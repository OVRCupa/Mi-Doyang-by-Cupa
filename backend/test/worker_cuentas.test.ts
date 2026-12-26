// Cuentas, sesiones cerradas y prefijos de aparato en el Worker de la nube.
import assert from 'node:assert/strict';
import test from 'node:test';
import { firmarJwtDoyang, hashPasswordScrypt, verificarPasswordScrypt } from '../src/auth.ts';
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
  const aparatos: Fila[] = [];
  const sinodales: Fila[] = [];
  const codigos: Fila[] = [];
  const sql: ConsultaSql = async (partes, ...v) => {
    const t = partes.join('?').replace(/\s+/g, ' ').trim();
    if (t.startsWith('SELECT revocado_en FROM dispositivos')) return aparatos.filter((a) => a.id === v[0] && a.academia_id === v[1]);
    if (t.startsWith('SELECT 1 FROM accesos_sinodal')) return sinodales.filter((a) => a.id === v[0] && a.academia_id === v[1] && a.revocado_en);
    if (t.startsWith('INSERT INTO dispositivos_vinculados')) {
      if (!aparatos.some((a) => a.id === v[0])) {
        aparatos.push({ id: v[0], academia_id: v[1], rol: v[2], usuario_id: v[3], tutor_id: v[4], nombre_titular: v[5], nombre: v[6], vinculado_en: v[7], revocado_en: null });
      }
      return [];
    }
    if (t.startsWith('SELECT id, rol, usuario_id, tutor_id')) return aparatos.filter((a) => a.academia_id === v[0]).map((a) => ({ ...a, revocado: a.revocado_en !== null }));
    if (t.startsWith('SELECT dispositivo_id AS id')) return sinodales.filter((a) => a.academia_id === v[0]).map((a) => ({ ...a, revocado: a.revocado_en !== null }));
    if (t.startsWith('UPDATE dispositivos_vinculados') && t.includes('RETURNING')) {
      const a = aparatos.find((x) => x.id === v[0] && x.academia_id === v[1] && !x.revocado_en);
      if (a) a.revocado_en = 'ya';
      return a ? [a] : [];
    }
    if (t.startsWith('UPDATE dispositivos_vinculados')) {
      for (const a of aparatos) if (a.academia_id === v[0] && a.usuario_id === v[1] && a.id !== v[2]) a.revocado_en ??= 'ya';
      return [];
    }
    if (t.startsWith('UPDATE accesos_sinodal')) {
      const a = sinodales.find((x) => x.id === v[0] && x.academia_id === v[1] && !x.revocado_en);
      if (a) a.revocado_en = 'ya';
      return a ? [a] : [];
    }
    if (t.startsWith('UPDATE codigos_vinculacion') && t.includes('RETURNING')) {
      const c = codigos.find((x) => !x.usado);
      if (c) c.usado = true;
      return c ? [c] : [];
    }
    if (t.startsWith('SELECT recuperacion_hash IS NOT NULL')) return usuarios.filter((u) => u.id === v[0]).map((u) => ({ lista: Boolean(u.recuperacion_hash) }));
    if (t.startsWith('SELECT password_hash')) return usuarios.filter((u) => u.id === v[0] && u.academia_id === v[1] && u.rol === 'dueno');
    if (t.startsWith('SELECT id, academia_id FROM usuarios_academia')) return usuarios.filter((u) => u.correo === v[0] && u.activo && u.rol === 'dueno' && u.recuperacion_hash === v[1]);
    if (t.startsWith('UPDATE usuarios_academia SET recuperacion_hash')) {
      usuarios.find((u) => u.id === v[1])!.recuperacion_hash = v[0];
      return [];
    }
    if (t.includes('recuperacion_hash = NULL')) {
      const u = usuarios.find((x) => x.id === v[2] && x.recuperacion_hash === v[3]);
      if (u) Object.assign(u, { password_hash: v[0], recuperacion_hash: null, sesiones_desde: v[1] });
      return u ? [{ id: u.id }] : [];
    }
    if (t.startsWith('UPDATE usuarios_academia SET password_hash = ?, sesiones_desde')) {
      Object.assign(usuarios.find((u) => u.id === v[2])!, { password_hash: v[0], sesiones_desde: v[1] });
      return [];
    }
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
  const sesion = (sub: string, rol: 'dueno' | 'recepcion' | 'instructor' | 'tutor' | 'sinodal', academiaId = 'A', dispositivoId?: string) =>
    firmarJwtDoyang({ sub, academiaId, rol, nombre: 'X', dispositivoId }, SECRETO);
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
  return { llamar, sesion, usuarios, cambios, aparatos, sinodales, codigos };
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

test('D1 · Desvincular un aparato lo saca solo a él, aunque fuera de antes', async () => {
  const { llamar, sesion, codigos, aparatos } = preparar();
  const d = sesion('dueno', 'dueno');
  codigos.push({ academia_id: 'A', rol: 'recepcion', nombre_titular: 'Ana', usuario_id: 'dueno', tutor_id: null });
  const nuevo = (await llamar('', 'POST', '/dispositivos/vincular', { codigo: 'x'.repeat(40), nombreDispositivo: 'Tablet' })).json;
  const viejo = sesion('tutor:t1', 'tutor', 'A', 'disp-viejo');
  assert.equal((await llamar(nuevo.token, 'GET', '/sync/cambios')).estado, 200);
  await llamar(viejo, 'GET', '/sync/mi-vista');
  assert.deepEqual(aparatos.map((a) => a.nombre), ['Tablet', 'Aparato enlazado antes']);
  assert.equal((await llamar(nuevo.token, 'GET', '/dispositivos')).estado, 403);
  assert.equal((await llamar(d, 'GET', '/dispositivos')).json.dispositivos.length, 2);

  assert.equal((await llamar(sesion('z', 'dueno', 'B'), 'POST', `/dispositivos/${nuevo.dispositivoId}/desvincular`)).estado, 404);
  assert.equal((await llamar(d, 'POST', `/dispositivos/${nuevo.dispositivoId}/desvincular`)).estado, 200);
  assert.equal((await llamar(nuevo.token, 'GET', '/sync/cambios')).estado, 401);
  assert.equal((await llamar(viejo, 'GET', '/sync/mi-vista')).estado, 200);
  assert.equal((await llamar(d, 'GET', '/dispositivos')).estado, 200);
  assert.equal((await llamar(d, 'POST', `/dispositivos/${nuevo.dispositivoId}/desvincular`)).estado, 404);
  const propio = sesion('dueno', 'dueno', 'A', 'disp-mio');
  assert.equal((await llamar(propio, 'POST', '/dispositivos/disp-mio/desvincular')).estado, 400);
});

test('D2 · La tablet del sinodal también se desvincula', async () => {
  const { llamar, sesion, sinodales } = preparar();
  sinodales.push({ id: 'disp-s', academia_id: 'A', rol: 'sinodal', nombre_titular: 'Kim', nombre: 'Tablet', vinculado_en: '2026-12-20 10:00:00+00', revocado_en: null });
  const s = sesion('sinodal:1', 'sinodal', 'A', 'disp-s');
  assert.notEqual((await llamar(s, 'GET', '/sync/mi-vista')).estado, 401);
  assert.equal((await llamar(sesion('dueno', 'dueno'), 'POST', '/dispositivos/disp-s/desvincular')).estado, 200);
  assert.equal((await llamar(s, 'GET', '/sync/mi-vista')).estado, 401);
});

test('R1 · El dueño cambia su contraseña solo si sabe la actual', async () => {
  const { llamar, sesion, usuarios } = preparar();
  usuarios[0].password_hash = hashPasswordScrypt(CLAVE);
  const d = sesion('dueno', 'dueno');
  const pedir = (cuerpo: unknown) => llamar(d, 'POST', '/cuentas/propia/password', cuerpo);
  assert.equal((await pedir({ actual: 'otra', nueva: 'clave-nueva-larga' })).estado, 400);
  assert.equal((await pedir({ actual: CLAVE, nueva: 'corta' })).estado, 400);
  assert.equal((await llamar(sesion('x', 'recepcion'), 'POST', '/cuentas/propia/password', {})).estado, 403);
  const r = await pedir({ actual: CLAVE, nueva: 'clave-nueva-larga' });
  assert.equal(r.estado, 200);
  assert.ok(verificarPasswordScrypt('clave-nueva-larga', String(usuarios[0].password_hash)));
  assert.equal((await llamar(d, 'GET', '/cuentas')).estado, 401);
  assert.equal((await llamar(r.json.token, 'GET', '/cuentas')).estado, 200);
});

test('R2 · El código de recuperación sirve una vez y saca a los demás', async () => {
  const { llamar, sesion, usuarios } = preparar();
  usuarios[0].password_hash = hashPasswordScrypt(CLAVE);
  usuarios[0].sesiones_desde = 1;
  const d = sesion('dueno', 'dueno');
  assert.equal((await llamar(d, 'POST', '/cuentas/propia/recuperacion', { actual: 'no' })).estado, 400);
  const codigo = (await llamar(d, 'POST', '/cuentas/propia/recuperacion', { actual: CLAVE })).json.codigo as string;
  assert.match(codigo, /^([0-9A-Z]{5}-){4}[0-9A-Z]{5}$/);
  assert.ok(!JSON.stringify(usuarios).includes(codigo));
  assert.equal((await llamar(d, 'GET', '/cuentas')).json.cuentas[0].conRecuperacion, true);

  const recuperar = (cuerpo: object) =>
    llamar('', 'POST', '/auth/recuperar', { correo: 'Ana@x.mx', codigo: codigo.toLowerCase().replaceAll('-', ' '), nueva: 'recuperada-larga', ...cuerpo });
  assert.equal((await recuperar({ correo: 'otro@x.mx' })).estado, 400);
  assert.equal((await recuperar({ codigo: 'AAAAA-AAAAA-AAAAA-AAAAA-AAAAA' })).estado, 400);
  assert.equal((await recuperar({ codigo: '' })).estado, 400);
  assert.equal((await recuperar({ nueva: 'corta' })).estado, 400);
  assert.ok(verificarPasswordScrypt(CLAVE, String(usuarios[0].password_hash)));
  assert.equal((await recuperar({})).estado, 200);
  assert.ok(verificarPasswordScrypt('recuperada-larga', String(usuarios[0].password_hash)));
  assert.ok(Number(usuarios[0].sesiones_desde) > 1);
  assert.equal((await recuperar({})).estado, 400);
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
