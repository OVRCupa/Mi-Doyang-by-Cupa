import { crearServidorHttpDoyang } from './app.ts';
import { resolverConfiguracion } from './configuracion.ts';
import { abrirRepositorio, cargarArchivoEnv, direccionesEnLaRed } from './repositorio.ts';

async function arrancar(): Promise<void> {
  cargarArchivoEnv();
  // `npm run academia` escucha en la red de la academia para que tablets y
  // celulares conectados al mismo Wi-Fi lleguen a esta computadora.
  const config = resolverConfiguracion(process.env, process.argv);
  const repo = await abrirRepositorio(config.motor, config.rutaSqlite);
  await repo.inicializar();

  if (config.enRed) {
    const apagadas = await repo.desactivarCuentasDemo();
    if (apagadas > 0) {
      console.log(`[mi-doyang-api] Se apagaron ${apagadas} cuenta(s) de demostración.`);
    }
    if (!(await repo.hayDuenoActivo())) {
      await repo.cerrar();
      throw new Error('Todavía no hay una cuenta de dueño. Créala primero con: npm run crear-dueno');
    }
  } else if (config.sembrarDemo) {
    await repo.sembrarDemoDesarrollo();
  }

  const server = crearServidorHttpDoyang({
    repo,
    jwtSecret: config.jwtSecret,
    origenPermitidoCors: config.origenesCors,
    direccionesEnRed: () => (config.enRed ? direccionesEnLaRed(config.puerto) : []),
    proxiesDeConfianza: config.proxiesDeConfianza,
  });

  server.on('error', (err: NodeJS.ErrnoException) => {
    console.error(
      err.code === 'EADDRINUSE'
        ? `[mi-doyang-api] El puerto ${config.puerto} ya está ocupado. Cierra Mi Doyang o el otro servidor y vuelve a intentar.`
        : `[mi-doyang-api] No se pudo abrir el servidor: ${err.message}`,
    );
    process.exit(1);
  });

  server.listen(config.puerto, config.host, () => {
    console.log(
      `[mi-doyang-api] Escuchando en http://${config.host}:${config.puerto} (motor=${repo.motor}, demostración=${config.sembrarDemo})`,
    );
    if (!config.enRed) return;
    const direcciones = direccionesEnLaRed(config.puerto);
    if (direcciones.length === 0) {
      console.log('[mi-doyang-api] No encontré esta computadora en ninguna red. Conéctala al Wi-Fi de la academia.');
    }
    for (const direccion of direcciones) {
      console.log(`[mi-doyang-api] Dirección para la app y las tablets: ${direccion}`);
    }
  });
}

arrancar().catch((err: unknown) => {
  console.error(`[mi-doyang-api] No se pudo iniciar: ${err instanceof Error ? err.message : String(err)}`);
  process.exit(1);
});
