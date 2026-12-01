import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const webOrigen = path.resolve(__dirname, '..', 'app', 'build', 'web');
const webDestino = path.resolve(__dirname, 'app-web');
const salidaBackend = path.resolve(__dirname, 'servidor-embebido.mjs');

if (!fs.existsSync(path.join(webOrigen, 'index.html'))) {
  throw new Error(
    `No se encontró el compilado web en ${webOrigen}. Ejecuta primero "flutter build web --release --pwa-strategy=none".`,
  );
}

await build({
  entryPoints: [path.resolve(__dirname, 'entrada-backend.ts')],
  bundle: true,
  platform: 'node',
  format: 'esm',
  target: 'node22',
  outfile: salidaBackend,
  external: ['node:*', 'sqlite', 'pg'],
  logLevel: 'info',
});

fs.rmSync(webDestino, { recursive: true, force: true });
fs.cpSync(webOrigen, webDestino, { recursive: true });

console.log('[preparar] Backend embebido y recursos UI copiados correctamente.');
