import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/utilidades_externas.dart';
import '../theme/belt_widget.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';
import '../theme/ticket_termico_widget.dart';
import '../widgets/dialogos_servidor.dart';
import '../widgets/organizar_examen.dart';
import '../widgets/preparar_examen.dart';
import 'pantalla_inicio_doyang.dart' show parsearMontoMxnACentavosSeguro;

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
  const VistaRecepcionWindows({super.key});

  @override
  ConsumerState<VistaRecepcionWindows> createState() =>
      _VistaRecepcionWindowsState();
}

class _VistaRecepcionWindowsState extends ConsumerState<VistaRecepcionWindows> {
  MetodoPago _metodoPago = MetodoPago.efectivo;
  final TextEditingController _busquedaCtrl = TextEditingController();
  final FocusNode _busquedaFocusNode = FocusNode();
  final TextEditingController _referenciaPagoCtrl = TextEditingController();
  final TextEditingController _abonoParcialCtrl = TextEditingController();

  // Campos de alta de familia y alumno (M2 + LFPDPPP 2025)
  String? _tutorExistenteParaHermanoId;
  final TextEditingController _nombreTutorCtrl = TextEditingController();
  final TextEditingController _telefonoTutorCtrl = TextEditingController();
  final TextEditingController _telefonoAlternoTutorCtrl =
      TextEditingController();
  final TextEditingController _correoTutorCtrl = TextEditingController();
  final TextEditingController _nombreAlumnoCtrl = TextEditingController();
  final TextEditingController _apellidosAlumnoCtrl = TextEditingController();
  final TextEditingController _fechaNacAlumnoCtrl = TextEditingController();
  final TextEditingController _horarioAlumnoCtrl = TextEditingController();
  final TextEditingController _fechaCintaCtrl = TextEditingController();
  final TextEditingController _clasesCintaCtrl = TextEditingController();
  String? _gradoAltaId;
  SexoRama? _ramaAlta;

  /// Cambia al limpiar el alta, para que cinta y rama se vacíen. No cambia al
  /// elegir: el foco del teclado se perdería.
  int _vueltaAlta = 0;

  /// Examen que se eligió ver. Sin elegir, se ve el que toca.
  String? _examenElegidoId;
  final TextEditingController _tipoSangreCtrl = TextEditingController();
  final TextEditingController _alergiasCtrl = TextEditingController();
  bool _patriaPotestad = false;
  bool _avisoIntegral = false;
  bool _consentimientoSalud = false;
  bool _consentimientoFoto = false;
  bool _consentimientoPromociones = false;

  // Controles de inscripción rápida a torneo en Recepción
  String? _alumnoTorneoSeleccionadoId;
  ModalidadTorneo _modalidadTorneoRecepcion = ModalidadTorneo.ambas;
  final TextEditingController _pesoTorneoCtrl =
      TextEditingController(text: '35.0');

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
    _busquedaFocusNode.dispose();
    _referenciaPagoCtrl.dispose();
    _abonoParcialCtrl.dispose();
    _nombreTutorCtrl.dispose();
    _telefonoTutorCtrl.dispose();
    _telefonoAlternoTutorCtrl.dispose();
    _correoTutorCtrl.dispose();
    _nombreAlumnoCtrl.dispose();
    _apellidosAlumnoCtrl.dispose();
    _fechaNacAlumnoCtrl.dispose();
    _horarioAlumnoCtrl.dispose();
    _fechaCintaCtrl.dispose();
    _clasesCintaCtrl.dispose();
    _tipoSangreCtrl.dispose();
    _alergiasCtrl.dispose();
    _pesoTorneoCtrl.dispose();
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
      if (next.motor.tutores.every((t) => t.id != _tutorExistenteParaHermanoId)) {
        _tutorExistenteParaHermanoId = null;
      }
      if (prev?.solicitudFocoBusqueda != next.solicitudFocoBusqueda) {
        _busquedaFocusNode.requestFocus();
      }
    });

    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);

    return LayoutBuilder(
      builder: (context, constraints) {
        final esMovilEstrecho = constraints.maxWidth < 600;
        final usarRailCompacto = constraints.maxWidth <
            DimensionesDoyang.puntoQuiebreEscritorioCompacto;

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
    switch (estado.seccionRecepcionIndex) {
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

  Widget _construirSeccionCajaYTickets(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    double anchoDisponible,
  ) {
    final primario = Theme.of(context).colorScheme.primary;
    final tutoresActivos =
        estado.motor.tutores.where((x) => !x.bloqueadoArco).toList();
    final q = estado.filtroBusqueda.trim().toLowerCase();
    final tutoresFiltrados = q.isEmpty
        ? tutoresActivos
        : tutoresActivos.where((t) {
            final coincideTutor = t.nombreCompleto.toLowerCase().contains(q) ||
                t.telefonoWhatsapp.toLowerCase().contains(q);
            final hijos =
                estado.motor.hijosDeTutor(t.id, incluirBloqueados: false);
            final coincideHijo = hijos.any(
              (h) =>
                  h.nombreCompleto.toLowerCase().contains(q) ||
                  h.codigoQr.toLowerCase().contains(q),
            );
            return coincideTutor || coincideHijo;
          }).toList();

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
          titulo: 'Familia y estado de cuenta en mostrador',
          subtitulo: tutoresActivos.isEmpty
              ? 'No hay familias activas registradas'
              : 'Selecciona una familia o busca por nombre de alumno [F3]',
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _construirBarraBusquedaRapida(estado, ctrl),
              const SizedBox(height: 10),
              if (tutoresFiltrados.isEmpty)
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
                    for (final t in tutoresFiltrados)
                      t.id == tutor.id
                          ? FilledButton(
                              style: EstilosBotonDoyang.pastillaSeleccion(
                                activo: true,
                                primario: primario,
                              ),
                              onPressed: () => ctrl.seleccionarTutor(t.id),
                              child: Text(t.nombreCompleto),
                            )
                          : OutlinedButton(
                              style: EstilosBotonDoyang.pastillaSeleccion(
                                activo: false,
                                primario: primario,
                              ),
                              onPressed: () => ctrl.seleccionarTutor(t.id),
                              child: Text(t.nombreCompleto),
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
                    OutlinedButton(
                      onPressed: () => ctrl.aplicarMoraVencidos(),
                      child: const Text('Aplicar mora'),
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
                  final campoRef = TextField(
                    controller: _referenciaPagoCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Referencia SPEI / Autorización terminal (sin PAN ni CVV)',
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
                        Expanded(child: campoRef),
                        const SizedBox(width: 10),
                        Expanded(child: campoAbono),
                      ],
                    );
                  }
                  return Column(
                    children: <Widget>[
                      campoRef,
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
                                  final t = ctrl.cobrarCargos(
                                    tutorId: tutor.id,
                                    abonosPorCargoId: mapa,
                                    metodoPago: _metodoPago,
                                    referenciaPagoOpcional:
                                        _referenciaPagoCtrl.text,
                                  );
                                  if (t != null) {
                                    setState(_limpiarCamposCobro);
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

  void _guardarAltaFamiliaAlumno(ControladorDoyang ctrl) {
    final clases = _clasesCintaCtrl.text.trim();
    final ok = ctrl.registrarFamiliaYAlumno(
      nombreTutor: _nombreTutorCtrl.text,
      telefonoWhatsapp: _telefonoTutorCtrl.text,
      telefonoAlternoOpcional: _telefonoAlternoTutorCtrl.text,
      correoTutor: _correoTutorCtrl.text,
      parentesco: 'Tutor legal',
      declaracionPatriaPotestad: _patriaPotestad,
      aceptoAvisoIntegral: _avisoIntegral,
      consentimientoSaludExpreso: _consentimientoSalud,
      consentimientoFotoInterna: _consentimientoFoto,
      consentimientoPromociones: _consentimientoPromociones,
      nombreAlumno: _nombreAlumnoCtrl.text,
      apellidosAlumno: _apellidosAlumnoCtrl.text,
      fechaNacimientoIso: _fechaNacAlumnoCtrl.text,
      sexoRama: _ramaAlta,
      gradoActualId: _gradoAltaId,
      horarioGrupo: _horarioAlumnoCtrl.text,
      fechaUltimoGradoIso: _fechaCintaCtrl.text,
      // Lo que no sea un número no pasa como cero.
      asistenciasEnGradoActual: clases.isEmpty ? 0 : (int.tryParse(clases) ?? -1),
      tipoSangreOpcional: _tipoSangreCtrl.text,
      alergiasCuidadosOpcional: _alergiasCtrl.text,
      tutorExistenteId: _tutorExistenteParaHermanoId,
    );

    if (ok) {
      setState(() {
        _nombreTutorCtrl.clear();
        _telefonoTutorCtrl.clear();
        _telefonoAlternoTutorCtrl.clear();
        _correoTutorCtrl.clear();
        _nombreAlumnoCtrl.clear();
        _apellidosAlumnoCtrl.clear();
        _fechaNacAlumnoCtrl.clear();
        _fechaCintaCtrl.clear();
        _clasesCintaCtrl.clear();
        _gradoAltaId = null;
        _ramaAlta = null;
        _vueltaAlta++;
        _tipoSangreCtrl.clear();
        _alergiasCtrl.clear();
        // Cada familia acepta por su cuenta: nada queda marcado de la anterior.
        _patriaPotestad = false;
        _avisoIntegral = false;
        _consentimientoSalud = false;
        _consentimientoFoto = false;
        _consentimientoPromociones = false;
      });
    }
  }

  Widget _construirSeccionAlumnosYPrivacidadArco(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    final q = estado.filtroBusqueda.trim().toLowerCase();
    final alumnosFiltrados = q.isEmpty
        ? estado.motor.alumnos
        : estado.motor.alumnos.where((al) {
            return al.nombreCompleto.toLowerCase().contains(q) ||
                al.codigoQr.toLowerCase().contains(q) ||
                al.horarioGrupo.toLowerCase().contains(q);
          }).toList();
    final tutoresActivos =
        estado.motor.tutores.where((t) => !t.bloqueadoArco).toList();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _TarjetaSeccion(
            titulo:
                'Integrantes de la academia y derechos ARCO (${alumnosFiltrados.length}/${estado.motor.alumnos.length})',
            subtitulo:
                'Consulta integrantes, alertas médicas autorizadas y solicitudes LFPDPPP 2025',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _construirBarraBusquedaRapida(
                  estado,
                  ctrl,
                  pista: 'Filtrar alumno por nombre, grupo o código QR [F3]',
                ),
                const SizedBox(height: 12),
                if (alumnosFiltrados.isEmpty)
                  Text(
                    estado.motor.alumnos.isEmpty
                        ? 'Aún no hay alumnos. Registra al primero aquí abajo.'
                        : 'Ningún alumno coincide con el filtro actual.',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  )
                else
                  for (final al in alumnosFiltrados)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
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
                                    al.nombreCompleto,
                                    style: TipografiaDoyang.cuerpo(
                                      peso: FontWeight.w700,
                                    ),
                                  ),
                                  BeltWidget(
                                    grado: estado.motor
                                        .obtenerGradoPorId(al.gradoActualId),
                                    minimalista: true,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${al.horarioGrupo} · ${al.asistenciasEnGradoActual} clases · QR ${al.codigoQr} · ${al.bloqueadoArco ? "Cancelado ARCO" : "Activo"}',
                                style: TipografiaDoyang.metadato(),
                              ),
                              if (al.tieneDatosSaludSensibles) ...<Widget>[
                                const SizedBox(height: 4),
                                Text(
                                  'Alerta médica autorizada: Sangre ${al.tipoSangreOpcional ?? "-"} · ${al.alergiasCuidadosOpcional ?? "Sin alergias"}',
                                  style: TipografiaDoyang.metadato(
                                    color: ColoresDoyang.selloHong,
                                    peso: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              OutlinedButton(
                                onPressed: () =>
                                    ctrl.exportarExpedienteArco(al.tutorId),
                                child: const Text('Exportar expediente ARCO'),
                              ),
                              if (!al.bloqueadoArco)
                                OutlinedButton(
                                  style: EstilosBotonDoyang.destructivo(),
                                  onPressed: () => _confirmarBajaArco(ctrl, al),
                                  child: const Text('Baja / Bloqueo ARCO'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo: 'Alta de familia y alumno · Aviso de Privacidad LFPDPPP',
            subtitulo:
                'Registra una familia nueva o vincula un hermano a una cuenta existente para aplicar descuento automático',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoAzulSuave,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(DimensionesDoyang.radioInterno),
                    ),
                    border: Border.all(
                      color: ColoresDoyang.azulChung.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    'Aviso de privacidad simplificado: "${estado.motor.academia.nombre}" es Responsable del tratamiento de los datos del alumno y su padre/tutor para gestión escolar, grados, cobranza y seguridad en tatami. CUPA actúa como Encargada tecnológica. Nunca almacenamos números de tarjeta bancaria ni CVV.',
                    style: TipografiaDoyang.celda(),
                  ),
                ),
                const SizedBox(height: 12),
                // BUG-013: Selector de familia nueva vs hermano en familia existente
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    ChoiceChip(
                      key: const Key('chip-alta-familia-nueva'),
                      label: const Text('Nueva familia'),
                      selected: _tutorExistenteParaHermanoId == null,
                      onSelected: (_) =>
                          setState(() => _tutorExistenteParaHermanoId = null),
                    ),
                    for (final t in tutoresActivos)
                      ChoiceChip(
                        key: Key('chip-alta-hermano-${t.id}'),
                        label: Text('Hermano en: ${t.nombreCompleto}'),
                        selected: _tutorExistenteParaHermanoId == t.id,
                        onSelected: (_) =>
                            setState(() => _tutorExistenteParaHermanoId = t.id),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, c) {
                    final camposTutor = _tutorExistenteParaHermanoId != null
                        ? const <Widget>[]
                        : <Widget>[
                            TextField(
                              key: const Key('input-alta-nombre-tutor'),
                              controller: _nombreTutorCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Nombre completo del Padre/Tutor',
                              ),
                            ),
                            TextField(
                              key: const Key('input-alta-telefono-tutor'),
                              controller: _telefonoTutorCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'WhatsApp del tutor (10 dígitos)',
                              ),
                            ),
                            TextField(
                              key: const Key('input-alta-telefono-alterno'),
                              controller: _telefonoAlternoTutorCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'WhatsApp alterno (opcional)',
                              ),
                            ),
                            TextField(
                              key: const Key('input-alta-correo-tutor'),
                              controller: _correoTutorCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Correo del Tutor',
                              ),
                            ),
                          ];
                    final camposAlumno = <Widget>[
                      TextField(
                        key: const Key('input-alta-nombre-alumno'),
                        controller: _nombreAlumnoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nombre(s) del Alumno',
                        ),
                      ),
                      TextField(
                        key: const Key('input-alta-apellidos-alumno'),
                        controller: _apellidosAlumnoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Apellidos del Alumno',
                        ),
                      ),
                      TextField(
                        key: const Key('input-alta-nacimiento-alumno'),
                        controller: _fechaNacAlumnoCtrl,
                        keyboardType: TextInputType.datetime,
                        decoration: const InputDecoration(
                          labelText: 'Nacimiento (día/mes/año)',
                          hintText: '15/08/2016',
                        ),
                      ),
                    ];
                    final camposCinta = <Widget>[
                      DropdownButtonFormField<String>(
                        key: ValueKey<String>('input-alta-cinta-$_vueltaAlta'),
                        initialValue: _gradoAltaId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Cinta actual'),
                        items: <DropdownMenuItem<String>>[
                          for (final g in estado.motor.grados)
                            DropdownMenuItem<String>(
                              value: g.id,
                              child: Text(
                                '${g.codigo} · ${g.nombre}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _gradoAltaId = v),
                      ),
                      TextField(
                        key: const Key('input-alta-fecha-cinta'),
                        controller: _fechaCintaCtrl,
                        keyboardType: TextInputType.datetime,
                        decoration: const InputDecoration(
                          labelText: 'La tiene desde (día/mes/año)',
                          hintText: '15/06/2026',
                        ),
                      ),
                      TextField(
                        key: const Key('input-alta-clases-cinta'),
                        controller: _clasesCintaCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Clases en esa cinta',
                          hintText: '0',
                        ),
                      ),
                    ];
                    final camposGrupo = <Widget>[
                      DropdownButtonFormField<SexoRama>(
                        key: ValueKey<String>('input-alta-rama-$_vueltaAlta'),
                        initialValue: _ramaAlta,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Rama'),
                        items: const <DropdownMenuItem<SexoRama>>[
                          DropdownMenuItem<SexoRama>(
                            value: SexoRama.femenil,
                            child: Text('Femenil'),
                          ),
                          DropdownMenuItem<SexoRama>(
                            value: SexoRama.varonil,
                            child: Text('Varonil'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _ramaAlta = v),
                      ),
                      TextField(
                        key: const Key('input-alta-horario'),
                        controller: _horarioAlumnoCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Grupo y horario (opcional)',
                          hintText: 'Infantil 17:00',
                        ),
                      ),
                    ];

                    if (c.maxWidth >= 720) {
                      return Column(
                        children: <Widget>[
                          if (camposTutor.isNotEmpty) ...<Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(flex: 4, child: camposTutor[0]),
                                const SizedBox(width: 10),
                                Expanded(flex: 3, child: camposTutor[1]),
                                const SizedBox(width: 10),
                                Expanded(flex: 3, child: camposTutor[2]),
                                const SizedBox(width: 10),
                                Expanded(flex: 3, child: camposTutor[3]),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
                          Row(
                            children: <Widget>[
                              Expanded(flex: 4, child: camposAlumno[0]),
                              const SizedBox(width: 10),
                              Expanded(flex: 4, child: camposAlumno[1]),
                              const SizedBox(width: 10),
                              Expanded(flex: 3, child: camposAlumno[2]),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(flex: 4, child: camposCinta[0]),
                              const SizedBox(width: 10),
                              Expanded(flex: 4, child: camposCinta[1]),
                              const SizedBox(width: 10),
                              Expanded(flex: 3, child: camposCinta[2]),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(flex: 4, child: camposGrupo[0]),
                              const SizedBox(width: 10),
                              Expanded(flex: 7, child: camposGrupo[1]),
                            ],
                          ),
                        ],
                      );
                    }

                    return Column(
                      children: <Widget>[
                        for (final w in <Widget>[
                          ...camposTutor,
                          ...camposAlumno,
                          ...camposCinta,
                          ...camposGrupo,
                        ]) ...<Widget>[
                          w,
                          const SizedBox(height: 8),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  value: _patriaPotestad,
                  onChanged: (v) =>
                      setState(() => _patriaPotestad = v ?? false),
                  title: Text(
                    '[Obligatorio menores] Declaro bajo protesta de decir verdad ejercer la patria potestad o tutela legal del menor.',
                    style: TipografiaDoyang.celda(peso: FontWeight.w600),
                  ),
                ),
                CheckboxListTile(
                  value: _avisoIntegral,
                  onChanged: (v) => setState(() => _avisoIntegral = v ?? false),
                  title: Text(
                    '[Obligatorio] He leído y acepto el Aviso de Privacidad Integral de la Academia.',
                    style: TipografiaDoyang.celda(peso: FontWeight.w600),
                  ),
                ),
                CheckboxListTile(
                  value: _consentimientoSalud,
                  onChanged: (v) =>
                      setState(() => _consentimientoSalud = v ?? false),
                  title: Text(
                    '[Opcional — Datos Sensibles] Otorgo consentimiento expreso y separado para tratar tipo de sangre y alergias para emergencias en el tatami.',
                    style: TipografiaDoyang.celda(),
                  ),
                ),
                if (_consentimientoSalud)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: _tipoSangreCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Tipo de sangre (opcional)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _alergiasCtrl,
                            decoration: const InputDecoration(
                              labelText:
                                  'Alergias o cuidados en tatami (opcional)',
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_tipoSangreCtrl.text.trim().isNotEmpty ||
                    _alergiasCtrl.text.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            'Hay datos médicos capturados sin consentimiento marcado; marca la casilla o límpialos antes de guardar.',
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.selloHong,
                              peso: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _tipoSangreCtrl.clear();
                            _alergiasCtrl.clear();
                          }),
                          child: const Text('Limpiar datos médicos'),
                        ),
                      ],
                    ),
                  ),
                CheckboxListTile(
                  value: _consentimientoFoto,
                  onChanged: (v) =>
                      setState(() => _consentimientoFoto = v ?? false),
                  title: Text(
                    '[Opcional] Autorizo el uso de fotografía exclusivamente para credencial interna del dojang.',
                    style: TipografiaDoyang.celda(),
                  ),
                ),
                CheckboxListTile(
                  value: _consentimientoPromociones,
                  onChanged: (v) =>
                      setState(() => _consentimientoPromociones = v ?? false),
                  title: Text(
                    '[Opcional] Deseo recibir avisos promocionales y descuentos en equipo deportivo.',
                    style: TipografiaDoyang.celda(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    onPressed: () => _guardarAltaFamiliaAlumno(ctrl),
                    child: const Text('Guardar expediente con consentimientos'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo: 'Alta de muchos alumnos desde Excel',
            subtitulo:
                'Copia el formato, pégalo en una hoja de Excel, llénalo y pega aquí las filas. Antes de guardar revisas a cada alumno.',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    OutlinedButton.icon(
                      key: const Key('btn-descargar-plantilla-excel'),
                      onPressed: () async {
                        final csv = ctrl.generarPlantillaExcelCsv();
                        await Clipboard.setData(ClipboardData(text: csv));
                      },
                      icon: const Icon(Icons.table_view_outlined),
                      label: const Text('Copiar formato para Excel'),
                    ),
                    FilledButton.icon(
                      key: const Key('btn-importar-excel-alumnos'),
                      onPressed: () => _abrirDialogoImportarExcel(ctrl),
                      icon: const Icon(Icons.upload_file_rounded),
                      label: const Text('Importar alumnos desde Excel'),
                    ),
                  ],
                ),
                if (estado.textoExportadoReciente != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.papelDobok,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(DimensionesDoyang.radioBoton),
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

  /// Borra datos para siempre: un toque por error no debe bastar.
  Future<void> _confirmarBajaArco(ControladorDoyang ctrl, Alumno alumno) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Cancelar los datos de ${alumno.nombreCompleto}?'),
        content: const Text(
          'Se borran su nombre y sus datos de salud, y deja de aparecer como alumno. No se puede deshacer. Hazlo solo si el tutor lo pidió.',
        ),
        actions: <Widget>[
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('No cancelar'),
          ),
          OutlinedButton(
            key: const Key('confirmar-baja-arco'),
            style: EstilosBotonDoyang.destructivo(),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar sus datos'),
          ),
        ],
      ),
    );
    if (si == true) ctrl.ejecutarBajaArco(alumnoId: alumno.id);
  }

  Future<void> _abrirDialogoImportarExcel(ControladorDoyang ctrl) async {
    await showDialog<void>(
      context: context,
      // Un toque afuera tiraría lo corregido.
      barrierDismissible: false,
      builder: (_) => _DialogoImportarExcel(
        ctrl: ctrl,
        grados: ref.read(controladorDoyangProvider).motor.grados,
      ),
    );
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

    final candidatosFiltrados = todosActivos.where((al) {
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
        case 'inscritos':
          return insc != null;
        case 'pendientes_pago':
          return insc != null && cargo != null && !cargo.estaLiquidado;
        default:
          return true;
      }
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
            ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo: '${convocatoria.titulo} · ${fechaLegible(convocatoria.fechaIso)}',
            subtitulo: 'Sinodal: ${convocatoria.sinodal}',
            accionEncabezado: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final opcion in <(String, String)>[
                  ('todos', 'Todos (${todosActivos.length})'),
                  ('elegibles', 'Elegibles'),
                  ('inscritos', 'Inscritos'),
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
                if (candidatosFiltrados.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      todosActivos.isEmpty
                          ? 'No hay alumnos activos en la academia.'
                          : 'Ningún candidato coincide con el filtro seleccionado.',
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
    final hijoSeleccionado =
        estado.hijoActual ?? (activos.isNotEmpty ? activos.first : null);
    final primario = Theme.of(context).colorScheme.primary;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _TarjetaSeccion(
            titulo:
                'Catálogo e inventario del dojang (${estado.motor.productosEquipo.length})',
            subtitulo: hijoSeleccionado != null
                ? 'Alumno seleccionado para cargo: ${hijoSeleccionado.nombreCompleto}'
                : 'Registra al menos un alumno activo para apartar equipo',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // BUG-013: Selector explícito de cualquier alumno/hermano activo
                if (activos.isNotEmpty) ...<Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        'Asignar pedido a:',
                        style: TipografiaDoyang.etiqueta(
                          color: ColoresDoyang.tintaCinturonNegro,
                        ),
                      ),
                      for (final al in activos)
                        ChoiceChip(
                          key: Key('chip-comprador-equipo-${al.id}'),
                          label: Text(al.nombreCompleto),
                          selected: hijoSeleccionado?.id == al.id,
                          selectedColor: primario.withValues(alpha: 0.16),
                          onSelected: (_) {
                            ctrl.seleccionarTutor(al.tutorId);
                            ctrl.seleccionarHijo(al.id);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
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
                        for (final prod in estado.motor.productosEquipo)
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
                                    'Talla ${prod.talla} · Stock: ${prod.existencias} disponibles',
                                    style: TipografiaDoyang.metadato(
                                      color: prod.existencias > 0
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
                                  FilledButton(
                                    key: Key('btn-pedir-recepcion-${prod.id}'),
                                    onPressed: (hijoSeleccionado == null ||
                                            prod.existencias <= 0)
                                        ? null
                                        : () => ctrl.solicitarEquipo(
                                              alumnoId: hijoSeleccionado.id,
                                              productoId: prod.id,
                                            ),
                                    child: const Text('Vender / Apartar'),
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
    if (estado.motor.torneos.isEmpty) {
      return _TarjetaSeccion(
        titulo: 'Torneos oficiales CUPA',
        hijo: Text(
          'No hay torneos programados en este momento.',
          style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
        ),
      );
    }

    final torneo = estado.motor.torneos.first;
    final activos = estado.motor.alumnosActivos;
    final inscritos = estado.motor.inscripcionesTorneo
        .where((i) => i.torneoId == torneo.id)
        .toList();
    final seleccionadoId =
        (_alumnoTorneoSeleccionadoId != null &&
                activos.any((a) => a.id == _alumnoTorneoSeleccionadoId))
            ? _alumnoTorneoSeleccionadoId
            : (activos.isNotEmpty ? activos.first.id : null);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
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
                if (activos.isNotEmpty)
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
                          width: 220,
                          child: DropdownButtonFormField<String>(
                            initialValue: seleccionadoId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Competidor',
                            ),
                            items: <DropdownMenuItem<String>>[
                              for (final al in activos)
                                DropdownMenuItem<String>(
                                  value: al.id,
                                  child: Text(
                                    al.nombreCompleto,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(
                              () => _alumnoTorneoSeleccionadoId = v,
                            ),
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
                          width: 120,
                          child: TextField(
                            controller: _pesoTorneoCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Peso (kg)',
                            ),
                          ),
                        ),
                        FilledButton(
                          onPressed: seleccionadoId == null
                              ? null
                              : () {
                                  final peso = double.tryParse(
                                        _pesoTorneoCtrl.text
                                            .trim()
                                            .replaceAll(',', '.'),
                                      ) ??
                                      0;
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

  void _mostrarDialogoEditarGrado(
    BuildContext context,
    GradoCinta grado,
    ControladorDoyang ctrl,
  ) {
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoEditarGradoDoyang(
        grado: grado,
        ctrl: ctrl,
      ),
    );
  }

  Widget _construirSeccionPersonalizacionDojang(
    BuildContext context,
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    final acad = estado.motor.academia;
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
          if (estado.rolActivo == RolUsuario.dueno) ...<Widget>[
            _TarjetaSeccion(
              titulo: 'Mi academia (logo y nombre)',
              subtitulo:
                  'Se muestra en la pantalla de Inicio, recibos de pago y credenciales.',
              hijo: _MiAcademiaLogoCard(
                academia: acad,
                ctrl: ctrl,
              ),
            ),
            const SizedBox(height: 14),
          ],
          _TarjetaSeccion(
            titulo: 'Ajustes de diseño, plantilla, sueldos y reglas de tu academia',
            subtitulo:
                'Aquí se concentra toda la personalización visual (colores, nombre, lema, tickets), tarifas y sueldo semanal (× ${estado.motor.semanasDelMes()} sem. este mes = ${formatearMxn(estado.motor.sueldosMensualesEstimadosCentavos)})',
            accionEncabezado: FilledButton(
              key: const Key('btn-guardar-ajustes-academia'),
              onPressed: () {
                final mensCentavos =
                    parsearMontoMxnACentavosSeguro(_mensualidadAcadCtrl.text) ??
                        acad.mensualidadBaseCentavos;
                final d2 = int.tryParse(_desc2HermanoCtrl.text.trim()) ??
                    acad.descuentoSegundoHermanoPct;
                final d3 = int.tryParse(_desc3HermanoCtrl.text.trim()) ??
                    acad.descuentoTercerHermanoPct;
                final instCount =
                    int.tryParse(_instructoresAcadCtrl.text.trim()) ??
                        acad.instructoresActivosCount;
                final textoSueldos = _sueldosAcadCtrl.text.trim();
                final sueldosCentavos =
                    (textoSueldos == '0' || textoSueldos == '0.00')
                        ? 0
                        : (parsearMontoMxnACentavosSeguro(textoSueldos) ??
                            acad.sueldoSemanalPlantillaCentavos);
                ctrl.actualizarConfiguracionAcademia(
                  acad.copyWith(
                    nombre: _nombreAcadCtrl.text.trim(),
                    lema: _lemaAcadCtrl.text.trim(),
                    telefono: _telefonoAcadCtrl.text.trim(),
                    direccion: _direccionAcadCtrl.text.trim(),
                    leyendaTicket: _leyendaTicketAcadCtrl.text.trim(),
                    colorPrimarioHex: _colorAcadCtrl.text.trim(),
                    mensualidadBaseCentavos: mensCentavos,
                    descuentoSegundoHermanoPct: d2,
                    descuentoTercerHermanoPct: d3,
                    instructoresActivosCount: instCount < 0 ? 0 : instCount,
                    sueldoSemanalPlantillaCentavos: sueldosCentavos,
                  ),
                );
              },
              child: const Text('Guardar cambios'),
            ),
            hijo: LayoutBuilder(
              builder: (context, c) {
                final esAncho = c.maxWidth >= 720;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (esAncho) ...<Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            flex: 5,
                            child: TextField(
                              controller: _nombreAcadCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Nombre comercial de la academia',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 6,
                            child: TextField(
                              controller: _lemaAcadCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Lema institucional',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _telefonoAcadCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Teléfono en ticket',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 5,
                            child: TextField(
                              controller: _direccionAcadCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Dirección en ticket',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 5,
                            child: TextField(
                              controller: _leyendaTicketAcadCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Leyenda al pie del ticket',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: TextField(
                              controller: _mensualidadAcadCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Mensualidad base (MXN)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _desc2HermanoCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Descuento 2.º hermano (%)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _desc3HermanoCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Descuento 3.er hermano (%)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _colorAcadCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Código de color (#RRGGBB)',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: TextField(
                              key: const Key('input-ajustes-instructores'),
                              controller: _instructoresAcadCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Instructores en plantilla',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              key: const Key('input-ajustes-sueldos'),
                              controller: _sueldosAcadCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText:
                                    'Sueldo semanal de plantilla (MXN)',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...<Widget>[
                      TextField(
                        controller: _nombreAcadCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nombre comercial de la academia',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _lemaAcadCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Lema institucional',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _telefonoAcadCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Teléfono en ticket',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _direccionAcadCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Dirección en ticket',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _leyendaTicketAcadCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Leyenda al pie del ticket',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _mensualidadAcadCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Mensualidad base (MXN)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _desc2HermanoCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Descuento 2.º hermano (%)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _desc3HermanoCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Descuento 3.er hermano (%)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _colorAcadCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Código de color (#RRGGBB)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('input-ajustes-instructores'),
                        controller: _instructoresAcadCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Instructores en plantilla',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('input-ajustes-sueldos'),
                        controller: _sueldosAcadCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Sueldo semanal de plantilla (MXN)',
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      'Paleta institucional rápida:',
                      style: TipografiaDoyang.etiqueta(
                        color: ColoresDoyang.tintaCinturonNegro,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final preset in ColoresDoyang.presetsColorAcademia)
                          OutlinedButton(
                            onPressed: () {
                              _colorAcadCtrl.text = preset.$2;
                              ctrl.actualizarColorPrimarioRapido(preset.$2);
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    color: ColoresDoyang.desdeHex(preset.$2),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(preset.$1),
                                if (acad.colorPrimarioHex.toUpperCase() ==
                                    preset.$2.toUpperCase()) ...<Widget>[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.check_rounded, size: 16),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo:
                'Escalafón oficial de cintas Kup, Poom y Dan (${estado.motor.grados.length} grados)',
            subtitulo:
                'Las cintas avanzadas muestran una franja longitudinal al centro con el color del siguiente grado',
            hijo: LayoutBuilder(
              builder: (context, c) {
                final vistaTabla = c.maxWidth >= 760;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final g in estado.motor.grados) ...<Widget>[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: ColoresDoyang.papelDobok,
                          borderRadius: const BorderRadius.all(
                            Radius.circular(DimensionesDoyang.radioBoton),
                          ),
                          border: Border.all(color: ColoresDoyang.bordePiedra),
                        ),
                        child: vistaTabla
                            ? Row(
                                children: <Widget>[
                                  SizedBox(
                                    width: 34,
                                    child: Text(
                                      '#${g.orden.toString().padLeft(2, "0")}',
                                      style: TipografiaDoyang.metadato(
                                        peso: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 190,
                                    child: BeltWidget(
                                      grado: g,
                                      compacto: true,
                                      mostrarEtiqueta: false,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    flex: 5,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          '${g.codigo} · ${g.nombre}',
                                          style: TipografiaDoyang.cuerpo(
                                            peso: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          g.esPoom
                                              ? 'Menores de 15 años · Cinta rojinegra Poom'
                                              : g.codigo.contains('Dan')
                                                  ? 'Mayores de 15 años · Cinta Negra Dan'
                                                  : g.esAvanzada
                                                      ? 'Cinta avanzada con franja longitudinal central'
                                                      : 'Cinta base sólida',
                                          style: TipografiaDoyang.metadato(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 4,
                                    child: Text(
                                      g.orden == 1
                                          ? 'Ingreso inicial'
                                          : 'Mín. ${g.asistenciasMinimas} clases · ${g.mesesMinimos} meses',
                                      style: TipografiaDoyang.celda(
                                        peso: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 125,
                                    child: Text(
                                      g.costoExamenCentavos == 0
                                          ? 'Sin costo'
                                          : formatearMxn(g.costoExamenCentavos),
                                      textAlign: TextAlign.right,
                                      style: TipografiaDoyang.celda(
                                        color: ColoresDoyang.tintaCinturonNegro,
                                        peso: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  OutlinedButton(
                                    key: Key('btn-editar-grado-${g.id}'),
                                    onPressed: () => _mostrarDialogoEditarGrado(
                                      context,
                                      g,
                                      ctrl,
                                    ),
                                    child: const Text('Editar'),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(
                                          '#${g.orden.toString().padLeft(2, "0")} · ${g.codigo} · ${g.nombre}',
                                          style: TipografiaDoyang.cuerpo(
                                            peso: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      OutlinedButton(
                                        key: Key('btn-editar-grado-${g.id}'),
                                        onPressed: () =>
                                            _mostrarDialogoEditarGrado(
                                          context,
                                          g,
                                          ctrl,
                                        ),
                                        child: const Text('Editar'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  BeltWidget(
                                    grado: g,
                                    compacto: true,
                                    mostrarEtiqueta: false,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Mín. ${g.asistenciasMinimas} clases / ${g.mesesMinimos} meses · Examen: ${formatearMxn(g.costoExamenCentavos)}',
                                    style: TipografiaDoyang.metadato(),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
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
    await ctrl.exportarTicketImprimible(ticket);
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
    return _SeccionGruposYHorarios(estado: estado, ctrl: ctrl);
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

  Future<bool> _confirmarSinCalificar(BuildContext context, {required bool falto}) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Aprobar sin calificar?'),
          content: Text(
            '${falto ? '${alumno.nombreCompleto} está marcado con falta.' : 'A ${alumno.nombreCompleto} le toca pasar con el sinodal.'} '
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
                  // Saltarse un requisito solo lo autoriza el dueño.
                  (dictamen.elegible || estado.rolActivo == RolUsuario.dueno))
                dictamen.elegible
                    ? FilledButton(
                        key: Key('btn-inscribir-examen-${alumno.id}'),
                        onPressed: () => _inscribir(context, dictamen),
                        child: const Text('Inscribir a examen'),
                      )
                    : OutlinedButton(
                        key: Key('btn-autorizar-examen-${alumno.id}'),
                        onPressed: () => _inscribir(context, dictamen),
                        child: const Text('Autorizar e inscribir'),
                      ),
              if (inscripcion != null &&
                  cargoExamen != null &&
                  !cargoExamen.estaLiquidado)
                OutlinedButton(
                  key: Key('btn-pagar-examen-${alumno.id}'),
                  onPressed: () {
                    // Un doble toque no debe avisar que falló lo ya cobrado.
                    final yaCobrado = estado.motor.cargos
                        .any((c) => c.id == cargoExamen.id && c.estaLiquidado);
                    if (yaCobrado) return;
                    ctrl.cobrarCargos(
                      tutorId: alumno.tutorId,
                      abonosPorCargoId: <String, int>{
                        cargoExamen.id: cargoExamen.saldoCentavos,
                      },
                      metodoPago: MetodoPago.efectivo,
                    );
                  },
                  child: Text(
                    'Cobrar examen (${formatearMxn(cargoExamen.saldoCentavos)})',
                  ),
                ),
              if (inscripcion != null &&
                  cargoExamen != null &&
                  cargoExamen.estaLiquidado &&
                  inscripcion.evaluacionOpcional == null)
                FilledButton(
                  key: Key('btn-aprobar-examen-${alumno.id}'),
                  style: EstilosBotonDoyang.confirmacionJade(),
                  onPressed: () async {
                    // Este botón sale donde estaba "Cobrar examen": un segundo
                    // toque no debe subirlo de cinta.
                    if (!await _confirmarSinCalificar(context, falto: inscripcion.falto)) {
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

class _BarraNavegacionHorizontalMovil extends StatelessWidget {
  final int indiceActivo;
  final bool esDueno;
  final ValueChanged<int> alSeleccionar;

  const _BarraNavegacionHorizontalMovil({
    required this.indiceActivo,
    required this.esDueno,
    required this.alSeleccionar,
  });

  @override
  Widget build(BuildContext context) {
    final indicesVisibles = <int>[
      0,
      1,
      2,
      3,
      4,
      6,
      if (esDueno) 7,
      5,
    ];
    return Container(
      color: ColoresDoyang.tintaCinturonNegro,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            for (final i in indicesVisibles)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Semantics(
                  button: true,
                  selected: i == indiceActivo,
                  child: InkWell(
                    key: Key('nav-recepcion-$i'),
                    onTap: () => alSeleccionar(i),
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: DimensionesDoyang.objetivoTactilMinimo,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: i == indiceActivo
                            ? Theme.of(context).colorScheme.primary
                            : ColoresDoyang.transparente,
                        borderRadius:
                            const BorderRadius.all(Radius.circular(10)),
                      ),
                      child: Center(
                        child: Text(
                          _BarraNavegacionLateral._destinos[i].$2,
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.papelDobok,
                            peso: i == indiceActivo
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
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
      'Grados',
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                        Text(
                          destino.$2,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.papelDobok,
                            peso: activo ? FontWeight.w700 : FontWeight.w500,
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
                for (var i = 0; i < 5; i++) _construirItem(context, i),
                _construirItem(context, 6),
                if (esDueno) _construirItem(context, 7),
                Divider(
                  height: 20,
                  color: ColoresDoyang.papelDobok.withValues(alpha: 0.16),
                ),
                _construirItem(context, 5),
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

class _DialogoImportarExcel extends StatefulWidget {
  final ControladorDoyang ctrl;
  final List<GradoCinta> grados;

  const _DialogoImportarExcel({required this.ctrl, required this.grados});

  @override
  State<_DialogoImportarExcel> createState() => _DialogoImportarExcelState();
}

class _DialogoImportarExcelState extends State<_DialogoImportarExcel> {
  final _csvCtrl = TextEditingController();

  /// `null` mientras lo pegado no se ha revisado.
  List<FilaPreviaImportacionCsv>? _filasPrevia;
  bool _autorizacionFirmada = false;
  bool _avisoEntregado = false;
  bool _guardando = false;
  String? _resultado;

  @override
  void dispose() {
    _csvCtrl.dispose();
    super.dispose();
  }

  void _revisar() {
    final filas = widget.ctrl.previsualizarImportacionExcelCsv(_csvCtrl.text);
    setState(() {
      _filasPrevia = filas;
      _resultado = null;
    });
  }

  void _revalidar() {
    for (final f in _filasPrevia ?? const <FilaPreviaImportacionCsv>[]) {
      widget.ctrl.revalidarFilaPreviaCsv(f, _filasPrevia!);
    }
  }

  void _guardar() {
    if (_guardando) return;
    _guardando = true;
    final filas = _filasPrevia!;
    final resultado = widget.ctrl.guardarFilasPreviaCsv(
      filas,
      confirmaAutorizacionFirmada: _autorizacionFirmada,
      confirmaAvisoEntregado: _avisoEntregado,
    );
    if (resultado != null && !resultado.tuvoErrores) {
      Navigator.of(context).pop();
      return;
    }
    // Lo que no se guardó se queda aquí para corregirlo.
    setState(() {
      _guardando = false;
      if (resultado == null) {
        _resultado = 'No se pudo guardar. Intenta de nuevo.';
        return;
      }
      final pendientes = resultado.errores.map((e) => e.numeroFila).toSet();
      _filasPrevia =
          filas.where((f) => pendientes.contains(f.numeroFila)).toList();
      _revalidar();
      _resultado = 'Se guardaron ${resultado.alumnosRegistrados}. '
          'Faltan ${pendientes.length}: corrígelos o descártalos.';
    });
  }

  Future<void> _editarFila(FilaPreviaImportacionCsv fila) async {
    final corregida = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoCorregirFila(fila: fila, grados: widget.grados),
    );
    if (corregida == true && mounted) setState(_revalidar);
  }

  @override
  Widget build(BuildContext context) {
    final filas = _filasPrevia?.where((f) => !f.descartada).toList();
    final validas = filas?.where((f) => f.esValida).length ?? 0;
    final conError = (filas?.length ?? 0) - validas;

    return AlertDialog(
      title: const Text('Importar alumnos desde Excel'),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'En Excel selecciona todo, con los títulos de las columnas, cópialo y pégalo aquí. También sirve una hoja de Google: no hace falta compartirla.',
                style: TipografiaDoyang.metadato(),
              ),
              const SizedBox(height: DimensionesDoyang.espacioSm),
              TextField(
                key: const Key('input-importar-excel-csv'),
                controller: _csvCtrl,
                minLines: 3,
                maxLines: 5,
                // Lo revisado ya no es lo que está escrito.
                onChanged: (_) {
                  if (_filasPrevia == null) return;
                  setState(() {
                    _filasPrevia = null;
                    // La confirmación era para la otra lista.
                    _autorizacionFirmada = false;
                    _avisoEntregado = false;
                  });
                },
                decoration: const InputDecoration(
                  labelText: 'Filas copiadas de Excel',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioSm),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  key: const Key('btn-previsualizar-excel'),
                  onPressed: _revisar,
                  icon: const Icon(Icons.preview_outlined, size: 18),
                  label: const Text('Revisar filas'),
                ),
              ),
              if (_resultado != null) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioSm),
                Text(
                  _resultado!,
                  style: TipografiaDoyang.celda(
                    color: ColoresDoyang.selloHong,
                    peso: FontWeight.w700,
                  ),
                ),
              ],
              if (filas != null) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioSm),
                Text(
                  filas.isEmpty
                      ? 'No encontré alumnos. Revisa que hayas copiado también los títulos de las columnas.'
                      : '$validas lista(s) · $conError por corregir',
                  style: TipografiaDoyang.celda(peso: FontWeight.w700),
                ),
                const SizedBox(height: DimensionesDoyang.espacioSm),
                if (filas.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: filas.length,
                      itemBuilder: (ctx, i) => _FilaPorImportar(
                        fila: filas[i],
                        grado: resolverCintaDeTexto(
                          widget.grados,
                          filas[i].grado,
                        ),
                        alCorregir: () => _editarFila(filas[i]),
                        alDescartar: () => setState(() {
                          filas[i].descartada = true;
                          _revalidar();
                        }),
                      ),
                    ),
                  ),
                if (filas.isNotEmpty) ...<Widget>[
                  CheckboxListTile(
                    key: const Key('importar-autorizacion-firmada'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _autorizacionFirmada,
                    onChanged: (v) =>
                        setState(() => _autorizacionFirmada = v ?? false),
                    title: const Text(
                      'Tengo firmada la autorización de quien ejerce la patria potestad o tutela de cada uno de estos alumnos.',
                    ),
                  ),
                  CheckboxListTile(
                    key: const Key('importar-aviso-entregado'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _avisoEntregado,
                    onChanged: (v) =>
                        setState(() => _avisoEntregado = v ?? false),
                    title: const Text(
                      'Cada tutor recibió y aceptó el aviso de privacidad.',
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FilledButton(
          key: const Key('btn-confirmar-importar-excel'),
          onPressed: validas > 0 && _autorizacionFirmada && _avisoEntregado
              ? _guardar
              : null,
          child: Text(
            validas == 0 ? 'Guardar alumnos' : 'Guardar $validas alumno(s)',
          ),
        ),
      ],
    );
  }
}

class _FilaPorImportar extends StatelessWidget {
  final FilaPreviaImportacionCsv fila;
  final GradoCinta? grado;
  final VoidCallback alCorregir;
  final VoidCallback alDescartar;

  const _FilaPorImportar({
    required this.fila,
    required this.grado,
    required this.alCorregir,
    required this.alDescartar,
  });

  @override
  Widget build(BuildContext context) {
    final f = fila;
    final detalle = f.errorValidacion ?? f.advertencia;
    return Container(
      margin: const EdgeInsets.only(bottom: DimensionesDoyang.espacioXs),
      padding: const EdgeInsets.all(DimensionesDoyang.espacioSm),
      decoration: BoxDecoration(
        color: f.esValida
            ? ColoresDoyang.fondoJadeSuave
            : ColoresDoyang.fondoHongSuave,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioInterno),
        ),
        border: Border.all(
          color: f.esValida ? ColoresDoyang.jadeAprobado : ColoresDoyang.selloHong,
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${f.nombreAlumno} ${f.apellidosAlumno} · ${grado?.nombre ?? 'Sin cinta'}',
                  style: TipografiaDoyang.celda(peso: FontWeight.w700),
                ),
                Text(
                  'Fila ${f.numeroFila} · Nació ${f.fechaNacimiento} · ${f.rama} · Tutor: ${f.nombreTutor} (${f.whatsappTutor})',
                  style: TipografiaDoyang.metadato(),
                ),
                if (detalle != null)
                  Text(
                    detalle,
                    style: TipografiaDoyang.metadato(
                      color: f.esValida
                          ? ColoresDoyang.tintaPrincipal
                          : ColoresDoyang.selloHong,
                      peso: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            key: Key('importar-corregir-${f.numeroFila}'),
            tooltip: 'Corregir a ${f.nombreAlumno}',
            onPressed: alCorregir,
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            key: Key('importar-descartar-${f.numeroFila}'),
            tooltip: 'Descartar a ${f.nombreAlumno}',
            onPressed: alDescartar,
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
        ],
      ),
    );
  }
}

class _DialogoCorregirFila extends StatefulWidget {
  final FilaPreviaImportacionCsv fila;
  final List<GradoCinta> grados;

  const _DialogoCorregirFila({required this.fila, required this.grados});

  @override
  State<_DialogoCorregirFila> createState() => _DialogoCorregirFilaState();
}

class _DialogoCorregirFilaState extends State<_DialogoCorregirFila> {
  late final _tutor = TextEditingController(text: widget.fila.nombreTutor);
  late final _whatsapp = TextEditingController(text: widget.fila.whatsappTutor);
  late final _alterno = TextEditingController(text: widget.fila.whatsappAlterno);
  late final _nombre = TextEditingController(text: widget.fila.nombreAlumno);
  late final _apellidos =
      TextEditingController(text: widget.fila.apellidosAlumno);
  late final _nacimiento =
      TextEditingController(text: widget.fila.fechaNacimiento);
  late final _rama = TextEditingController(text: widget.fila.rama);
  late final _ultimaCinta =
      TextEditingController(text: widget.fila.fechaUltimaCinta);
  late String? _gradoId =
      resolverCintaDeTexto(widget.grados, widget.fila.grado)?.id;

  @override
  void dispose() {
    for (final c in <TextEditingController>[
      _tutor,
      _whatsapp,
      _alterno,
      _nombre,
      _apellidos,
      _nacimiento,
      _rama,
      _ultimaCinta,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _aplicar() {
    widget.fila
      ..nombreTutor = _tutor.text.trim()
      ..whatsappTutor = _whatsapp.text.trim()
      ..whatsappAlterno = _alterno.text.trim()
      ..nombreAlumno = _nombre.text.trim()
      ..apellidosAlumno = _apellidos.text.trim()
      ..fechaNacimiento = _nacimiento.text.trim()
      ..rama = _rama.text.trim()
      ..fechaUltimaCinta = _ultimaCinta.text.trim()
      ..grado = _gradoId ?? widget.fila.grado;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    Widget campo(TextEditingController c, String etiqueta) => Padding(
          padding: const EdgeInsets.only(top: DimensionesDoyang.espacioSm),
          child: TextField(
            controller: c,
            decoration: InputDecoration(labelText: etiqueta),
          ),
        );
    return AlertDialog(
      title: Text('Corregir fila ${widget.fila.numeroFila}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              campo(_nombre, 'Nombre del alumno'),
              campo(_apellidos, 'Apellidos del alumno'),
              campo(_nacimiento, 'Fecha de nacimiento (DD/MM/AAAA)'),
              campo(_rama, 'Rama (varonil o femenil)'),
              const SizedBox(height: DimensionesDoyang.espacioSm),
              DropdownButtonFormField<String>(
                key: const Key('importar-cinta'),
                initialValue: _gradoId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Cinta que tiene hoy',
                ),
                items: <DropdownMenuItem<String>>[
                  for (final g in widget.grados)
                    DropdownMenuItem<String>(
                      value: g.id,
                      child: Text('${g.nombre} (${g.codigo})'),
                    ),
                ],
                onChanged: (v) => setState(() => _gradoId = v),
              ),
              campo(_ultimaCinta, 'Fecha de su última cinta (opcional)'),
              campo(_tutor, 'Nombre del tutor'),
              campo(_whatsapp, 'WhatsApp del tutor (10 dígitos)'),
              campo(_alterno, 'Otro WhatsApp (opcional)'),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('importar-aplicar-correccion'),
          onPressed: _aplicar,
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}

class _MiAcademiaLogoCard extends StatefulWidget {
  final AcademiaConfig academia;
  final ControladorDoyang ctrl;

  const _MiAcademiaLogoCard({
    required this.academia,
    required this.ctrl,
  });

  @override
  State<_MiAcademiaLogoCard> createState() => _MiAcademiaLogoCardState();
}

class _MiAcademiaLogoCardState extends State<_MiAcademiaLogoCard> {
  late final TextEditingController _nombreCtrl;
  final TextEditingController _rutaImagenCtrl = TextEditingController();
  String? _logoBase64;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nombreCtrl = TextEditingController(text: widget.academia.nombre);
    _logoBase64 = widget.academia.logoBase64Opcional;
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _rutaImagenCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarDesdeRuta() async {
    try {
      final b64 = await leerArchivoBase64(_rutaImagenCtrl.text);
      if (!mounted) return;
      setState(() {
        _logoBase64 = b64;
        _error = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: ColoresDoyang.tintaCinturonNegro,
                borderRadius: BorderRadius.circular(10),
              ),
              child: LogoAcademia(
                logoBase64Opcional: _logoBase64,
                nombreAcademia: _nombreCtrl.text,
                sobreOscuro: true,
                alto: 50,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TextField(
                key: const Key('input-mi-academia-nombre'),
                controller: _nombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre de la academia',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                key: const Key('input-mi-academia-ruta-logo'),
                controller: _rutaImagenCtrl,
                decoration: const InputDecoration(
                  labelText: 'Ruta del archivo de logo (PNG/JPG)',
                  hintText: r'C:\ruta\logo.png',
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const Key('btn-cargar-logo-academia'),
              onPressed: _cargarDesdeRuta,
              icon: const Icon(Icons.image_outlined, size: 18),
              label: const Text('Cargar imagen'),
            ),
            if ((_logoBase64 ?? '').isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => setState(() => _logoBase64 = null),
                child: const Text('Quitar logo'),
              ),
            ],
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            _error!,
            style: TipografiaDoyang.metadato(color: ColoresDoyang.selloHong),
          ),
        ],
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            key: const Key('btn-guardar-mi-academia'),
            onPressed: () {
              widget.ctrl.actualizarLogoYNombreAcademia(
                nombre: _nombreCtrl.text,
                logoBase64Opcional: _logoBase64,
                limpiarLogo: _logoBase64 == null,
              );
            },
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Guardar Mi academia'),
          ),
        ),
      ],
    );
  }
}

class _SeccionGruposYHorarios extends StatefulWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;

  const _SeccionGruposYHorarios({required this.estado, required this.ctrl});

  @override
  State<_SeccionGruposYHorarios> createState() =>
      _SeccionGruposYHorariosState();
}

class _SeccionGruposYHorariosState extends State<_SeccionGruposYHorarios> {
  final _nombreCtrl = TextEditingController();
  final _diasCtrl = TextEditingController(text: 'L-M-V');
  final _inicioCtrl = TextEditingController(text: '17:00');
  final _finCtrl = TextEditingController(text: '18:00');
  final _instructorCtrl = TextEditingController(text: 'inst-1');
  SexoRama? _rama;

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _diasCtrl.dispose();
    _inicioCtrl.dispose();
    _finCtrl.dispose();
    _instructorCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grupos = widget.estado.motor.gruposAcademia;
    final alumnos = widget.estado.motor.alumnosActivos;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _TarjetaSeccion(
            titulo: 'Crear grupo y horario',
            subtitulo: 'Define rama, días, hora de inicio/fin e instructor.',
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
                        key: const Key('input-grupo-nombre'),
                        controller: _nombreCtrl,
                        decoration: const InputDecoration(labelText: 'Nombre del grupo'),
                      ),
                    ),
                    SizedBox(
                      width: 140,
                      child: DropdownButtonFormField<SexoRama?>(
                        initialValue: _rama,
                        decoration: const InputDecoration(labelText: 'Rama'),
                        items: const <DropdownMenuItem<SexoRama?>>[
                          DropdownMenuItem(value: null, child: Text('Mixto')),
                          DropdownMenuItem(value: SexoRama.femenil, child: Text('Femenil')),
                          DropdownMenuItem(value: SexoRama.varonil, child: Text('Varonil')),
                        ],
                        onChanged: (v) => setState(() => _rama = v),
                      ),
                    ),
                    SizedBox(
                      width: 140,
                      child: TextField(
                        controller: _diasCtrl,
                        decoration: const InputDecoration(labelText: 'Días (ej. L-M-V)'),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: _inicioCtrl,
                        decoration: const InputDecoration(labelText: 'Inicio'),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: _finCtrl,
                        decoration: const InputDecoration(labelText: 'Fin'),
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: TextField(
                        controller: _instructorCtrl,
                        decoration: const InputDecoration(labelText: 'ID / nombre instructor'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    key: const Key('btn-guardar-grupo'),
                    onPressed: () {
                      final ok = widget.ctrl.guardarGrupoAcademia(
                        nombre: _nombreCtrl.text,
                        ramaOpcional: _rama,
                        diasTexto: _diasCtrl.text,
                        horaInicio: _inicioCtrl.text,
                        horaFin: _finCtrl.text,
                        instructorId: _instructorCtrl.text.trim().isEmpty
                            ? 'inst-1'
                            : _instructorCtrl.text.trim(),
                      );
                      if (ok) _nombreCtrl.clear();
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Guardar grupo'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo: 'Grupos activos (${grupos.length})',
            hijo: grupos.isEmpty
                ? Text('Aún no hay grupos creados.', style: TipografiaDoyang.metadato())
                : Column(
                    children: <Widget>[
                      for (final g in grupos)
                        ListTile(
                          title: Text(
                            '${g.nombre} (${g.ramaOpcional == null ? 'Mixto' : (g.ramaOpcional == SexoRama.femenil ? 'Femenil' : 'Varonil')})',
                          ),
                          subtitle: Text(
                            '${g.diasTexto} · ${g.horaInicio} - ${g.horaFin} · Instr. ${g.instructorId}',
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          _TarjetaSeccion(
            titulo: 'Asignar grupos a alumnos (${alumnos.length})',
            hijo: Column(
              children: <Widget>[
                for (final al in alumnos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            al.nombreCompleto,
                            style: TipografiaDoyang.celda(peso: FontWeight.w600),
                          ),
                        ),
                        Wrap(
                          spacing: 6,
                          children: <Widget>[
                            for (final g in grupos)
                              FilterChip(
                                label: Text(g.nombre),
                                selected: g.alumnosIds.contains(al.id),
                                onSelected: (sel) {
                                  widget.ctrl.actualizarAlumnoEnGrupo(
                                    grupoId: g.id,
                                    alumnoId: al.id,
                                    incluir: sel,
                                  );
                                },
                              ),
                          ],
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
    final activos = puestos.where((p) => p.activo).map((p) => p.id);
    final puestoSeleccionado =
        activos.contains(_puestoId) ? _puestoId : activos.firstOrNull;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _TarjetaSeccion(
            titulo: 'Puestos configurables (${puestos.length})',
            subtitulo: 'Crea, renombra o desactiva puestos (Instructor, Recepción, Limpieza, etc.).',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        key: const Key('input-nomina-puesto'),
                        controller: _puestoCtrl,
                        decoration: const InputDecoration(labelText: 'Nuevo puesto'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('btn-crear-puesto'),
                      onPressed: () {
                        if (_puestoCtrl.text.trim().isEmpty) return;
                        if (widget.ctrl.guardarPuestoPersonal(nombre: _puestoCtrl.text)) {
                          _puestoCtrl.clear();
                        }
                      },
                      child: const Text('Agregar puesto'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final p in puestos)
                      InputChip(
                        label: Text(p.activo ? p.nombre : '${p.nombre} (Inactivo)'),
                        selected: p.activo,
                        onPressed: () => widget.ctrl.guardarPuestoPersonal(
                          id: p.id,
                          nombre: p.nombre,
                          activo: !p.activo,
                        ),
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
                        decoration: const InputDecoration(labelText: 'Nombre completo'),
                      ),
                    ),
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<String>(
                        initialValue: puestoSeleccionado,
                        decoration: const InputDecoration(labelText: 'Puesto'),
                        items: <DropdownMenuItem<String>>[
                          for (final p in puestos.where((x) => x.activo))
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
                        decoration: const InputDecoration(labelText: 'Sueldo (MXN)'),
                      ),
                    ),
                    SizedBox(
                      width: 160,
                      child: DropdownButtonFormField<PeriodoSueldo>(
                        initialValue: _periodo,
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
                        ? null
                        : () {
                            final centavos = parsearMontoMxnACentavosSeguro(_sueldoCtrl.text);
                            if (centavos == null || centavos <= 0) return;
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
                      final pagos = motor.pagosDePersonal(persona.id);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text('${persona.nombre} · ${puesto?.nombre ?? 'Puesto'}'),
                          subtitle: Text(
                            '${formatearMxn(persona.montoSueldoCentavos)} (${persona.periodoSueldo.etiqueta}) · ${pagos.length} pago(s) registrados',
                          ),
                          trailing: OutlinedButton.icon(
                            key: Key('btn-pagar-sueldo-${persona.id}'),
                            onPressed: () => widget.ctrl.registrarPagoSueldo(
                              personalId: persona.id,
                            ),
                            icon: const Icon(Icons.payments_outlined, size: 17),
                            label: const Text('Registrar pago'),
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
