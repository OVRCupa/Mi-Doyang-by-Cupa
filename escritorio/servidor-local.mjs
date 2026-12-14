import fs from 'node:fs/promises';
import path from 'node:path';
import { credencialesNuevas, guardarAjustes, leerAjustes } from './datos-locales.mjs';
import {
  RepositorioSqliteDoyang,
  crearServidorHttpDoyang,
  direccionesEnLaRed,
  leerOCrearClave,
} from './servidor-embebido.mjs';

/** El mismo identificador que usa la app al registrar a la academia. */
const ACADEMIA_ID = 'acad-leones-tkd';
export const PUERTO_API = 8097;

const escuchar = (servidor, puerto, host) =>
  new Promise((resolve, reject) => {
    servidor.once('error', reject);
    servidor.listen(puerto, host, () => {
      servidor.off('error', reject);
      resolve();
    });
  });

const cerrar = (servidor) =>
  new Promise((resolve) => {
    servidor.close(() => resolve());
    servidor.closeAllConnections?.();
  });

/**
 * El servidor de la academia dentro de la app. Al principio solo lo alcanza esta
 * computadora; se abre al Wi-Fi cuando alguien lo permite en recepción.
 */
export async function abrirServidorLocal({ carpeta, origenInterfaz, puerto = PUERTO_API }) {
  await fs.mkdir(carpeta, { recursive: true });
  const repo = new RepositorioSqliteDoyang(path.join(carpeta, 'mi_doyang.sqlite'));
  await repo.inicializar();
  // Versiones anteriores traían cuentas con contraseña pública.
  await repo.desactivarCuentasDemo();
  const credenciales = credencialesNuevas();
  await repo.guardarDueno({
    academiaId: ACADEMIA_ID,
    nombreAcademia: 'Mi academia',
    nombre: 'Recepción',
    ...credenciales,
  });

  const jwtSecret = leerOCrearClave(path.join(carpeta, 'clave_sesiones.txt'));
  let enRed = (await leerAjustes(carpeta)).permitirTablets;
  const crear = () =>
    crearServidorHttpDoyang({
      repo,
      jwtSecret,
      origenPermitidoCors: origenInterfaz,
      direccionesEnRed: () => (enRed ? direccionesEnLaRed(puerto) : []),
    });

  let servidor = crear();
  try {
    await escuchar(servidor, puerto, enRed ? '0.0.0.0' : '127.0.0.1');
  } catch (err) {
    repo.cerrar();
    throw err;
  }

  return {
    conexion: { apiUrl: `http://127.0.0.1:${puerto}`, ...credenciales },
    async permitirTablets() {
      if (!enRed) {
        await cerrar(servidor);
        servidor = crear();
        try {
          await escuchar(servidor, puerto, '0.0.0.0');
          enRed = true;
        } catch (err) {
          // No se pudo abrir a la red: la computadora sigue trabajando sola.
          servidor = crear();
          await escuchar(servidor, puerto, '127.0.0.1');
          throw err;
        }
        await guardarAjustes(carpeta, { permitirTablets: true });
      }
      return direccionesEnLaRed(puerto);
    },
    async cerrar() {
      await cerrar(servidor);
      repo.cerrar();
    },
  };
}
