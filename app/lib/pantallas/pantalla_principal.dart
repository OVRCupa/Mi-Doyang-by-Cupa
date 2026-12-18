import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../estado/controlador_sinodal.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';
import '../widgets/barra_superior_pc_doyang.dart';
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
    // Guardamos si Sinodal está abierto para mostrarlo dentro del mismo Scaffold
    // manteniendo el navbar superior.
    final sinodalAbierto =
        ref.watch(controladorSinodalProvider.select((s) => s.abierto));
    if (estado.mostrarInicio && !sinodalAbierto) {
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
          resizeToAvoidBottomInset: true,
          bottomNavigationBar: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 600 ||
                  !(mostrarChipsAdministrativos || modoDemostracion)) {
                return const SizedBox.shrink();
              }
              return SafeArea(
                top: false,
                child: BarraInferiorMovilDoyang(
                  indiceActivo: estado.rolActivo == RolUsuario.instructor
                      ? 3
                      : estado.seccionRecepcionIndex == 1
                          ? 2
                          : 1,
                  mostrarAdmin: mostrarChipsAdministrativos,
                  mostrarTatami: modoDemostracion,
                  mostrarSinodal:
                      modoDemostracion ||
                      estado.rolActivo == RolUsuario.instructor,
                  alIrAInicio: () {
                    if (sinodalAbierto) {
                      ref.read(controladorSinodalProvider.notifier).cerrar();
                    }
                    ctrl.irAInicio();
                  },
                  alIrARecepcion: () {
                    if (sinodalAbierto) {
                      ref.read(controladorSinodalProvider.notifier).cerrar();
                    }
                    ctrl.cambiarRolActivo(RolUsuario.dueno);
                    ctrl.cambiarSeccionRecepcion(0);
                  },
                  alIrAIntegrantes: () {
                    if (sinodalAbierto) {
                      ref.read(controladorSinodalProvider.notifier).cerrar();
                    }
                    ctrl.abrirRecepcionSeccion(1);
                  },
                  alIrATatami: () {
                    if (sinodalAbierto) {
                      ref.read(controladorSinodalProvider.notifier).cerrar();
                    }
                    ctrl.cambiarRolActivo(RolUsuario.instructor);
                  },
                  alIrASinodal: () =>
                      ref.read(controladorSinodalProvider.notifier).abrir(),
                ),
              );
            },
          ),
          body: SafeArea(
            bottom: false,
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
                      if (esEscritorio) {
                        final seccionPc = sinodalAbierto
                            ? 'sinodal'
                            : estado.rolActivo == RolUsuario.instructor
                                ? 'tatami'
                                : (estado.seccionRecepcionIndex == 0 ||
                                        estado.seccionRecepcionIndex == 3 ||
                                        estado.seccionRecepcionIndex == 8)
                                    ? 'recepcion'
                                    : 'general';
                        return BarraSuperiorPcDoyang(
                          colorPrimarioHex:
                              estado.motor.academia.colorPrimarioHex,
                          nombreAcademia: estado.motor.academia.nombre,
                          logoBase64Opcional:
                              estado.motor.academia.logoBase64Opcional,
                          sincronizando: estado.sincronizando,
                          conectada: conectada,
                          pendientesOutbox: pendientesOutbox,
                          seccionActiva: seccionPc,
                          mostrarTatami: modoDemostracion,
                          mostrarSinodal: modoDemostracion ||
                              estado.rolActivo == RolUsuario.instructor,
                          mostrarAdmin: mostrarChipsAdministrativos,
                          alIrAInicio: () {
                            if (sinodalAbierto) {
                              ref
                                  .read(controladorSinodalProvider.notifier)
                                  .cerrar();
                            }
                            ctrl.irAInicio();
                          },
                          alIrARecepcion: () {
                            if (sinodalAbierto) {
                              ref
                                  .read(controladorSinodalProvider.notifier)
                                  .cerrar();
                            }
                            ctrl.cambiarRolActivo(RolUsuario.dueno);
                            ctrl.cambiarSeccionRecepcion(0);
                          },
                          alIrATatami: () {
                            if (sinodalAbierto) {
                              ref
                                  .read(controladorSinodalProvider.notifier)
                                  .cerrar();
                            }
                            ctrl.cambiarRolActivo(RolUsuario.instructor);
                          },
                          alIrASinodal: () => ref
                              .read(controladorSinodalProvider.notifier)
                              .abrir(),
                          alIrAGeneral: () {
                            if (sinodalAbierto) {
                              ref
                                  .read(controladorSinodalProvider.notifier)
                                  .cerrar();
                            }
                            ctrl.cambiarRolActivo(RolUsuario.dueno);
                            ctrl.abrirRecepcionSeccion(
                              estado.seccionRecepcionIndex == 0
                                  ? 5
                                  : estado.seccionRecepcionIndex,
                            );
                          },
                          alIrAAjustes: () {
                            if (sinodalAbierto) {
                              ref
                                  .read(controladorSinodalProvider.notifier)
                                  .cerrar();
                            }
                            ctrl.abrirRecepcionSeccion(5);
                          },
                          alEnlazarOConectar: () {
                            if (conectada) {
                              mostrarDialogoEnlazarDispositivo(context);
                            } else {
                              mostrarDialogoConexion(context);
                            }
                          },
                          alCerrarSesion:
                              !modoDemostracion ? ctrl.cerrarSesion : null,
                        );
                      }
                      final logoWidget = Tooltip(
                        message: 'Volver al Dashboard de Inicio',
                        child: Material(
                          color: ColoresDoyang.transparente,
                          child: InkWell(
                            onTap: () {
                              if (sinodalAbierto) {
                                ref
                                    .read(controladorSinodalProvider.notifier)
                                    .cerrar();
                              }
                              ctrl.irAInicio();
                            },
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
                            alTocar: () {
                              if (sinodalAbierto) {
                                ref.read(controladorSinodalProvider.notifier).cerrar();
                              }
                              ctrl.irAInicio();
                            },
                          ),
                          if (mostrarChipsAdministrativos)
                          _ChipSelectorVista(
                            llave: const Key('selector-vista-recepcion'),
                            etiqueta: 'Recepción',
                            icono: Icons.point_of_sale_outlined,
                            activo: !sinodalAbierto &&
                                esOperadorAdministrativo &&
                                (estado.seccionRecepcionIndex == 0 ||
                                    estado.seccionRecepcionIndex == 3),
                            colorActivo: primario,
                            alTocar: () {
                              if (sinodalAbierto) {
                                ref.read(controladorSinodalProvider.notifier).cerrar();
                              }
                              ctrl.cambiarRolActivo(RolUsuario.dueno);
                              ctrl.cambiarSeccionRecepcion(0);
                            },
                          ),
                          if (modoDemostracion)
                          _ChipSelectorVista(
                            llave: const Key('selector-vista-instructor'),
                            etiqueta: 'Tatami',
                            icono: Icons.sports_martial_arts_outlined,
                            activo: !sinodalAbierto &&
                                estado.rolActivo == RolUsuario.instructor,
                            colorActivo: primario,
                            alTocar: () {
                              if (sinodalAbierto) {
                                ref.read(controladorSinodalProvider.notifier).cerrar();
                              }
                              ctrl.cambiarRolActivo(RolUsuario.instructor);
                            },
                          ),
                          if (modoDemostracion ||
                              estado.rolActivo == RolUsuario.instructor)
                            _ChipSelectorVista(
                              llave: const Key('selector-vista-sinodal'),
                              etiqueta: 'Sinodal',
                              icono: Icons.qr_code_scanner_rounded,
                              activo: sinodalAbierto,
                              colorActivo: primario,
                              alTocar: () => ref
                                  .read(controladorSinodalProvider.notifier)
                                  .abrir(),
                            ),
                          if (mostrarChipsAdministrativos)
                            _ChipSelectorVista(
                              llave: const Key('selector-vista-general'),
                              etiqueta: 'General',
                              icono: Icons.tune_outlined,
                              activo: !sinodalAbierto &&
                                  esOperadorAdministrativo &&
                                  estado.seccionRecepcionIndex != 0 &&
                                  estado.seccionRecepcionIndex != 3,
                              colorActivo: primario,
                              alTocar: () {
                                if (sinodalAbierto) {
                                  ref.read(controladorSinodalProvider.notifier).cerrar();
                                }
                                ctrl.cambiarRolActivo(RolUsuario.dueno);
                                ctrl.abrirRecepcionSeccion(
                                  estado.seccionRecepcionIndex == 0
                                      ? 5
                                      : estado.seccionRecepcionIndex,
                                );
                              },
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
                            alTocar: () {
                              if (sinodalAbierto) {
                                ref
                                    .read(controladorSinodalProvider.notifier)
                                    .cerrar();
                              }
                              ctrl.abrirRecepcionSeccion(5);
                            },
                          ),
                          if (!conectada && mostrarChipsAdministrativos)
                            _ChipSelectorVista(
                              llave: const Key('btn-abrir-login-servidor'),
                              etiqueta: 'Iniciar sesión',
                              icono: Icons.login_rounded,
                              activo: false,
                              colorActivo: primario,
                              alTocar: () => mostrarDialogoConexion(context),
                            ),
                          if (conectada && mostrarChipsAdministrativos)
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

                      final esMovil = constraints.maxWidth < 600;
                      if (esMovil) {
                        final tituloMovil = estado.rolActivo == RolUsuario.instructor
                            ? 'TATAMI'
                            : estado.seccionRecepcionIndex == 1
                                ? 'INTEGRANTES'
                                : estado.seccionRecepcionIndex == 5
                                    ? 'AJUSTES'
                                    : 'RECEPCIÓN';
                        return Row(
                          children: <Widget>[
                            LogoAcademia(
                              logoBase64Opcional:
                                  estado.motor.academia.logoBase64Opcional,
                              nombreAcademia: estado.motor.academia.nombre,
                              sobreOscuro: true,
                              alto: 40,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    tituloMovil,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TipografiaDoyang.tituloSeccion(
                                      color: ColoresDoyang.superficieTatami,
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
                                              ? ColoresDoyang.jadeAprobado
                                              : ColoresDoyang.ambarTatami,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          '${estado.motor.academia.nombre} · ${conectada ? (pendientesOutbox == 0 ? 'Sincronizado' : 'Cola ($pendientesOutbox)') : 'Sin servidor'}',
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
                            ),
                            if (mostrarChipsAdministrativos)
                              IconButton(
                                key: Key(
                                  conectada
                                      ? 'btn-enlazar-dispositivo-qr'
                                      : 'btn-abrir-login-servidor',
                                ),
                                constraints: const BoxConstraints(
                                  minWidth:
                                      DimensionesDoyang.objetivoTactilMinimo,
                                  minHeight:
                                      DimensionesDoyang.objetivoTactilMinimo,
                                ),
                                tooltip:
                                    conectada ? 'Enlazar QR' : 'Iniciar sesión',
                                color: ColoresDoyang.superficieTatami,
                                onPressed: () => conectada
                                    ? mostrarDialogoEnlazarDispositivo(context)
                                    : mostrarDialogoConexion(context),
                                icon: const Icon(Icons.qr_code_2_rounded),
                              ),
                            if (mostrarChipsAdministrativos)
                              IconButton(
                                key: const Key('selector-vista-ajustes'),
                                constraints: const BoxConstraints(
                                  minWidth:
                                      DimensionesDoyang.objetivoTactilMinimo,
                                  minHeight:
                                      DimensionesDoyang.objetivoTactilMinimo,
                                ),
                                tooltip: 'Ajustes',
                                color: ColoresDoyang.superficieTatami,
                                onPressed: () {
                                  if (sinodalAbierto) {
                                    ref
                                        .read(
                                          controladorSinodalProvider.notifier,
                                        )
                                        .cerrar();
                                  }
                                  ctrl.abrirRecepcionSeccion(5);
                                },
                                icon: const Icon(Icons.settings_outlined),
                              ),
                            if (!modoDemostracion)
                              IconButton(
                                key: const Key('selector-cerrar-sesion'),
                                constraints: const BoxConstraints(
                                  minWidth:
                                      DimensionesDoyang.objetivoTactilMinimo,
                                  minHeight:
                                      DimensionesDoyang.objetivoTactilMinimo,
                                ),
                                tooltip: 'Cambiar de usuario',
                                color: ColoresDoyang.superficieTatami,
                                onPressed: ctrl.cerrarSesion,
                                icon: const Icon(Icons.logout_rounded),
                              ),
                          ],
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
                  child: sinodalAbierto
                      ? const PantallaSinodal()
                      : _construirVistaPorRol(estado.rolActivo),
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

/// Barra inferior fija de 5 secciones (PDF Parte 1) para celular (< 600 px).
class BarraInferiorMovilDoyang extends StatelessWidget {
  final int indiceActivo;
  final bool mostrarAdmin;
  final bool mostrarTatami;
  final bool mostrarSinodal;
  final VoidCallback alIrAInicio;
  final VoidCallback alIrARecepcion;
  final VoidCallback alIrAIntegrantes;
  final VoidCallback alIrATatami;
  final VoidCallback alIrASinodal;

  const BarraInferiorMovilDoyang({
    super.key,
    required this.indiceActivo,
    required this.mostrarAdmin,
    required this.mostrarTatami,
    required this.mostrarSinodal,
    required this.alIrAInicio,
    required this.alIrARecepcion,
    required this.alIrAIntegrantes,
    required this.alIrATatami,
    required this.alIrASinodal,
  });

  @override
  Widget build(BuildContext context) {
    final items = <({Key key, String etiqueta, IconData icono, bool activo, VoidCallback alTocar})>[
      if (mostrarAdmin)
        (
          key: const Key('selector-vista-inicio'),
          etiqueta: 'Inicio',
          icono: Icons.home_outlined,
          activo: indiceActivo == 0,
          alTocar: alIrAInicio,
        ),
      if (mostrarAdmin)
        (
          key: const Key('selector-vista-recepcion'),
          etiqueta: 'Recepción',
          icono: Icons.point_of_sale_outlined,
          activo: indiceActivo == 1,
          alTocar: alIrARecepcion,
        ),
      if (mostrarAdmin)
        (
          key: const Key('selector-vista-integrantes'),
          etiqueta: 'Integrantes',
          icono: Icons.groups_outlined,
          activo: indiceActivo == 2,
          alTocar: alIrAIntegrantes,
        ),
      if (mostrarTatami)
        (
          key: const Key('selector-vista-instructor'),
          etiqueta: 'Tatami',
          icono: Icons.view_list_outlined,
          activo: indiceActivo == 3,
          alTocar: alIrATatami,
        ),
      if (mostrarSinodal)
        (
          key: const Key('selector-vista-sinodal'),
          etiqueta: 'Sinodal',
          icono: Icons.workspace_premium_outlined,
          activo: indiceActivo == 4,
          alTocar: alIrASinodal,
        ),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        border: Border(top: BorderSide(color: ColoresDoyang.bordePiedra)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: <Widget>[
          for (final item in items)
            Expanded(
              child: InkWell(
                key: item.key,
                onTap: item.alTocar,
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: DimensionesDoyang.objetivoTactilMinimo,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          item.icono,
                          size: 22,
                          color: item.activo
                              ? ColoresDoyang.tintaCinturonNegro
                              : ColoresDoyang.tintaGrafito,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.etiqueta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.metadato(
                            color: item.activo
                                ? ColoresDoyang.tintaCinturonNegro
                                : ColoresDoyang.tintaGrafito,
                            peso: item.activo ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
