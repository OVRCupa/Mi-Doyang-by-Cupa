// Retirar el permiso de datos médicos los borra también del servidor.
import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { crearServidorHttpDoyang } from '../src/app.ts';
import { firmarJwtDoyang } from '../src/auth.ts';
import { crearWorker, type ConsultaSql, type Env } from '../src/worker.ts';
import { crearRepoPrueba } from './repo_prueba.ts';

const SECRETO = 'prueba-salud-mi-doyang-2026';
const ACADEMIA = 'acad-leones-tkd';
type Fila = Record<string, unknown>;

const estado = () => ({
  tutores: [
    { id: 't1', consentimiento: { tutorId: 't1', consentimientoSaludExpreso: true } },
    { id: 't2', consentimiento: { tutorId: 't2', consentimientoSaludExpreso: true } },
  ],
  alumnos: [
    { id: 'a1', tutorId: 't1', nombre: 'Leo', apellidos: 'Paz', fechaNacimientoIso: '2017-02-03', diagnosticoOpcional: 'SECRETO-1' },
    { id: 'a2', tutorId: 't2', nombre: 'Ana', apellidos: 'Sol', fechaNacimientoIso: '2016-02-03', diagnosticoOpcional: 'AJENO' },
  ],
});
const evento = (id: string, tipoOperacion: string, entidadId: string, payload: Fila) => ({
  id, academiaId: ACADEMIA, tipoOperacion, entidadId, payload, creadoEnIso: '2026-12-25T10:00:00.000',
});
const previos = [
  evento('e1', 'ACTUALIZAR_SALUD_ALUMNO', 'a1', { alumnoId: 'a1', consentimientoSaludExpreso: true, alergiasCuidadosOpcional: 'SECRETO-2' }),
  evento('e2', 'REGISTRAR_ALUMNO', 'a2', { id: 'a2', tutorId: 't2', tipoSangreOpcional: 'AJENO' }),
  evento('e3', 'SOLICITAR_INSCRIPCION', 'sol', { nombreTutor: 'Eva', nombre: 'Leo', apellidos: 'Paz', fechaNacimientoIso: '2017-02-03', alergiasOpcional: 'SECRETO-3' }),
];
const revocar = (id: string, tutorId: string) => evento(id, 'REVOCAR_CONSENTIMIENTO_SALUD', tutorId, { tutorId });
const ficha = (sub: string, rol: 'dueno' | 'tutor' | 'instructor') =>
  firmarJwtDoyang({ sub, academiaId: ACADEMIA, rol, nombre: 'X', tutorId: rol === 'tutor' ? 't1' : undefined }, SECRETO);

test('S1 · Servidor local: la familia retira su permiso y se borra del historial y del estado', async () => {
  const repo = await crearRepoPrueba();
  await repo.inicializar();
  await repo.sembrarDemoDesarrollo();
  const server = crearServidorHttpDoyang({ repo, jwtSecret: SECRETO });
  await new Promise<void>((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/v1/sync/outbox`;
  const mandar = (tk: string, cuerpo: Fila) =>
    fetch(base, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${tk}` },
      body: JSON.stringify({ academiaId: ACADEMIA, ...cuerpo }),
    });
  try {
    assert.equal((await mandar(ficha('dueno-1', 'dueno'), { eventos: previos, snapshot: estado() })).status, 200);
    assert.equal((await mandar(ficha('tutor:t1', 'tutor'), { eventos: [revocar('r0', 't2')] })).status, 403);
    assert.equal((await mandar(ficha('i', 'instructor'), { eventos: [revocar('r0', 't1')] })).status, 403);
    assert.equal((await mandar(ficha('tutor:t1', 'tutor'), { eventos: [revocar('r1', 't1')] })).status, 200);
    const todo = JSON.stringify([
      await repo.listarCambiosParaComputadora(ACADEMIA, 0, 100, { incluirRecepcion: true }),
      await repo.obtenerSnapshotAcademia(ACADEMIA),
    ]);
    assert.ok(!todo.includes('SECRETO'), todo);
    assert.equal(todo.split('AJENO').length - 1, 2, 'la otra familia no se toca');
    const tutores = (await repo.obtenerSnapshotAcademia(ACADEMIA))!.tutores as Array<{ consentimiento: Fila }>;
    assert.deepEqual(tutores.map((t) => t.consentimiento.consentimientoSaludExpreso), [false, true]);
  } finally {
    await new Promise<void>((r) => server.close(() => r()));
    await repo.cerrar();
  }
});

test('S2 · Nube: borra historial y estado, aunque otro aparato suba el suyo a la vez', async () => {
  const cambios: Fila[] = previos.map((e, i) => ({ secuencia: i + 1, entidad_id: e.entidadId, usuario_origen: 'dueno-1', payload_json: e.payload }));
  let guardado: Fila = estado();
  let version = 1;
  let interrupciones = 1;
  const sql: ConsultaSql = async (partes, ...v) => {
    const t = partes.join('?').replace(/\s+/g, ' ').trim();
    if (t.startsWith('SELECT secuencia, entidad_id, usuario_origen')) return cambios;
    if (t.startsWith('UPDATE cambios_para_computadora')) {
      cambios.find((c) => c.secuencia === v[2])!.payload_json = JSON.parse(String(v[0]));
      return [];
    }
    if (t.startsWith('SELECT estado_json, actualizado_en::text')) return [{ estado_json: guardado, version: `${version}` }];
    if (t.startsWith('SELECT estado_json')) return [{ estado_json: guardado }];
    if (t.startsWith('UPDATE snapshots_academia')) {
      if (interrupciones-- > 0) {
        version++;
        guardado = { ...estado(), nuevo: true };
      }
      if (v[2] !== `${version}`) return [];
      guardado = JSON.parse(String(v[0]));
      return [{ academia_id: ACADEMIA }];
    }
    return [];
  };
  const env: Env = { DATABASE_URL: '', JWT_SECRET: SECRETO };
  const mandar = async (tutorId: string) => {
    const r = await crearWorker(() => sql).fetch(
      new Request('https://api.prueba/api/v1/sync/outbox', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${ficha('tutor:t1', 'tutor')}` },
        body: JSON.stringify({ eventos: [revocar('r', tutorId)] }),
      }),
      env,
    );
    return (await r.json()) as { aceptados: string[]; rechazados: unknown[] };
  };
  assert.equal((await mandar('t2')).rechazados.length, 1);
  assert.deepEqual((await mandar('t1')).aceptados, ['r']);
  const todo = JSON.stringify([cambios, guardado]);
  assert.ok(!todo.includes('SECRETO'), todo);
  assert.equal(todo.split('AJENO').length - 1, 2);
  assert.equal(guardado.nuevo, true, 'no pisa lo que subió el otro aparato');
});
