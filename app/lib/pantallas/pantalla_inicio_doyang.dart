import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../estado/controlador_sinodal.dart';
import '../theme/belt_widget.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';
import '../widgets/asistente_nuevo_alumno.dart';
import '../widgets/barra_superior_pc_doyang.dart';
import '../widgets/calendario_doyang.dart';
import '../widgets/dialogos_servidor.dart';
import 'pantalla_principal.dart' show BarraInferiorMovilDoyang;

/// Convierte un monto escrito en pesos MXN (soportando coma decimal `"450,50"`
/// o separador de miles `"1,250.50"`) a centavos enteros seguros, rechazando
/// valores negativos, cero, texto inválido, más de 2 decimales o `Infinity`.
int? parsearMontoMxnACentavosSeguro(String crudo) {
  var limpio = crudo
      .trim()
      .replaceAll('\$', '')
      .replaceAll(RegExp(r'[mM][xX][nN]'), '')
      .replaceAll(' ', '');
  if (limpio.isEmpty) return null;

  final tieneComa = limpio.contains(',');
  final tienePunto = limpio.contains('.');
  if (tieneComa && tienePunto) {
    if (limpio.lastIndexOf(',') > limpio.lastIndexOf('.')) {
      limpio = limpio.replaceAll('.', '').replaceAll(',', '.');
    } else {
      limpio = limpio.replaceAll(',', '');
    }
  } else if (tieneComa) {
    if (RegExp(r'^\d+,\d{1,2}$').hasMatch(limpio)) {
      limpio = limpio.replaceAll(',', '.');
    } else if (RegExp(r'^\d{1,3}(,\d{3})+$').hasMatch(limpio)) {
      limpio = limpio.replaceAll(',', '');
    } else {
      return null;
    }
  }

  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(limpio)) {
    return null;
  }
  final valor = double.tryParse(limpio);
  if (valor == null || !valor.isFinite || valor <= 0 || valor > 1000000) {
    return null;
  }
  final centavos = (valor * 100).round();
  return centavos > 0 ? centavos : null;
}

/// Dashboard principal minimalista de **Mi Doyang by Cupa** (**Opción A**):
/// - **Navbar superior ampliada (`88 dp`)**: logo oficial `MI DOYANG / BY CUPA`,
///   navegación directa (*Inicio*, *Recepción y Caja*, *Integrantes*,
///   *Portal Padres*, *Tatami*), estado de sincronización y acceso a *Ajustes*
///   (donde vive toda la personalización visual y de colores).
/// - **Cabecera limpia de academia**: nombre de la academia y acción primaria
///   *Ir a Caja · Registrar cobro*.
/// - **3 métricas esenciales**:
///   1. *Cantidad de alumnos* (con total de *integrantes* incluyendo plantilla).
///   2. *Ingresos estimados* (colegiaturas por alumnos menos sueldos de plantilla).
///   3. *Ingresos obtenidos* (lo ya cobrado con barra minimalista de progreso).
/// - **2 paneles inferiores con aire generoso**: *Integrantes* (62%) y
///   *Actividad reciente y agenda* (38%).
class PantallaInicioDoyang extends ConsumerStatefulWidget {
  const PantallaInicioDoyang({super.key});

  @override
  ConsumerState<PantallaInicioDoyang> createState() =>
      _PantallaInicioDoyangState();
}

class _PantallaInicioDoyangState extends ConsumerState<PantallaInicioDoyang> {
  bool _mostrarFormularioGasto = false;
  final TextEditingController _conceptoGastoCtrl = TextEditingController();
  final TextEditingController _montoGastoCtrl = TextEditingController();
  CategoriaGasto _categoriaGasto = CategoriaGasto.nominaInstructores;
  MetodoPago _metodoGasto = MetodoPago.efectivo;
  String? _errorConceptoGasto;
  String? _errorMontoGasto;

  @override
  void dispose() {
    _conceptoGastoCtrl.dispose();
    _montoGastoCtrl.dispose();
    super.dispose();
  }

  void _guardarNuevoGasto(ControladorDoyang ctrl) {
    final concepto = _conceptoGastoCtrl.text.trim();
    final centavos = parsearMontoMxnACentavosSeguro(_montoGastoCtrl.text);

    final errConcepto = concepto.length < 3
        ? 'Escribe un concepto claro de al menos 3 caracteres.'
        : null;
    final errMonto = centavos == null
        ? 'Ingresa un monto válido en MXN (ej. 450.00 o 450,50).'
        : null;

    if (errConcepto != null || centavos == null) {
      setState(() {
        _errorConceptoGasto = errConcepto;
        _errorMontoGasto = errMonto;
      });
      return;
    }

    final ok = ctrl.registrarNuevoGasto(
      concepto: concepto,
      categoria: _categoriaGasto,
      montoCentavos: centavos,
      metodoPago: _metodoGasto,
    );
    if (ok) {
      setState(() {
        _conceptoGastoCtrl.clear();
        _montoGastoCtrl.clear();
        _errorConceptoGasto = null;
        _errorMontoGasto = null;
        _mostrarFormularioGasto = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final motor = estado.motor;
    final academia = motor.academia;
    final primario =
        ColoresDoyang.primarioAcademiaAccesible(academia.colorPrimarioHex);

    final alumnosActivos = motor.alumnosActivos;
    final dictamenesPorAlumno = <String, DictamenElegibilidad>{
      for (final al in alumnosActivos)
        al.id: motor.evaluarElegibilidadExamen(al.id),
    };

    // Priorizar integrantes con saldo pendiente o elegibles a examen
    final alumnosOrdenados = List<Alumno>.of(alumnosActivos)
      ..sort((a, b) {
        final da = dictamenesPorAlumno[a.id]!;
        final db = dictamenesPorAlumno[b.id]!;
        final pesoA = (da.adeudoCentavos > 0 ? 2 : 0) + (da.elegible ? 1 : 0);
        final pesoB = (db.adeudoCentavos > 0 ? 2 : 0) + (db.elegible ? 1 : 0);
        return pesoB.compareTo(pesoA);
      });

    final alumnosElegiblesExamen =
        dictamenesPorAlumno.values.where((d) => d.elegible).length;

    final totalIntegrantes = motor.totalIntegrantesActivos;
    final colegiaturasEstimadas = motor.colegiaturasMensualesEstimadasCentavos;
    final sueldosEstimados = motor.sueldosMensualesEstimadosCentavos;
    final ingresosEstimadosNetos = motor.ingresosEstimadosNetosCentavos;
    final ingresosObtenidos = motor.ingresosObtenidosCentavos;

    final baseProgreso = ingresosEstimadosNetos > 0
        ? ingresosEstimadosNetos
        : (colegiaturasEstimadas > 0 ? colegiaturasEstimadas : 1);
    final progresoCobranza =
        (ingresosObtenidos / baseProgreso).clamp(0.0, 1.0);

    final pendientesOutbox =
        motor.colaOutbox.where((e) => !e.sincronizado).length;
    final gastosVigentes =
        motor.gastos.where((g) => !g.cancelado).toList().reversed.toList();

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      resizeToAvoidBottomInset: true,
      bottomNavigationBar: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 600) {
            return const SizedBox.shrink();
          }
          return SafeArea(
            top: false,
            child: BarraInferiorMovilDoyang(
              indiceActivo: 0,
              mostrarAdmin: estado.rolDeSesion == null ||
                  estado.rolDeSesion == RolUsuario.dueno ||
                  estado.rolDeSesion == RolUsuario.recepcion,
              mostrarTatami: estado.rolDeSesion == null ||
                  estado.rolDeSesion == RolUsuario.instructor,
              mostrarSinodal: estado.rolDeSesion == null ||
                  estado.rolDeSesion == RolUsuario.instructor,
              alIrAInicio: () {},
              alIrARecepcion: () => ctrl.abrirRecepcionSeccion(0),
              alIrAIntegrantes: () => ctrl.abrirRecepcionSeccion(1),
              alIrATatami: () {
                ctrl.cambiarRolActivo(RolUsuario.instructor);
                ctrl.salirDeInicio();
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
            // ── Navbar superior ampliada (sin controles de color) ────────
            _NavbarMinimalistaDoyang(
              colorPrimarioHex: academia.colorPrimarioHex,
              nombreAcademia: academia.nombre,
              logoBase64Opcional: academia.logoBase64Opcional,
              pendientesOutbox: pendientesOutbox,
              sincronizando: estado.sincronizando,
              alIrACaja: () => ctrl.abrirRecepcionSeccion(0),
              alIrAIntegrantes: () => ctrl.abrirRecepcionSeccion(1),
              alIrATatami: () {
                ctrl.cambiarRolActivo(RolUsuario.instructor);
                ctrl.salirDeInicio();
              },
              alIrASinodal: () =>
                  ref.read(controladorSinodalProvider.notifier).abrir(),
              alIrAAjustes: () => ctrl.abrirRecepcionSeccion(5),
            ),

            // ── Avisos de retroalimentación accesibles ───────────────────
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
                            ? ColoresDoyang.selloHong.withValues(alpha: 0.35)
                            : ColoresDoyang.jadeAprobado.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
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

            // ── Lienzo minimalista Opción A ──────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 26,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: DimensionesDoyang.anchoMaxDashboard,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // 1. Cabecera limpia: en móvil tarjeta blanca con logo redondo 72px; en PC INICIO + fecha
                        LayoutBuilder(
                          builder: (context, cHeader) {
                            if (cHeader.maxWidth < 600) {
                              final rolLabel = estado.rolActivo == RolUsuario.dueno
                                  ? 'Dueño'
                                  : estado.rolActivo == RolUsuario.instructor
                                      ? 'Instructor'
                                      : 'Recepción';
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: ColoresDoyang.superficieTatami,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: ColoresDoyang.bordePiedra,
                                      ),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        _LogoCircularMovilInicio(
                                          logoBase64Opcional:
                                              academia.logoBase64Opcional,
                                          nombreAcademia: academia.nombre,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text(
                                                academia.nombre,
                                                key: const Key(
                                                  'titulo-dashboard-academia',
                                                ),
                                                style:
                                                    TipografiaDoyang.tituloSeccion(
                                                  color: ColoresDoyang
                                                      .tintaCinturonNegro,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                _fechaHoyLegible(),
                                                style: TipografiaDoyang.metadato(
                                                  color:
                                                      ColoresDoyang.tintaGrafito,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: ColoresDoyang
                                                      .fondoJadeSuave,
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                                child: Text(
                                                  'Sesión de $rolLabel',
                                                  style:
                                                      TipografiaDoyang.metadato(
                                                    color: ColoresDoyang
                                                        .jadeAprobado,
                                                    peso: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: FilledButton.icon(
                                          key: const Key(
                                            'btn-nuevo-alumno-inicio',
                                          ),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: ColoresDoyang
                                                .tintaCinturonNegro,
                                            minimumSize: const Size(0, 52),
                                          ),
                                          onPressed: () =>
                                              mostrarAsistenteNuevoAlumno(
                                            context,
                                          ),
                                          icon: const Icon(
                                            Icons.add_rounded,
                                            size: 18,
                                          ),
                                          label: const Text('Nuevo alumno'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          key: const Key(
                                            'inicio-entrar-recepcion',
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            backgroundColor: Colors.white,
                                            minimumSize: const Size(0, 52),
                                          ),
                                          onPressed: () =>
                                              ctrl.abrirRecepcionSeccion(0),
                                          icon: const Icon(
                                            Icons.point_of_sale_rounded,
                                            size: 18,
                                          ),
                                          label: const Text('Registrar cobro'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            }

                            return Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.end,
                              spacing: 16,
                              runSpacing: 12,
                              children: <Widget>[
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      'INICIO',
                                      style: TipografiaDoyang.granTotal(),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _fechaHoyLegible(),
                                      style: TipografiaDoyang.metadato(
                                        color: ColoresDoyang.tintaGrafito,
                                        peso: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: <Widget>[
                                    FilledButton.icon(
                                      key: const Key('btn-nuevo-alumno-inicio'),
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            ColoresDoyang.tintaCinturonNegro,
                                        minimumSize: const Size(
                                          0,
                                          DimensionesDoyang.altoBotonPrincipal,
                                        ),
                                      ),
                                      onPressed: () =>
                                          mostrarAsistenteNuevoAlumno(context),
                                      icon: const Icon(Icons.add_rounded, size: 20),
                                      label: const Text('Nuevo alumno'),
                                    ),
                                    OutlinedButton.icon(
                                      key: const Key('inicio-entrar-recepcion'),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(
                                          0,
                                          DimensionesDoyang.altoBotonPrincipal,
                                        ),
                                      ),
                                      onPressed: () =>
                                          ctrl.abrirRecepcionSeccion(0),
                                      icon: const Icon(
                                        Icons.point_of_sale_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Registrar cobro'),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),

                        const SizedBox(height: 24),

                        // 2. Las 4 métricas de Inicio PC (Boceto 5.1)
                        LayoutBuilder(
                          builder: (context, c) {
                            final mesActual = _mesActualNombre();
                            final semanasMes = estado.motor.semanasDelMes();
                            final sueldoSemanalTotal = semanasMes > 0
                                ? (sueldosEstimados ~/ semanasMes)
                                : academia.sueldoSemanalPlantillaCentavos;
                            final pagosPendientes = motor.cargos
                                .where((cg) => !cg.estaLiquidado)
                                .map((cg) => cg.alumnoId)
                                .toSet()
                                .length;
                            final quedaDelMes = ingresosObtenidos - sueldosEstimados;

                            final cardAlumnos = _TarjetaMetricaMinimalista(
                              llave: const Key('kpi-dashboard-integrantes'),
                              titulo: 'Alumnos activos',
                              valorPrincipal: '${alumnosActivos.length}',
                              subtitulo:
                                  '${academia.instructoresActivosCount} ${academia.instructoresActivosCount == 1 ? "instructor" : "instructores"} en plantilla',
                            );

                            final cardCobrado = _TarjetaMetricaMinimalista(
                              llave: const Key('kpi-dashboard-obtenidos'),
                              titulo: 'Cobrado en $mesActual',
                              valorPrincipal: formatearMxn(ingresosObtenidos),
                              colorValor: ColoresDoyang.jadeAprobado,
                              progresoOpcional: progresoCobranza,
                              destacada: true,
                              subtitulo: ingresosObtenidos == 0
                                  ? 'Aún no hay cobros este mes'
                                  : 'De ${formatearMxn(colegiaturasEstimadas)} · faltan $pagosPendientes pagos',
                            );

                            final cardSueldos = _TarjetaMetricaMinimalista(
                              llave: const Key('kpi-dashboard-sueldos'),
                              titulo: 'Sueldos de $mesActual',
                              valorPrincipal: formatearMxn(sueldosEstimados),
                              subtitulo:
                                  '$semanasMes semanas × ${formatearMxn(sueldoSemanalTotal)}',
                            );

                            final cardQueda = _TarjetaMetricaMinimalista(
                              llave: const Key('kpi-dashboard-queda'),
                              titulo: 'Queda del mes',
                              valorPrincipal: formatearMxn(quedaDelMes),
                              colorValor: quedaDelMes < 0
                                  ? ColoresDoyang.selloHong
                                  : ColoresDoyang.tintaCinturonNegro,
                              subtitulo: 'Cobrado menos sueldos',
                            );

                            if (c.maxWidth >= 920) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(child: cardAlumnos),
                                  const SizedBox(width: 14),
                                  Expanded(child: cardCobrado),
                                  const SizedBox(width: 14),
                                  Expanded(child: cardSueldos),
                                  const SizedBox(width: 14),
                                  Expanded(child: cardQueda),
                                ],
                              );
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(child: cardAlumnos),
                                    const SizedBox(width: 10),
                                    Expanded(child: cardCobrado),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                cardSueldos,
                                const SizedBox(height: 12),
                                cardQueda,
                              ],
                            );
                          },
                        ),

                        const SizedBox(height: 18),

                        LayoutBuilder(
                          builder: (context, c) => c.maxWidth >= 920
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const Expanded(
                                      child: CalendarioInicioPcDoyang(),
                                    ),
                                    const SizedBox(width: 18),
                                    SizedBox(
                                      width: 340,
                                      child: _ColumnaDerechaInicioPc(
                                        motor: motor,
                                        ctrl: ctrl,
                                        rolActivo: estado.rolActivo,
                                      ),
                                    ),
                                  ],
                                )
                              : const CalendarioResumenInicioMovil(),
                        ),

                        const SizedBox(height: 22),

                        // 3. Dos paneles inferiores limpios: Integrantes (izq.) + Actividad y agenda (der.)
                        LayoutBuilder(
                          builder: (context, c) {
                            final panelIntegrantes = _construirPanelIntegrantes(
                              alumnosOrdenados: alumnosOrdenados,
                              dictamenes: dictamenesPorAlumno,
                              totalIntegrantes: totalIntegrantes,
                              instructoresCount:
                                  academia.instructoresActivosCount,
                              ctrl: ctrl,
                              primario: primario,
                            );

                            final panelActividad =
                                _construirPanelActividadYAgenda(
                              motor: motor,
                              gastosVigentes: gastosVigentes,
                              alumnosElegiblesCount: alumnosElegiblesExamen,
                              ctrl: ctrl,
                              primario: primario,
                            );

                            if (c.maxWidth >= 920) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(flex: 16, child: panelIntegrantes),
                                  const SizedBox(width: 18),
                                  Expanded(flex: 10, child: panelActividad),
                                ],
                              );
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                panelIntegrantes,
                                const SizedBox(height: 14),
                                panelActividad,
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirPanelIntegrantes({
    required List<Alumno> alumnosOrdenados,
    required Map<String, DictamenElegibilidad> dictamenes,
    required int totalIntegrantes,
    required int instructoresCount,
    required ControladorDoyang ctrl,
    required Color primario,
  }) {
    final visibles = alumnosOrdenados.take(6).toList();

    return Container(
      key: const Key('panel-dashboard-alumnos'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioDestacado),
        ),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              Text(
                'Integrantes',
                style: TipografiaDoyang.subtituloSeccion(),
              ),
              TextButton(
                key: const Key('btn-ver-todos-integrantes'),
                onPressed: () => ctrl.abrirRecepcionSeccion(1),
                child: Text(
                  'Ver los $totalIntegrantes integrantes →',
                  style: TipografiaDoyang.celda(
                    color: primario,
                    peso: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (visibles.isEmpty && instructoresCount <= 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'Aún no hay integrantes activos registrados en la academia.',
                style: TipografiaDoyang.celda(
                  color: ColoresDoyang.tintaGrafito,
                ),
              ),
            )
          else ...<Widget>[
            for (var i = 0; i < visibles.length; i++) ...<Widget>[
              const Divider(height: 18),
              _FilaIntegranteMinimalista(
                alumno: visibles[i],
                dictamen: dictamenes[visibles[i].id]!,
                alTocar: () => ctrl.abrirRecepcionSeccion(
                  0,
                  tutorId: visibles[i].tutorId,
                  alumnoId: visibles[i].id,
                ),
              ),
            ],
            if (instructoresCount > 0) ...<Widget>[
              const Divider(height: 18),
              InkWell(
                onTap: () => ctrl.abrirRecepcionSeccion(5),
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: ColoresDoyang.fondoAzulSuave,
                              borderRadius:
                                  BorderRadius.all(Radius.circular(10)),
                            ),
                            child: Text(
                              'IN',
                              style: TipografiaDoyang.metadato(
                                color: ColoresDoyang.azulChung,
                                peso: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  instructoresCount == 1
                                      ? 'Plantilla · 1 instructor titular'
                                      : 'Plantilla · $instructoresCount instructores activos',
                                  style: TipografiaDoyang.celda(
                                    color: ColoresDoyang.tintaCinturonNegro,
                                    peso: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Sueldo mensual contemplado en ingresos estimados',
                                  style: TipografiaDoyang.metadato(),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Instructor',
                        style: TipografiaDoyang.metadato(
                          peso: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _construirPanelActividadYAgenda({
    required MotorDoyang motor,
    required List<GastoAcademia> gastosVigentes,
    required int alumnosElegiblesCount,
    required ControladorDoyang ctrl,
    required Color primario,
  }) {
    final convocatoriasAbiertas =
        motor.convocatoriasExamen.where((c) => !c.cerrada).toList();
    final torneosAbiertos = motor.torneos.where((t) => t.abierto).toList();
    final ticketsRecientes = motor.tickets.reversed.take(3).toList();
    final gastosRecientes = gastosVigentes.take(3).toList();

    return Container(
      key: const Key('panel-dashboard-ingresos'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioDestacado),
        ),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              Text(
                'Actividad reciente y agenda',
                style: TipografiaDoyang.subtituloSeccion(),
              ),
              TextButton(
                key: const Key('btn-toggle-nuevo-gasto'),
                onPressed: () {
                  setState(() {
                    _mostrarFormularioGasto = !_mostrarFormularioGasto;
                    _errorConceptoGasto = null;
                    _errorMontoGasto = null;
                  });
                },
                child: Text(
                  _mostrarFormularioGasto
                      ? 'Cerrar captura'
                      : '+ Registrar egreso',
                  style: TipografiaDoyang.celda(
                    color: primario,
                    peso: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),

          if (_mostrarFormularioGasto) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              key: const Key('panel-dashboard-gastos'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ColoresDoyang.papelDobok,
                borderRadius: const BorderRadius.all(Radius.circular(10)),
                border: Border.all(color: ColoresDoyang.bordePiedra),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    key: const Key('input-gasto-concepto'),
                    controller: _conceptoGastoCtrl,
                    onChanged: (_) {
                      if (_errorConceptoGasto != null) {
                        setState(() => _errorConceptoGasto = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Concepto (ej. Honorarios, renta, cintas)',
                      errorText: _errorConceptoGasto,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('input-gasto-monto'),
                    controller: _montoGastoCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) {
                      if (_errorMontoGasto != null) {
                        setState(() => _errorMontoGasto = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Monto en MXN (ej. 450.00)',
                      errorText: _errorMontoGasto,
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<CategoriaGasto>(
                    initialValue: _categoriaGasto,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Categoría',
                    ),
                    items: <DropdownMenuItem<CategoriaGasto>>[
                      for (final cat in CategoriaGasto.values)
                        DropdownMenuItem<CategoriaGasto>(
                          value: cat,
                          child: Text(
                            cat.etiqueta,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (valor) {
                      if (valor != null) {
                        setState(() => _categoriaGasto = valor);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final m in MetodoPago.values)
                            ChoiceChip(
                              label: Text(EtiquetasDominioDoyang.metodoPago(m)),
                              selected: _metodoGasto == m,
                              onSelected: (_) =>
                                  setState(() => _metodoGasto = m),
                            ),
                        ],
                      ),
                      FilledButton(
                        key: const Key('btn-guardar-gasto'),
                        onPressed: () => _guardarNuevoGasto(ctrl),
                        child: const Text('Guardar gasto'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 6),

          // Eventos próximos (Exámenes y Torneos)
          Column(
            key: const Key('panel-dashboard-eventos'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final conv in convocatoriasAbiertas) ...<Widget>[
                const Divider(height: 18),
                InkWell(
                  onTap: () => ctrl.abrirRecepcionSeccion(2),
                  borderRadius: const BorderRadius.all(Radius.circular(8)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                conv.titulo,
                                style: TipografiaDoyang.celda(
                                  color: ColoresDoyang.tintaCinturonNegro,
                                  peso: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${fechaLegible(conv.fechaIso)} · $alumnosElegiblesCount integrantes elegibles',
                                style: TipografiaDoyang.metadato(),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: const BoxDecoration(
                            color: ColoresDoyang.fondoAzulSuave,
                            borderRadius: BorderRadius.all(
                              Radius.circular(DimensionesDoyang.radioPastilla),
                            ),
                          ),
                          child: Text(
                            'Examen',
                            style: TipografiaDoyang.metadato(
                              color: primario,
                              peso: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              for (final torneo in torneosAbiertos) ...<Widget>[
                const Divider(height: 18),
                InkWell(
                  onTap: () => ctrl.abrirRecepcionSeccion(4),
                  borderRadius: const BorderRadius.all(Radius.circular(8)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                torneo.nombre,
                                style: TipografiaDoyang.celda(
                                  color: ColoresDoyang.tintaCinturonNegro,
                                  peso: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${fechaLegible(torneo.fechaEventoIso)} · Cierre ${fechaLegible(torneo.fechaLimiteInscripcionIso)}',
                                style: TipografiaDoyang.metadato(),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: const BoxDecoration(
                            color: ColoresDoyang.fondoHongSuave,
                            borderRadius: BorderRadius.all(
                              Radius.circular(DimensionesDoyang.radioPastilla),
                            ),
                          ),
                          child: Text(
                            'Torneo',
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.selloHong,
                              peso: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),

          // Últimos cobros obtenidos
          for (final t in ticketsRecientes) ...<Widget>[
            const Divider(height: 18),
            InkWell(
              onTap: () => ctrl.abrirRecepcionSeccion(0, ticketId: t.id),
              borderRadius: const BorderRadius.all(Radius.circular(8)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${t.folio} · ${t.lineas.isNotEmpty ? t.lineas.first.concepto : "Cobro"}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TipografiaDoyang.celda(
                              color: ColoresDoyang.tintaCinturonNegro,
                              peso: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${EtiquetasDominioDoyang.metodoPago(t.metodoPago)} · ${fechaLegible(t.emitidoEnIso)}',
                            style: TipografiaDoyang.metadato(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      t.cancelado
                          ? 'Cancelado'
                          : '+${formatearMxn(t.totalPagadoCentavos)}',
                      style: TipografiaDoyang.celda(
                        color: t.cancelado
                            ? ColoresDoyang.selloHong
                            : ColoresDoyang.jadeAprobado,
                        peso: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Egresos recientes con opción discreta de reverso
          for (final g in gastosRecientes) ...<Widget>[
            const Divider(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        g.concepto,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.celda(peso: FontWeight.w600),
                      ),
                      Text(
                        '${g.categoria.etiqueta} · ${fechaLegible(g.fechaIso)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.metadato(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '-${formatearMxn(g.montoCentavos)}',
                      style: TipografiaDoyang.celda(
                        color: ColoresDoyang.selloHong,
                        peso: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: Key('btn-cancelar-gasto-${g.id}'),
                  tooltip: 'Cancelar egreso ${g.concepto}',
                  onPressed: () =>
                      ctrl.cancelarGastoOperativo(gastoId: g.id),
                  icon: const Icon(
                    Icons.undo_rounded,
                    size: 17,
                    color: ColoresDoyang.tintaGrafito,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Navbar superior ampliada (`88 dp` en escritorio) sin controles de
/// personalización visual (todos trasladados a Ajustes).
class _NavbarMinimalistaDoyang extends StatelessWidget {
  final String colorPrimarioHex;
  final String nombreAcademia;
  final String? logoBase64Opcional;
  final int pendientesOutbox;
  final bool sincronizando;
  final VoidCallback alIrACaja;
  final VoidCallback alIrAIntegrantes;
  final VoidCallback alIrATatami;
  final VoidCallback alIrASinodal;
  final VoidCallback alIrAAjustes;

  const _NavbarMinimalistaDoyang({
    required this.colorPrimarioHex,
    required this.nombreAcademia,
    this.logoBase64Opcional,
    required this.pendientesOutbox,
    required this.sincronizando,
    required this.alIrACaja,
    required this.alIrAIntegrantes,
    required this.alIrATatami,
    required this.alIrASinodal,
    required this.alIrAAjustes,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, outerConstraints) {
        if (outerConstraints.maxWidth >= 980) {
          final conectada = ProviderScope.containerOf(context)
              .read(conexionServidorProvider)
              .estaConfigurado;
          return BarraSuperiorPcDoyang(
            colorPrimarioHex: colorPrimarioHex,
            nombreAcademia: nombreAcademia,
            logoBase64Opcional: logoBase64Opcional,
            sincronizando: sincronizando,
            conectada: conectada,
            pendientesOutbox: pendientesOutbox,
            seccionActiva: 'inicio',
            alIrAInicio: () {},
            alIrARecepcion: alIrACaja,
            alIrATatami: alIrATatami,
            alIrASinodal: alIrASinodal,
            alIrAGeneral: alIrAIntegrantes,
            alIrAAjustes: alIrAAjustes,
            alEnlazarOConectar: () {
              if (conectada) {
                mostrarDialogoEnlazarDispositivo(context);
              } else {
                mostrarDialogoConexion(context);
              }
            },
          );
        }
        return Container(
          decoration: BoxDecoration(
            gradient: ColoresDoyang.gradienteEncabezado(colorPrimarioHex),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
          final enlacesCentro = Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: <Widget>[
              const _ItemNavbarMinimal(
                etiqueta: 'Inicio',
                activo: true,
              ),
              _ItemNavbarMinimal(
                llave: const Key('nav-inicio-caja'),
                etiqueta: 'Recepción',
                alTocar: alIrACaja,
              ),
              _ItemNavbarMinimal(
                llave: const Key('inicio-entrar-instructor'),
                etiqueta: 'Tatami',
                alTocar: alIrATatami,
              ),
              _ItemNavbarMinimal(
                llave: const Key('inicio-entrar-sinodal'),
                etiqueta: 'Sinodal',
                alTocar: alIrASinodal,
              ),
              _ItemNavbarMinimal(
                llave: const Key('nav-inicio-general'),
                etiqueta: 'General',
                alTocar: alIrAIntegrantes,
              ),
            ],
          );

          final bloqueDerecha = Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.end,
            children: <Widget>[
              if (sincronizando || pendientesOutbox > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: pendientesOutbox == 0
                          ? ColoresDoyang.fondoJadeSuave
                          : ColoresDoyang.fondoAmbarSuave,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    sincronizando
                        ? 'Sincronizando'
                        : pendientesOutbox == 0
                            ? 'Sincronizado'
                            : 'Cola ($pendientesOutbox)',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.papelDobok,
                      peso: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                key: const Key('inicio-sesion-o-qr'),
                style: OutlinedButton.styleFrom(
                  backgroundColor:
                      ColoresDoyang.superficieTatami.withValues(alpha: 0.14),
                  foregroundColor: ColoresDoyang.superficieTatami,
                  side: BorderSide(
                    color: ColoresDoyang.superficieTatami.withValues(alpha: 0.35),
                  ),
                ),
                onPressed: () {
                  final conectada = ProviderScope.containerOf(context)
                      .read(conexionServidorProvider)
                      .estaConfigurado;
                  if (conectada) {
                    mostrarDialogoEnlazarDispositivo(context);
                  } else {
                    mostrarDialogoConexion(context);
                  }
                },
                icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                label: Text(
                  ProviderScope.containerOf(context)
                          .read(conexionServidorProvider)
                          .estaConfigurado
                      ? 'Enlazar QR'
                      : 'Iniciar sesión',
                ),
              ),
              Semantics(
                button: true,
                label: 'Abrir ajustes de academia',
                child: Material(
                  color: ColoresDoyang.transparente,
                  child: InkWell(
                    key: const Key('nav-inicio-ajustes'),
                    onTap: alIrAAjustes,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(DimensionesDoyang.radioBoton),
                    ),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: DimensionesDoyang.objetivoTactilMinimo,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: ColoresDoyang.superficieTatami
                            .withValues(alpha: 0.09),
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioBoton),
                        ),
                        border: Border.all(
                          color: ColoresDoyang.superficieTatami
                              .withValues(alpha: 0.22),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.settings_outlined,
                            size: 17,
                            color: ColoresDoyang.superficieTatami,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'Ajustes',
                            style: TipografiaDoyang.celda(
                              color: ColoresDoyang.superficieTatami,
                              peso: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );

          if (constraints.maxWidth < 600) {
            final conectada = ProviderScope.containerOf(context)
                .read(conexionServidorProvider)
                .estaConfigurado;
            return Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'MI DOYANG by Cupa',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TipografiaDoyang.etiqueta(
                      color: ColoresDoyang.superficieTatami,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('inicio-sesion-o-qr'),
                  constraints: const BoxConstraints(
                    minWidth: DimensionesDoyang.objetivoTactilMinimo,
                    minHeight: DimensionesDoyang.objetivoTactilMinimo,
                  ),
                  color: ColoresDoyang.superficieTatami,
                  tooltip: conectada ? 'Enlazar QR' : 'Iniciar sesión',
                  onPressed: () {
                    if (conectada) {
                      mostrarDialogoEnlazarDispositivo(context);
                    } else {
                      mostrarDialogoConexion(context);
                    }
                  },
                  icon: const Icon(Icons.qr_code_2_rounded),
                ),
                IconButton(
                  key: const Key('nav-inicio-ajustes'),
                  constraints: const BoxConstraints(
                    minWidth: DimensionesDoyang.objetivoTactilMinimo,
                    minHeight: DimensionesDoyang.objetivoTactilMinimo,
                  ),
                  color: ColoresDoyang.superficieTatami,
                  tooltip: 'Ajustes',
                  onPressed: alIrAAjustes,
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            );
          }

          if (constraints.maxWidth >= 980) {
            return ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: DimensionesDoyang.altoNavbarEscritorio - 24,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  _MarcaCuadradaNavbar(
                    logoBase64Opcional: logoBase64Opcional,
                    nombreAcademia: nombreAcademia,
                  ),
                  Expanded(
                    child: Center(child: enlacesCentro),
                  ),
                  bloqueDerecha,
                ],
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  LogoAcademia(
                    logoBase64Opcional: logoBase64Opcional,
                    nombreAcademia: nombreAcademia,
                    sobreOscuro: true,
                    alto: 38,
                  ),
                  bloqueDerecha,
                ],
              ),
              const SizedBox(height: 10),
              enlacesCentro,
            ],
          );
        },
      ),
    );
      },
    );
  }
}

class _ItemNavbarMinimal extends StatelessWidget {
  final Key? llave;
  final String etiqueta;
  final bool activo;
  final VoidCallback? alTocar;

  const _ItemNavbarMinimal({
    this.llave,
    required this.etiqueta,
    this.activo = false,
    this.alTocar,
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
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: activo
                  ? ColoresDoyang.superficieTatami.withValues(alpha: 0.16)
                  : ColoresDoyang.transparente,
              borderRadius: const BorderRadius.all(
                Radius.circular(DimensionesDoyang.radioBoton),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: Text(
                    etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TipografiaDoyang.celda(
                      color: activo
                          ? ColoresDoyang.superficieTatami
                          : ColoresDoyang.papelDobok,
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

/// Tarjeta limpia para las 3 métricas protagonistas del Boceto A.
class _TarjetaMetricaMinimalista extends StatelessWidget {
  final Key llave;
  final String titulo;
  final String valorPrincipal;
  final Color colorValor;
  final double? progresoOpcional;
  final String subtitulo;
  final bool destacada;

  const _TarjetaMetricaMinimalista({
    required this.llave,
    required this.titulo,
    required this.valorPrincipal,
    this.colorValor = ColoresDoyang.tintaCinturonNegro,
    this.progresoOpcional,
    required this.subtitulo,
    this.destacada = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: llave,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioDestacado),
        ),
        border: Border.all(
          color: destacada
              ? ColoresDoyang.bordeFuerte
              : ColoresDoyang.bordePiedra,
        ),
        boxShadow: destacada
            ? const <BoxShadow>[
                BoxShadow(
                  color: ColoresDoyang.sombraSuave,
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              Text(
                titulo,
                style: TipografiaDoyang.celda(
                  color: ColoresDoyang.tintaGrafito,
                  peso: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valorPrincipal,
              style: TipografiaDoyang.granTotal(color: colorValor),
            ),
          ),
          if (progresoOpcional != null) ...<Widget>[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(99)),
              child: LinearProgressIndicator(
                value: progresoOpcional,
                minHeight: 6,
                backgroundColor: ColoresDoyang.esqueletoCarga,
                color: ColoresDoyang.jadeAprobado,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            subtitulo,
            style: TipografiaDoyang.metadato(),
          ),
        ],
      ),
    );
  }
}

class _FilaIntegranteMinimalista extends StatelessWidget {
  final Alumno alumno;
  final DictamenElegibilidad dictamen;
  final VoidCallback alTocar;

  const _FilaIntegranteMinimalista({
    required this.alumno,
    required this.dictamen,
    required this.alTocar,
  });

  String _iniciales(Alumno a) {
    final n = a.nombre.trim();
    final ap = a.apellidos.trim();
    final i1 = n.isNotEmpty ? n[0].toUpperCase() : '';
    final i2 = ap.isNotEmpty ? ap[0].toUpperCase() : '';
    return '$i1$i2';
  }

  @override
  Widget build(BuildContext context) {
    final alDia = dictamen.adeudoCentavos == 0;

    return InkWell(
      onTap: alTocar,
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: ColoresDoyang.superficieAlterna,
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                  ),
                  child: Text(
                    _iniciales(alumno),
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.tintaCinturonNegro,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        alumno.nombreCompleto,
                        style: TipografiaDoyang.celda(
                          color: ColoresDoyang.tintaCinturonNegro,
                          peso: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Alumno · ${alumno.horarioGrupo} · ${dictamen.asistenciasActuales}/${dictamen.asistenciasRequeridas} asistencias${dictamen.elegible ? " · Listo examen" : ""}',
                        style: TipografiaDoyang.metadato(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                BeltWidget(
                  grado: dictamen.gradoActual,
                  minimalista: true,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: alDia
                            ? ColoresDoyang.jadeAprobado
                            : ColoresDoyang.selloHong,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        alDia
                            ? 'Al corriente'
                            : 'Pendiente ${formatearMxn(dictamen.adeudoCentavos)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.metadato(
                          color: alDia
                              ? ColoresDoyang.jadeAprobado
                              : ColoresDoyang.selloHong,
                          peso: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _mesActualNombre() {
  const meses = <String>[
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  return meses[relojDoyang().toLocal().month - 1];
}

String _fechaHoyLegible() {
  const dias = <String>[
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  final hoy = relojDoyang().toLocal();
  return '${dias[hoy.weekday - 1]} ${hoy.day} de ${_mesActualNombre()}';
}

class _MarcaCuadradaNavbar extends StatelessWidget {
  final String? logoBase64Opcional;
  final String nombreAcademia;

  const _MarcaCuadradaNavbar({
    this.logoBase64Opcional,
    required this.nombreAcademia,
  });

  @override
  Widget build(BuildContext context) {
    Widget cuadroLogo;
    if (logoBase64Opcional != null && logoBase64Opcional!.isNotEmpty) {
      cuadroLogo = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          base64Decode(logoBase64Opcional!),
          width: 44,
          height: 44,
          fit: BoxFit.cover,
        ),
      );
    } else {
      cuadroLogo = Container(
        width: 44,
        height: 44,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const LogoMiDoyang(
          compacto: true,
          sobreOscuro: true,
          altoPersonalizado: 36,
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        cuadroLogo,
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                nombreAcademia,
                key: const Key('titulo-dashboard-academia'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TipografiaDoyang.etiqueta(
                  color: ColoresDoyang.superficieTatami,
                ),
              ),
            ),
            Text(
              'Mi Doyang by Cupa',
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.superficieTatami.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _LogoCircularMovilInicio extends StatelessWidget {
  final String? logoBase64Opcional;
  final String nombreAcademia;

  const _LogoCircularMovilInicio({
    this.logoBase64Opcional,
    required this.nombreAcademia,
  });

  @override
  Widget build(BuildContext context) {
    if (logoBase64Opcional != null && logoBase64Opcional!.isNotEmpty) {
      return ClipOval(
        child: Image.memory(
          base64Decode(logoBase64Opcional!),
          width: 72,
          height: 72,
          fit: BoxFit.cover,
        ),
      );
    }
    final iniciales = nombreAcademia
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    return Container(
      width: 72,
      height: 72,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: ColoresDoyang.fondoAzulSuave,
        shape: BoxShape.circle,
      ),
      child: Text(
        iniciales.isEmpty ? 'MD' : iniciales,
        style: TipografiaDoyang.tituloSeccion(
          color: ColoresDoyang.tintaCinturonNegro,
        ),
      ),
    );
  }
}

class _ColumnaDerechaInicioPc extends StatelessWidget {
  final MotorDoyang motor;
  final ControladorDoyang ctrl;
  final RolUsuario rolActivo;

  const _ColumnaDerechaInicioPc({
    required this.motor,
    required this.ctrl,
    required this.rolActivo,
  });

  @override
  Widget build(BuildContext context) {
    final hoy = relojDoyang().toLocal();
    final hoyStr = hoyIso();
    final gruposHoy = motor.gruposAcademia
        .where((g) => g.activo && g.horarioPorDia.containsKey(hoy.weekday))
        .toList();
    final proximos = motor
        .eventosVisiblesPara(
          rolActor: rolActivo,
          usuarioId: rolActivo == RolUsuario.dueno ? 'dueno-1' : 'inst-1',
        )
        .where((e) => e.fechaFinIso.compareTo(hoyStr) >= 0)
        .take(3)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FilledButton.icon(
          key: const Key('btn-pc-nuevo-evento-col'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
          onPressed: () => mostrarModalNuevoEvento(context),
          icon: const Icon(Icons.event_available_outlined, size: 18),
          label: const Text('Nuevo evento'),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ColoresDoyang.superficieTatami,
            borderRadius: BorderRadius.circular(DimensionesDoyang.radioContenedor),
            border: Border.all(color: ColoresDoyang.bordePiedra),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'CLASE DE HOY',
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.tintaGrafito,
                  peso: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (gruposHoy.isEmpty)
                Text(
                  'Hoy no hay clase programada.',
                  style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
                )
              else
                for (final g in gruposHoy.take(2)) ...<Widget>[
                  Text(
                    g.nombre,
                    style: TipografiaDoyang.etiqueta(
                      color: ColoresDoyang.tintaCinturonNegro,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${g.horarioPorDia[hoy.weekday]!.rangoLegible} · ${g.alumnosIds.length} alumnos',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              if (gruposHoy.isNotEmpty &&
                  (ProviderScope.containerOf(context)
                              .read(controladorDoyangProvider)
                              .rolDeSesion ==
                          null ||
                      ProviderScope.containerOf(context)
                              .read(controladorDoyangProvider)
                              .rolDeSesion ==
                          RolUsuario.instructor))
                FilledButton.tonalIcon(
                  key: const Key('btn-pasar-lista-hoy'),
                  onPressed: () {
                    ctrl.cambiarRolActivo(RolUsuario.instructor);
                    ctrl.salirDeInicio();
                  },
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Pasar lista'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: ColoresDoyang.superficieTatami,
            borderRadius: BorderRadius.circular(DimensionesDoyang.radioContenedor),
            border: Border.all(color: ColoresDoyang.bordePiedra),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'PRÓXIMOS EVENTOS',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                        peso: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => abrirPantallaCalendario(context),
                    child: const Text('Ver todos'),
                  ),
                ],
              ),
              if (proximos.isEmpty)
                Text(
                  'Sin eventos próximos.',
                  style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
                )
              else
                for (final ev in proximos)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: ColoresDoyang.azulChung,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                ev.titulo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TipografiaDoyang.celda(
                                  peso: FontWeight.w600,
                                ),
                              ),
                              Text(
                                fechaLegible(ev.fechaInicioIso),
                                style: TipografiaDoyang.metadato(
                                  color: ColoresDoyang.tintaGrafito,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
