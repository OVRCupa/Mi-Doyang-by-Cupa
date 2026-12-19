// QR del Worker de la nube (Cloudflare + Neon) contra un Postgres real.
// Corre solo con MI_DOYANG_TEST_DATABASE_URL; con SQLite no aplica.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import test from 'node:test';
import pg from 'pg';
import { firmarJwtDoyang } from '../src/auth.ts';
import { aplicarMigraciones } from '../src/migraciones.ts';
import type { ClienteSqlPg } from '../src/persistence.ts';
import { crearWorker, nuevoCodigoQr, type ConsultaSql, type Env } from '../src/worker.ts';
import { URL_POSTGRES_PRUEBA } from './repo_prueba.ts';

const SECRETO = 'prueba-worker-qr-mi-doyang-2026-segura';
const PATRON_CODIGO_APP = /^[A-Za-z0-9_-]{16,200}$/;

test('W0 · El código del QR cabe en lo que la app acepta', () => {
  for (let i = 0; i < 50; i++) assert.match(nuevoCodigoQr(), PATRON_CODIGO_APP);
});

test('W1 · Enlazar QR, QR del sinodal, familia e instructor funcionan en el Worker', { skip: !URL_POSTGRES_PRUEBA }, async () => {
  const esquema = `prueba_w_${randomUUID().replaceAll('-', '')}`;
  const admin = new pg.Client({ connectionString: URL_POSTGRES_PRUEBA });
  await admin.connect();
  await admin.query(`CREATE SCHEMA ${esquema}`);
  await admin.end();
  const pool = new pg.Pool({
    connectionString: URL_POSTGRES_PRUEBA,
    options: `-c search_path=${esquema}`,
    max: 2,
  });
  try {
    await aplicarMigraciones(pool as unknown as ClienteSqlPg);
    // Como en la nube: la base tiene la regla vieja que no deja guardar QR de dueño o recepción.
    await pool.query(`ALTER TABLE codigos_vinculacion ADD CONSTRAINT codigos_vinculacion_check
      CHECK ((rol = 'instructor' AND usuario_id IS NOT NULL) OR (rol = 'tutor' AND tutor_id IS NOT NULL)) NOT VALID`);

    const hoy = new Date(Date.now() - 6 * 3600_000).toISOString().slice(0, 10);
    await pool.query(`INSERT INTO academias (id, nombre) VALUES ('acad-w', 'Leones Woo')`);
    await pool.query(
      `INSERT INTO usuarios_academia (id, academia_id, correo, nombre, rol, password_hash)
       VALUES ('u-dueno', 'acad-w', 'dueno@w.tkd', 'Sabonim', 'dueno', 'x'),
              ('u-kim', 'acad-w', 'kim@w.tkd', 'Kim', 'instructor', 'x')`,
    );
    const snapshot = {
      academia: { id: 'acad-w', nombre: 'Leones Woo' },
      tutores: [{ id: 'tut-1', nombreCompleto: 'Laura Pérez' }],
      alumnos: [{ id: 'al-1', nombre: 'Mateo', apellidos: 'Pérez', gradoActualId: 'kup-10', tutorId: 'tut-1' }],
      grados: [],
      convocatoriasExamen: [{ id: 'conv-1', titulo: 'Examen', fechaIso: hoy, sinodal: 'Kim', bloques: [] }],
      inscripcionesExamen: [{ id: 'insc-1', convocatoriaId: 'conv-1', alumnoId: 'al-1', gradoActualId: 'kup-10' }],
    };
    await pool.query(`INSERT INTO snapshots_academia (academia_id, estado_json) VALUES ('acad-w', $1)`, [
      JSON.stringify(snapshot),
    ]);

    const sql: ConsultaSql = async (partes, ...valores) => {
      const texto = partes.reduce((a, p, i) => a + (i > 0 ? `$${i}` : '') + p, '');
      return (await pool.query(texto, valores)).rows as Record<string, unknown>[];
    };
    const worker = crearWorker(() => sql);
    const env: Env = { DATABASE_URL: '', JWT_SECRET: SECRETO };
    const llamar = async (metodo: string, ruta: string, cuerpo?: unknown, token?: string) => {
      const r = await worker.fetch(
        new Request(`https://api.prueba${ruta}`, {
          method: metodo,
          headers: {
            'Content-Type': 'application/json',
            ...(token ? { Authorization: `Bearer ${token}` } : {}),
          },
          body: cuerpo === undefined ? undefined : JSON.stringify(cuerpo),
        }),
        env,
      );
      return { estado: r.status, json: (await r.json()) as Record<string, unknown> };
    };
    const tokenDueno = firmarJwtDoyang(
      { sub: 'u-dueno', academiaId: 'acad-w', rol: 'dueno', nombre: 'Sabonim' },
      SECRETO,
    );

    // Enlazar QR (otro aparato de recepción)
    const qr = await llamar('POST', '/api/v1/dispositivos/codigo', { tipo: 'dispositivo', rolDestino: 'recepcion' }, tokenDueno);
    assert.equal(qr.estado, 200, JSON.stringify(qr.json));
    assert.match(String(qr.json.codigo), PATRON_CODIGO_APP);
    const canje = await llamar('POST', '/api/v1/dispositivos/vincular', { codigo: qr.json.codigo, nombreDispositivo: 'Tablet' });
    assert.equal(canje.estado, 200, JSON.stringify(canje.json));
    assert.equal((canje.json.usuario as Record<string, unknown>).rol, 'recepcion');
    assert.equal((canje.json.usuario as Record<string, unknown>).nombre, 'Sabonim');
    assert.equal((await llamar('POST', '/api/v1/dispositivos/vincular', { codigo: qr.json.codigo })).estado, 400);

    // El dueño puede dar dueño; recepción no.
    const qrDueno = await llamar('POST', '/api/v1/dispositivos/codigo', { tipo: 'dispositivo', rolDestino: 'dueno' }, tokenDueno);
    assert.equal(qrDueno.json.rol, 'dueno');
    const tokenRecepcion = String(canje.json.token);
    const qrDeRecepcion = await llamar('POST', '/api/v1/dispositivos/codigo', { tipo: 'dispositivo', rolDestino: 'dueno' }, tokenRecepcion);
    assert.equal(qrDeRecepcion.json.rol, 'recepcion');

    // Familia e instructor
    const familia = await llamar('POST', '/api/v1/dispositivos/codigo', { tutorId: 'tut-1' }, tokenDueno);
    assert.equal(familia.json.rol, 'tutor');
    const canjeFamilia = await llamar('POST', '/api/v1/dispositivos/vincular', { codigo: familia.json.codigo });
    assert.equal((canjeFamilia.json.usuario as Record<string, unknown>).tutorIdOpcional, 'tut-1');
    const instructor = await llamar('POST', '/api/v1/dispositivos/codigo', { instructorUsuarioId: 'u-kim' }, tokenDueno);
    assert.equal(instructor.json.rol, 'instructor');

    // QR del sinodal: entra solo a su examen y la misma tablet puede repetir.
    const qrSinodal = await llamar(
      'POST',
      '/api/v1/dispositivos/codigo',
      { sinodalConvocatoriaId: 'conv-1', nombreSinodal: 'Sabonim Kim' },
      tokenDueno,
    );
    assert.equal(qrSinodal.estado, 200, JSON.stringify(qrSinodal.json));
    assert.match(String(qrSinodal.json.codigo), PATRON_CODIGO_APP);
    const clave = 'c'.repeat(40);
    const entrada = await llamar('POST', '/api/v1/dispositivos/vincular', {
      codigo: qrSinodal.json.codigo,
      rolEsperado: 'sinodal',
      claveCanje: clave,
    });
    assert.equal(entrada.estado, 200, JSON.stringify(entrada.json));
    const usuario = entrada.json.usuario as Record<string, unknown>;
    assert.equal(usuario.rol, 'sinodal');
    assert.equal(usuario.convocatoriaIdOpcional, 'conv-1');
    assert.ok(String(entrada.json.expiraEnIso).endsWith('Z'));
    const vista = entrada.json.snapshot as Record<string, unknown>;
    assert.equal((vista.inscripcionesExamen as unknown[]).length, 1);
    const repetida = await llamar('POST', '/api/v1/dispositivos/vincular', {
      codigo: qrSinodal.json.codigo,
      rolEsperado: 'sinodal',
      claveCanje: clave,
    });
    assert.equal(repetida.estado, 200);
    assert.equal(repetida.json.dispositivoId, entrada.json.dispositivoId);
    // Otra tablet ya no puede usarlo.
    assert.equal(
      (await llamar('POST', '/api/v1/dispositivos/vincular', { codigo: qrSinodal.json.codigo, rolEsperado: 'sinodal', claveCanje: 'd'.repeat(40) })).estado,
      400,
    );

    const tokenSinodal = String(entrada.json.token);
    const miVista = await llamar('GET', '/api/v1/academias/acad-w/mi-vista', undefined, tokenSinodal);
    assert.equal(miVista.estado, 200);
    assert.equal(((miVista.json.snapshot as Record<string, unknown>).alumnos as unknown[]).length, 1);

    const envio = await llamar(
      'POST',
      '/api/v1/sync/outbox',
      {
        eventos: [
          {
            id: 'ev-1',
            tipoOperacion: 'EVALUAR_EXAMEN_GRADO',
            entidadId: 'insc-1',
            creadoEnIso: new Date().toISOString(),
            payload: { convocatoriaId: 'conv-1', alumnoId: 'al-1', cambio: { calificaciones: { basicos: 9 } } },
          },
          {
            id: 'ev-2',
            tipoOperacion: 'COBRAR_TICKET',
            entidadId: 'x',
            creadoEnIso: new Date().toISOString(),
            payload: {},
          },
        ],
      },
      tokenSinodal,
    );
    assert.equal(envio.estado, 200);
    assert.deepEqual(envio.json.aceptados, ['ev-1']);
    assert.equal((envio.json.rechazados as unknown[]).length, 1);
  } finally {
    await pool.end();
    const limpieza = new pg.Client({ connectionString: URL_POSTGRES_PRUEBA });
    await limpieza.connect();
    await limpieza.query(`DROP SCHEMA ${esquema} CASCADE`);
    await limpieza.end();
  }
});
