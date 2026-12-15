import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../estado/controlador_sinodal.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';
import '../widgets/dialogos_servidor.dart';
import 'pantalla_inicio_doyang.dart';
import 'pantalla_sinodal.dart';
import 'vista_instructor_android.dart';
import 'vista_padre_android.dart';
import 'vista_recepcion_windows.dart';

/// Contenedor principal de **Mi Doyang by Cupa** con Navbar superior ampliada
/// (`88 dp` en escritorio), navegación limpia hacia *Inicio*, *Recepción y Caja*,
/// *Integrantes*, *Portal Padres*, *Tatami* y botón de *Ajustes*.
class PantallaPrincipalDoyang extends ConsumerWidget {
  const PantallaPrincipalDoyang({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    // Aquí y no en Recepción: la app abre en Inicio y sincroniza sola. Si nadie
    // muestra la pregunta, se queda sin enviar nada.
    ref.listen(controladorDoyangProvider.select((s) => s.choqueDeDatos), (
      antes,
      choque,
    ) {
      if (choque == null || antes != null) return;
      // Sobre la pantalla del sinodal no: espera a que se cierre.
      if (ref.read(controladorSinodalProvider).abierto) return;
      mostrarDialogoChoque(context, ctrl, choque);
    });
    ref.listen(controladorSinodalProvider.select((s) => s.abierto), (antes, abierto) {
      final choque = ref.read(controladorDoyangProvider).choqueDeDatos;
      if (antes == true && !abierto && choque != null) {
        mostrarDialogoChoque(context, ctrl, choque);
      }
    });
    // La tablet del sinodal tiene su propia pantalla, sin nada de la academia.
    if (ref.watch(controladorSinodalProvider.select((s) => s.abierto))) {
      return const PantallaSinodal();
    }
    if (estado.mostrarInicio) {
      return const PantallaInicioDoyang();
    }

    final esOperadorAdministrativo = estado.rolActivo == RolUsuario.dueno ||
        estado.rolActivo == RolUsuario.recepcion;
    // Con sesión, cada quien ve solo lo suyo y no hay botones para cambiar de rol.
    final rolDeSesion = estado.rolDeSesion;
    final modoDemostracion = rolDeSesion == null;
    final sesionAdministrativa = rolDeSesion == RolUsuario.dueno ||
        rolDeSesion == RolUsuario.recepcion;
    final mostrarChipsAdministrativos = modoDemostracion || sesionAdministrativa;
    final primario = ColoresDoyang.primarioAcademiaAccesible(
      estado.motor.academia.colorPrimarioHex,
    );
    final conectada = ref.watch(conexionServidorProvider).estaConfigurado;
    final pendientesOutbox =
        estado.motor.colaOutbox.where((e) => !e.sincronizado).length;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.f2): () {
          if (!esOperadorAdministrativo) return;
          if (estado.seccionRecepcionIndex == 0) {
            ctrl.cobrarTodoFamiliaSeleccionada();
          } else {
            ctrl.cambiarSeccionRecepcion(0);
          }
        },
        const SingleActivator(LogicalKeyboardKey.f3): () {
          if (!esOperadorAdministrativo) return;
          ctrl.solicitarFocoBusqueda();
        },
        const SingleActivator(LogicalKeyboardKey.f4): () {
          if (!esOperadorAdministrativo) return;
          ctrl.generarMensualidadesFamiliaSeleccionada();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Navbar superior ampliada homogénea con Boceto A
                Container(
                  decoration: BoxDecoration(
                    gradient: ColoresDoyang.gradienteEncabezado(
                      estado.motor.academia.colorPrimarioHex,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final esEscritorio = constraints.maxWidth >= 980;
                      final logoWidget = Tooltip(
                        message: 'Volver al Dashboard de Inicio',
                        child: Material(
                          color: ColoresDoyang.transparente,
                          child: InkWell(
                            onTap: ctrl.irAInicio,
                            borderRadius:
                                const BorderRadius.all(Radius.circular(8)),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight:
                                    DimensionesDoyang.objetivoTactilMinimo,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: 1,
                                  child: LogoMiDoyang(
                                    compacto: !esEscritorio,
                                    sobreOscuro: true,
                                    altoPersonalizado: esEscritorio ? 48 : 34,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );

                      final chipsNavegacion = Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          if (mostrarChipsAdministrativos)
                          _ChipSelectorVista(
                            llave: const Key('selector-vista-inicio'),
                            etiqueta: 'Inicio',
                            icono: Icons.space_dashboard_outlined,
                            activo: false,
                            colorActivo: primario,
                            alTocar: ctrl.irAInicio,
                          ),
                          if (mostrarChipsAdministrativos)
                          _ChipSelectorVista(
                            llave: const Key('selector-vista-recepcion'),
                            etiqueta: 'Recepción',
                            icono: Icons.point_of_sale_outlined,
                            activo: esOperadorAdministrativo &&
                                estado.seccionRecepcionIndex != 1 &&
                                estado.seccionRecepcionIndex != 5,
                            colorActivo: primario,
                            alTocar: () {
                              ctrl.cambiarRolActivo(RolUsuario.dueno);
                              ctrl.cambiarSeccionRecepcion(0);
                            },
                          ),
                          if (mostrarChipsAdministrativos)
                          _ChipSelectorVista(
                            llave: const Key('selector-vista-integrantes'),
                            etiqueta: 'Integrantes',
                            icono: Icons.groups_outlined,
                            activo: esOperadorAdministrativo &&
                                estado.seccionRecepcionIndex == 1,
                            colorActivo: primario,
                            alTocar: () => ctrl.abrirRecepcionSeccion(1),
                          ),
                          if (modoDemostracion)
                          _ChipSelectorVista(
                            llave: const Key('selector-vista-padre'),
                            etiqueta: 'Padres',
                            icono: Icons.family_restroom_outlined,
                            activo: estado.rolActivo == RolUsuario.tutor,
                            colorActivo: primario,
                            alTocar: () =>
                                ctrl.cambiarRolActivo(RolUsuario.tutor),
                          ),
                          if (modoDemostracion)
                          _ChipSelectorVista(
                            llave: const Key('selector-vista-instructor'),
                            etiqueta: 'Tatami',
                            icono: Icons.sports_martial_arts_outlined,
                            activo: estado.rolActivo == RolUsuario.instructor,
                            colorActivo: primario,
                            alTocar: () =>
                                ctrl.cambiarRolActivo(RolUsuario.instructor),
                          ),
                          if (modoDemostracion ||
                              estado.rolActivo == RolUsuario.instructor)
                            _ChipSelectorVista(
                              llave: const Key('selector-vista-sinodal'),
                              etiqueta: 'Sinodal',
                              icono: Icons.qr_code_scanner_rounded,
                              activo: false,
                              colorActivo: primario,
                              alTocar: () => ref
                                  .read(controladorSinodalProvider.notifier)
                                  .abrir(),
                            ),
                        ],
                      );

                      final bloqueDerecha = Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.end,
                        children: <Widget>[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                estado.motor.academia.nombre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TipografiaDoyang.celda(
                                  color: ColoresDoyang.superficieTatami,
                                  peso: FontWeight.w700,
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: conectada && pendientesOutbox == 0
                                          ? ColoresDoyang.fondoJadeSuave
                                          : ColoresDoyang.fondoAmbarSuave,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      estado.sincronizando
                                          ? 'Sincronizando...'
                                          : !conectada
                                              ? 'Sin servidor'
                                              : pendientesOutbox == 0
                                              ? 'Sincronizado'
                                              : 'Cola ($pendientesOutbox)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TipografiaDoyang.metadato(
                                        color: ColoresDoyang.papelDobok,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if (mostrarChipsAdministrativos)
                          _ChipSelectorVista(
                            llave: const Key('selector-vista-ajustes'),
                            etiqueta: 'Ajustes',
                            icono: Icons.settings_outlined,
                            activo: esOperadorAdministrativo &&
                                estado.seccionRecepcionIndex == 5,
                            colorActivo: primario,
                            alTocar: () => ctrl.abrirRecepcionSeccion(5),
                          ),
                          if (esEscritorio && !conectada && mostrarChipsAdministrativos)
                            _ChipSelectorVista(
                              llave: const Key('btn-abrir-login-servidor'),
                              etiqueta: 'Iniciar sesión',
                              icono: Icons.login_rounded,
                              activo: false,
                              colorActivo: primario,
                              alTocar: () => mostrarDialogoConexion(context),
                            ),
                          if (esEscritorio && conectada && mostrarChipsAdministrativos)
                            _ChipSelectorVista(
                              llave: const Key('btn-enlazar-dispositivo-qr'),
                              etiqueta: 'Enlazar QR',
                              icono: Icons.qr_code_2_rounded,
                              activo: false,
                              colorActivo: primario,
                              alTocar: () =>
                                  mostrarDialogoEnlazarDispositivo(context),
                            ),
                          if (!modoDemostracion)
                            _ChipSelectorVista(
                              llave: const Key('selector-cerrar-sesion'),
                              etiqueta: 'Cambiar de usuario',
                              icono: Icons.logout_rounded,
                              activo: false,
                              colorActivo: primario,
                              alTocar: ctrl.cerrarSesion,
                            ),
                        ],
                      );

                      if (esEscritorio) {
                        return ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight:
                                DimensionesDoyang.altoNavbarEscritorio - 22,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: <Widget>[
                              logoWidget,
                              Expanded(
                                child: Center(child: chipsNavegacion),
                              ),
                              Flexible(
                                flex: 0,
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 300),
                                  child: bloqueDerecha,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              logoWidget,
                              const SizedBox(width: 8),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: bloqueDerecha,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Center(child: chipsNavegacion),
                        ],
                      );
                    },
                  ),
                ),

                if (estado.avisoExito != null || estado.avisoError != null)
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      decoration: BoxDecoration(
                        color: estado.avisoError != null
                            ? ColoresDoyang.fondoHongSuave
                            : ColoresDoyang.fondoJadeSuave,
                        border: Border(
                          bottom: BorderSide(
                            color: estado.avisoError != null
                                ? ColoresDoyang.selloHong
                                    .withValues(alpha: 0.35)
                                : ColoresDoyang.jadeAprobado
                                    .withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            estado.avisoError != null
                                ? Icons.error_outline_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 18,
                            color: estado.avisoError != null
                                ? ColoresDoyang.selloHong
                                : ColoresDoyang.jadeAprobado,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              estado.avisoError ?? estado.avisoExito!,
                              style: TipografiaDoyang.celda(
                                color: estado.avisoError != null
                                    ? ColoresDoyang.selloHong
                                    : ColoresDoyang.jadeAprobado,
                                peso: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Cerrar aviso',
                            onPressed: ctrl.limpiarAvisos,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: estado.avisoError != null
                                  ? ColoresDoyang.selloHong
                                  : ColoresDoyang.jadeAprobado,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                Expanded(
                  child: _construirVistaPorRol(estado.rolActivo),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirVistaPorRol(RolUsuario rol) {
    switch (rol) {
      case RolUsuario.dueno:
      case RolUsuario.recepcion:
        return const VistaRecepcionWindows();
      case RolUsuario.tutor:
        return const VistaPadreAndroid();
      case RolUsuario.instructor:
        return const VistaInstructorAndroid();
    }
  }
}

class _ChipSelectorVista extends StatelessWidget {
  final Key llave;
  final String etiqueta;
  final IconData icono;
  final bool activo;
  final Color colorActivo;
  final VoidCallback alTocar;

  const _ChipSelectorVista({
    required this.llave,
    required this.etiqueta,
    required this.icono,
    required this.activo,
    required this.colorActivo,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: activo,
      child: Material(
        color: ColoresDoyang.transparente,
        child: InkWell(
          key: llave,
          onTap: alTocar,
          borderRadius: const BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioBoton),
          ),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: DimensionesDoyang.objetivoTactilMinimo,
              minWidth: DimensionesDoyang.objetivoTactilMinimo,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            decoration: BoxDecoration(
              color: activo
                  ? colorActivo
                  : ColoresDoyang.superficieTatami.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.all(
                Radius.circular(DimensionesDoyang.radioBoton),
              ),
              border: Border.all(
                color: activo
                    ? ColoresDoyang.superficieTatami.withValues(alpha: 0.72)
                    : ColoresDoyang.superficieTatami.withValues(alpha: 0.16),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  icono,
                  size: 16,
                  color: ColoresDoyang.superficieTatami,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.superficieTatami,
                      peso: activo ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
