import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { crearRepoPrueba } from './repo_prueba.ts';
import { crearServidorHttpDoyang } from '../src/app.ts';
import { firmarJwtDoyang } from '../src/auth.ts';
import { RepositorioSqliteDoyang } from '../src/persistence.ts';
import { filtrarSnapshotPorRol } from '../src/vistas_por_rol.ts';

const SECRETO_TEST = 'test-secret-mi-doyang-by-cupa-2026-seguro';
const ACADEMIA = 'acad-leones-tkd';
/** Hoy en el centro de México, para que la ventana del examen siempre incluya "ahora". */
const HOY = new Date(Date.now() - 6 * 3_600_000).toISOString().slice(0, 10);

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
    convocatoriasExamen: [
      { id: 'conv-1', titulo: 'Examen de invierno', fechaIso: HOY, cerrada: false },
      { id: 'conv-pasada', titulo: 'Examen de verano', fechaIso: '2026-06-20', cerrada: false },
      { id: 'conv-futura', titulo: 'Examen de primavera', fechaIso: '2099-03-14', cerrada: false },
    ],
    inscripcionesExamen: [
      { id: 'ie-1', convocatoriaId: 'conv-1', alumnoId: 'alu-mateo', bloque: 1, numero: 101, cargoId: 'c-1' },
      { id: 'ie-2', convocatoriaId: 'conv-pasada', alumnoId: 'alu-iker', bloque: 1, numero: 101, cargoId: 'c-2' },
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
  const repo = await crearRepoPrueba();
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
  assert.deepEqual(ids(vista.convocatoriasExamen), ['conv-1', 'conv-pasada', 'conv-futura']);
  assert.deepEqual(ids(vista.productosEquipo), ['p-1']);
});

test('R1b · La cuota del alumno la ve su familia, no el instructor', () => {
  const snapshot = snapshotDemo() as { alumnos: Array<Record<string, unknown>> };
  snapshot.alumnos.find((a) => a.id === 'alu-mateo')!.cuotaExamenCentavosOpcional = 0;
  const de = (contexto: Parameters<typeof filtrarSnapshotPorRol>[1]) =>
    (filtrarSnapshotPorRol(snapshot, contexto).alumnos as Array<Record<string, unknown>>)
      .find((a) => a.id === 'alu-mateo')!;
  assert.equal(de({ rol: 'tutor', tutorId: 'tutor-laura' }).cuotaExamenCentavosOpcional, 0);
  assert.equal('cuotaExamenCentavosOpcional' in de({ rol: 'instructor' }), false);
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

test('R4 · Dueño ve todo y recepción no ve nómina ni sueldos', () => {
  const base = snapshotDemo();
  const vistaDueno = filtrarSnapshotPorRol(base, { rol: 'dueno' });
  assert.deepEqual(vistaDueno, base);

  const conNomina = {
    ...base,
    puestosPersonal: [{ id: 'puesto-1', nombre: 'Instructor' }],
    personalAcademia: [{ id: 'per-1', nombre: 'Carlos', montoSueldoCentavos: 200000 }],
    pagosSueldo: [{ id: 'pago-1', personalId: 'per-1', montoCentavos: 200000 }],
  };
  const vistaRecepcion = filtrarSnapshotPorRol(conNomina, { rol: 'recepcion' });
  assert.deepEqual(vistaRecepcion.puestosPersonal, []);
  assert.deepEqual(vistaRecepcion.personalAcademia, []);
  assert.deepEqual(vistaRecepcion.pagosSueldo, []);
  assert.equal((vistaRecepcion.alumnos as unknown[]).length, (base.alumnos as unknown[]).length);

  const vistaInst = filtrarSnapshotPorRol(
    {
      ...conNomina,
      gruposAcademia: [
        { id: 'g-1', nombre: 'Infantil A', instructorIdOpcional: 'inst-1', rama: 'Varonil', dias: 'L-M-V', horaInicio: '17:00', horaFin: '18:00', activo: true },
        { id: 'g-2', nombre: 'Juvenil B', instructorIdOpcional: 'inst-2', rama: 'Mixto', dias: 'M-J', horaInicio: '18:00', horaFin: '19:00', activo: true },
      ],
    },
    { rol: 'instructor', sub: 'inst-1' },
  );
  assert.deepEqual(vistaInst.personalAcademia, []);
  assert.deepEqual((vistaInst.gruposAcademia as Array<{ id: string }>).map((g) => g.id), ['g-1']);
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

test('R9 · El sinodal entra con un QR que solo sirve el día del examen', async () => {
  const ctx = await levantar();
  try {
    const tkRecepcion = token('recepcion-1', 'recepcion');

    // Solo dueño y recepción generan el QR; el examen debe existir y ser hoy o después
    assert.equal(
      (await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { sinodalConvocatoriaId: 'conv-1' }, token('instructor-kim', 'instructor'))).status,
      403,
    );
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { sinodalConvocatoriaId: 'conv-inventada' }, tkRecepcion)).status, 400);
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { sinodalConvocatoriaId: 'conv-pasada' }, tkRecepcion)).status, 400);

    // Se puede imprimir antes, pero el QR de un examen futuro todavía no abre nada
    const futuro = await post(ctx.baseUrl, '/api/v1/dispositivos/codigo', { sinodalConvocatoriaId: 'conv-futura' }, tkRecepcion);
    assert.equal(futuro.status, 200);
    const qrFuturo = (await futuro.json()) as { codigo: string };
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo: qrFuturo.codigo })).status, 400);

    const resCodigo = await post(
      ctx.baseUrl,
      '/api/v1/dispositivos/codigo',
      { sinodalConvocatoriaId: 'conv-1', nombreSinodal: 'Mtro. Park' },
      tkRecepcion,
    );
    assert.equal(resCodigo.status, 200);
    const qr = (await resCodigo.json()) as { codigo: string; rol: string; expiraEnIso: string };
    assert.equal(qr.rol, 'sinodal');
    const horasRestantes = (Date.parse(qr.expiraEnIso) - Date.now()) / 3_600_000;
    assert.ok(horasRestantes > 0 && horasRestantes <= 32, `el QR solo dura el día del examen, dura ${horasRestantes} h`);

    const resVincular = await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo: qr.codigo, nombreDispositivo: 'Galaxy Tab' });
    assert.equal(resVincular.status, 200);
    const vinculo = (await resVincular.json()) as {
      token: string;
      dispositivoId: string;
      usuario: { rol: string; nombre: string; convocatoriaIdOpcional: string };
    };
    assert.equal(vinculo.usuario.rol, 'sinodal');
    assert.equal(vinculo.usuario.nombre, 'Mtro. Park');
    assert.equal(vinculo.usuario.convocatoriaIdOpcional, 'conv-1');

    // El mismo QR no sirve en otra tablet
    assert.equal((await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo: qr.codigo })).status, 400);

    // Solo ve su examen y a sus alumnos, sin dinero, salud ni papás
    const vista = (await (await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, vinculo.token)).json()) as {
      snapshot: Record<string, unknown>;
    };
    assert.deepEqual(ids(vista.snapshot.convocatoriasExamen), ['conv-1']);
    assert.deepEqual(ids(vista.snapshot.inscripcionesExamen), ['ie-1']);
    assert.deepEqual(ids(vista.snapshot.alumnos), ['alu-mateo']);
    const alumno = (vista.snapshot.alumnos as Array<Record<string, unknown>>)[0];
    assert.equal(alumno.tipoSangreOpcional, undefined);
    assert.equal(alumno.tutorId, undefined);
    const inscripcion = (vista.snapshot.inscripcionesExamen as Array<Record<string, unknown>>)[0];
    assert.equal(inscripcion.cargoId, undefined);
    for (const clave of ['tutores', 'cargos', 'tickets', 'gastos', 'asistencias', 'pedidosEquipo']) {
      assert.equal(vista.snapshot[clave], undefined, `el sinodal no debe ver ${clave}`);
    }
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/resumen`, vinculo.token)).status, 403);
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/estado`, vinculo.token)).status, 403);

    // Puede calificar y firmar su examen…
    const calificar = (id: string, tipoOperacion: string, entidadId: string, convocatoriaId: string) =>
      post(
        ctx.baseUrl,
        '/api/v1/sync/outbox',
        {
          academiaId: ACADEMIA,
          eventos: [{ id, tipoOperacion, entidadId, academiaId: ACADEMIA, payload: { convocatoriaId } }],
        },
        vinculo.token,
      );
    assert.equal((await calificar('ev-s1', 'EVALUAR_EXAMEN_GRADO', 'ie-1', 'conv-1')).status, 200);
    assert.equal((await calificar('ev-s2', 'FIRMAR_BLOQUE_EXAMEN', 'conv-1:1', 'conv-1')).status, 200);
    // …pero no otro examen, otro alumno ni otra cosa
    assert.equal((await calificar('ev-s3', 'EVALUAR_EXAMEN_GRADO', 'ie-2', 'conv-pasada')).status, 403);
    assert.equal((await calificar('ev-s4', 'EVALUAR_EXAMEN_GRADO', 'ie-2', 'conv-1')).status, 403);
    assert.equal((await calificar('ev-s5', 'REGISTRAR_ASISTENCIA', 'as-9', 'conv-1')).status, 403);

    // Recepción ve la tablet en la lista y puede cortarla al momento
    const lista = (await (await get(ctx.baseUrl, '/api/v1/dispositivos', tkRecepcion)).json()) as {
      dispositivos: Array<{ id: string; rol: string; titular: string; revocado: boolean }>;
    };
    const tablet = lista.dispositivos.find((d) => d.id === vinculo.dispositivoId);
    assert.ok(tablet);
    assert.equal(tablet!.rol, 'sinodal');
    assert.equal(tablet!.titular, 'Mtro. Park');
    assert.equal(tablet!.revocado, false);
    assert.equal((await post(ctx.baseUrl, `/api/v1/dispositivos/${vinculo.dispositivoId}/desvincular`, {}, tkRecepcion)).status, 200);
    assert.equal((await get(ctx.baseUrl, `/api/v1/academias/${ACADEMIA}/mi-vista`, vinculo.token)).status, 401);
  } finally {
    await ctx.cerrar();
  }
});

test('R10 · La computadora trae lo que califica el sinodal, en orden y sin repetir', async () => {
  const ctx = await levantar();
  try {
    const tkRecepcion = token('recepcion-1', 'recepcion');
    const qr = (await (
      await post(
        ctx.baseUrl,
        '/api/v1/dispositivos/codigo',
        { sinodalConvocatoriaId: 'conv-1', nombreSinodal: 'Mtro. Park' },
        tkRecepcion,
      )
    ).json()) as { codigo: string };
    const vinculo = (await (
      await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', { codigo: qr.codigo, nombreDispositivo: 'Galaxy Tab' })
    ).json()) as { token: string; dispositivoId: string };

    const evaluacion = { calificaciones: { poomsae: 9.5 }, calificacionMinima: 7, evaluadoEnIso: '2026-12-14T16:00:00Z' };
    const envio = await post(
      ctx.baseUrl,
      '/api/v1/sync/outbox',
      {
        academiaId: ACADEMIA,
        eventos: [
          {
            id: `sin-${vinculo.dispositivoId}-1`,
            tipoOperacion: 'EVALUAR_EXAMEN_GRADO',
            entidadId: 'ie-1',
            academiaId: ACADEMIA,
            payload: { convocatoriaId: 'conv-1', inscripcionId: 'ie-1', evaluacionOpcional: evaluacion },
          },
          {
            id: `sin-${vinculo.dispositivoId}-2`,
            tipoOperacion: 'FIRMAR_BLOQUE_EXAMEN',
            entidadId: 'conv-1:1',
            academiaId: ACADEMIA,
            payload: { convocatoriaId: 'conv-1', bloque: 1, firmadoPor: 'Mtro. Park', firmadoEnIso: '2026-12-14T17:00:00Z' },
          },
        ],
      },
      vinculo.token,
    );
    assert.equal(envio.status, 200);

    // Lo que sube la propia computadora no regresa como cambio
    assert.equal(
      (
        await post(
          ctx.baseUrl,
          '/api/v1/sync/outbox',
          {
            academiaId: ACADEMIA,
            eventos: [
              {
                id: 'pc-1',
                tipoOperacion: 'ACTUALIZAR_ACADEMIA',
                entidadId: ACADEMIA,
                academiaId: ACADEMIA,
                payload: { nombre: 'Doyang Leones TKD' },
              },
            ],
          },
          token('dueno-1', 'dueno'),
        )
      ).status,
      200,
    );

    const primera = (await (await get(ctx.baseUrl, '/api/v1/sync/cambios?desde=0', tkRecepcion)).json()) as {
      cambios: Array<{ id: string; tipoOperacion: string; rolOrigen: string; payload: Record<string, unknown>; secuencia: number }>;
      ultimaSecuencia: number;
      hayMas: boolean;
    };
    assert.deepEqual(
      primera.cambios.map((c) => c.tipoOperacion),
      ['EVALUAR_EXAMEN_GRADO', 'FIRMAR_BLOQUE_EXAMEN'],
    );
    assert.ok(primera.cambios.every((c) => c.rolOrigen === 'sinodal'));
    assert.deepEqual(primera.cambios[0].payload.evaluacionOpcional, evaluacion);
    assert.ok(primera.cambios[0].secuencia < primera.cambios[1].secuencia);
    assert.equal(primera.ultimaSecuencia, primera.cambios[1].secuencia);
    assert.equal(primera.hayMas, false);

    // Desde la última secuencia ya no hay nada nuevo
    const segunda = (await (
      await get(ctx.baseUrl, `/api/v1/sync/cambios?desde=${primera.ultimaSecuencia}`, tkRecepcion)
    ).json()) as { cambios: unknown[]; ultimaSecuencia: number };
    assert.equal(segunda.cambios.length, 0);
    assert.equal(segunda.ultimaSecuencia, primera.ultimaSecuencia);

    // Reenviar lo mismo (por ejemplo, sin señal) no lo duplica
    assert.equal(
      (
        await post(
          ctx.baseUrl,
          '/api/v1/sync/outbox',
          {
            academiaId: ACADEMIA,
            eventos: [
              {
                id: `sin-${vinculo.dispositivoId}-1`,
                tipoOperacion: 'EVALUAR_EXAMEN_GRADO',
                entidadId: 'ie-1',
                academiaId: ACADEMIA,
                payload: { convocatoriaId: 'conv-1', inscripcionId: 'ie-1', evaluacionOpcional: evaluacion },
              },
            ],
          },
          vinculo.token,
        )
      ).status,
      200,
    );
    const tercera = (await (
      await get(ctx.baseUrl, `/api/v1/sync/cambios?desde=${primera.ultimaSecuencia}`, tkRecepcion)
    ).json()) as { cambios: unknown[] };
    assert.equal(tercera.cambios.length, 0);

    // Solo la computadora (dueño o recepción) los trae
    assert.equal((await get(ctx.baseUrl, '/api/v1/sync/cambios?desde=0', vinculo.token)).status, 403);
    assert.equal((await get(ctx.baseUrl, '/api/v1/sync/cambios?desde=0', token('instructor-kim', 'instructor'))).status, 403);
    assert.equal((await get(ctx.baseUrl, '/api/v1/sync/cambios?desde=-1', tkRecepcion)).status, 400);
    assert.equal((await get(ctx.baseUrl, '/api/v1/sync/cambios?desde=abc', tkRecepcion)).status, 400);
  } finally {
    await ctx.cerrar();
  }
});

test('R10b · Lo cobrado en una caja le llega a la otra solo si lo pide (app nueva)', async () => {
  const ctx = await levantar();
  try {
    const ticket = {
      id: 'tkt-CAJA1-201',
      folio: 'CAJA1-2026-00002',
      academiaId: ACADEMIA,
      tutorId: 'tutor-laura',
      totalPagadoCentavos: 72000,
      emitidoEnIso: '2026-12-15T17:30:00Z',
      codigoVerificacionQr: 'qr-caja1-2',
      lineas: [],
    };
    const envio = await post(
      ctx.baseUrl,
      '/api/v1/sync/outbox',
      {
        academiaId: ACADEMIA,
        eventos: [
          { id: 'outbox-CAJA1-201', tipoOperacion: 'EMITIR_TICKET_PAGO', entidadId: ticket.id, academiaId: ACADEMIA, payload: ticket },
        ],
      },
      token('recepcion-1', 'recepcion'),
    );
    assert.equal(envio.status, 200);

    const tablet = token('dueno-1', 'dueno');
    type Pagina = { cambios: Array<{ id: string; rolOrigen: string; usuarioOrigen: string; payload: { folio?: string } }> };
    const nueva = (await (await get(ctx.baseUrl, '/api/v1/sync/cambios?desde=0&recepcion=1', tablet)).json()) as Pagina;
    const delPc = nueva.cambios.find((c) => c.id === 'outbox-CAJA1-201');
    assert.ok(delPc, 'la tablet de recepción recibe el cobro de la computadora');
    assert.equal(delPc.rolOrigen, 'recepcion');
    assert.equal(delPc.usuarioOrigen, 'recepcion-1');
    assert.equal(delPc.payload.folio, 'CAJA1-2026-00002');

    // La app 1.1.0 no lo pide y sigue recibiendo solo lo de celulares y tablets.
    const vieja = (await (await get(ctx.baseUrl, '/api/v1/sync/cambios?desde=0', tablet)).json()) as Pagina;
    assert.ok(vieja.cambios.every((c) => c.rolOrigen !== 'recepcion' && c.rolOrigen !== 'dueno'));

    // Un celular de familia no puede leer el registro.
    const familia = await get(ctx.baseUrl, '/api/v1/sync/cambios?desde=0&recepcion=1', token('tutor-laura', 'tutor', 'tutor-laura'));
    assert.equal(familia.status, 403);
  } finally {
    await ctx.cerrar();
  }
});

test('R10c · Cada aparato de recepción recibe un prefijo que nadie más usa', async () => {
  const ctx = await levantar();
  try {
    type Respuesta = { prefijo?: string; error?: string };
    const pedir = async (cuerpo: Record<string, unknown>, quien = token('dueno-1', 'dueno')) => {
      const r = await post(ctx.baseUrl, '/api/v1/aparatos/prefijo', cuerpo, quien);
      return { status: r.status, json: (await r.json()) as Respuesta };
    };
    // La computadora de siempre ya emitió folios CAJA1 y los sube.
    const ticket = {
      id: 'tkt-CAJA1-1',
      folio: 'CAJA1-2026-00001',
      academiaId: ACADEMIA,
      tutorId: 'tutor-laura',
      totalPagadoCentavos: 72000,
      emitidoEnIso: '2026-12-15T17:30:00Z',
      codigoVerificacionQr: 'qr-caja1-1',
      lineas: [],
    };
    const envio = await post(
      ctx.baseUrl,
      '/api/v1/sync/outbox',
      {
        academiaId: ACADEMIA,
        eventos: [
          { id: 'outbox-CAJA1-1', tipoOperacion: 'EMITIR_TICKET_PAGO', entidadId: ticket.id, academiaId: ACADEMIA, payload: ticket },
        ],
      },
      token('recepcion-1', 'recepcion'),
    );
    assert.equal(envio.status, 200);

    // Otra computadora que no emitió esos folios no se queda con CAJA1.
    const otra = await pedir({ sugerido: 'CAJA1' });
    assert.equal(otra.status, 200);
    assert.equal(otra.json.prefijo, 'CAJA2');

    // La de siempre sí, porque ella los emitió.
    const deSiempre = await pedir({ sugerido: 'caja1', yaLoUsaba: true });
    assert.equal(deSiempre.json.prefijo, 'CAJA1');

    // Ya apartado no se repite, aunque diga que lo usaba.
    const repetido = await pedir({ sugerido: 'CAJA1', yaLoUsaba: true });
    assert.equal(repetido.json.prefijo, 'CAJA3');

    // Las tablets cuentan aparte.
    assert.equal((await pedir({ sugerido: 'TAB1' })).json.prefijo, 'TAB1');
    assert.equal((await pedir({ sugerido: 'TAB1' }, token('recepcion-1', 'recepcion'))).json.prefijo, 'TAB2');

    // Nada raro ni celulares.
    assert.equal((await pedir({ sugerido: 'caja 1' })).status, 400);
    assert.equal((await pedir({ sugerido: 'X' })).status, 400);
    assert.equal((await pedir({ sugerido: 'TAB1' }, token('tutor-laura', 'tutor', 'tutor-laura'))).status, 403);
    assert.equal((await pedir({ sugerido: 'TAB1' }, token('instructor-1', 'instructor'))).status, 403);
  } finally {
    await ctx.cerrar();
  }
});

test('R11 · Dueño puede generar QR para enlazar dispositivo recepcion/dueno y canjearlo', async () => {
  const ctx = await levantar();
  try {
    const tkDueno = token('dueno-1', 'dueno');
    const gen = await post(
      ctx.baseUrl,
      '/api/v1/dispositivos/codigo',
      { tipo: 'dispositivo', rolDestino: 'recepcion' },
      tkDueno,
    );
    assert.equal(gen.status, 200);
    const genData = (await gen.json()) as { codigo: string; rol: string };
    assert.equal(genData.rol, 'recepcion');
    assert.ok(typeof genData.codigo === 'string' && genData.codigo.length > 10);

    const canje = await post(ctx.baseUrl, '/api/v1/dispositivos/vincular', {
      codigo: genData.codigo,
      nombreDispositivo: 'Tablet Recepción',
    });
    assert.equal(canje.status, 200);
    const canjeData = (await canje.json()) as { token: string; usuario: { rol: string } };
    assert.equal(canjeData.usuario.rol, 'recepcion');
    assert.ok(typeof canjeData.token === 'string' && canjeData.token.length > 10);
  } finally {
    await ctx.cerrar();
  }
});

test('R12 · Datos médicos solo los ve el instructor del grupo del alumno y el dueño', () => {
  const base = snapshotDemo();
  const conSalud = {
    ...base,
    tutores: [
      {
        id: 'tutor-laura',
        nombreCompleto: 'Laura López',
        telefonoWhatsapp: '5511223344',
        consentimiento: { consentimientoSaludExpreso: true },
      },
    ],
    alumnos: [
      {
        id: 'alu-mateo',
        tutorId: 'tutor-laura',
        nombre: 'Mateo',
        apellidos: 'López',
        tipoSangreOpcional: 'O+',
        tipoSeguroOpcional: 'IMSS',
        numeroSeguroOpcional: '12345',
        diagnosticoOpcional: 'Asma leve',
        infoMedicaImportanteOpcional: 'Inhalador',
      },
    ],
    gruposAcademia: [
      { id: 'g-1', nombre: 'Infantil', instructorId: 'inst-otro', alumnosIds: ['alu-mateo'] },
    ],
  };

  const instAjeno = filtrarSnapshotPorRol(conSalud, { rol: 'instructor', sub: 'inst-1' });
  const aluAjeno = (instAjeno.alumnos as Array<Record<string, unknown>>)[0];
  assert.equal(aluAjeno.tipoSangreOpcional, null);
  assert.equal(aluAjeno.diagnosticoOpcional, null);

  const instPropio = filtrarSnapshotPorRol(conSalud, { rol: 'instructor', sub: 'inst-otro' });
  const aluPropio = (instPropio.alumnos as Array<Record<string, unknown>>)[0];
  assert.equal(aluPropio.tipoSangreOpcional, 'O+');
  assert.equal(aluPropio.diagnosticoOpcional, 'Asma leve');
});

test('la familia recibe el grupo de su hijo sin los demás alumnos ni el instructor', () => {
  const snap = {
    ...snapshotDemo(),
    gruposAcademia: [
      { id: 'g-1', nombre: 'Tigres', activo: true, instructorId: 'inst-1', alumnosIds: ['alu-mateo', 'alu-iker'] },
      { id: 'g-2', nombre: 'Leones', activo: true, instructorId: 'inst-1', alumnosIds: ['alu-iker'] },
    ],
    eventosCalendario: [
      { id: 'av-1', tipo: 'aviso', destino: 'grupos', gruposIds: ['g-1', 'g-2'] },
      { id: 'av-2', tipo: 'aviso', destino: 'grupos', gruposIds: ['g-2'] },
    ],
  };
  const vista = filtrarSnapshotPorRol(snap, { rol: 'tutor', tutorId: 'tutor-laura' });
  assert.deepEqual(vista.gruposAcademia, [
    { id: 'g-1', nombre: 'Tigres', alumnosIds: ['alu-mateo'], activo: true },
  ]);
  assert.deepEqual(
    (vista.eventosCalendario as Array<{ id: string; gruposIds: string[] }>).map((e) => [e.id, e.gruposIds]),
    [['av-1', ['g-1']]],
  );
});
