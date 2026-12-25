// El Worker de la nube no entrega ni acepta lo que no le toca a cada rol.
import assert from 'node:assert/strict';
import test from 'node:test';
import { firmarJwtDoyang } from '../src/auth.ts';
import { filtrarSnapshotPorRol } from '../src/vistas_por_rol.ts';
import { crearWorker, type ConsultaSql, type Env } from '../src/worker.ts';

const SECRETO = 'prueba-worker-permisos-mi-doyang-2026';
const env: Env = { DATABASE_URL: '', JWT_SECRET: SECRETO };

function preparar() {
  const guardados: string[] = [];
  const sql: ConsultaSql = async (partes, ...valores) => {
    const texto = partes.join('?');
    if (texto.includes('INSERT INTO cambios_para_computadora')) guardados.push(String(valores[2]));
    if (texto.includes('SELECT secuencia')) {
      return [{ secuencia: 1, evento_id: 'e1', tipo_operacion: 'EMITIR_TICKET_PAGO', entidad_id: 't', payload_json: {}, rol_origen: 'dueno', usuario_origen: 'u', creado_en_iso: '' }];
    }
    return [];
  };
  const worker = crearWorker(() => sql);
  const llamar = async (rol: 'dueno' | 'recepcion' | 'instructor' | 'tutor', metodo: string, ruta: string, cuerpo?: unknown) => {
    const token = firmarJwtDoyang({ sub: 'u-1', academiaId: 'acad-w', rol, nombre: 'X', tutorId: 'tut-1' }, SECRETO);
    const r = await worker.fetch(
      new Request(`https://api.prueba${ruta}`, {
        method: metodo,
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
        body: cuerpo === undefined ? undefined : JSON.stringify(cuerpo),
      }),
      env,
    );
    return { estado: r.status, json: (await r.json()) as Record<string, unknown> };
  };
  return { llamar, guardados };
}

test('P1 · Solo dueño y recepción traen los cambios de la academia', async () => {
  const { llamar } = preparar();
  for (const rol of ['instructor', 'tutor'] as const) {
    const r = await llamar(rol, 'GET', '/api/v1/sync/cambios?desde=0');
    assert.equal(r.estado, 403);
    assert.equal(r.json.cambios, undefined);
  }
  for (const rol of ['dueno', 'recepcion'] as const) {
    assert.equal((await llamar(rol, 'GET', '/api/v1/sync/cambios?desde=0')).estado, 200);
  }
});

test('P2 · Cada rol solo manda lo suyo y lo demás regresa rechazado', async () => {
  const { llamar, guardados } = preparar();
  const ev = (id: string, tipoOperacion: string) => ({ id, tipoOperacion, entidadId: 'x', payload: {} });
  const r = await llamar('instructor', 'POST', '/api/v1/sync/outbox', {
    eventos: [ev('a', 'REGISTRAR_ASISTENCIA'), ev('b', 'EMITIR_TICKET_PAGO')],
  });
  assert.equal(r.estado, 200);
  assert.deepEqual(r.json.aceptados, ['a']);
  assert.deepEqual((r.json.rechazados as Array<{ id: string }>).map((x) => x.id), ['b']);
  assert.deepEqual(guardados, ['REGISTRAR_ASISTENCIA']);
  const caja = await llamar('recepcion', 'POST', '/api/v1/sync/outbox', { eventos: [ev('c', 'EMITIR_TICKET_PAGO')] });
  assert.deepEqual(caja.json.aceptados, ['c']);
});

test('P3 · El instructor recibe grupos con horario; los de otros no, si ya tiene suyos', () => {
  const grupo = (id: string, instructorId: string) => ({
    id, academiaId: 'acad-w', nombre: id, nivel: 'principiante', diasTexto: 'L-M', horarioPorDia: { '1': {} },
    horaInicio: '17:00', horaFin: '18:00', instructorId, instructoresIds: [instructorId], alumnosIds: ['al-1'], activo: true,
  });
  const ver = (grupos: unknown[]) =>
    filtrarSnapshotPorRol({ gruposAcademia: grupos }, { rol: 'instructor', sub: 'u-1' }).gruposAcademia as Array<Record<string, unknown>>;
  assert.deepEqual(ver([grupo('g1', 'u-1'), grupo('g2', 'otro')]).map((g) => g.id), ['g1']);
  const sinLigar = ver([grupo('g1', 'personal-1'), grupo('g2', 'otro')]);
  assert.equal(sinLigar.length, 2);
  assert.deepEqual(sinLigar[0].alumnosIds, ['al-1']);
  assert.ok(sinLigar[0].horarioPorDia);
});
