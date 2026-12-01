import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { app, BrowserWindow, shell } from 'electron';
import { crearServidorHttpDoyang, RepositorioSqliteDoyang } from './servidor-embebido.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.json': 'application/json; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.otf': 'font/otf',
  '.ttf': 'font/ttf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.bin': 'application/octet-stream',
};

let ventanaPrincipal = null;
let servidorApi = null;
let servidorUi = null;
let repositorioSqlite = null;

function resolverCarpetaWeb() {
  const rutaUnpacked = path.join(__dirname.replace('app.asar', 'app.asar.unpacked'), 'app-web');
  if (fs.existsSync(path.join(rutaUnpacked, 'index.html'))) {
    return rutaUnpacked;
  }
  return path.join(__dirname, 'app-web');
}

async function iniciarBackendEmbebido() {
  const carpetaDatos = path.join(app.getPath('userData'), 'datos');
  fs.mkdirSync(carpetaDatos, { recursive: true });
  const rutaSqlite = path.join(carpetaDatos, 'mi_doyang.sqlite');

  const repo = new RepositorioSqliteDoyang(rutaSqlite);
  await repo.inicializar();
  await repo.sembrarDemoDesarrollo();

  const server = crearServidorHttpDoyang({
    repo,
    jwtSecret: process.env.MI_DOYANG_JWT_SECRET ?? 'local-desktop-mi-doyang-cupa-2026',
  });

  await new Promise((resolve) => {
    server.once('error', (err) => {
      if (err && err.code === 'EADDRINUSE') {
        console.log('[mi-doyang] Puerto API 8097 ya activo; reutilizando instancia existente.');
        try {
          repo.cerrar();
        } catch {}
        resolve();
        return;
      }
      console.error('[mi-doyang] Aviso en API local:', err);
      resolve();
    });

    server.listen(8097, '127.0.0.1', () => {
      servidorApi = server;
      repositorioSqlite = repo;
      console.log(`[mi-doyang] API SQLite activa en http://127.0.0.1:8097 (${rutaSqlite})`);
      resolve();
    });
  });
}

function iniciarServidorUi() {
  const raizWeb = resolverCarpetaWeb();

  const srv = http.createServer((req, res) => {
    const urlLimpia = decodeURIComponent((req.url ?? '/').split('?')[0]);
    const relativa = urlLimpia === '/' ? 'index.html' : urlLimpia.replace(/^\/+/, '');
    let rutaArchivo = path.resolve(raizWeb, relativa);

    if (!rutaArchivo.startsWith(path.resolve(raizWeb))) {
      res.writeHead(403);
      res.end('Acceso denegado');
      return;
    }

    if (!fs.existsSync(rutaArchivo) || fs.statSync(rutaArchivo).isDirectory()) {
      rutaArchivo = path.join(raizWeb, 'index.html');
    }

    const ext = path.extname(rutaArchivo).toLowerCase();
    const contentType = MIME_TYPES[ext] ?? 'application/octet-stream';

    fs.readFile(rutaArchivo, (err, contenido) => {
      if (err) {
        res.writeHead(500);
        res.end('Error interno al leer interfaz');
        return;
      }
      res.writeHead(200, {
        'Content-Type': contentType,
        'Cache-Control': 'no-cache',
      });
      res.end(contenido);
    });
  });

  return new Promise((resolve, reject) => {
    const intentarPuerto = (puerto) => {
      srv.once('error', (err) => {
        if (err && err.code === 'EADDRINUSE' && puerto !== 0) {
          intentarPuerto(0);
          return;
        }
        reject(err);
      });
      srv.listen(puerto, '127.0.0.1', () => {
        servidorUi = srv;
        const addr = srv.address();
        const puertoFinal = typeof addr === 'object' && addr ? addr.port : puerto;
        resolve(`http://127.0.0.1:${puertoFinal}`);
      });
    };

    intentarPuerto(18098);
  });
}

async function crearVentanaPrincipal(urlUi) {
  const rutaIcono = path.join(__dirname, 'recursos', 'icon.ico');

  ventanaPrincipal = new BrowserWindow({
    width: 1380,
    height: 880,
    minWidth: 1024,
    minHeight: 700,
    title: 'Mi Doyang by Cupa',
    backgroundColor: '#051933',
    icon: fs.existsSync(rutaIcono) ? rutaIcono : undefined,
    autoHideMenuBar: true,
    show: false,
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
      spellcheck: false,
    },
  });

  ventanaPrincipal.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith('http://127.0.0.1') || url.startsWith('blob:') || url.startsWith('data:')) {
      return {
        action: 'allow',
        overrideBrowserWindowOptions: {
          width: 460,
          height: 740,
          title: 'Comprobante — Mi Doyang by Cupa',
          autoHideMenuBar: false,
        },
      };
    }
    shell.openExternal(url);
    return { action: 'deny' };
  });

  ventanaPrincipal.once('ready-to-show', () => {
    ventanaPrincipal?.show();
    ventanaPrincipal?.focus();
  });

  ventanaPrincipal.on('closed', () => {
    ventanaPrincipal = null;
  });

  await ventanaPrincipal.loadURL(urlUi);
}

const tieneCandadoInstancia = app.requestSingleInstanceLock();

if (!tieneCandadoInstancia) {
  app.quit();
} else {
  app.on('second-instance', () => {
    if (ventanaPrincipal) {
      if (ventanaPrincipal.isMinimized()) ventanaPrincipal.restore();
      ventanaPrincipal.focus();
    }
  });

  app.whenReady().then(async () => {
    await iniciarBackendEmbebido();
    const urlUi = await iniciarServidorUi();
    await crearVentanaPrincipal(urlUi);
  });

  app.on('window-all-closed', () => {
    try {
      servidorUi?.close();
    } catch {}
    try {
      servidorApi?.close();
    } catch {}
    try {
      repositorioSqlite?.cerrar();
    } catch {}
    app.quit();
  });
}
