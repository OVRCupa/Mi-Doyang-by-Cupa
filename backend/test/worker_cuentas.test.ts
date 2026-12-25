// Cuentas, sesiones cerradas y prefijos de aparato en el Worker de la nube.
import assert from 'node:assert/strict';
import test from 'node:test';
import { firmarJwtDoyang, verificarPasswordScrypt } from '../src/auth.ts';
import { crearWorker, type ConsultaSql, type Env } from '../src/worker.ts';

const SECRETO = 'prueba-worker-cuentas-mi-doyang-2026';
const env: Env = { DATABASE_URL: '', JWT_SECRET: SECRETO };
type Fila = Record<string, unknown>;

/** Base en memoria que entiende solo las consultas de estas rutas. */
function preparar(folios: string[] = []) {
  const usuarios: Fila[] = [
    { id: 'dueno', academia_id: 'A', nombre: 'Ana', correo: 'ana@x.mx', rol: 'dueno', activo: true, password_hash: '', sesiones_desde: null },
    { id: 'ajena', academia_id: 'B', nombre: 'Otro', correo: 'otro@x.mx', rol: 'recepcion', activo: true, password_hash: '', sesiones_desde: null },
  ];
  const prefijos = new Set<string>();
  const cambios: Fila[] = [];
  const sql: ConsultaSql = async (partes, ...v) => {
    const t = partes.join('?').replace(/\s+/g, ' ').trim();
    if (t.startsWith("SELECT activo, to_jsonb")) {
      return usuarios.filter((u) => u.id === v[0] && u.academia_id === v[1]).map((u) => ({ activo: u.activo, desde: u.sesiones_desde }));
    }
    if (t.startsWith('SELECT id, nombre, correo, rol, activo FROM usuarios_academia WHERE academia_id')) return usuarios.filter((u) => u.academia_id === v[0]);
    if (t.startsWith('SELECT id, nombre, correo, rol, activo FROM usuarios_academia WHERE id')) return usuarios.filter((u) => u.id === v[0] && u.academia_id === v[1]);
    if (t.startsWith('SELECT 1 FROM usuarios_academia WHERE lower')) return usuarios.filter((u) => u.correo === v[0]);
    if (t.startsWith('INSERT INTO usuarios_academia')) {
      usuarios.push({ id: v[0], academia_id: v[1], correo: v[2], nombre: v[3], rol: v[4], password_hash: v[5], activo: true, sesiones_desde: null });
      return [];
    }
    if (t.startsWith('UPDATE usuarios_academia')) {
      const u = usuarios.find((x) => x.id === v[4] && x.academia_id === v[5])!;
      u.activo = v[0];
      u.password_hash = v[1] ?? u.password_hash;
      if (v[2]) u.sesiones_desde = v[3];
      return [];
    }
    if (t.includes("tipo_operacion = 'EMITIR_TICKET_PAGO'")) return folios.filter((f) => f.startsWith(String(v[1]).replace('%', ''))).map(() => ({}));
    if (t.startsWith('INSERT INTO prefijos_aparatos')) {
      const k = `${v[0]}/${v[1]}`;
      if (prefijos.has(k)) return [];
      prefijos.add(k);
      return [{ prefijo: v[1] }];
    }
    if (t.startsWith('SELECT evento_id, tipo_operacion')) return cambios.filter((c) => c.evento_id === v[1] || c.evento_id === v[2]);
    if (t.startsWith('INSERT INTO cambios_para_computadora')) {
      cambios.push({ evento_id: v[1], tipo_operacion: v[2], entidad_id: v[3], creado_en_iso: v[7] });
      return [];
    }
    return [];
  };
  const worker = crearWorker(() => sql);
  const sesion = (sub: string, rol: 'dueno' | 'recepcion' | 'instructor' | 'tutor', academiaId = 'A') =>
    firmarJwtDoyang({ sub, academiaId, rol, nombre: 'X' }, SECRETO);
  const llamar = async (token: string, metodo: string, ruta: string, cuerpo?: unknown) => {
    const r = await worker.fetch(
      new Request(`https://api.prueba/api/v1${ruta}`, {
        method: metodo,
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
        body: cuerpo === undefined ? undefined : JSON.stringify(cuerpo),
      }),
      env,
    );
    return { estado: r.status, json: (await r.json()) as Record<string, any> };
  };
  return { llamar, sesion, usuarios, cambios };
}

const CLAVE = 'una-clave-larga-1';
const nueva = { nombre: 'Luis', correo: ' Luis@X.mx ', rol: 'recepcion', password: CLAVE };

test('C1 · Solo el dueño ve y crea cuentas, y nunca se regresa la contraseña', async () => {
  const { llamar, sesion, usuarios } = preparar();
  for (const rol of ['recepcion', 'instructor', 'tutor'] as const) {
    assert.equal((await llamar(sesion('x', rol), 'GET', '/cuentas')).estado, 403);
    assert.equal((await llamar(sesion('x', rol), 'POST', '/cuentas', nueva)).estado, 403);
  }
  const d = sesion('dueno', 'dueno');
  const r = await llamar(d, 'POST', '/cuentas', nueva);
  assert.equal(r.estado, 200);
  assert.equal(r.json.cuenta.correo, 'luis@x.mx');
  const guardada = usuarios.find((u) => u.correo === 'luis@x.mx')!;
  assert.equal(guardada.academia_id, 'A');
  assert.ok(verificarPasswordScrypt(CLAVE, String(guardada.password_hash)));
  assert.ok(!JSON.stringify(r.json).includes(CLAVE));
  assert.equal((await llamar(d, 'POST', '/cuentas', nueva)).estado, 409);
});

test('C2 · Datos malos no crean cuentas; nadie crea otro dueño', async () => {
  const { llamar, sesion, usuarios } = preparar();
  const d = sesion('dueno', 'dueno');
  for (const malo of [{ rol: 'dueno' }, { rol: 'tutor' }, { correo: 'x' }, { nombre: ' ' }, { password: 'corta' }]) {
    assert.equal((await llamar(d, 'POST', '/cuentas', { ...nueva, ...malo })).estado, 400);
  }
  assert.equal(usuarios.length, 2);
});

test('C3 · Desactivar o cambiar la contraseña saca a sus aparatos', async () => {
  const { llamar, sesion, usuarios } = preparar();
  const d = sesion('dueno', 'dueno');
  const id = (await llamar(d, 'POST', '/cuentas', nueva)).json.cuenta.id as string;
  const luis = sesion(id, 'recepcion');
  assert.equal((await llamar(luis, 'GET', '/sync/cambios')).estado, 200);
  await llamar(d, 'PATCH', `/cuentas/${id}`, { password: 'otra-clave-larga-2' });
  assert.equal((await llamar(luis, 'GET', '/sync/cambios')).estado, 401);
  assert.ok(verificarPasswordScrypt('otra-clave-larga-2', String(usuarios.at(-1)!.password_hash)));
  await llamar(d, 'PATCH', `/cuentas/${id}`, { activo: false });
  assert.equal(usuarios.at(-1)!.activo, false);
});

test('C4 · El dueño saca a los demás aparatos y se queda dentro', async () => {
  const { llamar, sesion } = preparar();
  const vieja = sesion('dueno', 'dueno');
  const r = await llamar(vieja, 'PATCH', '/cuentas/dueno', {});
  assert.equal(r.estado, 200);
  assert.equal((await llamar(vieja, 'GET', '/cuentas')).estado, 401);
  assert.equal((await llamar(r.json.token, 'GET', '/cuentas')).estado, 200);
  assert.equal((await llamar(r.json.token, 'PATCH', '/cuentas/dueno', { activo: false })).estado, 403);
});

test('C5 · No se toca una cuenta de otra academia', async () => {
  const { llamar, sesion, usuarios } = preparar();
  assert.equal((await llamar(sesion('dueno', 'dueno'), 'PATCH', '/cuentas/ajena', { activo: false })).estado, 404);
  assert.equal(usuarios[1].activo, true);
});

test('C6 · Cada aparato recibe un prefijo distinto', async () => {
  const { llamar, sesion } = preparar(['CAJA1-2026-0001']);
  const d = sesion('dueno', 'dueno');
  const pedir = async (cuerpo: unknown) => (await llamar(d, 'POST', '/aparatos/prefijo', cuerpo)).json;
  // La computadora de siempre conserva el suyo; uno nuevo no toma folios ajenos.
  assert.deepEqual(await pedir({ sugerido: 'CAJA1', yaLoUsaba: true }), { prefijo: 'CAJA1', apartado: true });
  assert.equal((await pedir({ sugerido: 'CAJA1', yaLoUsaba: true })).prefijo, 'CAJA2');
  assert.equal((await pedir({ sugerido: 'TAB1' })).prefijo, 'TAB1');
  assert.equal((await pedir({ sugerido: 'TAB1' })).prefijo, 'TAB2');
  assert.equal((await llamar(d, 'POST', '/aparatos/prefijo', { sugerido: 'x y' })).estado, 400);
  assert.equal((await llamar(sesion('i', 'instructor'), 'POST', '/aparatos/prefijo', { sugerido: 'TAB1' })).estado, 403);
});

test('C7 · Dos cambios distintos con el mismo id se guardan los dos; un reenvío no', async () => {
  const { llamar, sesion, cambios } = preparar();
  const d = sesion('dueno', 'dueno');
  const ev = (entidadId: string, hora: string) => ({ eventos: [{ id: 'outbox-TAB1-150', tipoOperacion: 'REGISTRAR_GASTO', entidadId, payload: {}, creadoEnIso: hora }] });
  for (const [e, h] of [['g1', '1'], ['g1', '1'], ['g2', '2'], ['g2', '2']]) {
    const r = await llamar(d, 'POST', '/sync/outbox', ev(e, h));
    assert.deepEqual(r.json.aceptados, ['outbox-TAB1-150']);
  }
  assert.deepEqual(cambios.map((c) => c.entidad_id), ['g1', 'g2']);
});

test('F1 · La inscripción pública llega como cambio, con permiso y sin salud no autorizada', async () => {
  const insertados: Fila[] = [];
  const sql: ConsultaSql = async (partes, ...v) => {
    const t = partes.join('?').replace(/\s+/g, ' ').trim();
    if (t.startsWith('SELECT estado_json FROM')) {
      return [{ estado_json: { codigoQrInscripcion: 'INS-1', gruposAcademia: [{ id: 'g', nombre: 'Kids', alumnosIds: ['secreto'] }] } }];
    }
    if (t.startsWith('INSERT INTO cambios_para_computadora')) insertados.push({ id: v[1], payload: JSON.parse(String(v[3])) });
    return [];
  };
  const worker = crearWorker(() => sql);
  const pedir = async (ruta: string, cuerpo?: unknown) => {
    const r = await worker.fetch(
      new Request(`https://api.prueba/api/v1${ruta}`, {
        method: cuerpo ? 'POST' : 'GET',
        headers: { 'Content-Type': 'application/json' },
        body: cuerpo ? JSON.stringify(cuerpo) : undefined,
      }),
      env,
    );
    return { estado: r.status, texto: await r.text() };
  };
  const base = {
    academiaId: 'A', codigo: 'INS-1', nombreTutor: 'Eva', whatsappTutor: '6621234567', nombresAlumno: 'Leo',
    apellidosAlumno: 'Paz', fechaNacimientoIso: '2017-02-03', alergiasCuidadosOpcional: 'Nueces',
  };
  const permiso = { aceptoAviso: true, declaracionPatriaPotestad: true };
  assert.equal((await pedir('/publico/inscripcion', base)).estado, 400);
  assert.equal((await pedir('/publico/inscripcion', { ...base, ...permiso, codigo: 'INS-2' })).estado, 403);
  assert.equal((await pedir('/publico/inscripcion', { ...base, ...permiso })).estado, 201);
  assert.equal(insertados.length, 1);
  assert.ok(!JSON.stringify(insertados[0]).includes('Nueces'));
  await pedir('/publico/inscripcion', { ...base, ...permiso, consentimientoSalud: true });
  assert.ok(JSON.stringify(insertados[1]).includes('Nueces'));

  assert.ok(!(await pedir('/publico/inscripcion?codigo=INS-1&academiaId=A')).texto.includes('secreto'));
  const otp = await pedir('/familia/otp/solicitar', { telefonoWhatsapp: '6621234567' });
  assert.equal(otp.estado, 410);
  assert.ok(!/\d{6}/.test(otp.texto));
});
