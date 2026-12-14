import { randomBytes } from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';

/** Solo estos archivos se pueden leer o escribir desde la interfaz. */
const ARCHIVOS = new Set([
  'mi_doyang_estado.json',
  'mi_doyang_sinodal.json',
  'mi_doyang_canje.json',
  'mi_doyang_conexion.json',
]);
const LARGO_MAXIMO = 256 * 1024 * 1024;
const COPIAS_QUE_SE_GUARDAN = 5;

async function leerOpcional(ruta) {
  try {
    return await fs.readFile(ruta, 'utf8');
  } catch (err) {
    if (err?.code === 'ENOENT') return null;
    throw err;
  }
}

const esJson = (texto) => {
  try {
    JSON.parse(texto);
    return true;
  } catch {
    return false;
  }
};

/**
 * Archivos de la interfaz en el disco. Escribe primero aparte y luego cambia el
 * nombre; el guardado anterior queda en `.bak` por si la luz se va a la mitad.
 */
export function crearAlmacen(carpeta) {
  let cola = Promise.resolve();
  const enOrden = (tarea) => {
    const siguiente = cola.then(tarea);
    cola = siguiente.catch(() => {});
    return siguiente;
  };
  const rutaDe = (nombre) => {
    if (typeof nombre !== 'string' || !ARCHIVOS.has(nombre)) {
      throw new Error('Archivo no permitido.');
    }
    return path.join(carpeta, nombre);
  };
  const copiar = async (ruta) => {
    const texto = await leerOpcional(ruta);
    if (texto === null) return;
    const base = `${path.basename(ruta)}.copia-`;
    const listar = async () =>
      (await fs.readdir(carpeta)).filter((f) => f.startsWith(base)).sort();
    const ultima = (await listar()).at(-1);
    // Repetir la misma copia sacaría a las anteriores.
    if (ultima && (await leerOpcional(path.join(carpeta, ultima))) === texto) return;
    await fs.writeFile(`${ruta}.copia-${Date.now()}`, texto, 'utf8');
    const copias = await listar();
    for (const vieja of copias.slice(0, -COPIAS_QUE_SE_GUARDAN)) {
      await fs.rm(path.join(carpeta, vieja), { force: true });
    }
  };

  return {
    leer: (nombre) => {
      const ruta = rutaDe(nombre);
      return enOrden(async () => {
        const actual = await leerOpcional(ruta);
        if (actual !== null && esJson(actual)) return actual;
        const anterior = await leerOpcional(`${ruta}.bak`);
        if (anterior !== null && esJson(anterior)) {
          if (actual !== null) {
            await copiar(ruta);
            // Si se quedara, el siguiente guardado lo pondría sobre el respaldo bueno.
            await fs.rm(ruta, { force: true });
          }
          return anterior;
        }
        return actual;
      });
    },
    guardar: (nombre, texto) => {
      const ruta = rutaDe(nombre);
      if (typeof texto !== 'string' || texto.length > LARGO_MAXIMO) {
        throw new Error('Datos no válidos.');
      }
      return enOrden(async () => {
        await fs.mkdir(carpeta, { recursive: true });
        const archivo = await fs.open(`${ruta}.tmp`, 'w');
        try {
          await archivo.writeFile(texto, 'utf8');
          await archivo.sync();
        } finally {
          await archivo.close();
        }
        await fs.rename(ruta, `${ruta}.bak`).catch((err) => {
          if (err?.code !== 'ENOENT') throw err;
        });
        await fs.rename(`${ruta}.tmp`, ruta);
      });
    },
    borrar: (nombre) => {
      const ruta = rutaDe(nombre);
      return enOrden(async () => {
        const base = path.basename(ruta);
        // Si uno está ocupado, se borran los demás y al final se avisa.
        let falla = null;
        const enCarpeta = await fs.readdir(carpeta).catch((e) => {
          if (e?.code !== 'ENOENT') falla = e;
          return [];
        });
        const copias = enCarpeta.filter((f) => f.startsWith(`${base}.copia-`));
        for (const f of [base, `${base}.bak`, `${base}.tmp`, ...copias]) {
          await fs.rm(path.join(carpeta, f), { force: true }).catch((e) => (falla = e));
        }
        if (falla) throw falla;
      });
    },
    apartarCopia: (nombre) => {
      const ruta = rutaDe(nombre);
      return enOrden(() => copiar(ruta));
    },
    /** Espera lo que falte por escribir antes de cerrar la app. */
    terminar: () => cola,
  };
}

/** Credenciales del servidor de esta computadora: nuevas cada vez que abre. */
export function credencialesNuevas() {
  return {
    correo: 'esta-computadora@mi-doyang.local',
    password: randomBytes(32).toString('base64url'),
  };
}

export async function leerAjustes(carpeta) {
  try {
    const a = JSON.parse((await leerOpcional(path.join(carpeta, 'ajustes.json'))) ?? '{}');
    return { permitirTablets: a?.permitirTablets === true };
  } catch {
    return { permitirTablets: false };
  }
}

export async function guardarAjustes(carpeta, ajustes) {
  await fs.mkdir(carpeta, { recursive: true });
  await fs.writeFile(path.join(carpeta, 'ajustes.json'), JSON.stringify(ajustes), 'utf8');
}
