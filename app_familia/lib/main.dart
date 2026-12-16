import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/pantallas/vista_padre_android.dart';
import 'package:mi_doyang_app/theme/tema_doyang.dart';
import 'package:mi_doyang_app/widgets/dialogos_servidor.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: MiDoyangFamiliaApp()));
}

/// Aplicación exclusiva para padres y tutores (Android e iOS).
class MiDoyangFamiliaApp extends ConsumerWidget {
  const MiDoyangFamiliaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorDoyangProvider);
    final conexion = ref.watch(conexionServidorProvider);
    final sesionActiva =
        conexion.estaConfigurado || estado.rolDeSesion == RolUsuario.tutor;

    return MaterialApp(
      title: 'Mi Doyang Familia',
      debugShowCheckedModeBanner: false,
      theme: construirTemaDoyang(
        colorPrimarioHex: estado.motor.academia.colorPrimarioHex,
      ),
      home: sesionActiva
          ? const Scaffold(
              body: SafeArea(
                child: VistaPadreAndroid(),
              ),
            )
          : Scaffold(
              body: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          'Mi Doyang Familia',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Consulta las cintas, asistencias, pagos e inscripciones de tus hijos.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          key: const Key('familia-abrir-login'),
                          onPressed: () {
                            showDialog<void>(
                              context: context,
                              builder: (_) => const DialogoConexion(),
                            );
                          },
                          icon: const Icon(Icons.login_rounded),
                          label: const Text('Iniciar sesión como padre o tutor'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
