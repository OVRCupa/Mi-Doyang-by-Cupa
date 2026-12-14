import { createInterface } from 'node:readline/promises';
import { resolverConfiguracion } from './configuracion.ts';
import { PASSWORD_DEMO } from './persistence.ts';
import { abrirRepositorio, cargarArchivoEnv } from './repositorio.ts';

/**
 * Crea la cuenta de la persona dueña (o le cambia la contraseña).
 * La contraseña se escribe aquí y solo se guarda su huella, nunca el texto.
 */
async function crear(): Promise<void> {
  cargarArchivoEnv();
  const config = resolverConfiguracion({ ...process.env, MI_DOYANG_SEED_DEMO: 'false' }, []);
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  try {
    const renglones = rl[Symbol.asyncIterator]();
    const preguntar = async (texto: string, porDefecto = ''): Promise<string> => {
      process.stdout.write(porDefecto ? `${texto} [${porDefecto}]: ` : `${texto}: `);
      const r = await renglones.next();
      return (r.done ? '' : r.value.trim()) || porDefecto;
    };
    const nombreAcademia = await preguntar('Nombre de la academia', 'Mi academia');
    // El identificador tiene que ser el mismo que usa la app de la computadora.
    const academiaId = await preguntar('Identificador de la academia', 'acad-leones-tkd');
    const nombre = await preguntar('Tu nombre');
    const correo = await preguntar('Tu correo para entrar');
    const password = await preguntar('Contraseña (mínimo 12 caracteres, se ve mientras la escribes)');
    if (!nombre || !/^[^\s@]+@[^\s@]+$/.test(correo)) {
      throw new Error('Faltan el nombre o un correo válido.');
    }
    if (password.length < 12 || password === PASSWORD_DEMO) {
      throw new Error('La contraseña debe tener al menos 12 caracteres y no ser la de demostración.');
    }
    const repo = await abrirRepositorio(config.motor, config.rutaSqlite);
    await repo.inicializar();
    await repo.guardarDueno({ academiaId, nombreAcademia, correo, nombre, password });
    await repo.cerrar();
    console.log('Listo. Ahora prende el servidor con: npm run academia');
  } finally {
    rl.close();
  }
}

crear().catch((err: unknown) => {
  const msg = err instanceof Error ? err.message : String(err);
  console.error(msg.replace(/^[A-Z_]+: /, ''));
  process.exit(1);
});
