import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/belt_widget.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';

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

/// Dashboard ejecutivo de Inicio de **Mi Doyang by Cupa**.
///
/// Rediseñado bajo el concepto *"Mesa de mando del Sabonim"* (`ui-ux-pro-max`
/// + `frontend-design`):
/// - **Encabezado institucional:** Logo `MI DOYANG / BY CUPA` a la izquierda,
///   academia centrada sin desborde (`BUG-017`) y selector discreto de color.
/// - **Módulos principales:** 3 accesos rápidos jerarquizados.
/// - **Banda ejecutiva:** 1 tarjeta protagonista oscura (*Balance neto en caja*)
///   acompañada de 3 indicadores limpios (*Ingresos*, *Gastos*, *Padrón*).
/// - **Cuadrícula operativa:** Alumnos minimalistas priorizados por acción,
///   ingresos recientes, gastos con validación en línea y cancelación auditable
///   (`BUG-007`), y agenda de exámenes y torneos.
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
  CategoriaGasto _categoriaGasto = CategoriaGasto.equipoYMaterial;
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

    // Ordenar mostrando primero alumnos con adeudo o listos para examen
    final alumnosOrdenados = List<Alumno>.of(alumnosActivos)
      ..sort((a, b) {
        final da = dictamenesPorAlumno[a.id]!;
        final db = dictamenesPorAlumno[b.id]!;
        final pesoA = (da.adeudoCentavos > 0 ? 2 : 0) + (da.elegible ? 1 : 0);
        final pesoB = (db.adeudoCentavos > 0 ? 2 : 0) + (db.elegible ? 1 : 0);
        return pesoB.compareTo(pesoA);
      });

    final alumnosConAdeudo = dictamenesPorAlumno.values
        .where((d) => d.adeudoCentavos > 0)
        .length;
    final alumnosAlCorriente = alumnosActivos.length - alumnosConAdeudo;
    final alumnosElegiblesExamen =
        dictamenesPorAlumno.values.where((d) => d.elegible).length;

    final corte = motor.calcularCorteCaja();
    final porCobrarCentavos = motor.saldoPorCobrarTotalCentavos;
    final gastosVigentes =
        motor.gastos.where((g) => !g.cancelado).toList().reversed.toList();
    final totalGastosCentavos = motor.totalGastosVigentesCentavos;
    final balanceNetoCentavos = motor.balanceNetoCentavos;
    final pendientesOutbox =
        motor.colaOutbox.where((e) => !e.sincronizado).length;
    final cargosPendientesCount = motor.cargos
        .where(
          (c) =>
              (c.estado == EstadoCargo.pendiente ||
                  c.estado == EstadoCargo.abonadoParcial) &&
              c.saldoCentavos > 0,
        )
        .length;

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // ── Encabezado institucional: Logo izq. + Academia centrada ──
            _EncabezadoDashboardDoyang(
              nombreAcademia: academia.nombre,
              lemaAcademia: academia.lema,
              colorPrimarioHex: academia.colorPrimarioHex,
              pendientesOutbox: pendientesOutbox,
              alCambiarColorRapido: ctrl.actualizarColorPrimarioRapido,
              alAbrirAjustes: () => ctrl.abrirRecepcionSeccion(5),
            ),

            // ── Avisos de retroalimentación inmediata accesibles ─────────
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
                    horizontal: 14,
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

            // ── Cuerpo desplazable del Dashboard ─────────────────────────
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  // 1. Módulos principales compactos (3 accesos rápidos)
                  Text(
                    'Módulos principales',
                    style: TipografiaDoyang.etiqueta(
                      color: ColoresDoyang.tintaCinturonNegro,
                      peso: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, c) {
                      final modulos = <Widget>[
                        _ModuloCompactoAcceso(
                          llave: const Key('inicio-entrar-recepcion'),
                          icono: Icons.point_of_sale_rounded,
                          colorAcento: primario,
                          destacado: true,
                          titulo: 'Recepción y Caja',
                          subtitulo:
                              '$cargosPendientesCount cargo(s) por cobrar · Alumnos y corte',
                          alTocar: () {
                            ctrl.cambiarRolActivo(RolUsuario.dueno);
                            ctrl.salirDeInicio();
                          },
                        ),
                        _ModuloCompactoAcceso(
                          llave: const Key('inicio-entrar-padres'),
                          icono: Icons.family_restroom_rounded,
                          colorAcento: ColoresDoyang.jadeAprobado,
                          titulo: 'Portal de Padres',
                          subtitulo:
                              '${motor.tutores.where((t) => !t.bloqueadoArco).length} familias · Cintas Kup y pase QR',
                          alTocar: () {
                            ctrl.cambiarRolActivo(RolUsuario.tutor);
                            ctrl.salirDeInicio();
                          },
                        ),
                        _ModuloCompactoAcceso(
                          llave: const Key('inicio-entrar-instructor'),
                          icono: Icons.sports_martial_arts_rounded,
                          colorAcento: ColoresDoyang.selloHong,
                          titulo: 'Instructor en Tatami',
                          subtitulo:
                              '${alumnosActivos.length} activos · Asistencia y examen',
                          alTocar: () {
                            ctrl.cambiarRolActivo(RolUsuario.instructor);
                            ctrl.salirDeInicio();
                          },
                        ),
                      ];
                      if (c.maxWidth >= 900) {
                        return Row(
                          children: <Widget>[
                            Expanded(child: modulos[0]),
                            const SizedBox(width: 10),
                            Expanded(child: modulos[1]),
                            const SizedBox(width: 10),
                            Expanded(child: modulos[2]),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          modulos[0],
                          const SizedBox(height: 8),
                          modulos[1],
                          const SizedBox(height: 8),
                          modulos[2],
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 16),

                  // 2. Banda Ejecutiva Jerarquizada (1 protagonista oscuro + 3 métricas limpias)
                  LayoutBuilder(
                    builder: (context, c) {
                      final tarjetaProtagonista = _TarjetaBalanceProtagonista(
                        balanceNetoCentavos: balanceNetoCentavos,
                        colorPrimarioHex: academia.colorPrimarioHex,
                      );
                      final kpisSoporte = <Widget>[
                        _TarjetaKpiSoporte(
                          etiqueta: 'Ingresos cobrados',
                          valorPrincipal:
                              formatearMxn(corte.totalCobradoCentavos),
                          detalle:
                              'Por cobrar: ${formatearMxn(porCobrarCentavos)} (${corte.ticketsVigentesCount} recibo(s))',
                          colorIndicador: ColoresDoyang.jadeAprobado,
                        ),
                        _TarjetaKpiSoporte(
                          etiqueta: 'Gastos operativos',
                          valorPrincipal: formatearMxn(totalGastosCentavos),
                          detalle:
                              '${gastosVigentes.length} egreso(s) vigente(s) en dojang',
                          colorIndicador: ColoresDoyang.selloHong,
                        ),
                        _TarjetaKpiSoporte(
                          etiqueta: 'Padrón en academia',
                          valorPrincipal: '${alumnosActivos.length} alumnos',
                          detalle:
                              '$alumnosAlCorriente al día · $alumnosConAdeudo adeudo · $alumnosElegiblesExamen examen',
                          colorIndicador: primario,
                        ),
                      ];

                      if (c.maxWidth >= 980) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(flex: 12, child: tarjetaProtagonista),
                            const SizedBox(width: 10),
                            Expanded(flex: 10, child: kpisSoporte[0]),
                            const SizedBox(width: 10),
                            Expanded(flex: 10, child: kpisSoporte[1]),
                            const SizedBox(width: 10),
                            Expanded(flex: 10, child: kpisSoporte[2]),
                          ],
                        );
                      }
                      if (c.maxWidth >= 600) {
                        return Column(
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(child: tarjetaProtagonista),
                                const SizedBox(width: 10),
                                Expanded(child: kpisSoporte[0]),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: <Widget>[
                                Expanded(child: kpisSoporte[1]),
                                const SizedBox(width: 10),
                                Expanded(child: kpisSoporte[2]),
                              ],
                            ),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          tarjetaProtagonista,
                          const SizedBox(height: 8),
                          kpisSoporte[0],
                          const SizedBox(height: 8),
                          kpisSoporte[1],
                          const SizedBox(height: 8),
                          kpisSoporte[2],
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 16),

                  // 3. Cuadrícula principal del Dashboard (4 paneles operativos)
                  LayoutBuilder(
                    builder: (context, c) {
                      final panelAlumnos = _construirPanelAlumnos(
                        alumnosOrdenados: alumnosOrdenados,
                        dictamenes: dictamenesPorAlumno,
                        ctrl: ctrl,
                      );
                      final panelIngresos = _construirPanelIngresos(
                        corte: corte,
                        porCobrarCentavos: porCobrarCentavos,
                        tickets: motor.tickets.reversed.toList(),
                        ctrl: ctrl,
                      );
                      final panelGastos = _construirPanelGastos(
                        gastosVigentes: gastosVigentes,
                        totalGastosCentavos: totalGastosCentavos,
                        ctrl: ctrl,
                      );
                      final panelEventos = _construirPanelEventosProximos(
                        motor: motor,
                        alumnosElegiblesCount: alumnosElegiblesExamen,
                        ctrl: ctrl,
                      );

                      if (c.maxWidth >= 980) {
                        return Column(
                          children: <Widget>[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Expanded(flex: 11, child: panelAlumnos),
                                const SizedBox(width: 14),
                                Expanded(flex: 9, child: panelIngresos),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Expanded(flex: 11, child: panelGastos),
                                const SizedBox(width: 14),
                                Expanded(flex: 9, child: panelEventos),
                              ],
                            ),
                          ],
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          panelAlumnos,
                          const SizedBox(height: 12),
                          panelIngresos,
                          const SizedBox(height: 12),
                          panelGastos,
                          const SizedBox(height: 12),
                          panelEventos,
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirPanelAlumnos({
    required List<Alumno> alumnosOrdenados,
    required Map<String, DictamenElegibilidad> dictamenes,
    required ControladorDoyang ctrl,
  }) {
    final visibles = alumnosOrdenados.take(6).toList();

    return Container(
      key: const Key('panel-dashboard-alumnos'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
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
            runSpacing: 8,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Alumnos en la academia',
                    style: TipografiaDoyang.subtituloSeccion(),
                  ),
                  Text(
                    'Grado Kup/Poom/Dan, asistencias y estatus de cuenta',
                    style: TipografiaDoyang.metadato(),
                  ),
                ],
              ),
              OutlinedButton(
                onPressed: () => ctrl.abrirRecepcionSeccion(1),
                child: Text(
                  alumnosOrdenados.length > 6
                      ? 'Ver los ${alumnosOrdenados.length}'
                      : 'Ver padrón',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (visibles.isEmpty)
            Text(
              'Aún no hay alumnos activos registrados.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else
            for (var i = 0; i < visibles.length; i++) ...<Widget>[
              if (i > 0) const Divider(height: 14),
              _FilaAlumnoDashboard(
                alumno: visibles[i],
                dictamen: dictamenes[visibles[i].id]!,
                alTocar: () => ctrl.abrirRecepcionSeccion(
                  0,
                  tutorId: visibles[i].tutorId,
                  alumnoId: visibles[i].id,
                ),
              ),
            ],
        ],
      ),
    );
  }

  Widget _construirPanelIngresos({
    required ResumenCorteCaja corte,
    required int porCobrarCentavos,
    required List<TicketPago> tickets,
    required ControladorDoyang ctrl,
  }) {
    final recientes = tickets.take(6).toList();

    return Container(
      key: const Key('panel-dashboard-ingresos'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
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
            runSpacing: 8,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Historial de ingresos',
                    style: TipografiaDoyang.subtituloSeccion(),
                  ),
                  Text(
                    'Recibos verificables con QR y corte por vía de pago',
                    style: TipografiaDoyang.metadato(),
                  ),
                ],
              ),
              FilledButton(
                onPressed: () => ctrl.abrirRecepcionSeccion(0),
                child: const Text('Ir a Caja'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              _EtiquetaMontoResumen(
                etiqueta: 'Efectivo',
                valor: formatearMxn(corte.totalEfectivoCentavos),
                fondo: ColoresDoyang.fondoJadeSuave,
                colorTexto: ColoresDoyang.jadeAprobado,
              ),
              _EtiquetaMontoResumen(
                etiqueta: 'SPEI',
                valor: formatearMxn(corte.totalTransferenciaCentavos),
                fondo: ColoresDoyang.fondoAzulSuave,
                colorTexto: ColoresDoyang.azulChung,
              ),
              _EtiquetaMontoResumen(
                etiqueta: 'Por cobrar',
                valor: formatearMxn(porCobrarCentavos),
                fondo: ColoresDoyang.fondoAmbarSuave,
                colorTexto: ColoresDoyang.ambarTatami,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (recientes.isEmpty)
            Text(
              'Sin tickets emitidos todavía.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else
            for (var i = 0; i < recientes.length; i++) ...<Widget>[
              if (i > 0) const Divider(height: 14),
              InkWell(
                onTap: () => ctrl.abrirRecepcionSeccion(
                  0,
                  ticketId: recientes[i].id,
                ),
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              recientes[i].folio,
                              style: TipografiaDoyang.ticketMonoespaciado(
                                peso: FontWeight.w700,
                                compacto: true,
                              ),
                            ),
                            Text(
                              recientes[i].lineas.isNotEmpty
                                  ? recientes[i].lineas.first.concepto
                                  : 'Cobro en recepción',
                              style: TipografiaDoyang.celda(),
                            ),
                            Text(
                              '${EtiquetasDominioDoyang.metodoPago(recientes[i].metodoPago)} · ${recientes[i].emitidoEnIso.length >= 10 ? recientes[i].emitidoEnIso.substring(0, 10) : recientes[i].emitidoEnIso}',
                              style: TipografiaDoyang.metadato(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        recientes[i].cancelado
                            ? 'Cancelado'
                            : '+${formatearMxn(recientes[i].totalPagadoCentavos)}',
                        style: TipografiaDoyang.celda(
                          color: recientes[i].cancelado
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
        ],
      ),
    );
  }

  Widget _construirPanelGastos({
    required List<GastoAcademia> gastosVigentes,
    required int totalGastosCentavos,
    required ControladorDoyang ctrl,
  }) {
    final recientes = gastosVigentes.take(6).toList();

    return Container(
      key: const Key('panel-dashboard-gastos'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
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
            runSpacing: 8,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Gastos operativos',
                    style: TipografiaDoyang.subtituloSeccion(),
                  ),
                  Text(
                    'Renta, servicios, equipo y mantenimiento del dojang',
                    style: TipografiaDoyang.metadato(),
                  ),
                ],
              ),
              OutlinedButton(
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
                      : '+ Registrar gasto',
                ),
              ),
            ],
          ),
          if (_mostrarFormularioGasto) ...<Widget>[
            const SizedBox(height: 12),
            Container(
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
                      labelText: 'Concepto del gasto (ej. Renta, luz, cintas)',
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
                      labelText: 'Categoría operativa',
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
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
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
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _EtiquetaMontoResumen(
              etiqueta: 'Total egresos vigentes',
              valor: '-${formatearMxn(totalGastosCentavos)}',
              fondo: ColoresDoyang.fondoHongSuave,
              colorTexto: ColoresDoyang.selloHong,
            ),
          ),
          const SizedBox(height: 10),
          if (recientes.isEmpty)
            Text(
              'No hay gastos vigentes en este periodo.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else
            for (var i = 0; i < recientes.length; i++) ...<Widget>[
              if (i > 0) const Divider(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          recientes[i].concepto,
                          style: TipografiaDoyang.celda(peso: FontWeight.w600),
                        ),
                        Text(
                          '${recientes[i].categoria.etiqueta} · ${EtiquetasDominioDoyang.metodoPago(recientes[i].metodoPago)} · ${recientes[i].fechaIso}',
                          style: TipografiaDoyang.metadato(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '-${formatearMxn(recientes[i].montoCentavos)}',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.selloHong,
                      peso: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: Key('btn-cancelar-gasto-${recientes[i].id}'),
                    tooltip: 'Cancelar egreso ${recientes[i].concepto}',
                    onPressed: () => ctrl.cancelarGastoOperativo(
                      gastoId: recientes[i].id,
                    ),
                    icon: const Icon(
                      Icons.undo_rounded,
                      size: 18,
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

  Widget _construirPanelEventosProximos({
    required MotorDoyang motor,
    required int alumnosElegiblesCount,
    required ControladorDoyang ctrl,
  }) {
    final convocatoriasAbiertas =
        motor.convocatoriasExamen.where((c) => !c.cerrada).toList();
    final torneosAbiertos = motor.torneos.where((t) => t.abierto).toList();

    return Container(
      key: const Key('panel-dashboard-eventos'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Eventos próximos',
            style: TipografiaDoyang.subtituloSeccion(),
          ),
          Text(
            'Exámenes de cintas Kup/Poom/Dan y torneos oficiales',
            style: TipografiaDoyang.metadato(),
          ),
          const SizedBox(height: 12),
          for (final conv in convocatoriasAbiertas) ...<Widget>[
            _TarjetaEventoDashboard(
              etiquetaTipo: 'Examen de grado',
              colorEtiqueta: ColoresDoyang.azulChung,
              fondoEtiqueta: ColoresDoyang.fondoAzulSuave,
              titulo: conv.titulo,
              fechaTexto: conv.fechaIso,
              subtitulo:
                  'Sinodal: ${conv.sinodal} · $alumnosElegiblesCount elegible(s) y ${motor.inscripcionesExamen.where((e) => e.convocatoriaId == conv.id).length} inscrito(s)',
              etiquetaAccion: 'Gestionar examen',
              alTocarAccion: () => ctrl.abrirRecepcionSeccion(2),
            ),
            const SizedBox(height: 10),
          ],
          for (final torneo in torneosAbiertos) ...<Widget>[
            _TarjetaEventoDashboard(
              etiquetaTipo: 'Torneo oficial',
              colorEtiqueta: ColoresDoyang.selloHong,
              fondoEtiqueta: ColoresDoyang.fondoHongSuave,
              titulo: torneo.nombre,
              fechaTexto:
                  '${torneo.fechaEventoIso} · Cierre ${torneo.fechaLimiteInscripcionIso}',
              subtitulo:
                  '${torneo.sede} · Cuota ${formatearMxn(torneo.cuotaCentavos)} · ${motor.inscripcionesTorneo.where((t) => t.torneoId == torneo.id).length} inscrito(s)',
              etiquetaAccion: 'Gestionar torneo',
              alTocarAccion: () => ctrl.abrirRecepcionSeccion(4),
            ),
            const SizedBox(height: 10),
          ],
          if (convocatoriasAbiertas.isEmpty && torneosAbiertos.isEmpty)
            Text(
              'No hay exámenes ni torneos próximos programados.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            ),
        ],
      ),
    );
  }
}

/// Encabezado institucional con imagen de academia de Taekwondo, logo corporativo
/// en la esquina superior izquierda, nombre de la academia centrado (sin
/// desbordes con textos largos — `BUG-017`) y muestras rápidas de color.
class _EncabezadoDashboardDoyang extends StatelessWidget {
  final String nombreAcademia;
  final String lemaAcademia;
  final String colorPrimarioHex;
  final int pendientesOutbox;
  final ValueChanged<String> alCambiarColorRapido;
  final VoidCallback alAbrirAjustes;

  const _EncabezadoDashboardDoyang({
    required this.nombreAcademia,
    required this.lemaAcademia,
    required this.colorPrimarioHex,
    required this.pendientesOutbox,
    required this.alCambiarColorRapido,
    required this.alAbrirAjustes,
  });

  @override
  Widget build(BuildContext context) {
    final primario = ColoresDoyang.primarioAcademiaAccesible(colorPrimarioHex);

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: Image.asset(
            'assets/imagenes/fondo_academia_tkd.jpg',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              decoration: BoxDecoration(
                gradient: ColoresDoyang.gradienteEncabezado(colorPrimarioHex),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  ColoresDoyang.tintaCinturonNegro.withValues(alpha: 0.86),
                  primario.withValues(alpha: 0.72),
                  ColoresDoyang.tintaCinturonNegro.withValues(alpha: 0.90),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final bloqueAcademiaCentrado = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Text(
                    nombreAcademia,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TipografiaDoyang.encabezadoPantalla(
                      color: ColoresDoyang.superficieTatami,
                    ),
                  ),
                  if (lemaAcademia.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      lemaAcademia,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.papelDobok,
                      ),
                    ),
                  ],
                ],
              );

              final controlesDerecha = Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  if (constraints.maxWidth >= 980)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (final preset
                            in ColoresDoyang.presetsColorAcademia.take(4))
                          Tooltip(
                            message: 'Color ${preset.$1}',
                            child: InkWell(
                              onTap: () => alCambiarColorRapido(preset.$2),
                              customBorder: const CircleBorder(),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: ColoresDoyang.desdeHex(preset.$2),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: ColoresDoyang.superficieTatami,
                                      width: colorPrimarioHex.toUpperCase() ==
                                              preset.$2.toUpperCase()
                                          ? 2.2
                                          : 1.0,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  Semantics(
                    button: true,
                    label: 'Abrir ajustes de academia',
                    child: Material(
                      color: ColoresDoyang.transparente,
                      child: InkWell(
                        onTap: alAbrirAjustes,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioPastilla),
                        ),
                        child: Container(
                          constraints: const BoxConstraints(
                            minHeight: DimensionesDoyang.objetivoTactilMinimo,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: ColoresDoyang.tintaCinturonNegro
                                .withValues(alpha: 0.55),
                            borderRadius: const BorderRadius.all(
                              Radius.circular(DimensionesDoyang.radioPastilla),
                            ),
                            border: Border.all(
                              color: ColoresDoyang.superficieTatami
                                  .withValues(alpha: 0.30),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const Icon(
                                Icons.tune_rounded,
                                size: 16,
                                color: ColoresDoyang.papelDobok,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  pendientesOutbox == 0
                                      ? 'En línea · Ajustes'
                                      : 'Cola ($pendientesOutbox) · Ajustes',
                                  overflow: TextOverflow.ellipsis,
                                  style: TipografiaDoyang.metadato(
                                    color: ColoresDoyang.papelDobok,
                                    peso: FontWeight.w600,
                                  ),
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

              if (constraints.maxWidth >= 820) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    const Expanded(
                      flex: 3,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: LogoMiDoyang(
                          compacto: false,
                          sobreOscuro: true,
                          altoPersonalizado: 44,
                        ),
                      ),
                    ),
                    // BUG-017: Expanded acota el ancho de nombres/lemas largos evitando RenderFlex overflow
                    Expanded(
                      flex: 5,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: bloqueAcademiaCentrado,
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: controlesDerecha,
                      ),
                    ),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      const LogoMiDoyang(
                        compacto: true,
                        sobreOscuro: true,
                      ),
                      controlesDerecha,
                    ],
                  ),
                  const SizedBox(height: 8),
                  bloqueAcademiaCentrado,
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Módulo principal compacto con diferenciación visual para la acción primaria.
class _ModuloCompactoAcceso extends StatelessWidget {
  final Key llave;
  final IconData icono;
  final Color colorAcento;
  final String titulo;
  final String subtitulo;
  final bool destacado;
  final VoidCallback alTocar;

  const _ModuloCompactoAcceso({
    required this.llave,
    required this.icono,
    required this.colorAcento,
    required this.titulo,
    required this.subtitulo,
    this.destacado = false,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioBoton),
        ),
        child: InkWell(
          key: llave,
          onTap: alTocar,
          borderRadius: const BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioBoton),
          ),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: DimensionesDoyang.altoFilaTactil,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(
                Radius.circular(DimensionesDoyang.radioBoton),
              ),
              border: Border.all(
                color: destacado
                    ? colorAcento.withValues(alpha: 0.55)
                    : ColoresDoyang.bordePiedra,
                width: destacado ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colorAcento.withValues(alpha: 0.12),
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                  ),
                  child: Icon(icono, color: colorAcento, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        titulo,
                        style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                      ),
                      Text(
                        subtitulo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.metadato(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colorAcento,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bloque protagonista único del Dashboard (`frontend-design` §Restraint).
class _TarjetaBalanceProtagonista extends StatelessWidget {
  final int balanceNetoCentavos;
  final String colorPrimarioHex;

  const _TarjetaBalanceProtagonista({
    required this.balanceNetoCentavos,
    required this.colorPrimarioHex,
  });

  @override
  Widget build(BuildContext context) {
    final positivo = balanceNetoCentavos >= 0;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: ColoresDoyang.gradienteProtagonista(colorPrimarioHex),
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: ColoresDoyang.sombraElevada,
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Balance neto en caja',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.papelDobok,
                    peso: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: positivo
                      ? ColoresDoyang.jadeAprobado
                      : ColoresDoyang.selloHong,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(DimensionesDoyang.radioPastilla),
                  ),
                ),
                child: Text(
                  positivo ? 'Positivo' : 'Déficit',
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.superficieTatami,
                    peso: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatearMxn(balanceNetoCentavos),
              style: TipografiaDoyang.granTotal(
                color: ColoresDoyang.superficieTatami,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            positivo
                ? 'Ingresos cobrados menos gastos vigentes'
                : 'Los egresos superan los cobros actuales',
            style: TipografiaDoyang.metadato(color: ColoresDoyang.papelDobok),
          ),
        ],
      ),
    );
  }
}

class _TarjetaKpiSoporte extends StatelessWidget {
  final String etiqueta;
  final String valorPrincipal;
  final String detalle;
  final Color colorIndicador;

  const _TarjetaKpiSoporte({
    required this.etiqueta,
    required this.valorPrincipal,
    required this.detalle,
    required this.colorIndicador,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colorIndicador,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  etiqueta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TipografiaDoyang.metadato(peso: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valorPrincipal,
              style: TipografiaDoyang.cifraKpi(
                color: ColoresDoyang.tintaCinturonNegro,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            detalle,
            style: TipografiaDoyang.metadato(),
          ),
        ],
      ),
    );
  }
}

class _FilaAlumnoDashboard extends StatelessWidget {
  final Alumno alumno;
  final DictamenElegibilidad dictamen;
  final VoidCallback alTocar;

  const _FilaAlumnoDashboard({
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
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: ColoresDoyang.superficieAlterna,
                borderRadius: const BorderRadius.all(Radius.circular(10)),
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: <Widget>[
                      Text(
                        alumno.nombreCompleto,
                        style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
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
                          const SizedBox(width: 5),
                          Text(
                            alDia
                                ? 'Al corriente'
                                : 'Adeudo ${formatearMxn(dictamen.adeudoCentavos)}',
                            style: TipografiaDoyang.metadato(
                              color: alDia
                                  ? ColoresDoyang.jadeAprobado
                                  : ColoresDoyang.selloHong,
                              peso: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      BeltWidget(
                        grado: dictamen.gradoActual,
                        minimalista: true,
                      ),
                      Text(
                        '${alumno.horarioGrupo} · ${dictamen.asistenciasActuales}/${dictamen.asistenciasRequeridas} clases${dictamen.elegible ? " · Listo examen" : ""}',
                        style: TipografiaDoyang.metadato(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EtiquetaMontoResumen extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Color fondo;
  final Color colorTexto;

  const _EtiquetaMontoResumen({
    required this.etiqueta,
    required this.valor,
    required this.fondo,
    required this.colorTexto,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: const BorderRadius.all(Radius.circular(8)),
      ),
      child: Text(
        '$etiqueta: $valor',
        style: TipografiaDoyang.metadato(
          color: colorTexto,
          peso: FontWeight.w700,
        ),
      ),
    );
  }
}

class _TarjetaEventoDashboard extends StatelessWidget {
  final String etiquetaTipo;
  final Color colorEtiqueta;
  final Color fondoEtiqueta;
  final String titulo;
  final String fechaTexto;
  final String subtitulo;
  final String etiquetaAccion;
  final VoidCallback alTocarAccion;

  const _TarjetaEventoDashboard({
    required this.etiquetaTipo,
    required this.colorEtiqueta,
    required this.fondoEtiqueta,
    required this.titulo,
    required this.fechaTexto,
    required this.subtitulo,
    required this.etiquetaAccion,
    required this.alTocarAccion,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ColoresDoyang.papelDobok,
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(width: 4, color: colorEtiqueta),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: fondoEtiqueta,
                            borderRadius:
                                const BorderRadius.all(Radius.circular(6)),
                          ),
                          child: Text(
                            etiquetaTipo,
                            style: TipografiaDoyang.metadato(
                              color: colorEtiqueta,
                              peso: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          fechaTexto,
                          style: TipografiaDoyang.metadato(
                            peso: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      titulo,
                      style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitulo,
                      style: TipografiaDoyang.metadato(),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        onPressed: alTocarAccion,
                        child: Text(etiquetaAccion),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
