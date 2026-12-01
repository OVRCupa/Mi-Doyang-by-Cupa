import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { crearServidorHttpDoyang } from '../src/app.ts';
import { RepositorioSqliteDoyang } from '../src/persistence.ts';

const SECRETO_TEST = 'test-secret-mi-doyang-by-cupa-2026-seguro';

async function levantarServidorPrueba() {
  const repo = new RepositorioSqliteDoyang(':memory:');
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
    assert.equal(health.motor, 'sqlite');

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
      `${ctx.baseUrl}/api/v1/tickets/verificar/acad-leones-tkd/CAJA1-2026-00101`,
    );
    assert.equal(verifRes.status, 200);
    const verif = (await verifRes.json()) as { encontrado: boolean; cancelado: boolean };
    assert.equal(verif.encontrado, true);
    assert.equal(verif.cancelado, false);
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
