import { networkInterfaces } from 'node:os';

import { crearServidorHttpDoyang } from './app.ts';
import {
  RepositorioPostgresDoyang,
  RepositorioSqliteDoyang,
  type ClienteSqlPg,
  type RepositorioDoyang,
} from './persistence.ts';

const port = Number(process.env.MI_DOYANG_PORT ?? 8097);
// `npm run academia` escucha en la red de la academia para que tablets y celulares
// conectados al mismo Wi-Fi lleguen a esta computadora.
const enRedLocal = process.argv.includes('--red-local');
const host = process.env.MI_DOYANG_HOST ?? (enRedLocal ? '0.0.0.0' : '127.0.0.1');
const dbEngine = (process.env.MI_DOYANG_DB_ENGINE ?? 'sqlite').toLowerCase();
const sqlitePath = process.env.MI_DOYANG_SQLITE_PATH ?? './data/mi_doyang.sqlite';
const seedDemo = (process.env.MI_DOYANG_SEED_DEMO ?? 'true').toLowerCase() === 'true';
const SECRETO_DE_DESARROLLO = 'dev-local-mi-doyang-jwt-secret-cupa-2026';
const jwtSecret = process.env.MI_DOYANG_JWT_SECRET ?? SECRETO_DE_DESARROLLO;

/** Direcciones de esta computadora en la red local (Wi-Fi o cable). */
function direccionesEnLaRed(): string[] {
  const resultado: string[] = [];
  type Red = { family: string | number; internal: boolean; address: string };
  const redes = networkInterfaces() as Record<string, Red[] | undefined>;
  for (const lista of Object.values(redes)) {
    for (const red of lista ?? []) {
      if ((red.family === 'IPv4' || red.family === 4) && !red.internal) resultado.push(red.address);
    }
  }
  return resultado;
}

async function crearRepositorio(): Promise<RepositorioDoyang> {
  if (dbEngine === 'postgres') {
    const databaseUrl = process.env.DATABASE_URL;
    if (!databaseUrl) {
      throw new Error('DATABASE_URL es obligatorio cuando MI_DOYANG_DB_ENGINE=postgres.');
    }
    const moduloPg = (await import('pg')) as unknown as {
      Pool: new (cfg: { connectionString: string }) => ClienteSqlPg;
    };
    return new RepositorioPostgresDoyang(new moduloPg.Pool({ connectionString: databaseUrl }));
  }
  return new RepositorioSqliteDoyang(sqlitePath);
}

async function arrancar(): Promise<void> {
  const repo = await crearRepositorio();
  await repo.inicializar();
  if (seedDemo) {
    await repo.sembrarDemoDesarrollo();
  }

  const server = crearServidorHttpDoyang({
    repo,
    jwtSecret,
  });

  server.listen(port, host, () => {
    console.log(
      `[mi-doyang-api] Escuchando en http://${host}:${port} (motor=${repo.motor}, demoSeed=${seedDemo})`,
    );
    if (host === '0.0.0.0') {
      const ips = direccionesEnLaRed();
      if (ips.length === 0) {
        console.log('[mi-doyang-api] No encontré esta computadora en ninguna red. Conéctala al Wi-Fi de la academia.');
      }
      for (const ip of ips) {
        console.log(`[mi-doyang-api] Dirección para la app y las tablets: http://${ip}:${port}`);
      }
      if (jwtSecret === SECRETO_DE_DESARROLLO) {
        console.log(
          '[mi-doyang-api] Aviso: estás usando la clave de pruebas. Pon tu propia clave en MI_DOYANG_JWT_SECRET antes de usarlo con alumnos reales.',
        );
      }
    }
  });
}

arrancar().catch((err) => {
  console.error('[mi-doyang-api] Error fatal al iniciar:', err);
  process.exit(1);
});
