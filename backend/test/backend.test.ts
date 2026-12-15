import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { crearRepoPrueba, MOTOR_PRUEBA } from './repo_prueba.ts';
import { crearServidorHttpDoyang } from '../src/app.ts';
import { firmarJwtDoyang } from '../src/auth.ts';
import {
  RepositorioPostgresDoyang,
  RepositorioSqliteDoyang,
  type ClienteSqlPg,
} from '../src/persistence.ts';

const SECRETO_TEST = 'test-secret-mi-doyang-by-cupa-2026-seguro';

async function levantarServidorPrueba() {
  const repo = await crearRepoPrueba();
  await repo.inicializar();
  await repo.sembrarDemoDesarrollo();
  const server = crearServidorHttpDoyang({ repo, jwtSecret: SECRETO_TEST });
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address() as AddressInfo;
  const baseUrl = `http://127.0.0.1:${port}`;
  return {
    baseUrl,
    cerrar: async () => {
      await new Promise<void>((resolve) => server.close(() => resolve()));
      await repo.cerrar();
    },
  };
}

test('1 · Healthcheck y login JWT devuelven motor sqlite y sesión válida', async () => {
  const ctx = await levantarServidorPrueba();
  try {
    const healthRes = await fetch(`${ctx.baseUrl}/api/v1/health`);
    assert.equal(healthRes.status, 200);
    const health = (await healthRes.json()) as { ok: boolean; motor: string };
    assert.equal(health.ok, true);
    assert.equal(health.motor, MOTOR_PRUEBA);

    const loginRes = await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        correo: 'sabonim@leones.tkd',
        password: 'DemoPassword2026!',
      }),
    });
    assert.equal(loginRes.status, 200);
    const loginData = (await loginRes.json()) as {
      token: string;
      usuario: { academiaId: string; rol: string };
    };
    assert.ok(loginData.token.length > 30);
    assert.equal(loginData.usuario.academiaId, 'acad-leones-tkd');
    assert.equal(loginData.usuario.rol, 'dueno');
  } finally {
    await ctx.cerrar();
  }
});

test('2 · Sync Outbox es idempotente en cobros y gastos y permite verificación QR de ticket', async () => {
  const ctx = await levantarServidorPrueba();
  try {
    const loginRes = await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        correo: 'sabonim@leones.tkd',
        password: 'DemoPassword2026!',
      }),
    });
    const { token } = (await loginRes.json()) as { token: string };

    const lote = {
      academiaId: 'acad-leones-tkd',
      eventos: [
        {
          id: 'outbox-CAJA1-101',
          academiaId: 'acad-leones-tkd',
          tipoOperacion: 'EMITIR_TICKET_PAGO',
          entidadId: 'tkt-101',
          creadoEnIso: '2026-11-25T15:00:00Z',
          payload: {
            id: 'tkt-101',
            folio: 'CAJA1-2026-00101',
            tutorId: 'tutor-laura',
            metodoPago: 'efectivo',
            totalPagadoCentavos: 80000,
            codigoVerificacionQr: 'dojang://verify/acad-leones-tkd/CAJA1-2026-00101/ABCD1234',
            emitidoEnIso: '2026-11-25T15:00:00Z',
          },
        },
        {
          id: 'outbox-CAJA1-102',
          academiaId: 'acad-leones-tkd',
          tipoOperacion: 'REGISTRAR_GASTO',
          entidadId: 'gasto-102',
          creadoEnIso: '2026-11-25T15:05:00Z',
          payload: {
            id: 'gasto-102',
            concepto: 'Cintas Kup y tablas',
            categoria: 'equipoYMaterial',
            montoCentavos: 30000,
            metodoPago: 'transferencia',
            fechaIso: '2026-11-25',
          },
        },
      ],
    };

    // Primer envío: procesa los 2 eventos
    const sync1 = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify(lote),
    });
    assert.equal(sync1.status, 200);
    const data1 = (await sync1.json()) as {
      procesadosNuevos: number;
      duplicadosIgnorados: number;
    };
    assert.equal(data1.procesadosNuevos, 2);
    assert.equal(data1.duplicadosIgnorados, 0);

    // Reintento por red inestable: ignora los 2 duplicados sin duplicar saldo
    const sync2 = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify(lote),
    });
    assert.equal(sync2.status, 200);
    const data2 = (await sync2.json()) as {
      procesadosNuevos: number;
      duplicadosIgnorados: number;
    };
    assert.equal(data2.procesadosNuevos, 0);
    assert.equal(data2.duplicadosIgnorados, 2);

    // Verificar resumen financiero exacto ($800 - $300 = $500 MXN = 50,000 centavos)
    const resResumen = await fetch(`${ctx.baseUrl}/api/v1/academias/acad-leones-tkd/resumen`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(resResumen.status, 200);
    const resumen = (await resResumen.json()) as {
      totalCobradoCentavos: number;
      totalGastosCentavos: number;
      balanceNetoCentavos: number;
    };
    assert.equal(resumen.totalCobradoCentavos, 80000);
    assert.equal(resumen.totalGastosCentavos, 30000);
    assert.equal(resumen.balanceNetoCentavos, 50000);

    // Verificar QR público del ticket
    const verifRes = await fetch(
      `${ctx.baseUrl}/api/v1/tickets/verificar/acad-leones-tkd/CAJA1-2026-00101/ABCD1234`,
    );
    assert.equal(verifRes.status, 200);
    const verif = (await verifRes.json()) as { encontrado: boolean; cancelado: boolean };
    assert.equal(verif.encontrado, true);
    assert.equal(verif.cancelado, false);
    assert.equal('codigoVerificacionQr' in verif, false);
    // El folio es consecutivo: sin el código del recibo no se confirma nada.
    const verificar = (codigo: string) =>
      fetch(`${ctx.baseUrl}/api/v1/tickets/verificar/acad-leones-tkd/CAJA1-2026-00101/${codigo}`);
    assert.deepEqual(await (await verificar('00000000')).json(), { encontrado: false });
    for (let i = 0; i < 40; i++) await verificar('00000000');
    assert.equal((await verificar('ABCD1234')).status, 429);
  } finally {
    await ctx.cerrar();
  }
});

test('3 · Aislamiento multi-tenant, RBAC por rol y bloqueo anti-PAN en servidor', async () => {
  const ctx = await levantarServidorPrueba();
  try {
    // Login dueño academia 1 y tutor academia 1
    const loginDueno = await (
      await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          correo: 'sabonim@leones.tkd',
          password: 'DemoPassword2026!',
        }),
      })
    ).json();
    const tokenDueno1 = (loginDueno as { token: string }).token;

    const loginTutor = await (
      await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          correo: 'laura@familia.mx',
          password: 'DemoPassword2026!',
        }),
      })
    ).json();
    const tokenTutor1 = (loginTutor as { token: string }).token;

    // 3a. Dueño de acad-leones-tkd NO puede consultar academia-otra-2 (403 Forbidden)
    const cruceTenant = await fetch(`${ctx.baseUrl}/api/v1/academias/academia-otra-2/resumen`, {
      headers: { Authorization: `Bearer ${tokenDueno1}` },
    });
    assert.equal(cruceTenant.status, 403);

    // 3b. Tutor NO puede emitir tickets ni registrar gastos de caja (403 Forbidden)
    const intentoTutorCaja = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenTutor1}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-hack-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'EMITIR_TICKET_PAGO',
            entidadId: 'tkt-hack',
            creadoEnIso: '2026-11-25T15:10:00Z',
            payload: { folio: 'HACK-1', tutorId: 'tutor-laura', totalPagadoCentavos: 80000 },
          },
        ],
      }),
    });
    assert.equal(intentoTutorCaja.status, 403);

    // 3c. Servidor rechaza PAN de 16 dígitos en referenciaPagoOpcional (400 Bad Request)
    const intentoPan = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenDueno1}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-pan-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'EMITIR_TICKET_PAGO',
            entidadId: 'tkt-pan',
            creadoEnIso: '2026-11-25T15:12:00Z',
            payload: {
              folio: 'CAJA1-2026-00999',
              tutorId: 'tutor-laura',
              referenciaPagoOpcional: '4152 3133 4444 5555',
              totalPagadoCentavos: 80000,
            },
          },
        ],
      }),
    });
    assert.equal(intentoPan.status, 400);
  } finally {
    await ctx.cerrar();
  }
});

test('4 · BUG-007 · CANCELAR_GASTO marca el egreso como cancelado en SQLite y recalcula balance neto', async () => {
  const ctx = await levantarServidorPrueba();
  try {
    const loginDueno = (await (
      await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          correo: 'sabonim@leones.tkd',
          password: 'DemoPassword2026!',
        }),
      })
    ).json()) as { token: string };

    const loginRecep = (await (
      await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          correo: 'recepcion@leones.tkd',
          password: 'DemoPassword2026!',
        }),
      })
    ).json()) as { token: string };

    const altaRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${loginDueno.token}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-tkt-700',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'EMITIR_TICKET_PAGO',
            entidadId: 'tkt-700',
            creadoEnIso: '2026-11-26T10:00:00Z',
            payload: {
              id: 'tkt-700',
              folio: 'CAJA1-2026-00700',
              tutorId: 'tutor-laura',
              metodoPago: 'efectivo',
              totalPagadoCentavos: 100000,
              codigoVerificacionQr: 'dojang://verify/acad-leones-tkd/CAJA1-2026-00700/AA11BB22',
              emitidoEnIso: '2026-11-26T10:00:00Z',
            },
          },
          {
            id: 'outbox-gst-701',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'REGISTRAR_GASTO',
            entidadId: 'gasto-701',
            creadoEnIso: '2026-11-26T10:05:00Z',
            payload: {
              id: 'gasto-701',
              concepto: 'Compra de focos LED dojang',
              categoria: 'mantenimientoTatami',
              montoCentavos: 35000,
              metodoPago: 'efectivo',
              fechaIso: '2026-11-26',
            },
          },
        ],
      }),
    });
    assert.equal(altaRes.status, 200);

    const cancelRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${loginRecep.token}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-gst-cancel-701',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'CANCELAR_GASTO',
            entidadId: 'gasto-701',
            creadoEnIso: '2026-11-26T10:15:00Z',
            payload: {
              gastoId: 'gasto-701',
              motivo: 'Captura duplicada en turno matutino',
              montoCentavos: 35000,
            },
          },
        ],
      }),
    });
    assert.equal(cancelRes.status, 200);

    const resumenRes = await fetch(`${ctx.baseUrl}/api/v1/academias/acad-leones-tkd/resumen`, {
      headers: { Authorization: `Bearer ${loginDueno.token}` },
    });
    assert.equal(resumenRes.status, 200);
    const resumen = (await resumenRes.json()) as {
      gastosVigentesCount: number;
      totalGastosCentavos: number;
      balanceNetoCentavos: number;
    };
    assert.equal(resumen.gastosVigentesCount, 0);
    assert.equal(resumen.totalGastosCentavos, 0);
    assert.equal(resumen.balanceNetoCentavos, 100000);
  } finally {
    await ctx.cerrar();
  }
});

test('5 · BUG-009 · Anti-PAN acepta teléfonos WhatsApp (+52 1 55 4123 8910) y flotantes IEEE-754 (36.300000000000004) pero rechaza PAN en referencias, conceptos y notas', async () => {
  const ctx = await levantarServidorPrueba();
  try {
    const { token } = (await (
      await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          correo: 'sabonim@leones.tkd',
          password: 'DemoPassword2026!',
        }),
      })
    ).json()) as { token: string };

    const legitimoRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-tutor-whats-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'REGISTRAR_TUTOR',
            entidadId: 'tutor-whats-1',
            creadoEnIso: '2026-11-26T11:00:00Z',
            payload: {
              id: 'tutor-whats-1',
              nombreCompleto: 'Mariana Gómez',
              telefonoWhatsapp: '+52 1 55 4123 8910',
              correo: 'mariana@familia.mx',
            },
          },
          {
            id: 'outbox-alumno-float-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'REGISTRAR_ALUMNO',
            entidadId: 'alumno-float-1',
            creadoEnIso: '2026-11-26T11:01:00Z',
            payload: {
              id: 'alumno-float-1',
              nombre: 'Mateo',
              pesoKgOpcional: 36.300000000000004,
              telefonoEmergenciaOpcional: '+52 1 55 9988 7766',
            },
          },
        ],
        snapshot: {
          academia: {
            id: 'acad-leones-tkd',
            telefono: '+52 1 55 4123 8910',
          },
          tutores: [
            {
              id: 'tutor-whats-1',
              telefonoWhatsapp: '+52 1 55 4123 8910',
            },
          ],
          alumnos: [
            {
              id: 'alumno-float-1',
              pesoKgOpcional: 36.300000000000004,
            },
          ],
        },
      }),
    });
    assert.equal(legitimoRes.status, 200);

    // PAN en referenciaPagoOpcional, concepto o notas sigue rechazándose con 400
    for (const payloadMalicioso of [
      {
        folio: 'CAJA1-2026-00901',
        tutorId: 'tutor-laura',
        referenciaPagoOpcional: '4152 3133 4444 5555',
        totalPagadoCentavos: 80000,
      },
      {
        folio: 'CAJA1-2026-00902',
        tutorId: 'tutor-laura',
        concepto: 'Mensualidad pagada con tarjeta 5204-1699-8877-0011',
        totalPagadoCentavos: 80000,
      },
      {
        folio: 'CAJA1-2026-00903',
        tutorId: 'tutor-laura',
        notas: 'Anotación indebida 4915667788990011 en mostrador',
        totalPagadoCentavos: 80000,
      },
    ]) {
      const resPan = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          academiaId: 'acad-leones-tkd',
          eventos: [
            {
              id: `outbox-pan-${payloadMalicioso.folio}`,
              academiaId: 'acad-leones-tkd',
              tipoOperacion: 'EMITIR_TICKET_PAGO',
              entidadId: 'tkt-pan-check',
              creadoEnIso: '2026-11-26T11:10:00Z',
              payload: payloadMalicioso,
            },
          ],
        }),
      });
      assert.equal(resPan.status, 400);
    }
  } finally {
    await ctx.cerrar();
  }
});

test('6 · BUG-010 · RBAC D-10 estricto, folio duplicado sin 500 y soporte CANCELAR_TICKET_PAGO + CANCELAR_GASTO en RepositorioPostgresDoyang', async () => {
  const ctx = await levantarServidorPrueba();
  try {
    const tokenDueno = firmarJwtDoyang(
      {
        sub: 'dueno-1',
        academiaId: 'acad-leones-tkd',
        rol: 'dueno',
        nombre: 'Sabonim Carlos',
      },
      SECRETO_TEST,
    );
    const tokenRecepcion = firmarJwtDoyang(
      {
        sub: 'recepcion-1',
        academiaId: 'acad-leones-tkd',
        rol: 'recepcion',
        nombre: 'Recepción Mostrador',
      },
      SECRETO_TEST,
    );
    const tokenInstructor = firmarJwtDoyang(
      {
        sub: 'inst-1',
        academiaId: 'acad-leones-tkd',
        rol: 'instructor',
        nombre: 'Instructor Tatami',
      },
      SECRETO_TEST,
    );
    const tokenTutor = firmarJwtDoyang(
      {
        sub: 'tutor-laura',
        academiaId: 'acad-leones-tkd',
        rol: 'tutor',
        nombre: 'Laura López',
        tutorId: 'tutor-laura',
      },
      SECRETO_TEST,
    );

    // 6a. Tutor no puede ejecutar EJECUTAR_BAJA_ARCO ni operaciones administrativas (403)
    const tutorArcoRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenTutor}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-tutor-arco-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'EJECUTAR_BAJA_ARCO',
            entidadId: 'tutor-carlos',
            creadoEnIso: '2026-11-26T12:00:00Z',
            payload: { tutorId: 'tutor-carlos' },
          },
        ],
      }),
    });
    assert.equal(tutorArcoRes.status, 403);

    // Tutor sí puede enviar CREAR_PEDIDO_EQUIPO e INSCRIBIR_TORNEO (200)
    const tutorPortalRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenTutor}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-tutor-pedido-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'CREAR_PEDIDO_EQUIPO',
            entidadId: 'ped-1',
            creadoEnIso: '2026-11-26T12:01:00Z',
            payload: { alumnoId: 'alumno-mateo', productoId: 'prod-peto-ch', cantidad: 1 },
          },
          {
            id: 'outbox-tutor-torneo-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'INSCRIBIR_TORNEO',
            entidadId: 'insc-1',
            creadoEnIso: '2026-11-26T12:02:00Z',
            payload: { alumnoId: 'alumno-mateo', torneoId: 'torneo-copa-primavera' },
          },
        ],
      }),
    });
    assert.equal(tutorPortalRes.status, 200);

    // 6b. Instructor solo puede tatami (REGISTRAR_ASISTENCIA / EVALUAR_EXAMEN_GRADO), nunca ARCO ni cobros
    const instTatamiRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenInstructor}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-inst-asist-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'REGISTRAR_ASISTENCIA',
            entidadId: 'asist-1',
            creadoEnIso: '2026-11-26T12:05:00Z',
            payload: { alumnoId: 'alumno-mateo', fechaDiaIso: '2026-11-26' },
          },
        ],
      }),
    });
    assert.equal(instTatamiRes.status, 200);

    const instArcoRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenInstructor}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-inst-arco-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'EJECUTAR_BAJA_ARCO',
            entidadId: 'alumno-mateo',
            creadoEnIso: '2026-11-26T12:06:00Z',
            payload: { alumnoId: 'alumno-mateo' },
          },
        ],
      }),
    });
    assert.equal(instArcoRes.status, 403);

    // Recepción no puede EJECUTAR_BAJA_ARCO ni ACTUALIZAR_ACADEMIA (403)
    const recepArcoRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenRecepcion}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-recep-arco-1',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'EJECUTAR_BAJA_ARCO',
            entidadId: 'alumno-mateo',
            creadoEnIso: '2026-11-26T12:07:00Z',
            payload: { alumnoId: 'alumno-mateo' },
          },
        ],
      }),
    });
    assert.equal(recepArcoRes.status, 403);

    // 6c. Folio duplicado en distintos eventos/ids no provoca 500 ni duplica cobro
    const dupFolioRes = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenDueno}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [
          {
            id: 'outbox-dup-folio-a',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'EMITIR_TICKET_PAGO',
            entidadId: 'tkt-dup-a',
            creadoEnIso: '2026-11-26T12:10:00Z',
            payload: {
              id: 'tkt-dup-a',
              folio: 'CAJA1-2026-00555',
              tutorId: 'tutor-laura',
              metodoPago: 'efectivo',
              totalPagadoCentavos: 60000,
              codigoVerificacionQr: 'dojang://verify/acad-leones-tkd/CAJA1-2026-00555/11223344',
            },
          },
          {
            id: 'outbox-dup-folio-b',
            academiaId: 'acad-leones-tkd',
            tipoOperacion: 'EMITIR_TICKET_PAGO',
            entidadId: 'tkt-dup-b',
            creadoEnIso: '2026-11-26T12:10:05Z',
            payload: {
              id: 'tkt-dup-b',
              folio: 'CAJA1-2026-00555',
              tutorId: 'tutor-laura',
              metodoPago: 'efectivo',
              totalPagadoCentavos: 60000,
              codigoVerificacionQr: 'dojang://verify/acad-leones-tkd/CAJA1-2026-00555/11223344',
            },
          },
        ],
      }),
    });
    assert.equal(dupFolioRes.status, 200);
    const resumenDup = (await (
      await fetch(`${ctx.baseUrl}/api/v1/academias/acad-leones-tkd/resumen`, {
        headers: { Authorization: `Bearer ${tokenDueno}` },
      })
    ).json()) as { totalCobradoCentavos: number };
    assert.equal(resumenDup.totalCobradoCentavos, 60000);

    // 6d. Mock de ClienteSqlPg verificando academias, ACTUALIZAR_ACADEMIA, CANCELAR_TICKET_PAGO y CANCELAR_GASTO en RepositorioPostgresDoyang
    const consultasEjecutadas: Array<{ sql: string; params?: unknown[] }> = [];
    const mockCliente: ClienteSqlPg & { release(): void } = {
      async query<T = Record<string, unknown>>(sql: string, params?: unknown[]) {
        consultasEjecutadas.push({ sql: sql.replace(/\s+/g, ' ').trim(), params });
        return { rows: [] as T[], rowCount: 1 };
      },
      async connect() {
        return mockCliente;
      },
      async end() {},
      release() {},
    };

    const repoPg = new RepositorioPostgresDoyang(mockCliente);
    const resPg = await repoPg.procesarLoteOutbox('acad-pg-1', 'dueno-1', 'dueno', [
      {
        id: 'ev-pg-acad',
        academiaId: 'acad-pg-1',
        tipoOperacion: 'ACTUALIZAR_ACADEMIA',
        entidadId: 'acad-pg-1',
        creadoEnIso: '2026-11-26T12:20:00Z',
        payload: { nombre: 'Academia PG Norte', lema: 'Honor', colorPrimarioHex: '#1644AD' },
      },
      {
        id: 'ev-pg-tkt-emit',
        academiaId: 'acad-pg-1',
        tipoOperacion: 'EMITIR_TICKET_PAGO',
        entidadId: 'tkt-pg-1',
        creadoEnIso: '2026-11-26T12:21:00Z',
        payload: {
          id: 'tkt-pg-1',
          folio: 'CAJA1-2026-00001',
          tutorId: 'tutor-1',
          metodoPago: 'efectivo',
          totalPagadoCentavos: 80000,
          codigoVerificacionQr: 'qr-pg-1',
        },
      },
      {
        id: 'ev-pg-tkt-cancel',
        academiaId: 'acad-pg-1',
        tipoOperacion: 'CANCELAR_TICKET_PAGO',
        entidadId: 'tkt-pg-1',
        creadoEnIso: '2026-11-26T12:22:00Z',
        payload: {
          id: 'tkt-pg-1',
          motivoCancelacionOpcional: 'Error en cobro',
          folioReversoOpcional: 'REV-CAJA1-2026-00001',
        },
      },
      {
        id: 'ev-pg-gst-cancel',
        academiaId: 'acad-pg-1',
        tipoOperacion: 'CANCELAR_GASTO',
        entidadId: 'gst-pg-1',
        creadoEnIso: '2026-11-26T12:23:00Z',
        payload: { id: 'gst-pg-1', cancelado: true },
      },
    ]);

    assert.equal(resPg.procesadosNuevos, 4);
    assert.ok(
      consultasEjecutadas.some((q) =>
        q.sql.includes('INSERT INTO academias (id, nombre) VALUES ($1, $2) ON CONFLICT (id) DO NOTHING'),
      ),
    );
    assert.ok(consultasEjecutadas.some((q) => q.sql.startsWith('UPDATE academias SET nombre = $1')));
    assert.ok(
      consultasEjecutadas.some((q) => q.sql.includes('ON CONFLICT (academia_id, folio) DO NOTHING')),
    );
    assert.ok(
      consultasEjecutadas.some((q) => q.sql.startsWith('UPDATE tickets_pago SET cancelado = TRUE')),
    );
    assert.ok(
      consultasEjecutadas.some((q) => q.sql.startsWith('UPDATE gastos_academia SET cancelado = TRUE')),
    );
  } finally {
    await ctx.cerrar();
  }
});

test('7 · BUG-016 · JSON inválido, cuerpo null, arreglo [null], evento nulo y URL con %E0%A4%A responden 400 Bad Request', async () => {
  const ctx = await levantarServidorPrueba();
  try {
    const tokenDueno = firmarJwtDoyang(
      {
        sub: 'dueno-1',
        academiaId: 'acad-leones-tkd',
        rol: 'dueno',
        nombre: 'Sabonim Carlos',
      },
      SECRETO_TEST,
    );

    // 7a. JSON malformado -> 400
    const resMalJson = await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{"correo": "sabonim@leones.tkd", MALFORMADO',
    });
    assert.equal(resMalJson.status, 400);

    // 7b. Cuerpo literal null -> 400
    const resNullBody = await fetch(`${ctx.baseUrl}/api/v1/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: 'null',
    });
    assert.equal(resNullBody.status, 400);

    // 7c. Cuerpo raíz arreglo [null] -> 400
    const resArrayBody = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenDueno}`,
      },
      body: '[null]',
    });
    assert.equal(resArrayBody.status, 400);

    // 7d. eventos: [null] -> 400
    const resEventoNull = await fetch(`${ctx.baseUrl}/api/v1/sync/outbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${tokenDueno}`,
      },
      body: JSON.stringify({
        academiaId: 'acad-leones-tkd',
        eventos: [null],
      }),
    });
    assert.equal(resEventoNull.status, 400);

    // 7e. Porcentaje malformado %E0%A4%A en segmentos URL -> 400
    const resUrlMal1 = await fetch(
      `${ctx.baseUrl}/api/v1/tickets/verificar/acad-leones-tkd/%E0%A4%A/ABCD1234`,
    );
    assert.equal(resUrlMal1.status, 400);

    const resUrlMal2 = await fetch(`${ctx.baseUrl}/api/v1/academias/%E0%A4%A/resumen`, {
      headers: { Authorization: `Bearer ${tokenDueno}` },
    });
    assert.equal(resUrlMal2.status, 400);
  } finally {
    await ctx.cerrar();
  }
});
