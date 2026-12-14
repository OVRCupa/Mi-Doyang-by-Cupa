import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { crearServidorHttpDoyang } from '../src/app.ts';
import { firmarJwtDoyang } from '../src/auth.ts';
import { RepositorioSqliteDoyang } from '../src/persistence.ts';
import { filtrarSnapshotPorRol } from '../src/vistas_por_rol.ts';

const SECRETO_TEST = 'test-secret-mi-doyang-by-cupa-2026-seguro';
const ACADEMIA = 'acad-leones-tkd';

function token(sub: string, rol: 'dueno' | 'recepcion' | 'instructor' | 'tutor', tutorId?: string) {
  return firmarJwtDoyang({ sub, academiaId: ACADEMIA, rol, nombre: sub, tutorId }, SECRETO_TEST);
}

function snapshotDemo(): Record<string, unknown> {
  return {
    academia: { id: ACADEMIA, nombre: 'Doyang Leones TKD' },
    grados: [{ id: 'g-verde' }],
    tutores: [
      {
        id: 'tutor-laura',
        nombreCompleto: 'Laura López',
        telefonoWhatsapp: '+52 1 55 1111 2222',
        correo: 'laura@familia.mx',
        parentesco: 'madre',
        consentimiento: { tutorId: 'tutor-laura', consentimientoSaludExpreso: true },
      },
      {
        id: 'tutor-otro',
        nombreCompleto: 'Pedro Ortega',
        telefonoWhatsapp: '+52 1 55 3333 4444',
        correo: 'pedro@familia.mx',
        parentesco: 'padre',
        consentimiento: { tutorId: 'tutor-otro', consentimientoSaludExpreso: false },
      },
    ],
    alumnos: [
      { id: 'alu-mateo', tutorId: 'tutor-laura', nombre: 'Mateo', tipoSangreOpcional: 'O+', alergiasCuidadosOpcional: 'Asma' },
      { id: 'alu-iker', tutorId: 'tutor-otro', nombre: 'Iker', tipoSangreOpcional: 'A+', alergiasCuidadosOpcional: 'Ninguna' },
    ],
    asistencias: [
      { id: 'as-1', alumnoId: 'alu-mateo' },
      { id: 'as-2', alumnoId: 'alu-iker' },
    ],
    cargos: [
      { id: 'c-1', tutorId: 'tutor-laura', alumnoId: 'alu-mateo' },
      { id: 'c-2', tutorId: 'tutor-otro', alumnoId: 'alu-iker' },
    ],
    tickets: [
      { id: 't-1', tutorId: 'tutor-laura' },
      { id: 't-2', tutorId: 'tutor-otro' },
    ],
    gastos: [{ id: 'gasto-1' }],
    convocatoriasExamen: [{ id: 'conv-1' }],
    inscripcionesExamen: [
      { id: 'ie-1', alumnoId: 'alu-mateo' },
      { id: 'ie-2', alumnoId: 'alu-iker' },
    ],
    historialGrados: [
      { id: 'h-1', alumnoId: 'alu-mateo' },
      { id: 'h-2', alumnoId: 'alu-iker' },
    ],
    productosEquipo: [{ id: 'p-1' }],
    pedidosEquipo: [
      { id: 'pe-1', tutorId: 'tutor-laura', alumnoId: 'alu-mateo' },
      { id: 'pe-2', tutorId: 'tutor-otro', alumnoId: 'alu-iker' },
    ],
    torneos: [{ id: 'tor-1' }],
    inscripcionesTorneo: [
      { id: 'it-1', tutorId: 'tutor-laura', alumnoId: 'alu-mateo' },
      { id: 'it-2', tutorId: 'tutor-otro', alumnoId: 'alu-iker' },
    ],
    colaOutbox: [{ id: 'ev-1' }],
    bitacoraAuditoria: [{ id: 'b-1' }],
    secuenciaInterna: 7,
  };
}

function ids(lista: unknown): string[] {
  return (lista as Array<{ id: string }>).map((x) => x.id);
}

async function levantar() {
  const repo = new RepositorioSqliteDoyang(':memory:');
  await repo.inicializar();
  await repo.sembrarDemoDesarrollo();
  const server = crearServidorHttpDoyang({ repo, jwtSecret: SECRETO_TEST });
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address() as AddressInfo;
  const baseUrl = `http://127.0.0.1:${port}`;
  // El dueño sube el estado completo de la academia
  const res = await fetch(`${baseUrl}/api/v1/sync/outbox`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token('dueno-1', 'dueno')}` },
    body: JSON.stringify({ academiaId: ACADEMIA, eventos: [], snapshot: snapshotDemo() }),
  });
  assert.equal(res.status, 200);
  return {
    baseUrl,
    cerrar: async () => {
      await new Promise<void>((resolve) => server.close(() => resolve()));
      await repo.cerrar();
    },
  };
}

function get(baseUrl: string, ruta: string, tk: string) {
  return fetch(`${baseUrl}${ruta}`, { headers: { Authorization: `Bearer ${tk}` } });
}

function post(baseUrl: string, ruta: string, body: unknown, tk?: string) {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  if (tk) headers.Authorization = `Bearer ${tk}`;
  return fetch(`${baseUrl}${ruta}`, { method: 'POST', headers, body: JSON.stringify(body) });
}

test('R1 · El tutor solo ve a su familia', () => {
  const vista = filtrarSnapshotPorRol(snapshotDemo(), { rol: 'tutor', tutorId: 'tutor-laura' });
  assert.deepEqual(ids(vista.tutores), ['tutor-laura']);
  assert.deepEqual(ids(vista.alumnos), ['alu-mateo']);
  assert.deepEqual(ids(vista.asistencias), ['as-1']);
  assert.deepEqual(ids(vista.cargos), ['c-1']);
  assert.deepEqual(ids(vista.tickets), ['t-1']);
  assert.deepEqual(ids(vista.inscripcionesExamen), ['ie-1']);
  assert.deepEqual(ids(vista.historialGrados), ['h-1']);
  assert.deepEqual(ids(vista.pedidosEquipo), ['pe-1']);
  assert.deepEqual(ids(vista.inscripcionesTorneo), ['it-1']);
  assert.deepEqual(vista.gastos, []);
  assert.deepEqual(vista.colaOutbox, []);
  assert.deepEqual(vista.bitacoraAuditoria, []);
  // Lo público de la academia sí lo ve
  assert.deepEqual(ids(vista.convocatoriasExamen), ['conv-1']);
  assert.deepEqual(ids(vista.productosEquipo), ['p-1']);
});

test('R2 · El tutor sin familia vinculada no ve a nadie', () => {
  const vista = filtrarSnapshotPorRol(snapshotDemo(), { rol: 'tutor' });
  assert.deepEqual(vista.tutores, []);
  assert.deepEqual(vista.alumnos, []);
  assert.deepEqual(vista.tickets, []);
});

test('R3 · El instructor no ve dinero y la salud solo con consentimiento', () => {
  const vista = filtrarSnapshotPorRol(snapshotDemo(), { rol: 'instructor' });
  assert.deepEqual(vista.cargos, []);
  assert.deepEqual(vista.tickets, []);
  assert.deepEqual(vista.gastos, []);
  assert.deepEqual(vista.pedidosEquipo, []);
  assert.deepEqual(vista.productosEquipo, []);
  assert.deepEqual(ids(vista.alumnos), ['alu-mateo', 'alu-iker']);
  const [mateo, iker] = vista.alumnos as Array<Record<string, unknown>>;
  assert.equal(mateo.alergiasCuidadosOpcional, 'Asma');
  assert.equal(iker.alergiasCuidadosOpcional, null);
  assert.equal(iker.tipoSangreOpcional, null);
  const tutores = vista.tutores as Array<Record<string, unknown>>;
  assert.equal(tutores[0].telefonoWhatsapp, '+52 1 55 1111 2222');
  assert.equal(tutores[0].correo, undefined);
});

test('R4 · Dueño y recepción ven todo', () => {
  for (const rol of ['dueno', 'recepcion'] as const) {
    const vista = filtrarSnapshotPorRol(snapshotDemo(), { rol });
    assert.deepEqual(vista, snapshotDemo());
  }
});

test('R5 · Estado completo y resumen de dinero solo para dueño y recepción', async () => {
  const ctx = await levantar();
  try {
    for (const tk of [token('tutor-laura', 'tutor', 'tutor-laura'), token('instructor-kim', 'instructor')]) {
      assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/estado`, tk)).status, 403);
      assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/resumen`, tk)).status, 403);
    }
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/estado`, token('recepcion-1', 'recepcion'))).status, 200);
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/resumen`, token('recepcion-1', 'recepcion'))).status, 200);
  } finally {
    await ctx.cerrar();
  }
});

test('R6 · mi-vista entrega a cada rol solo lo suyo', async () => {
  const ctx = await levantar();
  try {
    const resTutor = await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, token('tutor-laura', 'tutor', 'tutor-laura'));
    assert.equal(resTutor.status, 200);
    const tutor = (await resTutor.json()) as { rol: string; snapshot: Record<string, unknown> };
    assert.equal(tutor.rol, 'tutor');
    assert.deepEqual(ids(tutor.snapshot.alumnos), ['alu-mateo']);

    const resInstr = await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, token('instructor-kim', 'instructor'));
    const instr = (await resInstr.json()) as { snapshot: Record<string, unknown> };
    assert.deepEqual(instr.snapshot.tickets, []);

    const otraAcademia = await get(ctx.baseUrl, `/api/v1/academias/academia-otra-2/mi-vista`, token('tutor-laura', 'tutor', 'tutor-laura'));
    assert.equal(otraAcademia.status, 403);
  } finally {
    await ctx.cerrar();
  }
});

test('R7 · Vincular el celular del instructor con un QR de un solo uso', async () => {
  const ctx = await levantar();
  try {
    const tkRecepcion = token('recepcion-1', 'recepcion');

    // Un tutor o un instructor no pueden generar códigos
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { instructorUsuarioId: 'instructor-kim' }, token('tutor-laura', 'tutor', 'tutor-laura'))).status, 403);
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { instructorUsuarioId: 'instructor-kim' }, token('instructor-kim', 'instructor'))).status, 403);
    // Solo se vinculan usuarios que son instructores de la academia
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { instructorUsuarioId: 'tutor-laura' }, tkRecepcion)).status, 400);

    const resCodigo = await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { instructorUsuarioId: 'instructor-kim' }, tkRecepcion);
    assert.equal(resCodigo.status, 200);
    const { codigo, expiraEnIso } = (await resCodigo.json()) as { codigo: string; expiraEnIso: string };
    assert.ok(codigo.length >= 40);
    assert.ok(Date.parse(expiraEnIso) > Date.now());

    const resVincular = await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo, nombreDispositivo: 'Android de Kim' });
    assert.equal(resVincular.status, 200);
    const vinculo = (await resVincular.json()) as { token: string; dispositivoId: string; usuario: { rol: string } };
    assert.equal(vinculo.usuario.rol, 'instructor');

    // El código no sirve dos veces
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo })).status, 400);
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo: 'inventado' })).status, 400);

    // Con la sesión del celular, el instructor ve su vista pero no el dinero
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, vinculo.token)).status, 200);
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/resumen`, vinculo.token)).status, 403);

    // Recepción ve el celular vinculado y lo puede desvincular
    const resLista = await get(ctx.baseUrl, '/api/v1/dispositivos', tkRecepcion);
    const lista = (await resLista.json()) as { dispositivos: Array<{ id: string; nombre: string; usuarioId: string; revocado: boolean }> };
    assert.equal(lista.dispositivos.length, 1);
    assert.equal(lista.dispositivos[0].nombre, 'Android de Kim');
    assert.equal(lista.dispositivos[0].usuarioId, 'instructor-kim');

    assert.equal((await post(ctx.baseUrl, `/api/v1/dispositivos/${vinculo.dispositivoId}/desvincular`, {}, token('tutor-laura', 'tutor', 'tutor-laura'))).status, 403);
    assert.equal((await post(ctx.baseUrl, `/api/v1/dispositivos/${vinculo.dispositivoId}/desvincular`, {}, tkRecepcion)).status, 200);

    // Desvinculado: la sesión del celular deja de servir al momento
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, vinculo.token)).status, 401);
  } finally {
    await ctx.cerrar();
  }
});

test('R8 · Invitar a una familia con un link de registro de un solo uso', async () => {
  const ctx = await levantar();
  try {
    const tkRecepcion = token('recepcion-1', 'recepcion');

    // Solo familias registradas en esta academia, y no ambos a la vez
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { tutorId: 'tutor-inventado' }, tkRecepcion)).status, 400);
    assert.equal(
      (await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { tutorId: 'tutor-laura', instructorUsuarioId: 'instructor-kim' }, tkRecepcion)).status,
      400,
    );
    // Un papá no puede invitar a nadie
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { tutorId: 'tutor-otro' }, token('tutor-laura', 'tutor', 'tutor-laura'))).status, 403);

    const resCodigo = await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { tutorId: 'tutor-laura' }, tkRecepcion);
    assert.equal(resCodigo.status, 200);
    const invitacion = (await resCodigo.json()) as { codigo: string; expiraEnIso: string; rol: string; titular: { nombre: string } };
    assert.equal(invitacion.rol, 'tutor');
    assert.equal(invitacion.titular.nombre, 'Laura López');
    const horas = (Date.parse(invitacion.expiraEnIso) - Date.now()) / 3_600_000;
    assert.ok(horas > 71 && horas <= 72, `el link debe durar 72 horas, dura ${horas}`);

    const resVincular = await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo: invitacion.codigo, nombreDispositivo: 'iPhone de Laura' });
    assert.equal(resVincular.status, 200);
    const vinculo = (await resVincular.json()) as { token: string; dispositivoId: string; usuario: { rol: string; tutorIdOpcional: string } };
    assert.equal(vinculo.usuario.rol, 'tutor');
    assert.equal(vinculo.usuario.tutorIdOpcional, 'tutor-laura');

    // El mismo link no sirve en otro celular
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo: invitacion.codigo })).status, 400);

    // Ya enlazada, la familia solo ve a sus hijos y nada del dinero de la academia
    const vista = (await (await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, vinculo.token)).json()) as {
      snapshot: Record<string, unknown>;
    };
    assert.deepEqual(ids(vista.snapshot.alumnos), ['alu-mateo']);
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/resumen`, vinculo.token)).status, 403);

    // Celular perdido: recepción lo desvincula y la sesión se corta
    const lista = (await (await get(ctx.baseUrl, '/api/v1/dispositivos', tkRecepcion)).json()) as {
      dispositivos: Array<{ id: string; rol: string; tutorId: string; titular: string }>;
    };
    assert.equal(lista.dispositivos[0].rol, 'tutor');
    assert.equal(lista.dispositivos[0].tutorId, 'tutor-laura');
    assert.equal((await post(ctx.baseUrl, `/api/v1/dispositivos/${vinculo.dispositivoId}/desvincular`, {}, tkRecepcion)).status, 200);
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, vinculo.token)).status, 401);

    // Celular nuevo: un link nuevo la vuelve a enlazar
    const nuevo = (await (await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { tutorId: 'tutor-laura' }, tkRecepcion)).json()) as { codigo: string };
    const revinculo = await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo: nuevo.codigo, nombreDispositivo: 'Celular nuevo de Laura' });
    assert.equal(revinculo.status, 200);
    const { token: tokenNuevo } = (await revinculo.json()) as { token: string };
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, tokenNuevo)).status, 200);
  } finally {
    await ctx.cerrar();
  }
});
