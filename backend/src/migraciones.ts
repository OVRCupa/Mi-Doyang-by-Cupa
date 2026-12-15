import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { ClienteSqlPg } from './persistence.ts';

const CARPETA_SQL = join(dirname(fileURLToPath(import.meta.url)), '..', 'sql');

/** Archivos `sql/NNN_*.sql` en el orden en que se aplican. */
export function listarMigraciones(carpeta = CARPETA_SQL): string[] {
  return readdirSync(carpeta)
    .filter((nombre) => /^\d{3}_.+\.sql$/.test(nombre))
    .sort();
}

/** Número fijo para que dos servidores no migren la misma base al mismo tiempo. */
const LLAVE_CANDADO_MIGRACIONES = 7_420_261;

/**
 * Aplica en Postgres las migraciones que falten, cada una en su propia
 * transacción, y anota cuáles ya se corrieron en `migraciones_aplicadas`.
 * Si dos servidores arrancan a la vez, el segundo espera al primero.
 * Devuelve los nombres de las que aplicó en esta llamada.
 */
export async function aplicarMigraciones(pool: ClienteSqlPg, carpeta = CARPETA_SQL): Promise<string[]> {
  const cliente = await pool.connect();
  const aplicadas: string[] = [];
  try {
    await cliente.query('SELECT pg_advisory_lock($1)', [LLAVE_CANDADO_MIGRACIONES]);
    await cliente.query(
      `CREATE TABLE IF NOT EXISTS migraciones_aplicadas (
         nombre TEXT PRIMARY KEY,
         aplicada_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
       )`,
    );
    const res = await cliente.query<{ nombre: string }>(`SELECT nombre FROM migraciones_aplicadas`);
    const hechas = new Set(res.rows.map((f) => f.nombre));
    for (const nombre of listarMigraciones(carpeta)) {
      if (hechas.has(nombre)) continue;
      const sql = readFileSync(join(carpeta, nombre), 'utf8');
      try {
        await cliente.query('BEGIN');
        await cliente.query(sql);
        await cliente.query(`INSERT INTO migraciones_aplicadas (nombre) VALUES ($1)`, [nombre]);
        await cliente.query('COMMIT');
      } catch (error) {
        await cliente.query('ROLLBACK');
        throw new Error(`La migración ${nombre} falló: ${(error as Error).message}`);
      }
      aplicadas.push(nombre);
    }
  } finally {
    await cliente.query('SELECT pg_advisory_unlock($1)', [LLAVE_CANDADO_MIGRACIONES]).catch(() => {});
    cliente.release();
  }
  return aplicadas;
}
