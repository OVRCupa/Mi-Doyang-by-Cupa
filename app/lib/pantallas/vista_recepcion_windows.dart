import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/generador_pdf_ticket.dart';
import '../servicios/utilidades_externas.dart';
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';
import '../theme/ticket_termico_widget.dart';
import '../widgets/ajustes_doyang.dart';
import '../widgets/alta_masiva_doyang.dart';
import '../widgets/aviso_privacidad.dart';
import '../widgets/buscador_alumno.dart';
import '../widgets/cobranza_doyang.dart';
import '../widgets/cobro_transferencia.dart';
import '../widgets/dialogos_equipo_torneo.dart';
import '../widgets/dialogos_servidor.dart';
import '../widgets/grupos_y_horarios_doyang.dart';
import '../widgets/historial_sueldos_doyang.dart';
import '../widgets/integrantes_doyang.dart';
import '../widgets/organizar_examen.dart';
import '../widgets/pantalla_pago_registrado.dart';
import '../widgets/precio_examenes_doyang.dart';
import '../widgets/preparar_examen.dart';
import 'pantalla_inicio_doyang.dart' show parsearMontoMxnACentavosSeguro;
import 'secciones_doyang.dart';

final Map<String, DateTime> _ultimoCobroExamen = <String, DateTime>{};

void _cobrarExamen(
  EstadoAppDoyang estado,
  ControladorDoyang ctrl,
  Alumno alumno,
  CargoCuenta cargo, {
  String? referencia,
}) {
  // Un doble toque no debe avisar que falló lo ya cobrado.
  if (estado.motor.cargos.any((c) => c.id == cargo.id && c.estaLiquidado)) {
    return;
  }
  _ultimoCobroExamen[alumno.id] = DateTime.now();
  ctrl.cobrarCargos(
    tutorId: alumno.tutorId,
    abonosPorCargoId: <String, int>{cargo.id: cargo.saldoCentavos},
    metodoPago: referencia == null ? MetodoPago.efectivo : MetodoPago.transferencia,
    referenciaPagoOpcional: referencia,
  );
}

/// Vista 1 · Escritorio Windows — Recepción, Caja Offline-First y Administración
/// (`docs/diseno.md` §6.1 y §6.2).
///
/// Rediseñada con jerarquía limpia (`ui-ux-pro-max` + `frontend-design`):
/// - Buscador instantáneo conectado a `[F3]` (`filtroBusqueda`).
/// - Caja con validación estricta de abonos parciales en centavos y limpieza
///   automática de referencias SPEI al cobrar o cambiar de familia (`BUG-006`).
/// - Selección de hermano para pedidos de equipo y alta de hermanos sobre
///   familias existentes (`BUG-013`).
/// - Barra de filtros real en Exámenes (`filtroExamenes`) y cintas minimalistas
///   en filas de candidatos.
/// - Ciclo de vida seguro de `TextEditingController` e hidratación reactiva
///   desde disco (`BUG-012`), más estados vacíos seguros ante bajas ARCO (`BUG-011`).
class VistaRecepcionWindows extends ConsumerStatefulWidget {
  final int? seccionForzadaOpcional;
  final bool ocultarBarraLateral;

  const VistaRecepcionWindows({
    super.key,
    this.seccionForzadaOpcional,
    this.ocultarBarraLateral = false,
  });

  @override
  ConsumerState<VistaRecepcionWindows> createState() =>
      _VistaRecepcionWindowsState();
}

class _VistaRecepcionWindowsState extends ConsumerState<VistaRecepcionWindows> {
  MetodoPago _metodoPago = MetodoPago.efectivo;
  final TextEditingController _busquedaCtrl = TextEditingController();
  final FocusNode _busquedaFocusNode = FocusNode();
  final TextEditingController _referenciaPagoCtrl = TextEditingController();
  final TextEditingController _recibidoEfectivoCtrl = TextEditingController();
  final TextEditingController _abonoParcialCtrl = TextEditingController();

  /// Examen que se eligió ver. Sin elegir, se ve el que toca.
  String? _examenElegidoId;

  /// 18 · "+ Agregar alumnos" del tablero lleva a la lista de inscripción.
  final _llaveInscripcionExamen = GlobalKey();

  // Controles de inscripción rápida a torneo en Recepción
  String? _alumnoTorneoSeleccionadoId;
  String? _torneoElegidoId;

  /// A quién se le carga el equipo. Empieza vacío: así no se le vende a otro.
  String? _compradorEquipoId;

  /// Lo que se escribió para buscar en la lista de inscripción a examen.
  final TextEditingController _busquedaExamenCtrl = TextEditingController();
  final FocusNode _focoBusquedaExamen = FocusNode();
  ModalidadTorneo _modalidadTorneoRecepcion = ModalidadTorneo.ambas;
  final TextEditingController _pesoTorneoCtrl = TextEditingController();
  String? _errorPesoTorneo;

  // Campos de personalización de la academia (M1)
  late final TextEditingController _nombreAcadCtrl;
  late final TextEditingController _lemaAcadCtrl;
  late final TextEditingController _telefonoAcadCtrl;
  late final TextEditingController _direccionAcadCtrl;
  late final TextEditingController _leyendaTicketAcadCtrl;
  late final TextEditingController _colorAcadCtrl;
  late final TextEditingController _mensualidadAcadCtrl;
  late final TextEditingController _desc2HermanoCtrl;
  late final TextEditingController _desc3HermanoCtrl;
  late final TextEditingController _instructoresAcadCtrl;
  late final TextEditingController _sueldosAcadCtrl;

  @override
  void initState() {
    super.initState();
    final estadoInicial = ref.read(controladorDoyangProvider);
    final acad = estadoInicial.motor.academia;
    _huellaAcademia = _huellaDe(acad);
    _busquedaCtrl.text = estadoInicial.filtroBusqueda;
    _nombreAcadCtrl = TextEditingController(text: acad.nombre);
    _lemaAcadCtrl = TextEditingController(text: acad.lema);
    _telefonoAcadCtrl = TextEditingController(text: acad.telefono);
    _direccionAcadCtrl = TextEditingController(text: acad.direccion);
    _leyendaTicketAcadCtrl = TextEditingController(text: acad.leyendaTicket);
    _colorAcadCtrl = TextEditingController(text: acad.colorPrimarioHex);
    _mensualidadAcadCtrl = TextEditingController(
      text: (acad.mensualidadBaseCentavos / 100).toStringAsFixed(
        acad.mensualidadBaseCentavos % 100 == 0 ? 0 : 2,
      ),
    );
    _desc2HermanoCtrl = TextEditingController(
      text: acad.descuentoSegundoHermanoPct.toString(),
    );
    _desc3HermanoCtrl = TextEditingController(
      text: acad.descuentoTercerHermanoPct.toString(),
    );
    _instructoresAcadCtrl = TextEditingController(
      text: acad.instructoresActivosCount.toString(),
    );
    _sueldosAcadCtrl = TextEditingController(
      text: (acad.sueldoSemanalPlantillaCentavos / 100).toStringAsFixed(
        acad.sueldoSemanalPlantillaCentavos % 100 == 0 ? 0 : 2,
      ),
    );
  }

  String? _huellaAcademia;

  static String _huellaDe(AcademiaConfig acad) => jsonEncode(acad.toJson());

  void _sincronizarCamposAcademia(AcademiaConfig acad) {
    _huellaAcademia = _huellaDe(acad);
    if (_nombreAcadCtrl.text != acad.nombre) _nombreAcadCtrl.text = acad.nombre;
    if (_lemaAcadCtrl.text != acad.lema) _lemaAcadCtrl.text = acad.lema;
    if (_telefonoAcadCtrl.text != acad.telefono) {
      _telefonoAcadCtrl.text = acad.telefono;
    }
    if (_direccionAcadCtrl.text != acad.direccion) {
      _direccionAcadCtrl.text = acad.direccion;
    }
    if (_leyendaTicketAcadCtrl.text != acad.leyendaTicket) {
      _leyendaTicketAcadCtrl.text = acad.leyendaTicket;
    }
    if (_colorAcadCtrl.text != acad.colorPrimarioHex) {
      _colorAcadCtrl.text = acad.colorPrimarioHex;
    }
    final mensTexto = (acad.mensualidadBaseCentavos / 100).toStringAsFixed(
      acad.mensualidadBaseCentavos % 100 == 0 ? 0 : 2,
    );
    if (_mensualidadAcadCtrl.text != mensTexto) {
      _mensualidadAcadCtrl.text = mensTexto;
    }
    final d2Texto = acad.descuentoSegundoHermanoPct.toString();
    if (_desc2HermanoCtrl.text != d2Texto) _desc2HermanoCtrl.text = d2Texto;
    final d3Texto = acad.descuentoTercerHermanoPct.toString();
    if (_desc3HermanoCtrl.text != d3Texto) _desc3HermanoCtrl.text = d3Texto;
    final instTexto = acad.instructoresActivosCount.toString();
    if (_instructoresAcadCtrl.text != instTexto) {
      _instructoresAcadCtrl.text = instTexto;
    }
    final sueldosTexto =
        (acad.sueldoSemanalPlantillaCentavos / 100).toStringAsFixed(
      acad.sueldoSemanalPlantillaCentavos % 100 == 0 ? 0 : 2,
    );
    if (_sueldosAcadCtrl.text != sueldosTexto) {
      _sueldosAcadCtrl.text = sueldosTexto;
    }
  }

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    _busquedaExamenCtrl.dispose();
    _busquedaFocusNode.dispose();
    _referenciaPagoCtrl.dispose();
    _recibidoEfectivoCtrl.dispose();
    _abonoParcialCtrl.dispose();
    _pesoTorneoCtrl.dispose();
    _focoBusquedaExamen.dispose();
    _nombreAcadCtrl.dispose();
    _lemaAcadCtrl.dispose();
    _telefonoAcadCtrl.dispose();
    _direccionAcadCtrl.dispose();
    _leyendaTicketAcadCtrl.dispose();
    _colorAcadCtrl.dispose();
    _mensualidadAcadCtrl.dispose();
    _desc2HermanoCtrl.dispose();
    _desc3HermanoCtrl.dispose();
    _instructoresAcadCtrl.dispose();
    _sueldosAcadCtrl.dispose();
    super.dispose();
  }

  void _limpiarCamposCobro() {
    _referenciaPagoCtrl.clear();
    _abonoParcialCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    // BUG-012 y BUG-015: Sincronizar campos al hidratar desde disco o cambiar tutor/búsqueda
    ref.listen<EstadoAppDoyang>(controladorDoyangProvider, (prev, next) {
      if (prev?.tutorSeleccionadoId != next.tutorSeleccionadoId) {
        _limpiarCamposCobro();
      }
      if (prev?.filtroBusqueda != next.filtroBusqueda &&
          _busquedaCtrl.text != next.filtroBusqueda) {
        _busquedaCtrl.text = next.filtroBusqueda;
      }
      // El motor es el mismo objeto antes y después: se compara con lo que
      // quedó en los campos, no con `prev`.
      final acad = next.motor.academia;
      if (_huellaDe(acad) != _huellaAcademia) _sincronizarCamposAcademia(acad);
      if (prev?.solicitudFocoBusqueda != next.solicitudFocoBusqueda) {
        _busquedaFocusNode.requestFocus();
      }
    });

    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final esMovilEstrecho = constraints.maxWidth < 720;
        final usarRailCompacto = constraints.maxWidth <
            DimensionesDoyang.puntoQuiebreEscritorioCompacto;

        if (widget.ocultarBarraLateral) {
          return Padding(
            padding: const EdgeInsets.all(14),
            child: _construirSeccionActiva(
              context,
              estado,
              ctrl,
              constraints.maxWidth,
            ),
          );
        }
        if (esMovilEstrecho) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _BarraNavegacionHorizontalMovil(
                indiceActivo: estado.seccionRecepcionIndex,
                esDueno: estado.rolActivo == RolUsuario.dueno,
                alSeleccionar: ctrl.cambiarSeccionRecepcion,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: _construirSeccionActiva(
                    context,
                    estado,
                    ctrl,
                    constraints.maxWidth,
                  ),
                ),
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _BarraNavegacionLateral(
              compacto: usarRailCompacto,
              indiceActivo: estado.seccionRecepcionIndex,
              esDueno: estado.rolActivo == RolUsuario.dueno,
              sincronizando: estado.sincronizando,
              pendientesOutbox: estado.motor.colaOutbox
                  .where((e) => !e.sincronizado)
                  .length,
              alSeleccionar: ctrl.cambiarSeccionRecepcion,
              faltaElegir: estado.faltaElegirDatos,
              conectada: ref.watch(conexionServidorProvider).estaConfigurado,
              alSincronizar: ref.read(conexionServidorProvider).estaConfigurado
                  ? ctrl.sincronizarColaOutbox
                  : () => mostrarDialogoConexion(context),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: _construirSeccionActiva(
                  context,
                  estado,
                  ctrl,
                  constraints.maxWidth,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _construirSeccionActiva(
    BuildContext context,
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    double anchoDisponible,
  ) {
    switch (widget.seccionForzadaOpcional ?? estado.seccionRecepcionIndex) {
      case 0:
        return _construirSeccionCajaYTickets(
          estado,
          ctrl,
          anchoDisponible,
        );
      case 1:
        return _construirSeccionAlumnosYPrivacidadArco(estado, ctrl);
      case 2:
        return _construirSeccionExamenesYGrados(estado, ctrl);
      case 3:
        return _construirSeccionEquipoEInventario(estado, ctrl);
      case 4:
        return _construirSeccionTorneosYCupa(estado, ctrl);
      case 5:
        return _construirSeccionPersonalizacionDojang(context, estado, ctrl);
      case 6:
        return _construirSeccionGruposYHorarios(context, estado, ctrl);
      case 7:
        return _construirSeccionNominaYPuestos(context, estado, ctrl);
      case 8:
        return SeccionPrecioExamenesDoyang(estado: estado, ctrl: ctrl);
      default:
        return _construirSeccionCajaYTickets(
          estado,
          ctrl,
          anchoDisponible,
        );
    }
  }

  Widget _construirBarraBusquedaRapida(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl, {
    String pista = 'Buscar alumno, familia o teléfono [F3]',
  }) {
    return TextField(
      key: const Key('input-busqueda-recepcion'),
      controller: _busquedaCtrl,
      focusNode: _busquedaFocusNode,
      onChanged: ctrl.actualizarFiltroBusqueda,
      decoration: InputDecoration(
        labelText: pista,
        prefixIcon: const Icon(Icons.search_rounded, size: 19),
        suffixIcon: estado.filtroBusqueda.isNotEmpty
            ? IconButton(
                tooltip: 'Limpiar búsqueda',
                onPressed: () {
                  _busquedaCtrl.clear();
                  ctrl.actualizarFiltroBusqueda('');
                },
                icon: const Icon(Icons.clear_rounded, size: 18),
              )
            : null,
      ),
    );
  }

  // ── SECCIÓN 0: M3 · CAJA, COBROS Y TICKETS TÉRMICOS ──────────────────────

  void _procesarAbonoParcial(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    TutorFamilia tutor,
    List<CargoCuenta> cargosPendientes,
  ) {
    if (cargosPendientes.isEmpty) return;
    final textoAbono = _abonoParcialCtrl.text.trim();
    final centavos = parsearMontoMxnACentavosSeguro(textoAbono);
    if (centavos == null) {
      ctrl.cobrarCargos(
        tutorId: tutor.id,
        abonosPorCargoId: <String, int>{cargosPendientes.first.id: 0},
        metodoPago: _metodoPago,
      );
      return;
    }
    final primerCargo = cargosPendientes.first;
    if (centavos > primerCargo.saldoCentavos) {
      // Delegar al motor para que emita el error exacto de sobrepago
      ctrl.cobrarCargos(
        tutorId: tutor.id,
        abonosPorCargoId: <String, int>{primerCargo.id: centavos},
        metodoPago: _metodoPago,
        referenciaPagoOpcional: _referenciaPagoCtrl.text,
      );
      return;
    }
    final ticket = ctrl.cobrarCargos(
      tutorId: tutor.id,
      abonosPorCargoId: <String, int>{primerCargo.id: centavos},
      metodoPago: _metodoPago,
      referenciaPagoOpcional: _referenciaPagoCtrl.text,
    );
    if (ticket != null) {
      setState(_limpiarCamposCobro);
    }
  }

  void _elegirFamilia(ControladorDoyang ctrl, String tutorId) {
    ctrl.seleccionarTutor(tutorId);
    _busquedaCtrl.clear();
    ctrl.actualizarFiltroBusqueda('');
  }

  Widget _construirSeccionCajaYTickets(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    double anchoDisponible,
  ) {
    final primario = Theme.of(context).colorScheme.primary;
    final tutoresActivos =
        estado.motor.tutores.where((x) => !x.bloqueadoArco).toList();
    // Con muchas familias un botón por cada una no cabía: solo salen las que
    // coinciden con lo escrito.
    final q = estado.filtroBusqueda.trim();
    final tutoresFiltrados = q.isEmpty
        ? const <TutorFamilia>[]
        : tutoresActivos.where((t) {
            final hijos =
                estado.motor.hijosDeTutor(t.id, incluirBloqueados: false);
            return coincideBusqueda(q, <String>[
              t.nombreCompleto,
              t.telefonoWhatsapp,
              for (final h in hijos) ...<String>[h.nombreCompleto, h.codigoQr],
            ]);
          }).toList();
    const maximoFamilias = 8;

    final tutor = estado.tutorActual;
    final hijos = estado.hijosTutorActual;
    final cargosPendientes = tutor.bloqueadoArco
        ? const <CargoCuenta>[]
        : estado.motor.cargosPendientesTutor(tutor.id);
    final totalPendienteCentavos =
        cargosPendientes.fold<int>(0, (s, c) => s + c.saldoCentavos);
    final corte = estado.motor.calcularCorteCaja(fechaDiaIso: hoyIso());
    final ticketActual = estado.ticketActual;

    final panelCobro = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _TarjetaSeccion(
          titulo: 'Cobranza de la academia',
          hijo: AccionesCobranza(estado: estado, ctrl: ctrl),
        ),
        const SizedBox(height: 12),
        _TarjetaSeccion(
          titulo: 'Familia y estado de cuenta en mostrador',
          subtitulo: tutoresActivos.isEmpty
              ? 'No hay familias activas registradas'
              : 'Selecciona una familia o busca por nombre de alumno [F3]',
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _construirBarraBusquedaRapida(estado, ctrl),
              const SizedBox(height: 10),
              if (tutoresActivos.isNotEmpty && q.isEmpty)
                Text(
                  'Escribe el nombre del alumno, de la familia o el teléfono.',
                  style: TipografiaDoyang.metadato(),
                )
              else if (tutoresFiltrados.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    tutoresActivos.isEmpty
                        ? 'No existen familias activas en integrantes.'
                        : 'Ninguna familia o integrante coincide con "${estado.filtroBusqueda}".',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final t in tutoresFiltrados.take(maximoFamilias))
                      t.id == tutor.id
                          ? FilledButton(
                              style: EstilosBotonDoyang.pastillaSeleccion(
                                activo: true,
                                primario: primario,
                              ),
                              onPressed: () => _elegirFamilia(ctrl, t.id),
                              child: Text(t.nombreCompleto),
                            )
                          : OutlinedButton(
                              style: EstilosBotonDoyang.pastillaSeleccion(
                                activo: false,
                                primario: primario,
                              ),
                              onPressed: () => _elegirFamilia(ctrl, t.id),
                              child: Text(t.nombreCompleto),
                            ),
                    if (tutoresFiltrados.length > maximoFamilias)
                      Text(
                        'Y ${tutoresFiltrados.length - maximoFamilias} más. Escribe más letras.',
                        style: TipografiaDoyang.metadato(),
                      ),
                  ],
                ),
              if (!tutor.bloqueadoArco) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'Titular: ${tutor.nombreCompleto} · WhatsApp: ${tutor.telefonoWhatsapp} · ${hijos.length} alumno(s)',
                  style: TipografiaDoyang.celda(
                    color: ColoresDoyang.tintaGrafito,
                    peso: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                for (final al in hijos) ...<Widget>[
                  InkWell(
                    onTap: () => ctrl.seleccionarHijo(al.id),
                    borderRadius: const BorderRadius.all(
                      Radius.circular(DimensionesDoyang.radioBoton),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: estado.hijoActual?.id == al.id
                            ? primario.withValues(alpha: 0.06)
                            : ColoresDoyang.papelDobok,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioBoton),
                        ),
                        border: Border.all(
                          color: estado.hijoActual?.id == al.id
                              ? primario.withValues(alpha: 0.5)
                              : ColoresDoyang.bordePiedra,
                        ),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 6,
                        children: <Widget>[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '${al.nombreCompleto} (${al.calcularEdadAnios()} años)',
                                style: TipografiaDoyang.cuerpo(
                                  peso: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${al.horarioGrupo} · ${al.asistenciasEnGradoActual} clases en grado',
                                style: TipografiaDoyang.metadato(),
                              ),
                            ],
                          ),
                          BeltWidget(
                            grado:
                                estado.motor.obtenerGradoPorId(al.gradoActualId),
                            minimalista: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _TarjetaSeccion(
          titulo: 'Cargos por cobrar (${cargosPendientes.length})',
          accionEncabezado: tutor.bloqueadoArco
              ? null
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () =>
                          ctrl.generarMensualidadesFamiliaSeleccionada(),
                      child: const Text('+ Mensualidades del mes [F4]'),
                    ),
                    if (tutoresActivos.isNotEmpty)
                      OutlinedButton(
                        key: const Key('btn-otro-cargo'),
                        onPressed: () => mostrarNuevoCargo(
                          context,
                          estado: estado,
                          ctrl: ctrl,
                        ),
                        child: const Text('+ Otro cargo'),
                      ),
                  ],
                ),
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (cargosPendientes.isEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoJadeSuave,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(DimensionesDoyang.radioBoton),
                    ),
                  ),
                  child: Text(
                    tutor.bloqueadoArco
                        ? 'Selecciona o registra una familia activa para operar la caja.'
                        : 'La familia está al corriente. No tiene cargos con saldo pendiente.',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.jadeAprobado,
                      peso: FontWeight.w700,
                    ),
                  ),
                )
              else
                for (final cargo in cargosPendientes)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.papelDobok,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(DimensionesDoyang.radioBoton),
                      ),
                      border: Border.all(color: ColoresDoyang.bordePiedra),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: <Widget>[
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              cargo.concepto,
                              style: TipografiaDoyang.cuerpo(
                                peso: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Vence ${fechaLegible(cargo.fechaVencimientoIso)} · Total ${formatearMxn(cargo.totalCentavos)} · Abonado ${formatearMxn(cargo.pagadoCentavos)}',
                              style: TipografiaDoyang.metadato(),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Text(
                              formatearMxn(cargo.saldoCentavos),
                              style: TipografiaDoyang.cuerpo(
                                color: ColoresDoyang.selloHong,
                                peso: FontWeight.w700,
                              ),
                            ),
                            if (estado.esDueno && MotorDoyang.sePuedeAnular(cargo))
                              TextButton(
                                key: Key('btn-anular-cargo-${cargo.id}'),
                                onPressed: () =>
                                    anularCargoConMotivo(context, ctrl, cargo),
                                child: const Text('Anular'),
                              ),
                            FilledButton(
                              key: Key('btn-cobrar-cargo-${cargo.id}'),
                              onPressed: () {
                                final t = ctrl.cobrarCargos(
                                  tutorId: tutor.id,
                                  abonosPorCargoId: <String, int>{
                                    cargo.id: cargo.saldoCentavos,
                                  },
                                  metodoPago: _metodoPago,
                                  referenciaPagoOpcional:
                                      _referenciaPagoCtrl.text,
                                );
                                if (t != null) {
                                  setState(_limpiarCamposCobro);
                                }
                              },
                              child: const Text('Liquidar cargo'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    'Método de pago:',
                    style: TipografiaDoyang.etiqueta(
                      color: ColoresDoyang.tintaCinturonNegro,
                    ),
                  ),
                  for (final m in <MetodoPago>[
                    MetodoPago.efectivo,
                    MetodoPago.transferencia,
                  ])
                    ChoiceChip(
                      label: Text(
                        m == MetodoPago.efectivo ? 'Efectivo' : 'Transferencia',
                      ),
                      selected: _metodoPago == m,
                      onSelected: (_) => setState(() => _metodoPago = m),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, c) {
                  final recibidoCentavos = _metodoPago == MetodoPago.efectivo
                      ? parsearMontoMxnACentavosSeguro(
                          _recibidoEfectivoCtrl.text,
                        )
                      : null;
                  final cambioCentavos = (recibidoCentavos != null &&
                          recibidoCentavos >= totalPendienteCentavos)
                      ? recibidoCentavos - totalPendienteCentavos
                      : null;

                  final campoPrincipalMetodo =
                      _metodoPago == MetodoPago.efectivo
                          ? TextField(
                              key: const Key('input-recibi-efectivo'),
                              controller: _recibidoEfectivoCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: 'Recibí en efectivo (MXN)',
                                suffixText: cambioCentavos == null
                                    ? null
                                    : 'Cambio: ${formatearMxn(cambioCentavos)}',
                              ),
                            )
                          : TextField(
                              controller: _referenciaPagoCtrl,
                              decoration: const InputDecoration(
                                labelText:
                                    'Referencia SPEI (sin PAN ni CVV)',
                              ),
                            );
                  final campoAbono = TextField(
                    key: const Key('input-abono-parcial-caja'),
                    controller: _abonoParcialCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Abono parcial al primer cargo (MXN)',
                    ),
                  );
                  if (c.maxWidth >= 560) {
                    return Row(
                      children: <Widget>[
                        Expanded(child: campoPrincipalMetodo),
                        const SizedBox(width: 10),
                        Expanded(child: campoAbono),
                      ],
                    );
                  }
                  return Column(
                    children: <Widget>[
                      campoPrincipalMetodo,
                      const SizedBox(height: 8),
                      campoAbono,
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              // Barra destacada de liquidación
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: ColoresDoyang.superficieAlterna,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(DimensionesDoyang.radioBoton),
                  ),
                  border: Border.all(color: ColoresDoyang.bordePiedra),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: <Widget>[
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Total por liquidar',
                          style: TipografiaDoyang.etiqueta(),
                        ),
                        Text(
                          formatearMxn(totalPendienteCentavos),
                          style: TipografiaDoyang.granTotal(
                            color: totalPendienteCentavos > 0
                                ? ColoresDoyang.tintaCinturonNegro
                                : ColoresDoyang.jadeAprobado,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        if (cargosPendientes.isNotEmpty)
                          OutlinedButton(
                            key: const Key('btn-registrar-abono-parcial'),
                            onPressed: () => _procesarAbonoParcial(
                              estado,
                              ctrl,
                              tutor,
                              cargosPendientes,
                            ),
                            child: const Text('Registrar abono parcial'),
                          ),
                        FilledButton.icon(
                          key: const Key('btn-cobrar-todo-familia'),
                          onPressed: cargosPendientes.isEmpty
                              ? null
                              : () {
                                  final mapa = <String, int>{
                                    for (final c in cargosPendientes)
                                      c.id: c.saldoCentavos,
                                  };
                                  final recibidoCentavos =
                                      _metodoPago == MetodoPago.efectivo
                                          ? parsearMontoMxnACentavosSeguro(
                                              _recibidoEfectivoCtrl.text,
                                            )
                                          : null;
                                  final t = ctrl.cobrarCargos(
                                    tutorId: tutor.id,
                                    abonosPorCargoId: mapa,
                                    metodoPago: _metodoPago,
                                    referenciaPagoOpcional:
                                        _referenciaPagoCtrl.text,
                                    recibidoCentavosOpcional: recibidoCentavos,
                                  );
                                  if (t != null) {
                                    setState(() {
                                      _limpiarCamposCobro();
                                      _recibidoEfectivoCtrl.clear();
                                    });
                                    if (anchoDisponible < 600) {
                                      final nombreAlumno = t.lineas.isNotEmpty
                                          ? t.lineas.first.alumnoNombre
                                          : tutor.nombreCompleto;
                                      mostrarPantallaPagoRegistrado(
                                        context,
                                        ticket: t,
                                        academia: estado.motor.academia,
                                        tutor: tutor,
                                        nombreAlumno: nombreAlumno,
                                        alVerPdf: () =>
                                            ctrl.exportarTicketImprimible(t),
                                      );
                                    }
                                  }
                                },
                          icon: const Icon(Icons.print_rounded, size: 18),
                          label: const Text(
                            '[F2] Cobrar e imprimir',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _TarjetaSeccion(
          titulo: 'Corte de caja del día',
          accionEncabezado: OutlinedButton(
            key: const Key('btn-cerrar-caja'),
            onPressed: () => mostrarCierreCaja(context),
            child: const Text('Cerrar caja'),
          ),
          hijo: Wrap(
            spacing: 24,
            runSpacing: 10,
            children: <Widget>[
              _IndicadorResumen(
                etiqueta: 'Total cobrado',
                valor: formatearMxn(corte.totalCobradoCentavos),
                destacado: true,
              ),
              _IndicadorResumen(
                etiqueta: 'Efectivo',
                valor: formatearMxn(corte.totalEfectivoCentavos),
              ),
              _IndicadorResumen(
                etiqueta: 'Transferencia SPEI',
                valor: formatearMxn(corte.totalTransferenciaCentavos),
              ),
              _IndicadorResumen(
                etiqueta: 'Terminal TPV',
                valor: formatearMxn(corte.totalTerminalCentavos),
              ),
              _IndicadorResumen(
                etiqueta: 'Recibos vigentes / cancelados',
                valor:
                    '${corte.ticketsVigentesCount} / ${corte.ticketsCanceladosCount}',
              ),
            ],
          ),
        ),
      ],
    );

    final panelTicket = _TarjetaSeccion(
      titulo: 'Comprobante · Vista previa',
      accionEncabezado: Wrap(
        spacing: 6,
        children: <Widget>[
          ChoiceChip(
            label: const Text('80 mm'),
            selected: estado.anchoTicketColumnas == 48,
            onSelected: (_) => ctrl.cambiarAnchoTicket(48),
          ),
          ChoiceChip(
            label: const Text('58 mm'),
            selected: estado.anchoTicketColumnas == 32,
            onSelected: (_) => ctrl.cambiarAnchoTicket(32),
          ),
        ],
      ),
      hijo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (ticketActual != null) ...<Widget>[
            TicketTermicoWidget(
              ticket: ticketActual,
              academia: estado.motor.academia,
              anchoColumnas: estado.anchoTicketColumnas,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () => ctrl.exportarTicketEscPos(ticketActual),
                  icon: const Icon(Icons.receipt_outlined, size: 17),
                  label: const Text('Generar ESC/POS'),
                ),
                OutlinedButton.icon(
                  onPressed: () => ctrl.exportarTicketImprimible(ticketActual),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                  label: const Text('Imprimir / PDF'),
                ),
                OutlinedButton.icon(
                  key: const Key('btn-compartir-whatsapp-ticket'),
                  onPressed: () => _compartirTicketWhatsApp(
                    context,
                    estado,
                    ctrl,
                    ticketActual,
                  ),
                  icon: const Icon(Icons.share_outlined, size: 17),
                  label: const Text('Compartir por WhatsApp'),
                ),
              ],
            ),
            if (!ticketActual.cancelado) ...<Widget>[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: EstilosBotonDoyang.destructivo(),
                onPressed: () => ctrl.cancelarTicketConReverso(
                  ticketId: ticketActual.id,
                  motivo: 'Cancelación y reverso autorizado en mostrador',
                ),
                icon: const Icon(Icons.undo_rounded, size: 17),
                label: Text('Cancelar ${ticketActual.folio} (Reverso)'),
              ),
            ],
          ],
          const SizedBox(height: 14),
          Text(
            'Folios recientes (${estado.motor.tickets.length})',
            style: TipografiaDoyang.etiqueta(
              color: ColoresDoyang.tintaCinturonNegro,
            ),
          ),
          const SizedBox(height: 8),
          for (final t in estado.motor.tickets.reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: () => ctrl.seleccionarTicket(t.id),
                borderRadius: const BorderRadius.all(
                  Radius.circular(DimensionesDoyang.radioInterno),
                ),
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: DimensionesDoyang.objetivoTactilMinimo,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: ticketActual?.id == t.id
                        ? primario.withValues(alpha: 0.08)
                        : ColoresDoyang.papelDobok,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(DimensionesDoyang.radioInterno),
                    ),
                    border: Border.all(
                      color: ticketActual?.id == t.id
                          ? primario
                          : ColoresDoyang.bordePiedra,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          '${t.folio} · ${t.cancelado ? "Cancelado" : "Pagado"}',
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.ticketMonoespaciado(
                            compacto: true,
                            peso: ticketActual?.id == t.id
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        formatearMxn(t.totalPagadoCentavos),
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
            ),
        ],
      ),
    );

    if (anchoDisponible >= 980) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 7,
            child: SingleChildScrollView(child: panelCobro),
          ),
          const SizedBox(width: 14),
          Expanded(
            flex: 5,
            child: SingleChildScrollView(child: panelTicket),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          panelCobro,
          const SizedBox(height: 14),
          panelTicket,
        ],
      ),
    );
  }

  // ── SECCIÓN 1: M2 · ALUMNOS, FAMILIAS Y PRIVACIDAD ARCO (LFPDPPP 2025) ──

  Widget _construirSeccionAlumnosYPrivacidadArco(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    return SingleChildScrollView(
      child: SeccionIntegrantesDoyang(
        estado: estado,
        ctrl: ctrl,
        onAbrirImportarExcel: () => _abrirDialogoImportarExcel(ctrl),
      ),
    );
  }

  Future<void> _abrirDialogoImportarExcel(ControladorDoyang ctrl) async {
    await mostrarModalAltaMasiva(context, ctrl: ctrl);
  }

  // ── SECCIÓN 2: M4 · GRADOS, ELEGIBILIDAD Y EXÁMENES INTERNOS ─────────────

  Widget _construirSeccionExamenesYGrados(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    final nuevoExamen = OutlinedButton.icon(
      key: const Key('examen-nuevo'),
      onPressed: () async {
        final id = await crearExamenConDialogo(context, ctrl);
        if (id != null && mounted) setState(() => _examenElegidoId = id);
      },
      icon: const Icon(Icons.add_rounded),
      label: const Text('Nuevo examen'),
    );
    final examenes = estado.motor.convocatoriasExamen;
    if (examenes.isEmpty) {
      return _TarjetaSeccion(
        titulo: 'Exámenes de grado',
        accionEncabezado: nuevoExamen,
        hijo: Text(
          'Todavía no hay exámenes. Crea el primero con su fecha y su sinodal.',
          style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
        ),
      );
    }

    final convocatoria =
        examenes.where((c) => c.id == _examenElegidoId).firstOrNull ??
            estado.motor.examenVigente(
              hoyIso(),
            )!;
    final todosActivos = estado.motor.alumnosActivos;
    final filtro = estado.filtroExamenes;

    final busqueda = _busquedaExamenCtrl.text;
    final candidatosFiltrados = todosActivos.where((al) {
      if (busqueda.trim().isNotEmpty) {
        final tutor = estado.motor.tutores
            .where((t) => t.id == al.tutorId)
            .firstOrNull;
        if (!coincideBusqueda(busqueda, <String>[
          al.nombreCompleto,
          tutor?.nombreCompleto ?? '',
          tutor?.telefonoWhatsapp ?? '',
        ])) {
          return false;
        }
      }
      final dictamen = estado.motor.elegibilidadPara(convocatoria, al.id);
      final insc = estado.motor.inscripcionesExamen
          .where(
            (i) => i.convocatoriaId == convocatoria.id && i.alumnoId == al.id,
          )
          .firstOrNull;
      final cargo = insc == null
          ? null
          : estado.motor.cargos.where((c) => c.id == insc.cargoId).firstOrNull;

      switch (filtro) {
        case 'elegibles':
          return dictamen.elegible;
        case 'no_cumplen':
          return insc == null && !dictamen.elegible;
        case 'inscritos':
          return insc != null;
        case 'pendientes_pago':
          return insc != null && cargo != null && !cargo.estaLiquidado;
        default:
          return true;
      }
    }).toList();

    final noCumplen = todosActivos.where((al) {
      final insc = estado.motor.inscripcionesExamen.any(
        (i) => i.convocatoriaId == convocatoria.id && i.alumnoId == al.id,
      );
      if (insc) return false;
      return !estado.motor.elegibilidadPara(convocatoria, al.id).elegible;
    }).toList();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: DimensionesDoyang.espacioSm,
            runSpacing: DimensionesDoyang.espacioSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (examenes.length > 1)
                for (final c in examenes)
                  ChoiceChip(
                    key: Key('examen-elegir-${c.id}'),
                    label: Text('${fechaLegible(c.fechaIso)} · ${c.titulo}'),
                    selected: c.id == convocatoria.id,
                    onSelected: (_) => setState(() => _examenElegidoId = c.id),
                  ),
              nuevoExamen,
              // Arriba: con 50 alumnos quedaba hasta el fondo de la página.
              OutlinedButton.icon(
                key: const Key('examen-qr-sinodal'),
                onPressed: () => mostrarQrSinodal(context, convocatoria),
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text('QR del sinodal'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo: 'Día del examen: bloques, números y asistencia',
            subtitulo: 'Lo que acomodes aquí es lo que ve la tablet del sinodal',
            hijo: OrganizarExamen(
              estado: estado,
              ctrl: ctrl,
              convocatoria: convocatoria,
              alAgregarAlumnos: () {
                ctrl.actualizarFiltroExamenes('todos');
                // El cursor queda en el buscador: se nota aunque ya se viera la lista.
                _focoBusquedaExamen.requestFocus();
                final destino = _llaveInscripcionExamen.currentContext;
                if (destino != null) {
                  Scrollable.ensureVisible(
                    destino,
                    duration: MediaQuery.of(context).disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                  );
                }
              },
            ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            key: _llaveInscripcionExamen,
            titulo: '${convocatoria.titulo} · ${fechaLegible(convocatoria.fechaIso)}',
            subtitulo: 'Sinodal: ${convocatoria.sinodal}',
            accionEncabezado: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final opcion in <(String, String)>[
                  ('todos', 'Todos (${todosActivos.length})'),
                  ('elegibles', 'Elegibles'),
                  ('no_cumplen', 'No cumplen ${noCumplen.length}'),
                  ('inscritos', 'Aceptados'),
                  ('pendientes_pago', 'Pendientes de pago'),
                ])
                  ChoiceChip(
                    key: Key('filtro-examen-${opcion.$1}'),
                    label: Text(opcion.$2),
                    selected: filtro == opcion.$1,
                    onSelected: (_) => ctrl.actualizarFiltroExamenes(opcion.$1),
                  ),
              ],
            ),
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  key: const Key('buscador-examen'),
                  focusNode: _focoBusquedaExamen,
                  controller: _busquedaExamenCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Buscar alumno en este examen',
                    hintText: 'Nombre, apellido, familia o teléfono',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: busqueda.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpiar búsqueda',
                            onPressed: () => setState(_busquedaExamenCtrl.clear),
                            icon: const Icon(Icons.clear_rounded, size: 18),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                if (noCumplen.isNotEmpty &&
                    !convocatoria.cerrada &&
                    estado.esDueno) ...<Widget>[
                  Container(
                    key: const Key('aviso-aceptar-todos-excepcion'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.fondoAmbarSuave,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: ColoresDoyang.ambarTatami.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 540),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '${noCumplen.length} ${noCumplen.length == 1 ? "alumno no cumple" : "alumnos no cumplen"} asistencia o tiempo.',
                                style: TipografiaDoyang.celda(
                                  color: ColoresDoyang.ambarTatami,
                                  peso: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Si son alumnos recién agregados a la app, puedes aceptarlos con excepción.',
                                style: TipografiaDoyang.metadato(
                                  color: ColoresDoyang.ambarTatami,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton(
                          key: const Key('btn-aceptar-todos-excepcion'),
                          style: FilledButton.styleFrom(
                            backgroundColor: ColoresDoyang.tintaCinturonNegro,
                          ),
                          onPressed: () async {
                            final confirmar = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(
                                  '¿Aceptar a ${noCumplen.length} alumnos con excepción?',
                                ),
                                content: const Text(
                                  'Se inscribirán al examen y se generará su cargo correspondiente. '
                                  'Confirmas que ya tienes la autorización de sus papás o tutores.',
                                ),
                                actions: <Widget>[
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: const Text('Cancelar'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    child: const Text('Sí, aceptar a todos'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmar == true) {
                              for (final al in noCumplen) {
                                ctrl.inscribirAExamen(
                                  convocatoriaId: convocatoria.id,
                                  alumnoId: al.id,
                                  consentimientoTutorAceptado: true,
                                  excepcionAutorizada: true,
                                );
                              }
                            }
                          },
                          child: Text(
                            'Aceptar a los ${noCumplen.length} con excepción',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (candidatosFiltrados.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      todosActivos.isEmpty
                          ? 'No hay alumnos activos en la academia.'
                          : 'Nadie coincide con la búsqueda o el filtro.',
                      style: TipografiaDoyang.celda(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                  )
                else
                  for (final al in candidatosFiltrados) ...<Widget>[
                    _FilaCandidatoExamen(
                      alumno: al,
                      convocatoria: convocatoria,
                      estado: estado,
                      ctrl: ctrl,
                    ),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── SECCIÓN 3: M5 · EQUIPO E INVENTARIO DEL DOJANG ───────────────────────

  Widget _construirSeccionEquipoEInventario(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    final activos = estado.motor.alumnosActivos;
    final comprador =
        activos.where((a) => a.id == _compradorEquipoId).firstOrNull;
    final productos = estado.motor.productosEquipo.toList()
      ..sort((a, b) {
        final porNombre = a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
        return porNombre != 0 ? porNombre : a.talla.compareTo(b.talla);
      });
    final primario = Theme.of(context).colorScheme.primary;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _TarjetaSeccion(
            titulo: 'Catálogo e inventario del dojang (${productos.length})',
            subtitulo: activos.isEmpty
                ? 'Registra al menos un alumno activo para vender equipo'
                : comprador == null
                    ? 'Elige primero a quién se lo vendes'
                    : 'El cargo va a la cuenta de ${comprador.nombreCompleto}',
            accionEncabezado: OutlinedButton.icon(
              key: const Key('equipo-agregar'),
              onPressed: () => mostrarDialogoProducto(context, ctrl),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Agregar artículo'),
            ),
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (activos.isNotEmpty) ...<Widget>[
                  BuscadorAlumno(
                    llave: 'equipo',
                    motor: estado.motor,
                    etiqueta: '¿Para quién es?',
                    elegidoId: _compradorEquipoId,
                    alElegir: (al) => setState(() => _compradorEquipoId = al.id),
                    alQuitar: () => setState(() => _compradorEquipoId = null),
                  ),
                  const SizedBox(height: 12),
                ],
                if (productos.isEmpty)
                  Text(
                    'Todavía no hay artículos. Agrega el primero con su talla, su precio y cuántas piezas tienes.',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  ),
                LayoutBuilder(
                  builder: (context, c) {
                    final columnas = c.maxWidth >= 900
                        ? 3
                        : (c.maxWidth >= 560 ? 2 : 1);
                    final anchoItem =
                        (c.maxWidth - (columnas - 1) * 12) / columnas;

                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: <Widget>[
                        for (final prod in productos)
                          SizedBox(
                            width: anchoItem,
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: ColoresDoyang.papelDobok,
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(DimensionesDoyang.radioBoton),
                                ),
                                border: Border.all(
                                  color: ColoresDoyang.bordePiedra,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    prod.nombre,
                                    style: TipografiaDoyang.cuerpo(
                                      peso: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    prod.activo
                                        ? 'Talla ${prod.talla} · Stock: ${prod.existencias} disponibles'
                                        : 'Talla ${prod.talla} · Fuera de venta',
                                    style: TipografiaDoyang.metadato(
                                      color: prod.activo && prod.existencias > 0
                                          ? ColoresDoyang.tintaGrafito
                                          : ColoresDoyang.selloHong,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    formatearMxn(prod.precioCentavos),
                                    style: TipografiaDoyang.tituloSeccion(
                                      color: primario,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: <Widget>[
                                      FilledButton(
                                        key: Key('btn-pedir-recepcion-${prod.id}'),
                                        onPressed: (comprador == null ||
                                                !prod.activo ||
                                                prod.existencias <= 0)
                                            ? null
                                            : () async {
                                                if (!await confirmarVentaEquipo(
                                                  context,
                                                  producto: prod,
                                                  alumno: comprador,
                                                )) {
                                                  return;
                                                }
                                                ctrl.solicitarEquipo(
                                                  alumnoId: comprador.id,
                                                  productoId: prod.id,
                                                );
                                              },
                                        child: const Text('Vender / Apartar'),
                                      ),
                                      OutlinedButton(
                                        key: Key('equipo-editar-${prod.id}'),
                                        onPressed: () => mostrarDialogoProducto(
                                          context,
                                          ctrl,
                                          producto: prod,
                                        ),
                                        child: const Text('Editar'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo:
                'Pedidos y entregas en mostrador (${estado.motor.pedidosEquipo.length})',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (estado.motor.pedidosEquipo.isEmpty)
                  Text(
                    'Aún no hay pedidos de equipo registrados.',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  )
                else
                  for (final ped in estado.motor.pedidosEquipo)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: ColoresDoyang.papelDobok,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioInterno),
                        ),
                        border: Border.all(color: ColoresDoyang.bordePiedra),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 8,
                        children: <Widget>[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '${ped.nombreProductoSnapshot} (${ped.tallaSnapshot}) · ${formatearMxn(ped.totalCentavos)}',
                                style: TipografiaDoyang.cuerpo(
                                  peso: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${estado.motor.obtenerAlumnoPorId(ped.alumnoId).nombreCompleto} · ${_etiquetaEstadoEquipo(ped.estadoEntrega)}',
                                style: TipografiaDoyang.metadato(
                                  color: ped.estadoEntrega ==
                                          EstadoEntregaEquipo.entregado
                                      ? ColoresDoyang.jadeAprobado
                                      : ColoresDoyang.ambarTatami,
                                  peso: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          if (ped.estadoEntrega !=
                              EstadoEntregaEquipo.entregado)
                            FilledButton(
                              key: Key('btn-entregar-pedido-${ped.id}'),
                              onPressed: () =>
                                  ctrl.entregarEquipoEnMostrador(ped.id),
                              child: const Text('Entregar equipo en mostrador'),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── SECCIÓN 4: M6 · TORNEOS E INTEROPERABILIDAD CUPA (D-12) ──────────────

  Widget _construirSeccionTorneosYCupa(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    // Lo que registra un instructor en su aparato no lo recibe recepción.
    final puedeEditar = estado.puedeOrganizarExamenes;
    final nuevoTorneo = OutlinedButton.icon(
      key: const Key('torneo-nuevo'),
      onPressed: () async {
        final id = await mostrarDialogoTorneo(context, ctrl);
        if (id != null && mounted) setState(() => _torneoElegidoId = id);
      },
      icon: const Icon(Icons.add_rounded),
      label: const Text('Nuevo torneo'),
    );
    if (estado.motor.torneos.isEmpty) {
      return SingleChildScrollView(
        child: _TarjetaSeccion(
          titulo: 'Torneos',
          accionEncabezado: puedeEditar ? nuevoTorneo : null,
          hijo: Text(
            puedeEditar
                ? 'Todavía no hay torneos. Agrega el primero con su sede, sus fechas y su cuota.'
                : 'No hay torneos programados en este momento.',
            style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
          ),
        ),
      );
    }

    final torneos = estado.motor.torneos.toList()
      ..sort((a, b) => a.fechaEventoIso.compareTo(b.fechaEventoIso));
    // Sin elegir, el próximo; si ya pasaron todos, el último.
    final torneo =
        torneos.where((t) => t.id == _torneoElegidoId).firstOrNull ??
            torneos
                .where((t) => t.fechaEventoIso.compareTo(hoyIso()) >= 0)
                .firstOrNull ??
            torneos.last;
    final activos = estado.motor.alumnosActivos;
    final inscritos = estado.motor.inscripcionesTorneo
        .where((i) => i.torneoId == torneo.id)
        .toList();
    final seleccionadoId =
        activos.any((a) => a.id == _alumnoTorneoSeleccionadoId)
            ? _alumnoTorneoSeleccionadoId
            : null;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: DimensionesDoyang.espacioSm,
            runSpacing: DimensionesDoyang.espacioSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (torneos.length > 1)
                for (final t in torneos)
                  ChoiceChip(
                    key: Key('torneo-elegir-${t.id}'),
                    label: Text('${fechaLegible(t.fechaEventoIso)} · ${t.nombre}'),
                    selected: t.id == torneo.id,
                    onSelected: (_) => setState(() => _torneoElegidoId = t.id),
                  ),
              if (puedeEditar) ...<Widget>[
                nuevoTorneo,
                OutlinedButton.icon(
                  key: const Key('torneo-editar'),
                  onPressed: () =>
                      mostrarDialogoTorneo(context, ctrl, torneo: torneo),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar torneo'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo: '${torneo.nombre} · ${torneo.sede}',
            subtitulo:
                'Evento ${fechaLegible(torneo.fechaEventoIso)} · Límite ${fechaLegible(torneo.fechaLimiteInscripcionIso)} · Cuota ${formatearMxn(torneo.cuotaCentavos)}',
            accionEncabezado: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton(
                  onPressed: () => ctrl.exportarTorneoCupaJson(torneo.id),
                  child: const Text('Exportar inscritos JSON CUPA'),
                ),
                OutlinedButton(
                  onPressed: () => ctrl.exportarTorneoCupaCsv(torneo.id),
                  child: const Text('Exportar inscritos CSV CUPA'),
                ),
              ],
            ),
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (!torneo.abierto)
                  Text(
                    'Las inscripciones están cerradas.',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.ambarTatami,
                      peso: FontWeight.w700,
                    ),
                  )
                else if (activos.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.superficieAlterna,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(DimensionesDoyang.radioBoton),
                      ),
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        SizedBox(
                          width: 340,
                          child: BuscadorAlumno(
                            llave: 'torneo',
                            motor: estado.motor,
                            etiqueta: 'Competidor',
                            elegidoId: seleccionadoId,
                            // El peso es de cada quien: no se queda el del anterior.
                            alElegir: (al) => setState(() {
                              _alumnoTorneoSeleccionadoId = al.id;
                              _pesoTorneoCtrl.text =
                                  al.pesoKgOpcional?.toString() ?? '';
                              _errorPesoTorneo = null;
                            }),
                            alQuitar: () => setState(() {
                              _alumnoTorneoSeleccionadoId = null;
                              _pesoTorneoCtrl.clear();
                              _errorPesoTorneo = null;
                            }),
                          ),
                        ),
                        SizedBox(
                          width: 210,
                          child: DropdownButtonFormField<ModalidadTorneo>(
                            initialValue: _modalidadTorneoRecepcion,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Modalidad',
                            ),
                            items: <DropdownMenuItem<ModalidadTorneo>>[
                              for (final m in ModalidadTorneo.values)
                                DropdownMenuItem<ModalidadTorneo>(
                                  value: m,
                                  child: Text(
                                    EtiquetasDominioDoyang.modalidadTorneo(m),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _modalidadTorneoRecepcion = v);
                              }
                            },
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: TextField(
                            key: const Key('torneo-peso-recepcion'),
                            controller: _pesoTorneoCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Peso (kg)',
                              errorText: _errorPesoTorneo,
                              errorMaxLines: 2,
                            ),
                          ),
                        ),
                        FilledButton(
                          onPressed: seleccionadoId == null
                              ? null
                              : () async {
                                  final peso = double.tryParse(
                                    _pesoTorneoCtrl.text.trim().replaceAll(',', '.'),
                                  );
                                  final bien =
                                      peso != null && peso >= 10 && peso <= 250;
                                  setState(
                                    () => _errorPesoTorneo = bien
                                        ? null
                                        : 'Escribe su peso, por ejemplo 34.5.',
                                  );
                                  if (!bien) return;
                                  final alumno =
                                      estado.motor.obtenerAlumnoPorId(seleccionadoId);
                                  final nombre = alumno.nombreCompleto;
                                  final cuota =
                                      estado.motor.precioTorneoDe(alumno, torneo);
                                  final ok = await confirmarAutorizacionTutor(
                                    context,
                                    titulo: '¿Inscribir a $nombre en ${torneo.nombre}?',
                                    detalle:
                                        'Se registra que su tutor firmó la carta '
                                        'responsiva. '
                                        '${cuota == 0 ? "No paga este torneo." : "Se mandan ${formatearMxn(cuota)} a caja."}',
                                    textoBoton: 'Sí, inscribir',
                                  );
                                  if (!ok) return;
                                  ctrl.inscribirATorneo(
                                    torneoId: torneo.id,
                                    alumnoId: seleccionadoId,
                                    modalidad: _modalidadTorneoRecepcion,
                                    pesoKg: peso,
                                    categoriaDivision: 'División Oficial WT',
                                    responsivaTutorAceptada: true,
                                  );
                                },
                          child: const Text('Inscribir competidor'),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                if (inscritos.isEmpty)
                  Text(
                    'Aún no hay competidores inscritos en este torneo.',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  )
                else
                  for (final insc in inscritos)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: ColoresDoyang.papelDobok,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioInterno),
                        ),
                        border: Border.all(color: ColoresDoyang.bordePiedra),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 8,
                        children: <Widget>[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  Text(
                                    estado.motor
                                        .obtenerAlumnoPorId(insc.alumnoId)
                                        .nombreCompleto,
                                    style: TipografiaDoyang.cuerpo(
                                      peso: FontWeight.w700,
                                    ),
                                  ),
                                  BeltWidget(
                                    grado: estado.motor.obtenerGradoPorId(
                                      insc.gradoIdAlInscribir,
                                    ),
                                    minimalista: true,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${insc.pesoKgRegistrado.toStringAsFixed(1)} kg · ${EtiquetasDominioDoyang.modalidadTorneo(insc.modalidad)} · Resultado: ${EtiquetasDominioDoyang.medallaTorneo(insc.medalla)}',
                                style: TipografiaDoyang.metadato(),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 6,
                            children: <Widget>[
                              for (final med in <MedallaTorneo>[
                                MedallaTorneo.oro,
                                MedallaTorneo.plata,
                                MedallaTorneo.bronce,
                              ])
                                ChoiceChip(
                                  label: Text(
                                    EtiquetasDominioDoyang.medallaTorneo(med),
                                  ),
                                  selected: insc.medalla == med,
                                  onSelected: (_) => ctrl.registrarMedalla(
                                    inscripcionTorneoId: insc.id,
                                    medalla: med,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                if (estado.textoExportadoReciente != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.papelDobok,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(DimensionesDoyang.radioInterno),
                      ),
                      border: Border.all(color: ColoresDoyang.bordePiedra),
                    ),
                    child: SelectableText(
                      estado.textoExportadoReciente!,
                      style: TipografiaDoyang.ticketMonoespaciado(
                        compacto: true,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── SECCIÓN 5: PERSONALIZACIÓN E IDENTIDAD DE LA ACADEMIA ────────────────

  Widget _construirSeccionPersonalizacionDojang(
    BuildContext context,
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (estado.motor.tieneDatosDeEjemplo &&
              estado.rolActivo == RolUsuario.dueno) ...<Widget>[
            _TarjetaSeccion(
              titulo: 'Estás viendo datos de ejemplo',
              subtitulo:
                  'Cuando termines de probar, quítalos y registra a tus alumnos',
              accionEncabezado: FilledButton(
                key: const Key('empezar-academia'),
                onPressed: () => empezarConMiAcademia(context, ctrl),
                child: const Text('Empezar con mi academia'),
              ),
              hijo: const SizedBox.shrink(),
            ),
            const SizedBox(height: 14),
          ],
          SeccionAjustesDoyang(estado: estado, ctrl: ctrl),
        ],
      ),
    );
  }

  Future<void> _compartirTicketWhatsApp(
    BuildContext context,
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    TicketPago ticket,
  ) async {
    final tutor = estado.motor.tutores
        .where((t) => t.id == ticket.tutorId)
        .firstOrNull;
    final tel10 = normalizarWhatsapp10Digitos(tutor?.telefonoWhatsapp ?? '');
    final metodo =
        ticket.metodoPago == MetodoPago.efectivo ? 'Efectivo' : 'Transferencia';
    final conceptos = ticket.lineas
        .map((l) => '• ${l.concepto}: ${formatearMxn(l.montoAbonadoCentavos)}')
        .join('\n');
    final mensaje = '''Recibo de pago · ${estado.motor.academia.nombre}
Folio: ${ticket.folio}
Fecha: ${ticket.emitidoEnIso.split('T').first}
Tutor: ${tutor?.nombreCompleto ?? ''}
Método: $metodo
$conceptos
Total pagado: ${formatearMxn(ticket.totalPagadoCentavos)}''';

    await Clipboard.setData(ClipboardData(text: mensaje));
    if (tel10 == null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'La familia no tiene WhatsApp registrado. El recibo se copió para que lo pegues.',
          ),
        ),
      );
    }
    if (tutor != null) {
      await GeneradorPdfTicket.compartirPdfWhatsApp(
        ticket: ticket,
        academia: estado.motor.academia,
        nombreTutor: tutor.nombreCompleto,
        nombreAlumno: ticket.lineas.isNotEmpty
            ? ticket.lineas.first.alumnoNombre
            : tutor.nombreCompleto,
        mensaje: mensaje,
      );
    }
    if (tel10 != null) {
      final url =
          'https://wa.me/52$tel10?text=${Uri.encodeComponent(mensaje)}';
      await abrirEnlaceExterno(url);
    }
  }

  Widget _construirSeccionGruposYHorarios(
    BuildContext context,
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    return SingleChildScrollView(
      child: SeccionGruposDoyang(estado: estado, ctrl: ctrl),
    );
  }

  Widget _construirSeccionNominaYPuestos(
    BuildContext context,
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    if (estado.rolActivo != RolUsuario.dueno) {
      return _TarjetaSeccion(
        titulo: 'Acceso restringido',
        subtitulo: 'Solo el dueño (jefe general) puede ver la nómina y los sueldos.',
        hijo: const SizedBox.shrink(),
      );
    }
    return _SeccionNominaYPuestos(estado: estado, ctrl: ctrl);
  }
}

/// BUG-012: Diálogo con ciclo de vida propio que libera sus `TextEditingController`
/// en `dispose()` y valida entradas antes de cerrar.
class _DialogoEditarGradoDoyang extends StatefulWidget {
  final GradoCinta grado;
  final ControladorDoyang ctrl;

  const _DialogoEditarGradoDoyang({
    required this.grado,
    required this.ctrl,
  });

  @override
  State<_DialogoEditarGradoDoyang> createState() =>
      _DialogoEditarGradoDoyangState();
}

class _DialogoEditarGradoDoyangState extends State<_DialogoEditarGradoDoyang> {
  late final TextEditingController _clasesCtrl;
  late final TextEditingController _mesesCtrl;
  late final TextEditingController _costoCtrl;
  String? _errorValidacion;

  @override
  void initState() {
    super.initState();
    _clasesCtrl = TextEditingController(
      text: widget.grado.asistenciasMinimas.toString(),
    );
    _mesesCtrl = TextEditingController(
      text: widget.grado.mesesMinimos.toString(),
    );
    _costoCtrl = TextEditingController(
      text: (widget.grado.costoExamenCentavos / 100).toStringAsFixed(
        widget.grado.costoExamenCentavos % 100 == 0 ? 0 : 2,
      ),
    );
  }

  @override
  void dispose() {
    _clasesCtrl.dispose();
    _mesesCtrl.dispose();
    _costoCtrl.dispose();
    super.dispose();
  }

  void _guardar() {
    final nuevasClases = int.tryParse(_clasesCtrl.text.trim());
    final nuevosMeses = int.tryParse(_mesesCtrl.text.trim());
    final textoCosto = _costoCtrl.text.trim();
    final nuevoCostoCentavos = textoCosto == '0' || textoCosto == '0.00'
        ? 0
        : parsearMontoMxnACentavosSeguro(textoCosto);

    if (nuevasClases == null ||
        nuevasClases < 0 ||
        nuevosMeses == null ||
        nuevosMeses < 0 ||
        nuevoCostoCentavos == null) {
      setState(() {
        _errorValidacion =
            'Verifica que clases, meses y costo sean números válidos (>= 0).';
      });
      return;
    }

    final ok = widget.ctrl.guardarGradoPersonalizado(
      GradoCinta(
        id: widget.grado.id,
        orden: widget.grado.orden,
        codigo: widget.grado.codigo,
        nombre: widget.grado.nombre,
        colorBaseHex: widget.grado.colorBaseHex,
        colorPuntaHex: widget.grado.colorPuntaHex,
        esPoom: widget.grado.esPoom,
        mesesMinimos: nuevosMeses,
        asistenciasMinimas: nuevasClases,
        costoExamenCentavos: nuevoCostoCentavos,
      ),
    );
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Editar ${widget.grado.codigo} · ${widget.grado.nombre}',
        style: TipografiaDoyang.tituloSeccion(),
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            BeltWidget(
              grado: widget.grado,
              compacto: true,
              mostrarEtiqueta: false,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _clasesCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Clases mínimas requeridas',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _mesesCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Meses mínimos en el grado',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _costoCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Costo de examen (MXN)',
              ),
            ),
            if (_errorValidacion != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _errorValidacion!,
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.selloHong,
                  peso: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardar,
          child: const Text('Guardar grado'),
        ),
      ],
    );
  }
}

class _FilaCandidatoExamen extends StatelessWidget {
  final Alumno alumno;
  final ConvocatoriaExamen convocatoria;
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;

  const _FilaCandidatoExamen({
    required this.alumno,
    required this.convocatoria,
    required this.estado,
    required this.ctrl,
  });

  Future<bool> _confirmarSinCalificar(
    BuildContext context, {
    required bool falto,
    required bool conBloque,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Aprobar sin calificar?'),
          content: Text(
            '${falto ? '${alumno.nombreCompleto} está marcado con falta.' : conBloque ? 'A ${alumno.nombreCompleto} le toca pasar con el sinodal.' : '${alumno.nombreCompleto} no tiene calificaciones.'} '
            'Si sigues, sube de cinta ahora, sin calificaciones.',
          ),
          actions: <Widget>[
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            OutlinedButton(
              key: const Key('confirmar-aprobar-sin-calificar'),
              style: EstilosBotonDoyang.destructivo(),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Aprobar sin calificar'),
            ),
          ],
        ),
      ) ??
      false;

  void _inscribir(BuildContext context, DictamenElegibilidad dictamen) =>
      inscribirConDialogo(
        context,
        ctrl: ctrl,
        convocatoria: convocatoria,
        alumno: alumno,
        dictamen: dictamen,
      );

  @override
  Widget build(BuildContext context) {
    final dictamen = estado.motor.elegibilidadPara(convocatoria, alumno.id);
    final inscripcion = estado.motor.inscripcionesExamen
        .where(
          (i) =>
              i.convocatoriaId == convocatoria.id && i.alumnoId == alumno.id,
        )
        .firstOrNull;
    final cargoExamen = inscripcion == null
        ? null
        : estado.motor.cargos
            .where((c) => c.id == inscripcion.cargoId)
            .firstOrNull;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ColoresDoyang.papelDobok,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioBoton),
        ),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                alumno.nombreCompleto,
                style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              // Transición minimalista de cintas sin barra pesada de ancho completo
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  BeltWidget(
                    grado: dictamen.gradoActual,
                    minimalista: true,
                  ),
                  if (dictamen.siguienteGrado != null) ...<Widget>[
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: ColoresDoyang.tintaGrafito,
                    ),
                    BeltWidget(
                      grado: dictamen.siguienteGrado!,
                      minimalista: true,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                dictamen.elegible
                    ? 'Elegible ✓ (${dictamen.asistenciasActuales}/${dictamen.asistenciasRequeridas} clases · ${dictamen.mesesTranscurridos}/${dictamen.mesesRequeridos} meses · Pagos al día)'
                    : 'Pendiente: ${dictamen.motivos.join(" · ")}',
                style: TipografiaDoyang.metadato(
                  color: dictamen.elegible
                      ? ColoresDoyang.jadeAprobado
                      : ColoresDoyang.ambarTatami,
                  peso: FontWeight.w700,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              if (inscripcion == null &&
                  dictamen.siguienteGrado != null &&
                  !convocatoria.cerrada &&
                  (dictamen.elegible || estado.esDueno))
                dictamen.elegible
                    ? FilledButton(
                        key: Key('btn-inscribir-examen-${alumno.id}'),
                        onPressed: () => _inscribir(context, dictamen),
                        child: const Text('Inscribir a examen'),
                      )
                    : FilledButton(
                        key: Key('btn-autorizar-examen-${alumno.id}'),
                        style: FilledButton.styleFrom(
                          backgroundColor: ColoresDoyang.tintaCinturonNegro,
                        ),
                        onPressed: () async {
                          final ok = await confirmarAutorizacionTutor(
                            context,
                            titulo: '¿Aceptar a ${alumno.nombreCompleto} con excepción?',
                            detalle:
                                'No cumple todos los requisitos. Se inscribirá al '
                                'examen y se generará su cargo.',
                            textoBoton: 'Sí, aceptar',
                          );
                          if (!ok) return;
                          ctrl.inscribirAExamen(
                            convocatoriaId: convocatoria.id,
                            alumnoId: alumno.id,
                            consentimientoTutorAceptado: true,
                            excepcionAutorizada: true,
                          );
                        },
                        child: const Text('Aceptar con excepción'),
                      ),
              if (inscripcion != null && inscripcion.excepcionAutorizada) ...<Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoJadeSuave,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '✓ Aceptado con excepción',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.jadeAprobado,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
                if (inscripcion.evaluacionOpcional == null &&
                    !convocatoria.cerrada)
                  OutlinedButton(
                    key: Key('btn-deshacer-excepcion-${alumno.id}'),
                    onPressed: () =>
                        ctrl.deshacerInscripcionExamen(inscripcion.id),
                    child: const Text('Deshacer'),
                  ),
              ],
              if (inscripcion != null && cargoExamen != null)
                if (!cargoExamen.estaLiquidado)
                  OutlinedButton(
                    key: Key('btn-pagar-examen-${alumno.id}'),
                    onPressed: () =>
                        _cobrarExamen(estado, ctrl, alumno, cargoExamen),
                    child: Text(
                      'Cobrar en efectivo (${formatearMxn(cargoExamen.saldoCentavos)})',
                    ),
                  )
                else
                  const OutlinedButton(
                    onPressed: null,
                    child: Text('Derecho pagado'),
                  ),
              if (inscripcion != null &&
                  cargoExamen != null &&
                  !cargoExamen.estaLiquidado)
                OutlinedButton(
                  key: Key('btn-pagar-examen-transferencia-${alumno.id}'),
                  onPressed: () async {
                    final referencia = await pedirReferenciaTransferencia(
                      context,
                      titulo: 'Examen de ${alumno.nombreCompleto}',
                      montoCentavos: cargoExamen.saldoCentavos,
                    );
                    if (referencia == null || !context.mounted) return;
                    _cobrarExamen(
                      estado,
                      ctrl,
                      alumno,
                      cargoExamen,
                      referencia: referencia,
                    );
                  },
                  child: const Text('Cobrar por transferencia'),
                ),
              if (inscripcion != null &&
                  cargoExamen != null &&
                  cargoExamen.estaLiquidado &&
                  inscripcion.evaluacionOpcional == null &&
                  estado.esDueno)
                FilledButton(
                  key: Key('btn-aprobar-examen-${alumno.id}'),
                  style: EstilosBotonDoyang.confirmacionJade(),
                  onPressed: () async {
                    final ultimo = _ultimoCobroExamen[alumno.id];
                    if (ultimo != null &&
                        DateTime.now().difference(ultimo) <
                            const Duration(milliseconds: 150)) {
                      return;
                    }
                    // Un toque por error no debe subirlo de cinta: siempre se
                    // confirma (20 dic).
                    if (!await _confirmarSinCalificar(
                      context,
                      falto: inscripcion.falto,
                      conBloque: inscripcion.bloqueOpcional != null,
                    )) {
                      return;
                    }
                    ctrl.evaluarAlumnoEnExamen(
                      inscripcionExamenId: inscripcion.id,
                      dictamen: true,
                      observaciones: 'Aprobado en examen oficial de dojang.',
                    );
                  },
                  child: const Text('Aprobar y promover cinta'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BarraNavegacionHorizontalMovil extends StatefulWidget {
  final int indiceActivo;
  final bool esDueno;
  final ValueChanged<int> alSeleccionar;

  const _BarraNavegacionHorizontalMovil({
    required this.indiceActivo,
    required this.esDueno,
    required this.alSeleccionar,
  });

  @override
  State<_BarraNavegacionHorizontalMovil> createState() =>
      _BarraNavegacionHorizontalMovilState();
}

class _BarraNavegacionHorizontalMovilState
    extends State<_BarraNavegacionHorizontalMovil> {
  @override
  Widget build(BuildContext context) {
    final indicesVisibles = seccionesDelGrupo(
      grupoDeSeccion(widget.indiceActivo),
      esDueno: widget.esDueno,
    );
    // Mismo menú que Tatami: botones claros con palomita en una sola fila.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: <Widget>[
          for (final i in indicesVisibles)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                key: Key('nav-recepcion-$i'),
                label: Text(_BarraNavegacionLateral._destinos[i].$2),
                selected: i == widget.indiceActivo,
                onSelected: (_) => widget.alSeleccionar(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarraNavegacionLateral extends StatelessWidget {
  final bool compacto;
  final int indiceActivo;
  final bool esDueno;
  final bool sincronizando;
  final int pendientesOutbox;
  final bool faltaElegir;
  final ValueChanged<int> alSeleccionar;
  final bool conectada;
  final VoidCallback alSincronizar;

  const _BarraNavegacionLateral({
    required this.compacto,
    required this.indiceActivo,
    required this.esDueno,
    required this.sincronizando,
    required this.pendientesOutbox,
    required this.faltaElegir,
    required this.alSeleccionar,
    required this.conectada,
    required this.alSincronizar,
  });

  static const _destinos = <(String, String, IconData, IconData)>[
    (
      '[F2] Caja',
      'Caja',
      Icons.point_of_sale_outlined,
      Icons.point_of_sale_rounded,
    ),
    (
      'Integrantes y Familias',
      'Integrantes',
      Icons.groups_outlined,
      Icons.groups_rounded,
    ),
    (
      'Exámenes y Cintas',
      'Exámenes',
      Icons.workspace_premium_outlined,
      Icons.workspace_premium_rounded,
    ),
    (
      'Equipo y Tienda',
      'Equipo',
      Icons.checkroom_outlined,
      Icons.checkroom_rounded,
    ),
    (
      'Torneos CUPA',
      'Torneos',
      Icons.emoji_events_outlined,
      Icons.emoji_events_rounded,
    ),
    (
      'Ajustes de Academia',
      'Ajustes',
      Icons.tune_outlined,
      Icons.tune_rounded,
    ),
    (
      'Grupos y Horarios',
      'Grupos',
      Icons.schedule_outlined,
      Icons.schedule_rounded,
    ),
    (
      'Nómina y Puestos',
      'Nómina',
      Icons.payments_outlined,
      Icons.payments_rounded,
    ),
    (
      'Precio de Exámenes',
      'Precios',
      Icons.price_change_outlined,
      Icons.price_change_rounded,
    ),
  ];

  Widget _construirItem(BuildContext context, int i) {
    final activo = i == indiceActivo;
    final destino = _destinos[i];
    final primario = Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        selected: activo,
        label: destino.$1,
        child: Material(
          color: ColoresDoyang.transparente,
          child: InkWell(
            key: Key('nav-recepcion-$i'),
            onTap: () => alSeleccionar(i),
            borderRadius: const BorderRadius.all(Radius.circular(10)),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: DimensionesDoyang.objetivoTactilMinimo,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: compacto ? 2 : 10,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: activo ? primario : ColoresDoyang.transparente,
                borderRadius: const BorderRadius.all(Radius.circular(10)),
              ),
              child: compacto
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          activo ? destino.$4 : destino.$3,
                          color: ColoresDoyang.papelDobok,
                          size: 20,
                        ),
                        const SizedBox(height: 2),
                        // Se encoge un poco antes que cortar el nombre.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            destino.$2,
                            maxLines: 1,
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.papelDobok,
                              peso: activo ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: <Widget>[
                        Icon(
                          activo ? destino.$4 : destino.$3,
                          color: ColoresDoyang.papelDobok,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            destino.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TipografiaDoyang.celda(
                              color: ColoresDoyang.papelDobok,
                              peso: activo ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: compacto
          ? DimensionesDoyang.anchoRailCompacto
          : DimensionesDoyang.anchoSidebarExpandido,
      color: ColoresDoyang.tintaCinturonNegro,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: ListView(
              children: <Widget>[
                for (final i in seccionesDelGrupo(
                  grupoDeSeccion(indiceActivo),
                  esDueno: esDueno,
                ))
                  _construirItem(context, i),
              ],
            ),
          ),
          // BUG-019 y BUG-008: Botón de sincronización accesible (>= 48 dp) con candado
          Tooltip(
            message: faltaElegir
                ? 'Elegir con qué datos seguir'
                : conectada
                    ? 'Sincronizar con el servidor'
                    : 'Conectar servidor',
            excludeFromSemantics: true,
            child: Semantics(
            button: true,
            label: faltaElegir
                ? 'Elegir con qué datos seguir'
                : conectada
                ? 'Sincronizar con el servidor'
                : 'Conectar esta computadora con el servidor',
            child: Material(
              color: ColoresDoyang.transparente,
              child: InkWell(
                key: const Key('btn-sincronizar-outbox'),
                onTap: sincronizando ? null : alSincronizar,
                borderRadius: const BorderRadius.all(Radius.circular(10)),
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: DimensionesDoyang.objetivoTactilMinimo,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: !conectada || faltaElegir || pendientesOutbox > 0
                        ? ColoresDoyang.ambarTatami
                        : ColoresDoyang.jadeAprobado,
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        sincronizando
                            ? Icons.sync_rounded
                            : !conectada
                                ? Icons.cloud_off_rounded
                                : faltaElegir
                                ? Icons.rule_rounded
                                : pendientesOutbox == 0
                                ? Icons.cloud_done_rounded
                                : Icons.cloud_upload_rounded,
                        size: 17,
                        color: ColoresDoyang.superficieTatami,
                      ),
                      if (!compacto) ...<Widget>[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            sincronizando
                                ? 'Sincronizando...'
                                : !conectada
                                    ? 'Conectar servidor'
                                    : faltaElegir
                                    ? 'Elegir datos'
                                    : pendientesOutbox == 0
                                    ? 'Sincronizado'
                                    : 'Subir cola ($pendientesOutbox)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.superficieTatami,
                              peso: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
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

class _TarjetaSeccion extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final Widget? accionEncabezado;
  final Widget hijo;

  const _TarjetaSeccion({
    super.key,
    required this.titulo,
    this.subtitulo,
    this.accionEncabezado,
    required this.hijo,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      padding: const EdgeInsets.all(16),
      child: Material(
        color: ColoresDoyang.transparente,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      titulo,
                      style: TipografiaDoyang.subtituloSeccion(),
                    ),
                    if (subtitulo != null) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitulo!,
                        style: TipografiaDoyang.metadato(),
                      ),
                    ],
                  ],
                ),
                ?accionEncabezado,
              ],
            ),
            const SizedBox(height: 14),
            hijo,
          ],
        ),
      ),
    );
  }
}

class _IndicadorResumen extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final bool destacado;

  const _IndicadorResumen({
    required this.etiqueta,
    required this.valor,
    this.destacado = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(etiqueta, style: TipografiaDoyang.metadato()),
        Text(
          valor,
          style: destacado
              ? TipografiaDoyang.tituloSeccion(
                  color: ColoresDoyang.jadeAprobado,
                )
              : TipografiaDoyang.cuerpo(peso: FontWeight.w700),
        ),
      ],
    );
  }
}

String _etiquetaEstadoEquipo(EstadoEntregaEquipo estado) {
  switch (estado) {
    case EstadoEntregaEquipo.pendientePago:
      return 'Pago pendiente · Pendiente de entregar';
    case EstadoEntregaEquipo.pagadoPendienteEntrega:
      return 'Pagado · Listo para recoger en mostrador';
    case EstadoEntregaEquipo.entregado:
      return 'Pagado y Entregado';
    case EstadoEntregaEquipo.cancelado:
      return 'Cancelado';
  }
}

class _DialogoPuesto extends StatefulWidget {
  final PuestoPersonal puesto;

  /// Personas activas con este puesto.
  final int personas;

  const _DialogoPuesto({required this.puesto, required this.personas});

  @override
  State<_DialogoPuesto> createState() => _DialogoPuestoState();
}

class _DialogoPuestoState extends State<_DialogoPuesto> {
  late final _nombre = TextEditingController(text: widget.puesto.nombre);
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activo = widget.puesto.activo;
    return AlertDialog(
      title: const Text('Editar puesto'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const Key('input-editar-puesto'),
              controller: _nombre,
              decoration: InputDecoration(labelText: 'Nombre', errorText: _error),
            ),
            const SizedBox(height: 12),
            Text(
              !activo
                  ? 'Está inactivo: no aparece al agregar personal.'
                  : widget.personas == 0
                      ? 'Si lo desactivas, ya no aparece al agregar personal.'
                      : 'Lo tienen ${widget.personas} persona(s). Si lo desactivas, '
                          'conservan su puesto, pero ya no aparece al agregar personal.',
              style: TipografiaDoyang.metadato(),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          key: const Key('btn-alternar-puesto'),
          onPressed: () => Navigator.of(context)
              .pop((nombre: widget.puesto.nombre, activo: !activo)),
          child: Text(activo ? 'Desactivar' : 'Activar'),
        ),
        FilledButton(
          key: const Key('btn-guardar-nombre-puesto'),
          onPressed: () {
            final nombre = _nombre.text.trim();
            if (nombre.isEmpty) {
              setState(() => _error = 'Escribe el nombre del puesto.');
              return;
            }
            Navigator.of(context).pop((nombre: nombre, activo: activo));
          },
          child: const Text('Guardar nombre'),
        ),
      ],
    );
  }
}

class _SeccionNominaYPuestos extends StatefulWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;

  const _SeccionNominaYPuestos({required this.estado, required this.ctrl});

  @override
  State<_SeccionNominaYPuestos> createState() => _SeccionNominaYPuestosState();
}

class _SeccionNominaYPuestosState extends State<_SeccionNominaYPuestos> {
  final _puestoCtrl = TextEditingController();
  final _personaNombreCtrl = TextEditingController();
  final _sueldoCtrl = TextEditingController();
  String? _puestoId;
  PeriodoSueldo _periodo = PeriodoSueldo.semanal;
  String? _errorPuesto;
  String? _errorPersona;
  String? _errorSueldo;

  Future<void> _pagoExtra(PersonalAcademia persona) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registrar pago extra'),
        content: Text(
          'Se anota un pago de ${formatearMxn(persona.montoSueldoCentavos)} a '
          '${persona.nombre}, aparte de los de este mes.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-confirmar-pago-extra'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Registrar'),
          ),
        ],
      ),
    );
    if (si == true) widget.ctrl.registrarPagoSueldo(personalId: persona.id);
  }

  Future<void> _editarPuesto(PuestoPersonal puesto) async {
    final cambio = await showDialog<({String nombre, bool activo})>(
      context: context,
      builder: (_) => _DialogoPuesto(
        puesto: puesto,
        personas: widget.estado.motor.personalAcademia
            .where((p) => p.activo && p.puestoId == puesto.id)
            .length,
      ),
    );
    if (cambio == null || !mounted) return;
    widget.ctrl.guardarPuestoPersonal(
      id: puesto.id,
      nombre: cambio.nombre,
      activo: cambio.activo,
    );
  }

  @override
  void dispose() {
    _puestoCtrl.dispose();
    _personaNombreCtrl.dispose();
    _sueldoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motor = widget.estado.motor;
    final puestos = motor.puestosPersonal;
    final personal = motor.personalAcademia;
    final activos = puestos.where((p) => p.activo).toList();
    // El elegido pudo quedar inactivo: se pasa al primero que siga activo.
    final puestoSeleccionado = activos.any((p) => p.id == _puestoId)
        ? _puestoId
        : activos.firstOrNull?.id;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _TarjetaSeccion(
            titulo: 'Puestos configurables (${puestos.length})',
            subtitulo: 'Agrega puestos. Toca uno para cambiarle el nombre o desactivarlo.',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                LayoutBuilder(
                  builder: (context, c) {
                    final campo = TextField(
                      key: const Key('input-nomina-puesto'),
                      controller: _puestoCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nuevo puesto',
                        errorText: _errorPuesto,
                      ),
                    );
                    final boton = FilledButton(
                      key: const Key('btn-crear-puesto'),
                      style: c.maxWidth < 600
                          ? FilledButton.styleFrom(
                              minimumSize: const Size(double.infinity, 48),
                            )
                          : null,
                      onPressed: () {
                        final vacio = _puestoCtrl.text.trim().isEmpty;
                        setState(
                          () => _errorPuesto =
                              vacio ? 'Escribe el nombre del puesto.' : null,
                        );
                        if (vacio) return;
                        if (widget.ctrl
                            .guardarPuestoPersonal(nombre: _puestoCtrl.text)) {
                          _puestoCtrl.clear();
                        }
                      },
                      child: const Text('Agregar puesto'),
                    );
                    if (c.maxWidth < 600) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          campo,
                          const SizedBox(height: 8),
                          boton,
                        ],
                      );
                    }
                    return Row(
                      children: <Widget>[
                        Expanded(child: campo),
                        const SizedBox(width: 8),
                        boton,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final p in puestos)
                      InputChip(
                        key: Key('puesto-${p.id}'),
                        label: Text(p.activo ? p.nombre : '${p.nombre} (Inactivo)'),
                        selected: p.activo,
                        onPressed: () => _editarPuesto(p),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo: 'Personal y sueldos (${personal.length})',
            subtitulo: 'Solo visible para el dueño. Registra pagos e historial por integrante.',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    SizedBox(
                      width: 220,
                      child: TextField(
                        key: const Key('input-personal-nombre'),
                        controller: _personaNombreCtrl,
                        decoration: InputDecoration(
                          labelText: 'Nombre completo',
                          errorText: _errorPersona,
                          errorMaxLines: 2,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<String>(
                        // Con otra lista de puestos se arma de nuevo.
                        key: ValueKey<String>(
                          'puesto-personal-${activos.map((p) => p.id).join('|')}',
                        ),
                        initialValue: puestoSeleccionado,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Puesto'),
                        items: <DropdownMenuItem<String>>[
                          for (final p in activos)
                            DropdownMenuItem(value: p.id, child: Text(p.nombre)),
                        ],
                        onChanged: (v) => setState(() => _puestoId = v),
                      ),
                    ),
                    SizedBox(
                      width: 140,
                      child: TextField(
                        key: const Key('input-personal-sueldo'),
                        controller: _sueldoCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Sueldo (MXN)',
                          errorText: _errorSueldo,
                          errorMaxLines: 3,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 160,
                      child: DropdownButtonFormField<PeriodoSueldo>(
                        initialValue: _periodo,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Periodo'),
                        items: <DropdownMenuItem<PeriodoSueldo>>[
                          for (final per in PeriodoSueldo.values)
                            DropdownMenuItem(value: per, child: Text(per.etiqueta)),
                        ],
                        onChanged: (v) => setState(() => _periodo = v ?? PeriodoSueldo.semanal),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    key: const Key('btn-agregar-personal'),
                    onPressed: puestoSeleccionado == null
                        ? () => setState(
                              () => _errorPuesto =
                                  'Primero agrega o activa un puesto.',
                            )
                        : () {
                            final centavos = parsearMontoMxnACentavosSeguro(_sueldoCtrl.text);
                            final sinNombre = _personaNombreCtrl.text.trim().isEmpty;
                            final sinSueldo = centavos == null || centavos <= 0;
                            setState(() {
                              _errorPersona = sinNombre ? 'Escribe el nombre.' : null;
                              _errorSueldo =
                                  sinSueldo ? 'Escribe un sueldo mayor a cero.' : null;
                            });
                            if (sinNombre || sinSueldo) return;
                            final ok = widget.ctrl.guardarPersonalAcademia(
                              nombre: _personaNombreCtrl.text,
                              puestoId: puestoSeleccionado,
                              montoSueldoCentavos: centavos,
                              periodoSueldo: _periodo,
                            );
                            if (ok) {
                              _personaNombreCtrl.clear();
                              _sueldoCtrl.clear();
                            }
                          },
                    icon: const Icon(Icons.person_add_outlined, size: 18),
                    label: const Text('Guardar en nómina'),
                  ),
                ),
                const SizedBox(height: 12),
                for (final persona in personal)
                  Builder(
                    builder: (ctx) {
                      final puesto = puestos.where((p) => p.id == persona.puestoId).firstOrNull;
                      final hoy = relojDoyang().toLocal();
                      final resumen = motor.resumenPagosMesPersonal(
                        persona.id,
                        anio: hoy.year,
                        mes: hoy.month,
                      );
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
                      final nombreMes = meses[hoy.month - 1];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          '${persona.nombre} · ${puesto?.nombre ?? 'Puesto'}',
                                          style: TipografiaDoyang.celda(peso: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${formatearMxn(persona.montoSueldoCentavos)} (${persona.periodoSueldo.etiqueta}) · Pagos de $nombreMes: ${resumen.entregados} de ${resumen.totalEsperados} entregados',
                                          style: TipografiaDoyang.metadato(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: <Widget>[
                                  OutlinedButton.icon(
                                    key: Key('btn-historial-sueldo-${persona.id}'),
                                    onPressed: () =>
                                        mostrarHistorialSueldos(context, persona.id),
                                    icon: const Icon(Icons.history_rounded, size: 17),
                                    label: const Text('Historial'),
                                  ),
                                  OutlinedButton.icon(
                                    key: Key('btn-pagar-sueldo-${persona.id}'),
                                    onPressed: () => _pagoExtra(persona),
                                    icon: const Icon(Icons.payments_outlined, size: 17),
                                    label: const Text('Pago extra'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: <Widget>[
                                  for (final casilla in resumen.casillas)
                                    FilterChip(
                                      selected: casilla.entregado,
                                      label: Text(
                                        casilla.entregado
                                            ? '${casilla.fechaIso} · Entregado (${casilla.pagoExistente?.marcadoPorNombreOpcional ?? 'Dueño'})'
                                            : casilla.fechaIso,
                                      ),
                                      avatar: Icon(
                                        casilla.entregado
                                            ? Icons.check_circle
                                            : Icons.radio_button_unchecked,
                                        size: 18,
                                        color: casilla.entregado
                                            ? ColoresDoyang.jadeAprobado
                                            : ColoresDoyang.tintaGrafito,
                                      ),
                                      onSelected: (_) async {
                                        if (!casilla.entregado) {
                                          widget.ctrl.marcarPagoMesPersonal(
                                            personalId: persona.id,
                                            anio: hoy.year,
                                            mes: hoy.month,
                                            indiceCasilla: casilla.indice,
                                            fechaCasillaIso: casilla.fechaIso,
                                          );
                                          return;
                                        }
                                        final confirmar = await showDialog<bool>(
                                          context: context,
                                          builder: (dCtx) => AlertDialog(
                                            title: const Text('Desmarcar pago'),
                                            content: Text(
                                              '¿Deseas desmarcar el pago del ${casilla.fechaIso} de ${persona.nombre} y quitarlo del historial?',
                                            ),
                                            actions: <Widget>[
                                              TextButton(
                                                onPressed: () => Navigator.of(dCtx).pop(false),
                                                child: const Text('Cancelar'),
                                              ),
                                              FilledButton(
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: ColoresDoyang.selloHong,
                                                ),
                                                onPressed: () => Navigator.of(dCtx).pop(true),
                                                child: const Text('Desmarcar'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirmar == true && casilla.pagoExistente != null) {
                                          widget.ctrl.desmarcarPagoMesPersonal(
                                            pagoSueldoId: casilla.pagoExistente!.id,
                                          );
                                        }
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
