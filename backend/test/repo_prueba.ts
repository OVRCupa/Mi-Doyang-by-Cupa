// Repositorio para las pruebas.
// Sin variables: SQLite en memoria (como siempre).
// Con MI_DOYANG_TEST_DATABASE_URL=postgresql://...: Postgres real, con un esquema
// nuevo por servidor de prueba que se borra al cerrar.
import { randomUUID } from 'node:crypto';
import pg from 'pg';
import { aplicarMigraciones } from '../src/migraciones.ts';
import {
  RepositorioPostgresDoyang,
  RepositorioSqliteDoyang,
  type ClienteSqlPg,
  type RepositorioDoyang,
} from '../src/persistence.ts';

export const URL_POSTGRES_PRUEBA = process.env.MI_DOYANG_TEST_DATABASE_URL ?? '';
export const MOTOR_PRUEBA: 'sqlite' | 'postgres' = URL_POSTGRES_PRUEBA ? 'postgres' : 'sqlite';

export async function crearRepoPrueba(): Promise<RepositorioDoyang> {
  if (!URL_POSTGRES_PRUEBA) return new RepositorioSqliteDoyang(':memory:');

  const esquema = `prueba_${randomUUID().replaceAll('-', '')}`;
  const admin = new pg.Client({ connectionString: URL_POSTGRES_PRUEBA });
  await admin.connect();
  await admin.query(`CREATE SCHEMA ${esquema}`);
  await admin.end();

  const pool = new pg.Pool({
    connectionString: URL_POSTGRES_PRUEBA,
    options: `-c search_path=${esquema}`,
    max: 4,
  }) as unknown as ClienteSqlPg;
  await aplicarMigraciones(pool);
  const repo = new RepositorioPostgresDoyang(pool);

  const cerrarOriginal = repo.cerrar.bind(repo);
  repo.cerrar = async () => {
    await cerrarOriginal();
    const limpieza = new pg.Client({ connectionString: URL_POSTGRES_PRUEBA });
    await limpieza.connect();
    await limpieza.query(`DROP SCHEMA ${esquema} CASCADE`);
    await limpieza.end();
  };
  return repo;
}

/** Pone la hora de vencimiento de todos los accesos de sinodal, en cualquier motor. */
export async function vencerAccesosSinodal(repo: RepositorioDoyang, iso: string): Promise<void> {
  if (repo instanceof RepositorioSqliteDoyang) {
    const db = (repo as unknown as { db: { prepare(s: string): { run(...a: unknown[]): void } } }).db;
    db.prepare('UPDATE accesos_sinodal SET expira_en_iso = ?').run(iso);
    return;
  }
  const pool = (repo as unknown as { pool: ClienteSqlPg }).pool;
  // Postgres exige que venza después de empezar: se recorre también el inicio.
  await pool.query(
    `UPDATE accesos_sinodal SET expira_en = $1, valido_desde = LEAST(valido_desde, $1::timestamptz - INTERVAL '1 day')`,
    [iso],
  );
}
