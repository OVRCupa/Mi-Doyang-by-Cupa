// Aplica en Postgres las migraciones de `sql/` que falten.
// Uso: DATABASE_URL=postgresql://... npm run migrar
import { aplicarMigraciones } from './migraciones.ts';
import type { ClienteSqlPg } from './persistence.ts';
import { cargarArchivoEnv } from './repositorio.ts';

cargarArchivoEnv();
const databaseUrl = process.env.DATABASE_URL;
if (!databaseUrl) {
  console.error('Falta DATABASE_URL (por ejemplo postgresql://usuario:clave@servidor:5432/mi_doyang).');
  process.exit(1);
}

const { default: pg } = (await import('pg')) as unknown as {
  default: { Pool: new (cfg: { connectionString: string }) => ClienteSqlPg };
};
const pool = new pg.Pool({ connectionString: databaseUrl });
try {
  const aplicadas = await aplicarMigraciones(pool);
  console.log(aplicadas.length ? `Migraciones aplicadas: ${aplicadas.join(', ')}` : 'La base ya estaba al día.');
} finally {
  await pool.end();
}
