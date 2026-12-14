import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { app, BrowserWindow, dialog, ipcMain, shell } from 'electron';
import { crearAlmacen } from './datos-locales.mjs';
import { abrirServidorLocal, PUERTO_API } from './servidor-local.mjs';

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
let servidorLocal = null;
let servidorUi = null;
let almacen = null;

function resolverCarpetaWeb() {
  const rutaUnpacked = path.join(__dirname.replace('app.asar', 'app.asar.unpacked'), 'app-web');
  if (fs.existsSync(path.join(rutaUnpacked, 'index.html'))) {
    return rutaUnpacked;
  }
  return path.join(__dirname, 'app-web');
}

/** Solo la ventana principal, en su propia página, puede usar el puente. */
function registrarPuente(urlUi) {
  const atender = (canal, accion) =>
    ipcMain.handle(canal, (evento, ...args) => {
      const marco = evento.senderFrame;
      const esPrincipal =
        ventanaPrincipal !== null &&
        evento.sender === ventanaPrincipal.webContents &&
        marco === ventanaPrincipal.webContents.mainFrame &&
        new URL(marco.url).origin === urlUi;
      if (!esPrincipal) throw new Error('Acceso denegado.');
      return accion(...args);
    });
  atender('datos:leer', (nombre) => almacen.leer(nombre));
  atender('datos:guardar', (nombre, texto) => almacen.guardar(nombre, texto));
  atender('datos:borrar', (nombre) => almacen.borrar(nombre));
  atender('datos:copia', (nombre) => almacen.apartarCopia(nombre));
  atender('servidor:conexion', () => servidorLocal?.conexion ?? null);
  atender('servidor:permitir-tablets', () => servidorLocal?.permitirTablets() ?? []);
}

async function iniciarServidorLocal(carpeta, urlUi) {
  try {
    servidorLocal = await abrirServidorLocal({ carpeta, origenInterfaz: urlUi });
  } catch (err) {
    console.error('[mi-doyang] No se pudo abrir el servidor local:', err);
    await dialog.showMessageBox({
      type: 'warning',
      title: 'Mi Doyang by Cupa',
      message:
        err?.code === 'EADDRINUSE'
          ? `Otro programa está usando el puerto ${PUERTO_API}.`
          : 'No se pudo abrir el servidor de la academia.',
      detail:
        'Puedes cobrar y registrar: todo se guarda en esta computadora. Las tablets no ' +
        'podrán conectarse hasta que cierres el otro programa y vuelvas a abrir Mi Doyang.',
    });
  }
}

function iniciarServidorUi() {
  const raizWeb = resolverCarpetaWeb();

  const srv = http.createServer((req, res) => {
    let urlLimpia;
    try {
      urlLimpia = decodeURIComponent((req.url ?? '/').split('?')[0]);
    } catch {
      res.writeHead(400);
      res.end();
      return;
    }
    const relativa = urlLimpia === '/' ? 'index.html' : urlLimpia.replace(/^\/+/, '');
    let rutaArchivo = path.resolve(raizWeb, relativa);

    if (!rutaArchivo.startsWith(path.resolve(raizWeb) + path.sep)) {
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
      sandbox: true,
      spellcheck: false,
      preload: path.join(__dirname, 'preload.cjs'),
    },
  });

  // La ventana principal nunca sale de la app.
  ventanaPrincipal.webContents.on('will-navigate', (evento, destino) => {
    if (new URL(destino).origin !== urlUi) evento.preventDefault();
  });

  ventanaPrincipal.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith(`${urlUi}/`) || url.startsWith('blob:') || url.startsWith('data:') || url === 'about:blank') {
      return {
        action: 'allow',
        overrideBrowserWindowOptions: {
          width: 460,
          height: 740,
          title: 'Comprobante — Mi Doyang by Cupa',
          autoHideMenuBar: false,
          // El comprobante es solo para imprimir: no usa el puente.
          webPreferences: { preload: undefined, contextIsolation: true, nodeIntegration: false, sandbox: true },
        },
      };
    }
    if (/^(https:|mailto:|tel:)/.test(url)) shell.openExternal(url);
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
    const carpeta = path.join(app.getPath('userData'), 'datos');
    almacen = crearAlmacen(carpeta);
    // Primero la interfaz: el servidor solo acepta páginas de esa dirección.
    const urlUi = await iniciarServidorUi();
    await iniciarServidorLocal(carpeta, urlUi);
    registrarPuente(urlUi);
    await crearVentanaPrincipal(urlUi);
  }).catch((err) => {
    dialog.showErrorBox('Mi Doyang by Cupa', `No se pudo abrir la app: ${err?.message ?? err}`);
    app.quit();
  });

  let cerrando = false;
  app.on('before-quit', (evento) => {
    if (cerrando) return;
    cerrando = true;
    evento.preventDefault();
    Promise.allSettled([almacen?.terminar(), servidorLocal?.cerrar()]).then(() => {
      servidorUi?.close();
      app.exit(0);
    });
  });

  app.on('window-all-closed', () => app.quit());
}
