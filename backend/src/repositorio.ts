import { existsSync } from 'node:fs';
import { networkInterfaces } from 'node:os';
import { aplicarMigraciones } from './migraciones.ts';
import {
  RepositorioPostgresDoyang,
  RepositorioSqliteDoyang,
  type ClienteSqlPg,
  type RepositorioDoyang,
} from './persistence.ts';

/** Lee `backend/.env` si existe. Lo que ya esté en el entorno gana. */
export function cargarArchivoEnv(): void {
  if (existsSync('.env')) process.loadEnvFile('.env');
}

export async function abrirRepositorio(motor: 'sqlite' | 'postgres', rutaSqlite: string): Promise<RepositorioDoyang> {
  if (motor === 'sqlite') return new RepositorioSqliteDoyang(rutaSqlite);
  const databaseUrl = process.env.DATABASE_URL;
  if (!databaseUrl) {
    throw new Error('DATABASE_URL es obligatorio cuando MI_DOYANG_DB_ENGINE=postgres.');
  }
  const moduloPg = (await import('pg')) as unknown as {
    Pool: new (cfg: { connectionString: string }) => ClienteSqlPg;
  };
  const pool = new moduloPg.Pool({ connectionString: databaseUrl });
  // La base queda al día antes de atender a nadie (ver sql/ y `npm run migrar`).
  const aplicadas = await aplicarMigraciones(pool);
  if (aplicadas.length > 0) {
    console.log(`[mi-doyang-api] Migraciones aplicadas: ${aplicadas.join(', ')}`);
  }
  return new RepositorioPostgresDoyang(pool);
}

/** Direcciones de esta computadora en la red local (Wi-Fi o cable). */
export function direccionesEnLaRed(puerto: number): string[] {
  type Red = { family: string | number; internal: boolean; address: string };
  const redes = networkInterfaces() as Record<string, Red[] | undefined>;
  return Object.values(redes)
    .flatMap((lista) => lista ?? [])
    .filter((red) => (red.family === 'IPv4' || red.family === 4) && !red.internal)
    .filter((red) => !red.address.startsWith('169.254.')) // sin red: Windows se asigna una sola
    .sort((a, b) => Number(b.address.startsWith('192.168.')) - Number(a.address.startsWith('192.168.')))
    .map((red) => `http://${red.address}:${puerto}`);
}
