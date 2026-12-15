import assert from 'node:assert/strict';
import type { IncomingMessage } from 'node:http';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import pg from 'pg';
import { crearServidorHttpDoyang, ipDelCliente } from '../src/app.ts';
import { resolverConfiguracion } from '../src/configuracion.ts';
import { aplicarMigraciones, listarMigraciones } from '../src/migraciones.ts';
import { PASSWORD_DEMO, type ClienteSqlPg } from '../src/persistence.ts';
import { crearRepoPrueba, URL_POSTGRES_PRUEBA } from './repo_prueba.ts';

const SECRETO = 'prueba-nube-mi-doyang-by-cupa-2026-segura';
const CLAVE_PROPIA = 'k'.repeat(40);

function peticion(remoteAddress: string, xff?: string): IncomingMessage {
  return {
    socket: { remoteAddress },
    headers: xff === undefined ? {} : { 'x-forwarded-for': xff },
  } as unknown as IncomingMessage;
}

test('N1 · Sin proxy se usa la conexión; detrás de uno se usa lo que él agregó', () => {
  assert.equal(ipDelCliente(peticion('10.0.0.9', '1.1.1.1'), 0), '10.0.0.9');
  assert.equal(ipDelCliente(peticion('10.0.0.9', '203.0.113.7'), 1), '203.0.113.7');
  // Lo de la izquierda lo escribe quien manda: no se le cree.
  assert.equal(ipDelCliente(peticion('10.0.0.9', '6.6.6.6, 203.0.113.7'), 1), '203.0.113.7');
  assert.equal(ipDelCliente(peticion('10.0.0.9', '6.6.6.6, 203.0.113.7, 10.1.1.1'), 2), '203.0.113.7');
  assert.equal(ipDelCliente(peticion('10.0.0.9'), 1), '10.0.0.9');
});

test('N2 · Postgres pide clave propia de sesiones y los proxies se validan', () => {
  assert.throws(
    () => resolverConfiguracion({ MI_DOYANG_DB_ENGINE: 'postgres', MI_DOYANG_HOST: '0.0.0.0' }, []),
    /MI_DOYANG_JWT_SECRET/,
  );
  const ok = resolverConfiguracion(
    { MI_DOYANG_DB_ENGINE: 'postgres', MI_DOYANG_HOST: '0.0.0.0', MI_DOYANG_JWT_SECRET: CLAVE_PROPIA, MI_DOYANG_PROXIES_CONFIANZA: '1' },
    [],
  );
  assert.equal(ok.motor, 'postgres');
  assert.equal(ok.proxiesDeConfianza, 1);
  assert.equal(ok.sembrarDemo, false);
  assert.throws(
    () => resolverConfiguracion({ MI_DOYANG_JWT_SECRET: CLAVE_PROPIA, MI_DOYANG_PROXIES_CONFIANZA: 'muchos' }, []),
    /PROXIES_CONFIANZA/,
  );
});

test('N3 · Detrás del proxy de la nube, quien prueba contraseñas no deja fuera a los demás', async () => {
  const repo = await crearRepoPrueba();
  await repo.inicializar();
  await repo.sembrarDemoDesarrollo();
  const server = crearServidorHttpDoyang({ repo, jwtSecret: SECRETO, proxiesDeConfianza: 1 });
  await new Promise<void>((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/v1`;
  const entrar = (ip: string, password: string) =>
    fetch(`${base}/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': ip },
      body: JSON.stringify({ correo: 'sabonim@leones.tkd', password }),
    }).then((r) => r.status);
  try {
    for (let i = 0; i < 12; i++) await entrar('198.51.100.4', 'mala');
    assert.equal(await entrar('198.51.100.4', 'mala'), 429);
    // Otra persona llega por el mismo proxy y sí entra.
    assert.equal(await entrar('203.0.113.7', PASSWORD_DEMO), 200);
  } finally {
    await new Promise<void>((r) => server.close(() => r()));
    await repo.cerrar();
  }
});

test('N4 · Las migraciones van en orden de número', () => {
  const lista = listarMigraciones();
  assert.ok(lista.length >= 5);
  assert.deepEqual([...lista].sort(), lista);
  assert.equal(lista[0], '001_esquema_postgres.sql');
});

test('N5 · Migrar dos veces no repite nada', { skip: !URL_POSTGRES_PRUEBA && 'sin MI_DOYANG_TEST_DATABASE_URL' }, async () => {
  const esquema = `prueba_migrar_${Date.now()}`;
  const admin = new pg.Client({ connectionString: URL_POSTGRES_PRUEBA });
  await admin.connect();
  await admin.query(`CREATE SCHEMA ${esquema}`);
  const pool = new pg.Pool({ connectionString: URL_POSTGRES_PRUEBA, options: `-c search_path=${esquema}` });
  try {
    const primera = await aplicarMigraciones(pool as unknown as ClienteSqlPg);
    assert.deepEqual(primera, listarMigraciones());
    const segunda = await aplicarMigraciones(pool as unknown as ClienteSqlPg);
    assert.deepEqual(segunda, []);
    const identidad = await pool.query(`SELECT valor FROM ajustes_servidor WHERE clave = 'identidad'`);
    assert.equal(identidad.rowCount, 1);
  } finally {
    await pool.end();
    await admin.query(`DROP SCHEMA ${esquema} CASCADE`);
    await admin.end();
  }
});
