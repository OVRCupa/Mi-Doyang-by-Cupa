import { randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';

export interface ConfiguracionServidor {
  puerto: number;
  host: string;
  enRed: boolean;
  motor: 'sqlite' | 'postgres';
  rutaSqlite: string;
  sembrarDemo: boolean;
  jwtSecret: string;
  origenesCors: string[];
  /** Proxies del alojamiento delante del servidor (0 en la academia). */
  proxiesDeConfianza: number;
}

const LARGO_MINIMO_CLAVE = 32;
/** Claves que aparecen en el repositorio: cualquiera las puede leer. */
const CLAVES_PUBLICAS = new Set([
  'dev-local-mi-doyang-jwt-secret-cupa-2026',
  'local-desktop-mi-doyang-cupa-2026',
]);

export function esHostLocal(host: string): boolean {
  return host === 'localhost' || host === '::1' || /^127(\.\d{1,3}){3}$/.test(host);
}

/**
 * Clave para firmar sesiones, distinta en cada computadora. Se crea sola la
 * primera vez y se guarda junto a la base de datos (carpeta que no se sube al
 * repositorio).
 */
export function leerOCrearClave(rutaArchivo: string): string {
  if (existsSync(rutaArchivo)) {
    const guardada = readFileSync(rutaArchivo, 'utf8').trim();
    if (guardada.length >= LARGO_MINIMO_CLAVE) return guardada;
  }
  const clave = randomBytes(48).toString('base64url');
  mkdirSync(dirname(rutaArchivo), { recursive: true });
  writeFileSync(rutaArchivo, clave, { encoding: 'utf8', mode: 0o600 });
  return clave;
}

type Entorno = Record<string, string | undefined>;

/** Lanza un error en español si la configuración no es segura para la red. */
export function resolverConfiguracion(entorno: Entorno, argumentos: string[]): ConfiguracionServidor {
  const host =
    entorno.MI_DOYANG_HOST?.trim() || (argumentos.includes('--red-local') ? '0.0.0.0' : '127.0.0.1');
  const enRed = !esHostLocal(host);
  // PORT es el nombre que usan los alojamientos en la nube.
  const puerto = Number(entorno.MI_DOYANG_PORT?.trim() || entorno.PORT?.trim() || 8097);
  if (!Number.isInteger(puerto) || puerto < 1 || puerto > 65535) {
    throw new Error('MI_DOYANG_PORT debe ser un número de puerto entre 1 y 65535.');
  }
  const motorTexto = (entorno.MI_DOYANG_DB_ENGINE?.trim() || 'sqlite').toLowerCase();
  if (motorTexto !== 'sqlite' && motorTexto !== 'postgres') {
    throw new Error('MI_DOYANG_DB_ENGINE debe ser sqlite o postgres.');
  }
  const rutaSqlite = entorno.MI_DOYANG_SQLITE_PATH?.trim() || './data/mi_doyang.sqlite';

  // Las cuentas de demostración tienen una contraseña pública: nunca en la red.
  const sembrarDemo = (entorno.MI_DOYANG_SEED_DEMO?.trim() || (enRed ? 'false' : 'true')).toLowerCase() === 'true';
  if (enRed && sembrarDemo) {
    throw new Error(
      'Las cuentas de demostración no se pueden usar en la red de la academia. Quita MI_DOYANG_SEED_DEMO=true.',
    );
  }

  const claveEntorno = entorno.MI_DOYANG_JWT_SECRET?.trim();
  if (claveEntorno && (claveEntorno.length < LARGO_MINIMO_CLAVE || CLAVES_PUBLICAS.has(claveEntorno))) {
    throw new Error(
      `MI_DOYANG_JWT_SECRET debe ser una clave propia de al menos ${LARGO_MINIMO_CLAVE} caracteres. Si la quitas, se crea una sola.`,
    );
  }
  // En la nube el disco se borra al reiniciar: una clave creada ahí cerraría
  // todas las sesiones en cada reinicio, y con dos servidores no coincidiría.
  if (motorTexto === 'postgres' && !claveEntorno) {
    throw new Error('Con MI_DOYANG_DB_ENGINE=postgres hace falta MI_DOYANG_JWT_SECRET (una clave propia de al menos 32 caracteres).');
  }

  const proxiesTexto = entorno.MI_DOYANG_PROXIES_CONFIANZA?.trim() || '0';
  const proxiesDeConfianza = Number(proxiesTexto);
  if (!Number.isInteger(proxiesDeConfianza) || proxiesDeConfianza < 0 || proxiesDeConfianza > 5) {
    throw new Error('MI_DOYANG_PROXIES_CONFIANZA debe ser un número entero de 0 a 5.');
  }

  return {
    puerto,
    host,
    enRed,
    motor: motorTexto,
    rutaSqlite,
    sembrarDemo,
    jwtSecret: claveEntorno || leerOCrearClave(join(dirname(rutaSqlite), 'clave_sesiones.txt')),
    origenesCors: (entorno.MI_DOYANG_ORIGENES_CORS ?? '')
      .split(',')
      .map((o) => o.trim())
      .filter(Boolean),
    proxiesDeConfianza,
  };
}
