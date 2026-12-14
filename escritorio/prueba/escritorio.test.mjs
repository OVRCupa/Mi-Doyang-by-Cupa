import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { crearAlmacen } from '../datos-locales.mjs';
import { abrirServidorLocal } from '../servidor-local.mjs';

const PUERTO = 18197;
const ORIGEN = 'http://127.0.0.1:18098';
const carpetaNueva = () => fs.mkdtempSync(path.join(os.tmpdir(), 'mi-doyang-'));

test('guarda en disco, recupera el anterior si el archivo se daña y deja copia', async () => {
  const dir = carpetaNueva();
  const a = crearAlmacen(dir);
  const n = 'mi_doyang_estado.json';
  assert.equal(await a.leer(n), null);
  await a.guardar(n, '{"v":1}');
  await a.guardar(n, '{"v":2}');
  assert.equal(await crearAlmacen(dir).leer(n), '{"v":2}');
  fs.writeFileSync(path.join(dir, n), '{"v":');
  assert.equal(await a.leer(n), '{"v":1}');
  assert.equal(fs.readdirSync(dir).filter((f) => f.includes('.copia-')).length, 1);
  // Apartar otra vez lo mismo no hace otra copia: sacaría a las anteriores.
  await a.apartarCopia(n);
  fs.writeFileSync(path.join(dir, n), '{"v":');
  await a.apartarCopia(n);
  assert.equal(fs.readdirSync(dir).filter((f) => f.includes('.copia-')).length, 1);
  assert.equal(await a.leer(n), '{"v":1}');
  // El dañado no debe quedar como respaldo del siguiente guardado.
  await a.guardar(n, '{"v":3}');
  assert.equal(fs.readFileSync(path.join(dir, `${n}.bak`), 'utf8'), '{"v":1}');
  await a.borrar(n);
  assert.deepEqual(fs.readdirSync(dir), [], 'Borrar también quita las copias con datos.');
});

test('la interfaz no puede tocar otros archivos', () => {
  const a = crearAlmacen(carpetaNueva());
  for (const malo of ['../x.json', 'clave_sesiones.txt', 'mi_doyang.sqlite', null]) {
    assert.throws(() => a.leer(malo), /no permitido/);
    assert.throws(() => a.guardar(malo, 'x'), /no permitido/);
  }
});

test('el servidor local entra con credenciales propias, sin demo, y se abre a las tablets', async () => {
  const carpeta = carpetaNueva();
  const s = await abrirServidorLocal({ carpeta, origenInterfaz: ORIGEN, puerto: PUERTO });
  const entrar = (correo, password, origin = ORIGEN) =>
    fetch(`${s.conexion.apiUrl}/api/v1/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Origin: origin },
      body: JSON.stringify({ correo, password }),
    });
  try {
    const ok = await entrar(s.conexion.correo, s.conexion.password);
    assert.equal(ok.status, 200);
    assert.equal(ok.headers.get('access-control-allow-origin'), ORIGEN);
    assert.equal((await entrar('sabonim@leones.tkd', 'DemoPassword2026!')).status, 401);
    const ajeno = await entrar(s.conexion.correo, s.conexion.password, 'http://otra.pagina');
    assert.notEqual(ajeno.headers.get('access-control-allow-origin'), 'http://otra.pagina');

    const direcciones = await s.permitirTablets();
    assert.equal((await entrar(s.conexion.correo, s.conexion.password)).status, 200);
    for (const d of direcciones) {
      assert.equal((await fetch(`${d}/api/v1/health`)).status, 200);
    }
  } finally {
    await s.cerrar();
  }
  const otra = await abrirServidorLocal({ carpeta, origenInterfaz: ORIGEN, puerto: PUERTO });
  assert.notEqual(otra.conexion.password, s.conexion.password);
  await otra.cerrar();
});
