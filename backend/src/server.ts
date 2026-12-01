import { crearServidorHttpDoyang } from './app.ts';
import {
  RepositorioPostgresDoyang,
  RepositorioSqliteDoyang,
  type ClienteSqlPg,
  type RepositorioDoyang,
} from './persistence.ts';

const port = Number(process.env.MI_DOYANG_PORT ?? 8097);
const host = process.env.MI_DOYANG_HOST ?? '127.0.0.1';
const dbEngine = (process.env.MI_DOYANG_DB_ENGINE ?? 'sqlite').toLowerCase();
const sqlitePath = process.env.MI_DOYANG_SQLITE_PATH ?? './data/mi_doyang.sqlite';
const seedDemo = (process.env.MI_DOYANG_SEED_DEMO ?? 'true').toLowerCase() === 'true';
const jwtSecret =
  process.env.MI_DOYANG_JWT_SECRET ?? 'dev-local-mi-doyang-jwt-secret-cupa-2026';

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
  });
}

arrancar().catch((err) => {
  console.error('[mi-doyang-api] Error fatal al iniciar:', err);
  process.exit(1);
});
