import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { request } from 'node:http';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { crearRepoPrueba, vencerAccesosSinodal } from './repo_prueba.ts';
import { crearServidorHttpDoyang, idDeDispositivo } from '../src/app.ts';
import { firmarJwtDoyang } from '../src/auth.ts';
import { resolverConfiguracion } from '../src/configuracion.ts';
import { PASSWORD_DEMO, RepositorioSqliteDoyang, validarPayloadSinDatosTarjeta } from '../src/persistence.ts';
import { filtrarSnapshotPorRol } from '../src/vistas_por_rol.ts';

const SECRETO = 'test-secret-mi-doyang-by-cupa-2026-seguro';
const ACADEMIA = 'acad-leones-tkd';
const HOY = new Date(Date.now() - 6 * 3_600_000).toISOString().slice(0, 10);
const DUENO = { sub: 'dueno-1', academiaId: ACADEMIA, rol: 'dueno', nombre: 'Dueño' } as const;

type Json = Record<string, any>;

function estado(extra: Json = {}): Json {
  return {
    academia: {
      id: ACADEMIA,
      nombre: 'Leones',
      rfcOpcional: 'XAXX010101000',
      nominaMensualSueldosCentavos: 9_000_000,
      instructoresActivosCount: 3,
    },
    grados: [{ id: 'g-1', nombre: 'Verde', costoExamenCentavos: 45000 }],
    tutores: [
      { id: 'tut-1', nombreCompleto: 'Laura', correo: 'l@x.mx', consentimiento: { consentimientoSaludExpreso: false } },
      { id: 'tut-2', nombreCompleto: 'Baja', bloqueadoArco: true },
    ],
    alumnos: [
      { id: 'a-1', tutorId: 'tut-1', nombre: 'Mateo', apellidos: 'L', fechaNacimientoIso: '2015-01-01', sexoRama: 'varonil', campoNuevo: 'x' },
      { id: 'a-2', tutorId: 'tut-2', nombre: 'Bloqueado', bloqueadoArco: true },
    ],
    convocatoriasExamen: [{ id: 'conv-1', titulo: 'Examen', fechaIso: HOY, cerrada: false, notaInterna: 'x' }],
    inscripcionesExamen: [
      { id: 'ie-1', convocatoriaId: 'conv-1', alumnoId: 'a-1', motivoExcepcionOpcional: 'privado' },
      { id: 'ie-2', convocatoriaId: 'conv-1', alumnoId: 'a-2' },
    ],
    gastos: [{ id: 'gasto-1' }],
    productosEquipo: [{ id: 'p-1', costoProveedorCentavos: 1 }],
    configuracionSecreta: 'no debe salir',
    secuenciaInterna: 99,
    ...extra,
  };
}

async function levantar(snapshot: Json = estado()) {
  const repo = await crearRepoPrueba();
  await repo.inicializar();
  await repo.sembrarDemoDesarrollo();
  const server = crearServidorHttpDoyang({
    repo,
    jwtSecret: SECRETO,
    origenPermitidoCors: ['http://127.0.0.1:18098'],
    direccionesEnRed: () => ['http://192.168.1.20:8097'],
  });
  await new Promise<void>((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/v1`;
  const pedir = async (metodo: string, ruta: string, tk?: string, body?: unknown) => {
    const res = await fetch(base + ruta, {
      method: metodo,
      headers: { 'Content-Type': 'application/json', ...(tk ? { Authorization: `Bearer ${tk}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, headers: res.headers, json: (await res.json()) as Json };
  };
  const dueno = firmarJwtDoyang(DUENO, SECRETO);
  const subir = (tk: string, eventos: unknown[], extra: Json = {}) =>
    pedir('POST', '/sync/outbox', tk, { academiaId: ACADEMIA, eventos, ...extra });
  assert.equal((await subir(dueno, [], { snapshot })).status, 200);
  const pedirQr = async (nombreSinodal = 'Mtro. Park') =>
    (await pedir('POST', '/dispositivos/codigo', dueno, { sinodalConvocatoriaId: 'conv-1', nombreSinodal })).json;
  const entrar = async () => {
    const { codigo } = await pedirQr();
    return (await pedir('POST', '/dispositivos/vincular', undefined, { codigo, rolEsperado: 'sinodal' })).json;
  };
  return {
    repo,
    base,
    pedir,
    subir,
    dueno,
    pedirQr,
    entrar,
    cerrar: async () => {
      await new Promise<void>((r) => server.close(() => r()));
      await repo.cerrar();
    },
  };
}

const calificar = (id: string, payload: Json = {}, entidadId = 'ie-1') => ({
  id,
  academiaId: ACADEMIA,
  tipoOperacion: 'EVALUAR_EXAMEN_GRADO',
  entidadId,
  creadoEnIso: '2026-12-14T18:00:00Z',
  payload: { convocatoriaId: 'conv-1', ...payload },
});

function con(nombre: string, prueba: (c: Awaited<ReturnType<typeof levantar>>) => Promise<void>) {
  test(nombre, async () => {
    const c = await levantar();
    try {
      await prueba(c);
    } finally {
      await c.cerrar();
    }
  });
}

test('S1 · Cada rol recibe solo las claves permitidas (ni nómina, ni RFC, ni campos nuevos)', () => {
  const tutor = filtrarSnapshotPorRol(estado(), { rol: 'tutor', tutorId: 'tut-1' }) as Json;
  const instructor = filtrarSnapshotPorRol(estado(), { rol: 'instructor' }) as Json;
  const sinodal = filtrarSnapshotPorRol(estado(), { rol: 'sinodal', convocatoriaId: 'conv-1' }) as Json;
  const sinFamilia = filtrarSnapshotPorRol(estado(), { rol: 'tutor' }) as Json;
  for (const vista of [tutor, instructor, sinodal, sinFamilia]) {
    const texto = JSON.stringify(vista);
    for (const secreto of ['rfcOpcional', 'nominaMensual', 'instructoresActivos', 'configuracionSecreta', 'secuenciaInterna', 'campoNuevo', 'notaInterna', 'costoProveedor', 'motivoExcepcion', 'Bloqueado', 'Baja']) {
      assert.ok(!texto.includes(secreto), `se filtró ${secreto}`);
    }
  }
  assert.deepEqual(Object.keys(tutor.academia).sort(), ['id', 'nombre']);
  assert.deepEqual(Object.keys(sinodal.alumnos[0]).sort(), ['apellidos', 'id', 'nombre']);
  assert.deepEqual(sinodal.inscripcionesExamen.map((i: Json) => i.id), ['ie-1']);
  assert.deepEqual(instructor.grados, [{ id: 'g-1', nombre: 'Verde' }]);
  // Una familia dada de baja no ve nada aunque su celular siga vinculado.
  assert.deepEqual((filtrarSnapshotPorRol(estado(), { rol: 'tutor', tutorId: 'tut-2' }) as Json).alumnos, []);
});

con('S2 · Un evento malo no frena a los buenos y se dice cuál y por qué', async (c) => {
  const { token } = await c.entrar();
  const r = await c.subir(
    token,
    [
      calificar('e1', { observaciones: 'bien' }),
      calificar('e2', { observaciones: '4111 1111 1111 1111' }),
      calificar('e3', {}, 'ie-no-existe'),
      calificar('e4'),
    ],
    { permitirParcial: true },
  );
  assert.equal(r.status, 200);
  assert.equal(r.json.procesadosNuevos, 2);
  assert.deepEqual(
    r.json.rechazados.map((x: Json) => [x.id, x.codigo]).sort(),
    [['e2', 'VIOLACION_PCI'], ['e3', 'PERMISO_DENEGADO']],
  );
  // Sin pedirlo, el lote sigue siendo todo o nada.
  assert.equal((await c.subir(token, [calificar('e5'), calificar('e6', { n: '4111111111111111' })])).status, 400);
  const cambios = (await c.pedir('GET', '/sync/cambios?desde=0', c.dueno)).json;
  assert.deepEqual(cambios.cambios.map((x: Json) => x.id), ['e1', 'e4']);
});

con('S3 · Un mismo id con otro contenido se avisa; repetido igual no estorba', async (c) => {
  const gasto = (monto: number) => ({
    id: 'outbox-1',
    academiaId: ACADEMIA,
    tipoOperacion: 'REGISTRAR_GASTO',
    entidadId: 'gasto-1',
    creadoEnIso: '2026-12-14T18:00:00Z',
    payload: { id: 'gasto-1', montoCentavos: monto },
  });
  assert.equal((await c.subir(c.dueno, [gasto(100)])).json.procesadosNuevos, 1);
  assert.equal((await c.subir(c.dueno, [gasto(100)])).json.duplicadosIgnorados, 1);
  assert.equal((await c.subir(c.dueno, [gasto(200)])).status, 409);
  const parcial = await c.subir(c.dueno, [gasto(200)], { permitirParcial: true });
  assert.equal(parcial.json.rechazados[0].codigo, 'CONFLICTO_ID');
});

con('S4 · Una tablet no puede ocupar el id de la computadora, ni una academia el de otra', async (c) => {
  const { token } = await c.entrar();
  assert.equal((await c.subir(token, [calificar('outbox-1')])).json.procesadosNuevos, 1);
  assert.equal((await c.subir(c.dueno, [calificar('outbox-1', { deLaPc: true })])).json.procesadosNuevos, 1);
  const otra = firmarJwtDoyang({ ...DUENO, sub: 'd2', academiaId: 'academia-otra-2' }, SECRETO);
  const r = await c.pedir('POST', '/sync/outbox', otra, {
    eventos: [{ ...calificar('outbox-1'), academiaId: 'academia-otra-2' }],
  });
  assert.equal(r.json.procesadosNuevos, 1);
});

con('S5 · El estado de más de 1 MB sube desde la computadora pero no desde una tablet', async (c) => {
  const grande = estado({ asistencias: Array.from({ length: 12000 }, (_, i) => ({ id: `as-${i}`, nota: 'x'.repeat(120) })) });
  assert.ok(JSON.stringify(grande).length > 1024 * 1024);
  assert.equal((await c.subir(c.dueno, [], { snapshot: grande })).status, 200);
  const { token } = await c.entrar();
  assert.equal((await c.subir(token, [], { snapshot: grande })).status, 413);
});

con('S6 · Un número de tarjeta escrito en el estado se tapa y no frena la sincronización', async (c) => {
  const r = await c.subir(c.dueno, [], {
    permitirParcial: true,
    snapshot: estado({ gastos: [{ id: 'g', concepto: 'pagué con 4111 1111 1111 1111' }] }),
  });
  assert.equal(r.status, 200);
  const guardado = await c.repo.obtenerSnapshotAcademia(ACADEMIA);
  assert.ok(!JSON.stringify(guardado).includes('4111'));
});

con('S7 · Al terminar el día la tablet ya no ve alumnos, pero sí manda lo pendiente', async (c) => {
  const { token } = await c.entrar();
  const vencerHace = (ms: number) => vencerAccesosSinodal(c.repo, new Date(Date.now() - ms).toISOString());
  await vencerHace(3_600_000);
  assert.equal((await c.pedir('GET', `/academias/${ACADEMIA}/mi-vista`, token)).status, 401);
  assert.equal((await c.subir(token, [calificar('tarde-1')])).json.procesadosNuevos, 1);
  await vencerHace(8 * 24 * 3_600_000);
  assert.equal((await c.subir(token, [calificar('tarde-2')])).status, 401);
});

con('S8 · Repetir el canje con la misma clave da la misma sesión; con otra, no', async (c) => {
  const { codigo, direcciones } = await c.pedirQr();
  assert.deepEqual(direcciones, ['http://192.168.1.20:8097']);
  const canjear = (claveCanje: string) =>
    c.pedir('POST', '/dispositivos/vincular', undefined, { codigo, rolEsperado: 'sinodal', claveCanje });
  const a = await canjear('a'.repeat(40));
  const b = await canjear('a'.repeat(40));
  assert.equal(a.status, 200);
  assert.equal(b.json.dispositivoId, a.json.dispositivoId);
  assert.deepEqual(a.json.snapshot.alumnos.map((x: Json) => x.id), ['a-1']);
  assert.equal((await canjear('b'.repeat(40))).status, 400);
});

con('S9 · La pantalla del sinodal no gasta el código de una familia', async (c) => {
  const { codigo } = (await c.pedir('POST', '/dispositivos/codigo', c.dueno, { tutorId: 'tut-1' })).json;
  assert.equal((await c.pedir('POST', '/dispositivos/vincular', undefined, { codigo, rolEsperado: 'sinodal' })).status, 400);
  assert.equal((await c.pedir('POST', '/dispositivos/vincular', undefined, { codigo })).status, 200);
});

con('S10 · Quien firma lo dice la sesión de la tablet', async (c) => {
  const { token, dispositivoId } = await c.entrar();
  await c.subir(token, [
    { ...calificar('f1', { firmadoPor: 'Gran Maestro Falso' }, 'conv-1:1'), tipoOperacion: 'FIRMAR_BLOQUE_EXAMEN' },
  ]);
  const { cambios } = (await c.pedir('GET', '/sync/cambios?desde=0', c.dueno)).json;
  assert.equal(cambios[0].payload.firmadoPor, 'Gran Maestro Falso (QR de Mtro. Park)');
  assert.equal(cambios[0].payload.firmadoEnDispositivo, dispositivoId);
});

con('S10b · La tablet ve lo ya mandado aunque la computadora no lo aplique, y sus avisos', async (c) => {
  const { token, dispositivoId } = await c.entrar();
  await c.subir(token, [
    calificar('n1', { cambio: { calificaciones: { poomsae: 9 } } }),
    calificar('n2', { cambio: { calificaciones: { bal_kisul: 7 }, observaciones: 'bien' } }),
  ]);
  const ver = async () => (await c.pedir('GET', `/academias/${ACADEMIA}/mi-vista`, token)).json.snapshot;
  const ev = (await ver()).inscripcionesExamen[0].evaluacionOpcional;
  assert.deepEqual(ev.calificaciones, { poomsae: 9, bal_kisul: 7 });
  assert.equal(ev.observaciones, 'bien');
  // Cuando la computadora ya los revisó, manda su estado y sus motivos.
  await c.subir(c.dueno, [], {
    snapshot: estado({
      ultimaSecuenciaCambiosRemotos: 2,
      cambiosOmitidos: [
        { id: 'n1', motivo: 'ausente', usuarioOrigen: `sinodal:${dispositivoId}` },
        { id: 'x', motivo: 'de otra tablet', usuarioOrigen: 'sinodal:otra' },
      ],
    }),
  });
  const vista = await ver();
  assert.equal(vista.inscripcionesExamen[0].evaluacionOpcional, undefined);
  assert.deepEqual(vista.avisos.map((a: Json) => a.id), ['n1']);
});

con('S11 · Dos celulares se vinculan al mismo tiempo sin error', async (c) => {
  const fin = new Date(Date.now() + 60_000).toISOString();
  const titular = { rol: 'instructor', academiaId: ACADEMIA, usuarioId: 'instructor-kim', nombre: 'Kim' } as const;
  const hash = (t: string) => createHash('sha256').update(t).digest('hex');
  for (const n of ['uno', 'dos']) await c.repo.guardarCodigoVinculacion(hash(n), titular, 'dueno-1', fin);
  const ahora = new Date().toISOString();
  const r = await Promise.all(['uno', 'dos'].map((n) => c.repo.consumirCodigoVinculacion(hash(n), `d-${n}`, n, ahora)));
  assert.ok(r.every((x) => x?.nombre === 'Kim'));
});

con('S12 · Una página ajena no puede leer al servidor desde el navegador', async (c) => {
  const pedir = async (origin: string) =>
    (await fetch(`${c.base}/health`, { headers: { Origin: origin } })).headers.get('access-control-allow-origin');
  assert.equal(await pedir('https://pagina-mala.example'), null);
  assert.equal(await pedir('http://127.0.0.1:18098'), 'http://127.0.0.1:18098');
});

con('S13 · Frena a quien prueba contraseñas', async (c) => {
  const entrar = (password: string) => c.pedir('POST', '/auth/login', undefined, { correo: 'sabonim@leones.tkd', password });
  for (let i = 0; i < 10; i++) assert.equal((await entrar('mala')).status, 401);
  assert.equal((await entrar(PASSWORD_DEMO)).status, 429);
});

con('S13b · Fallar desde otro aparato no deja fuera a recepción', async (c) => {
  // 127.0.0.2 es la misma computadora con otra dirección: hace de otro aparato.
  const entrarDesde = (localAddress: string, password: string, tipo = 'application/json') =>
    new Promise<number>((listo, falla) => {
      const r = request(
        `${c.base}/auth/login`,
        { method: 'POST', localAddress, headers: { 'Content-Type': tipo } },
        (res) => {
          res.resume();
          listo(res.statusCode ?? 0);
        },
      );
      r.on('error', falla);
      r.end(JSON.stringify({ correo: 'sabonim@leones.tkd', password }));
    });
  for (let i = 0; i < 12; i++) await entrarDesde('127.0.0.2', 'mala');
  assert.equal(await entrarDesde('127.0.0.2', PASSWORD_DEMO), 429);
  assert.equal(await entrarDesde('127.0.0.1', PASSWORD_DEMO), 200);
  // Una página ajena no puede mandar JSON sin pedir permiso antes.
  assert.equal(await entrarDesde('127.0.0.1', PASSWORD_DEMO, 'text/plain'), 415);
});

con('S19 · Si cambia la fecha del examen, el QR del día anterior ya no entra', async (c) => {
  const { codigo } = await c.pedirQr();
  const otroDia = [{ id: 'conv-1', titulo: 'Examen', fechaIso: '2099-06-01', cerrada: false }];
  await c.subir(c.dueno, [], { snapshot: estado({ convocatoriasExamen: otroDia }) });
  const r = await c.pedir('POST', '/dispositivos/vincular', undefined, { codigo, rolEsperado: 'sinodal' });
  assert.equal(r.status, 400);
  assert.equal(r.json.token, undefined);
});

con('S20 · Si reemplazan los datos, la nota no cae en otro alumno con el mismo id', async (c) => {
  const { token } = await c.entrar();
  const otros = estado();
  otros.inscripcionesExamen = [{ id: 'ie-1', convocatoriaId: 'conv-1', alumnoId: 'a-9' }];
  await c.subir(c.dueno, [], { snapshot: otros });
  const nota = calificar('n1', { alumnoId: 'a-1', cambio: { calificaciones: { poomsae: 9 } } });
  const r = await c.subir(token, [nota], { permitirParcial: true });
  assert.equal(r.json.rechazados.length, 1);
  assert.match(r.json.rechazados[0].motivo, /otro alumno/);
  const firma = {
    id: 'f1',
    tipoOperacion: 'FIRMAR_BLOQUE_EXAMEN',
    entidadId: 'conv-1:1',
    creadoEnIso: nota.creadoEnIso,
    payload: {
      convocatoriaId: 'conv-1',
      bloque: 1,
      firmadoPor: 'X',
      firmadoEnIso: nota.creadoEnIso,
      alumnos: { 'ie-1': 'a-1' },
    },
  };
  const f = await c.subir(token, [firma], { permitirParcial: true });
  assert.equal(f.json.rechazados.length, 1);
  assert.match(f.json.rechazados[0].motivo, /otros alumnos/);
});

con('S21 · El servidor dice hasta dónde va su cuenta', async (c) => {
  const cambios = async (desde: number) => (await c.pedir('GET', `/sync/cambios?desde=${desde}`, c.dueno)).json;
  assert.equal((await cambios(50)).secuenciaActual, 0);
  const { token } = await c.entrar();
  await c.subir(token, [calificar('n1', { cambio: { calificaciones: { poomsae: 9 } } })]);
  const r = await cambios(50);
  assert.equal(r.cambios.length, 0);
  assert.ok(r.secuenciaActual > 0);
  assert.equal(r.idEnDesde, null);
  assert.equal((await cambios(r.secuenciaActual)).idEnDesde, 'n1');
});

con('S23 · Una falla del servidor no cuenta como contraseña equivocada', async (c) => {
  const entrar = (password: string) =>
    c.pedir('POST', '/auth/login', undefined, { correo: 'sabonim@leones.tkd', password });
  const real = c.repo.autenticarUsuario;
  c.repo.autenticarUsuario = async () => {
    throw new Error('la base no responde');
  };
  for (let i = 0; i < 12; i++) assert.equal((await entrar('x')).status, 500);
  c.repo.autenticarUsuario = real;
  assert.equal((await entrar('mala')).status, 401);
});

con('S22 · Muchos intentos a la vez no se saltan el freno', async (c) => {
  const real = c.repo.autenticarUsuario.bind(c.repo);
  let consultas = 0;
  c.repo.autenticarUsuario = async (correo: string, clave: string) => {
    consultas++;
    await new Promise((r) => setTimeout(r, 30));
    return real(correo, clave);
  };
  await Promise.all(
    Array.from({ length: 40 }, () =>
      c.pedir('POST', '/auth/login', undefined, { correo: 'sabonim@leones.tkd', password: 'mala' }),
    ),
  );
  assert.equal(consultas, 10);
});

test('S17 · El id de una tablet nunca parece número de tarjeta', () => {
  for (const hex of ['0927042185386c11aabbccddeeff0011', '4111111111111111aaaaaaaaaaaaaaaa', '0'.repeat(32)]) {
    const id = idDeDispositivo(hex);
    assert.doesNotMatch(id, /\d/);
    validarPayloadSinDatosTarjeta({ firmadoEnDispositivo: id, usuarioOrigen: `sinodal:${id}` });
  }
  assert.notEqual(idDeDispositivo('01'.repeat(16)), idDeDispositivo('10'.repeat(16)));
});

con('S18 · Generar otro QR deja sin efecto el anterior que nadie usó', async (c) => {
  const primero = (await c.pedirQr()).codigo;
  const segundo = (await c.pedirQr()).codigo;
  const entrar = (codigo: string) =>
    c.pedir('POST', '/dispositivos/vincular', undefined, { codigo, rolEsperado: 'sinodal' });
  assert.equal((await entrar(primero)).status, 400);
  const tablet = await entrar(segundo);
  assert.equal(tablet.status, 200);
  // Quien ya entró sigue adentro aunque se genere otro para un segundo sinodal.
  await c.pedirQr();
  assert.equal((await c.pedir('GET', `/academias/${ACADEMIA}/mi-vista`, tablet.json.token)).status, 200);
});

con('S14 · Las cuentas de demostración se apagan y la cuenta propia sí entra', async (c) => {
  assert.ok((await c.repo.desactivarCuentasDemo()) >= 5);
  assert.equal(await c.repo.autenticarUsuario('sabonim@leones.tkd', PASSWORD_DEMO), null);
  assert.equal(await c.repo.hayDuenoActivo(), false);
  const dueno = { academiaId: ACADEMIA, nombreAcademia: 'L', correo: 'Ana@X.mx', nombre: 'Ana', password: 'una-clave-larga-1' };
  await c.repo.guardarDueno(dueno);
  await c.repo.guardarDueno({ ...dueno, password: 'otra-clave-larga-2' });
  assert.equal(await c.repo.autenticarUsuario('ana@x.mx', 'una-clave-larga-1'), null);
  assert.equal((await c.repo.autenticarUsuario('ana@x.mx', 'otra-clave-larga-2'))?.rol, 'dueno');
  await assert.rejects(c.repo.guardarDueno({ ...dueno, academiaId: 'academia-otra-2' }), /otra academia/);
});

con('S15 · El servidor dice su identidad para notar si la base se creó de nuevo', async (c) => {
  const a = (await c.pedir('GET', '/sync/cambios?desde=0', c.dueno)).json.identidadServidor;
  assert.ok(a.length > 20);
  const otro = await levantar();
  assert.notEqual((await otro.pedir('GET', '/sync/cambios?desde=0', otro.dueno)).json.identidadServidor, a);
  await otro.cerrar();
  assert.equal((await c.pedir('GET', '/sync/cambios?desde=1e2', c.dueno)).status, 400);
});

test('S16 · En la red no se puede arrancar con cuentas de demostración ni con una clave pública', () => {
  const dir = mkdtempSync(join(tmpdir(), 'doyang-'));
  try {
    const MI_DOYANG_SQLITE_PATH = join(dir, 'x.sqlite');
    const red = ['--red-local'];
    assert.throws(() => resolverConfiguracion({ MI_DOYANG_SQLITE_PATH, MI_DOYANG_SEED_DEMO: 'true' }, red), /demostración/);
    assert.throws(
      () => resolverConfiguracion({ MI_DOYANG_SQLITE_PATH, MI_DOYANG_JWT_SECRET: 'dev-local-mi-doyang-jwt-secret-cupa-2026' }, red),
      /clave propia/,
    );
    assert.throws(() => resolverConfiguracion({ MI_DOYANG_SQLITE_PATH, MI_DOYANG_JWT_SECRET: 'corta' }, []), /clave propia/);
    const a = resolverConfiguracion({ MI_DOYANG_SQLITE_PATH }, red);
    assert.equal(a.sembrarDemo, false);
    assert.equal(a.enRed, true);
    assert.ok(a.jwtSecret.length >= 32);
    assert.equal(readFileSync(join(dir, 'clave_sesiones.txt'), 'utf8'), a.jwtSecret);
    assert.equal(resolverConfiguracion({ MI_DOYANG_SQLITE_PATH }, []).jwtSecret, a.jwtSecret);
    assert.equal(resolverConfiguracion({ MI_DOYANG_SQLITE_PATH, MI_DOYANG_HOST: '192.168.1.5' }, []).enRed, true);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

con('S17 · Al quitar los datos de ejemplo cambia la identidad, para que otro aparato no los regrese', async (c) => {
  const identidad = async () => (await c.pedir('GET', '/sync/cambios?desde=0', c.dueno)).json.identidadServidor;
  const antes = await identidad();
  const snapshot = { ...(await c.repo.obtenerSnapshotAcademia(ACADEMIA)), empezadoEnIsoOpcional: '2026-12-17T10:00:00.000Z' };
  const r = await c.subir(c.dueno, [], { snapshot });
  assert.equal(r.status, 200);
  assert.equal(await identidad(), `${antes}#2026-12-17T10:00:00.000Z`);
});
