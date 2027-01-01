import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';
import '../theme/ticket_termico_widget.dart';
import '../widgets/aviso_privacidad.dart';
import '../widgets/avisos_doyang.dart';
import '../widgets/calendario_doyang.dart';
import '../widgets/campo_fecha_calendario.dart';
import '../widgets/credenciales_qr.dart';
import '../widgets/visor_formato_examen.dart';

/// Vista 2 · App Móvil Android — Portal del Padre de Familia (`docs/diseno.md` §6.3).
///
/// Rediseñada con jerarquía visual clara (`ui-ux-pro-max` + `frontend-design`):
/// - Cabecera familiar compacta con pastillas táctiles `>= 48 dp` por hijo.
/// - Tarjeta protagonista de grado actual, banda semántica de cuenta y pase QR
///   visual escaneable para acceso al tatami.
/// - Bandeja de recibos seleccionables sin muros de botones azules, línea de
///   tiempo de cintas certificadas, inscripción a torneo con elección de
///   modalidad y tienda del dojang.
class VistaPadreAndroid extends ConsumerStatefulWidget {
  const VistaPadreAndroid({super.key});

  @override
  ConsumerState<VistaPadreAndroid> createState() => _VistaPadreAndroidState();
}

class _VistaPadreAndroidState extends ConsumerState<VistaPadreAndroid> {
  bool _responsivaTorneoAceptada = false;
  ModalidadTorneo _modalidadTorneo = ModalidadTorneo.kyorugi;
  final _pesoTorneoCtrl = TextEditingController();
  String? _pesoDeHijoId;
  String? _errorPeso;

  // Estado de la pestaña Inscripción (Nuevo ingreso)
  bool _usarFamiliaActual = true;
  final _regTutorCtrl = TextEditingController();
  final _regWhatsappCtrl = TextEditingController();
  final _regCorreoCtrl = TextEditingController();
  final _regNombreAlumnoCtrl = TextEditingController();
  final _regApellidosAlumnoCtrl = TextEditingController();
  final _regNacimientoCtrl = TextEditingController();
  final _regGrupoCtrl = TextEditingController();
  final _regSangreCtrl = TextEditingController();
  final _regAlergiasCtrl = TextEditingController();
  SexoRama _regRama = SexoRama.varonil;
  String? _regGradoId;
  bool _regPatriaPotestad = false;
  bool _regAvisoPrivacidad = false;
  bool _regConsentimientoSalud = false;

  @override
  void dispose() {
    _pesoTorneoCtrl.dispose();
    _regTutorCtrl.dispose();
    _regWhatsappCtrl.dispose();
    _regCorreoCtrl.dispose();
    _regNombreAlumnoCtrl.dispose();
    _regApellidosAlumnoCtrl.dispose();
    _regNacimientoCtrl.dispose();
    _regGrupoCtrl.dispose();
    _regSangreCtrl.dispose();
    _regAlergiasCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final tutor = estado.tutorActual;
    final hijos = estado.hijosTutorActual;
    final hijo = estado.hijoActual;
    final primario = Theme.of(context).colorScheme.primary;

    if (tutor.bloqueadoArco) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.family_restroom_outlined,
                size: 40,
                color: ColoresDoyang.tintaGrafito,
              ),
              const SizedBox(height: 10),
              Text(
                'No hay alumnos activos vinculados a esta cuenta familiar.',
                textAlign: TextAlign.center,
                style: TipografiaDoyang.cuerpo(
                  color: ColoresDoyang.tintaGrafito,
                  peso: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (hijo == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: estado.pestanaPadreIndex == 4
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: _construirPestanaInscripcion(estado, ctrl, tutor),
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.family_restroom_outlined,
                            size: 40,
                            color: ColoresDoyang.tintaGrafito,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No hay alumnos activos vinculados a esta cuenta familiar.',
                            textAlign: TextAlign.center,
                            style: TipografiaDoyang.cuerpo(
                              color: ColoresDoyang.tintaGrafito,
                              peso: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () => ctrl.cambiarPestanaPadre(4),
                            icon: const Icon(Icons.person_add_alt_rounded),
                            label: const Text('Inscribir alumno'),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              decoration: const BoxDecoration(
                color: ColoresDoyang.superficieTatami,
                border: Border(
                  top: BorderSide(color: ColoresDoyang.bordePiedra),
                ),
              ),
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
              child: Row(
                children: <Widget>[
                  _BotonDestinoInferior(
                    llave: const Key('nav-padre-inicio'),
                    etiqueta: 'Inicio',
                    iconoInactivo: Icons.home_outlined,
                    iconoActivo: Icons.home_rounded,
                    activo: estado.pestanaPadreIndex != 4,
                    alTocar: () => ctrl.cambiarPestanaPadre(0),
                  ),
                  _BotonDestinoInferior(
                    llave: const Key('nav-padre-inscripcion'),
                    etiqueta: 'Inscripción',
                    iconoInactivo: Icons.person_add_alt_outlined,
                    iconoActivo: Icons.person_add_alt_rounded,
                    activo: estado.pestanaPadreIndex == 4,
                    alTocar: () => ctrl.cambiarPestanaPadre(4),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Cabecera familiar compacta + selector horizontal multi-hijo (>= 48 dp)
        Container(
          decoration: const BoxDecoration(
            color: ColoresDoyang.superficieTatami,
            border: Border(
              bottom: BorderSide(color: ColoresDoyang.bordePiedra),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: ColoresDoyang.tintaGrafito,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Familia · ${tutor.nombreCompleto}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.celda(peso: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (final h in hijos)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _PastillaHijoSelector(
                          llave: Key('tab-hijo-${h.id}'),
                          alumno: h,
                          grado: estado.motor.obtenerGradoPorId(
                            h.gradoActualId,
                          ),
                          activo: h.id == hijo.id,
                          primario: primario,
                          alTocar: () => ctrl.seleccionarHijo(h.id),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Cuerpo desplazable de la pestaña activa
        Expanded(
          child: SingleChildScrollView(
            key: const Key('scroll-contenido-padre'),
            padding: const EdgeInsets.all(12),
            child: _construirContenidoPestana(estado, ctrl, tutor, hijo),
          ),
        ),

        // Barra inferior de 4 destinos táctiles (>= 48 dp, íconos outline -> rounded)
        Container(
          decoration: const BoxDecoration(
            color: ColoresDoyang.superficieTatami,
            border: Border(
              top: BorderSide(color: ColoresDoyang.bordePiedra),
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
          child: Row(
            children: <Widget>[
              _BotonDestinoInferior(
                llave: const Key('nav-padre-inicio'),
                etiqueta: 'Inicio',
                iconoInactivo: Icons.home_outlined,
                iconoActivo: Icons.home_rounded,
                activo: estado.pestanaPadreIndex == 0,
                alTocar: () => ctrl.cambiarPestanaPadre(0),
              ),
              _BotonDestinoInferior(
                llave: const Key('nav-padre-tickets'),
                etiqueta: 'Tickets',
                iconoInactivo: Icons.receipt_long_outlined,
                iconoActivo: Icons.receipt_long_rounded,
                activo: estado.pestanaPadreIndex == 1,
                alTocar: () => ctrl.cambiarPestanaPadre(1),
              ),
              _BotonDestinoInferior(
                llave: const Key('nav-padre-grados'),
                etiqueta: 'Grados',
                iconoInactivo: Icons.workspace_premium_outlined,
                iconoActivo: Icons.workspace_premium_rounded,
                activo: estado.pestanaPadreIndex == 2,
                alTocar: () => ctrl.cambiarPestanaPadre(2),
              ),
              _BotonDestinoInferior(
                llave: const Key('nav-padre-tienda'),
                etiqueta: 'Tienda',
                iconoInactivo: Icons.shopping_bag_outlined,
                iconoActivo: Icons.shopping_bag_rounded,
                activo: estado.pestanaPadreIndex == 3,
                alTocar: () => ctrl.cambiarPestanaPadre(3),
              ),
              _BotonDestinoInferior(
                llave: const Key('nav-padre-inscripcion'),
                etiqueta: 'Inscripción',
                iconoInactivo: Icons.person_add_alt_outlined,
                iconoActivo: Icons.person_add_alt_rounded,
                activo: estado.pestanaPadreIndex == 4,
                alTocar: () => ctrl.cambiarPestanaPadre(4),
              ),
              _BotonDestinoInferior(
                llave: const Key('nav-padre-calendario'),
                etiqueta: 'Calendario',
                iconoInactivo: Icons.calendar_month_outlined,
                iconoActivo: Icons.calendar_month_rounded,
                activo: estado.pestanaPadreIndex == 5,
                alTocar: () => ctrl.cambiarPestanaPadre(5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _construirContenidoPestana(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    TutorFamilia tutor,
    Alumno hijo,
  ) {
    switch (estado.pestanaPadreIndex) {
      case 0:
        return _construirPestanaInicioHijo(estado, ctrl, tutor, hijo);
      case 1:
        return _construirPestanaTickets(estado, ctrl, tutor);
      case 2:
        return _construirPestanaGradosYEventos(estado, ctrl, hijo);
      case 3:
        return _construirPestanaTiendaEquipo(estado, ctrl, hijo);
      case 4:
        return _construirPestanaInscripcion(estado, ctrl, tutor);
      case 5:
        return SizedBox(
          height: 580,
          child: PantallaCalendarioDoyang(
            soloLecturaFamilia: true,
            filtroHijoIdInicial: hijo.id,
          ),
        );
      default:
        return _construirPestanaInicioHijo(estado, ctrl, tutor, hijo);
    }
  }

  // ── PESTAÑA 0: INICIO · PROGRESO DE CINTA, CUENTA Y PASE QR ──────────────

  Widget _construirPestanaInicioHijo(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    TutorFamilia tutor,
    Alumno hijo,
  ) {
    final gradoActual = estado.motor.obtenerGradoPorId(hijo.gradoActualId);
    final dictamen = estado.motor.evaluarElegibilidadExamen(hijo.id);
    final cargosHijo = estado.motor
        .cargosPendientesTutor(tutor.id)
        .where((c) => c.alumnoId == hijo.id || c.alumnoId == null)
        .toList();
    final saldoHijoCentavos =
        cargosHijo.fold<int>(0, (s, c) => s + c.saldoCentavos);
    final ticketsFamilia =
        estado.motor.tickets.where((t) => t.tutorId == tutor.id).toList();
    final pedidosHijo = estado.motor.pedidosEquipo
        .where((p) => p.alumnoId == hijo.id)
        .toList();

    final requeridas = dictamen.asistenciasRequeridas > 0
        ? dictamen.asistenciasRequeridas
        : 24;
    final progreso =
        (hijo.asistenciasEnGradoActual / requeridas).clamp(0.0, 1.0);

    final eventosHijo = estado.motor.eventosVisiblesPara(
      rolActor: RolUsuario.tutor,
      tutorId: tutor.id,
      alumnoIdOpcional: hijo.id,
    );
    final proximosEventos = eventosHijo
        .where((e) => !e.esAviso && e.fechaFinIso.compareTo(hoyIso()) >= 0)
        .toList()
      ..sort((a, b) => a.fechaInicioIso.compareTo(b.fechaInicioIso));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AvisosParaFamilia(
          avisos: estado.motor.avisosVigentes(eventosHijo, hoyIso()),
        ),
        // 0. Próximos eventos de este hijo (Parte 3 · Boceto 3.1)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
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
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'PRÓXIMOS EVENTOS DE ${hijo.nombre.toUpperCase()}',
                      style: TipografiaDoyang.etiqueta(),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ctrl.cambiarPestanaPadre(5),
                    child: const Text('Ver calendario'),
                  ),
                ],
              ),
              if (proximosEventos.isEmpty)
                Text('Sin eventos próximos.', style: TipografiaDoyang.metadato())
              else
                for (final ev in proximosEventos.take(3))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 6,
                      backgroundColor: Color(ev.tipo.colorArgb),
                    ),
                    title: Text(ev.titulo),
                    subtitle: Text(
                      '${fechaLegible(ev.fechaInicioIso)} · ${ev.todoElDia ? 'Todo el día' : (ev.horaInicioOpcional ?? '')}',
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                    onTap: () => mostrarDetalleEvento(
                      context,
                      ev,
                      soloLecturaFamilia: true,
                      nombreHijoContexto: hijo.nombre,
                    ),
                  ),
            ],
          ),
        ),
        // 1. Bloque protagonista: Faja de cinta actual y avance a examen
        Container(
          decoration: BoxDecoration(
            color: ColoresDoyang.superficieTatami,
            borderRadius: const BorderRadius.all(
              Radius.circular(DimensionesDoyang.radioDestacado),
            ),
            border: Border.all(color: ColoresDoyang.bordePiedra),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: ColoresDoyang.sombraSuave,
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          padding: const EdgeInsets.all(14),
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
                    'GRADO ACTUAL · ${hijo.nombre.toUpperCase()}',
                    style: TipografiaDoyang.tituloSeccion(),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: dictamen.elegible
                          ? ColoresDoyang.fondoJadeSuave
                          : ColoresDoyang.fondoAmbarSuave,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(DimensionesDoyang.radioPastilla),
                      ),
                    ),
                    child: Text(
                      dictamen.elegible
                          ? 'Elegible para examen ✓'
                          : 'En preparación',
                      style: TipografiaDoyang.metadato(
                        color: dictamen.elegible
                            ? ColoresDoyang.jadeAprobado
                            : ColoresDoyang.ambarTatami,
                        peso: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              BeltWidget(grado: gradoActual),
              const SizedBox(height: 12),
              Text(
                'Siguiente meta: ${dictamen.siguienteGrado?.codigo ?? "Grado máximo"} (${dictamen.siguienteGrado?.nombre ?? "Dan"})',
                style: TipografiaDoyang.celda(peso: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      'Asistencias: ${hijo.asistenciasEnGradoActual} de $requeridas clases',
                      style: TipografiaDoyang.celda(),
                    ),
                  ),
                  Text(
                    '${(progreso * 100).round()}%',
                    style: TipografiaDoyang.celda(
                      color: dictamen.elegible
                          ? ColoresDoyang.jadeAprobado
                          : ColoresDoyang.azulChung,
                      peso: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                child: LinearProgressIndicator(
                  value: progreso,
                  minHeight: 9,
                  backgroundColor: ColoresDoyang.esqueletoCarga,
                  color: dictamen.elegible
                      ? ColoresDoyang.jadeAprobado
                      : ColoresDoyang.azulChung,
                ),
              ),
              if (!dictamen.elegible && dictamen.motivos.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  'Requisitos pendientes: ${dictamen.motivos.join(" · ")}',
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.ambarTatami,
                    peso: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. Banda semántica de Estado de Cuenta
        Container(
          decoration: BoxDecoration(
            color: saldoHijoCentavos == 0
                ? ColoresDoyang.fondoJadeSuave
                : ColoresDoyang.superficieTatami,
            borderRadius: const BorderRadius.all(
              Radius.circular(DimensionesDoyang.radioContenedor),
            ),
            border: Border.all(
              color: saldoHijoCentavos == 0
                  ? ColoresDoyang.jadeAprobado.withValues(alpha: 0.4)
                  : ColoresDoyang.selloHong.withValues(alpha: 0.55),
              width: 1.2,
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Estado de cuenta · ${hijo.nombre}',
                style: TipografiaDoyang.etiqueta(
                  color: ColoresDoyang.tintaCinturonNegro,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                saldoHijoCentavos == 0
                    ? 'Mensualidad al corriente ✓'
                    : 'SALDO PENDIENTE: ${formatearMxn(saldoHijoCentavos)}',
                style: TipografiaDoyang.tituloSeccion(
                  color: saldoHijoCentavos == 0
                      ? ColoresDoyang.jadeAprobado
                      : ColoresDoyang.selloHong,
                ),
              ),
              if (cargosHijo.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                for (final c in cargosHijo)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            c.concepto,
                            style: TipografiaDoyang.celda(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatearMxn(c.saldoCentavos),
                          style: TipografiaDoyang.celda(
                            color: ColoresDoyang.selloHong,
                            peso: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (ticketsFamilia.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const Key('btn-ver-ultimo-recibo-padre'),
                  onPressed: () {
                    ctrl.seleccionarTicket(ticketsFamilia.last.id);
                    ctrl.cambiarPestanaPadre(1);
                  },
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: Text(
                    'Ver recibo ${ticketsFamilia.last.folio} (${formatearMxn(ticketsFamilia.last.totalPagadoCentavos)})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 3. Pase QR escaneable de entrada al tatami + pedidos de equipo
        _ContenedorSeccionMovil(
          titulo: 'Pase QR de asistencia y equipo',
          subtitulo: hijo.horarioGrupo,
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: ColoresDoyang.superficieAlterna,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(DimensionesDoyang.radioBoton),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    InkWell(
                      key: const Key('qr-pase-hijo'),
                      onTap: () => mostrarPaseQr(context, hijo),
                      child: QrDeterministaDoyang(
                        semilla: hijo.codigoQr,
                        tamano: 72,
                        etiquetaSemantica:
                            'Código QR de asistencia de ${hijo.nombreCompleto}. Toca para verlo grande',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            hijo.nombreCompleto,
                            style: TipografiaDoyang.celda(
                              peso: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            hijo.codigoQr,
                            style: TipografiaDoyang.ticketMonoespaciado(
                              compacto: true,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Toca el código para verlo grande y enséñalo al entrar al tatami',
                            style: TipografiaDoyang.metadato(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (pedidosHijo.isEmpty)
                Text(
                  'Sin pedidos de equipo activos.',
                  style: TipografiaDoyang.metadato(),
                )
              else
                for (final p in pedidosHijo)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: p.estadoEntrega ==
                                EstadoEntregaEquipo.pagadoPendienteEntrega
                            ? ColoresDoyang.fondoJadeSuave
                            : ColoresDoyang.papelDobok,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioInterno),
                        ),
                        border: Border.all(color: ColoresDoyang.bordePiedra),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: <Widget>[
                          Text(
                            '${p.nombreProductoSnapshot} (Talla ${p.tallaSnapshot})',
                            style: TipografiaDoyang.celda(
                              peso: FontWeight.w600,
                            ),
                          ),
                          Text(
                            _textoEstadoPedidoPadre(p.estadoEntrega),
                            style: TipografiaDoyang.metadato(
                              color: p.estadoEntrega ==
                                      EstadoEntregaEquipo.pagadoPendienteEntrega
                                  ? ColoresDoyang.jadeAprobado
                                  : ColoresDoyang.ambarTatami,
                              peso: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  // ── PESTAÑA 1: BANDEJA DE TICKETS DE COMPROBANTE ─────────────────────────

  Widget _construirPestanaTickets(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    TutorFamilia tutor,
  ) {
    final tickets = estado.motor.tickets
        .where((t) => t.tutorId == tutor.id)
        .toList()
        .reversed
        .toList();
    final candidato = estado.ticketActual;
    final seleccionado = (candidato != null && candidato.tutorId == tutor.id)
        ? candidato
        : (tickets.isNotEmpty ? tickets.first : null);
    final primario = Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _ContenedorSeccionMovil(
          titulo: 'Comprobantes de pago (${tickets.length})',
          subtitulo: 'Toca un recibo para ver su folio y código QR',
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (tickets.isEmpty)
                Text(
                  'Aún no tienes comprobantes emitidos.',
                  style: TipografiaDoyang.celda(),
                )
              else
                for (final t in tickets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Semantics(
                      button: true,
                      selected: seleccionado?.id == t.id,
                      child: Material(
                        color: seleccionado?.id == t.id
                            ? primario.withValues(alpha: 0.08)
                            : ColoresDoyang.papelDobok,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioBoton),
                        ),
                        child: InkWell(
                          key: Key('item-ticket-padre-${t.folio}'),
                          onTap: () => ctrl.seleccionarTicket(t.id),
                          borderRadius: const BorderRadius.all(
                            Radius.circular(DimensionesDoyang.radioBoton),
                          ),
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: DimensionesDoyang.objetivoTactilMinimo,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.all(
                                Radius.circular(DimensionesDoyang.radioBoton),
                              ),
                              border: Border.all(
                                color: seleccionado?.id == t.id
                                    ? primario
                                    : ColoresDoyang.bordePiedra,
                                width: seleccionado?.id == t.id ? 1.5 : 1.0,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        t.folio,
                                        overflow: TextOverflow.ellipsis,
                                        style: TipografiaDoyang
                                            .ticketMonoespaciado(
                                          peso: FontWeight.w700,
                                          compacto: true,
                                        ),
                                      ),
                                      Text(
                                        '${EtiquetasDominioDoyang.metodoPago(t.metodoPago)} · ${fechaLegible(t.emitidoEnIso)}',
                                        overflow: TextOverflow.ellipsis,
                                        style: TipografiaDoyang.metadato(),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  t.cancelado
                                      ? 'Cancelado'
                                      : formatearMxn(t.totalPagadoCentavos),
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
                    ),
                  ),
            ],
          ),
        ),
        if (seleccionado != null) ...<Widget>[
          const SizedBox(height: 12),
          TicketTermicoWidget(
            ticket: seleccionado,
            academia: estado.motor.academia,
            anchoColumnas: 32,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => ctrl.exportarTicketImprimible(seleccionado),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text('Imprimir o guardar comprobante PDF'),
          ),
        ],
      ],
    );
  }

  // ── PESTAÑA 2: GRADOS, HISTORIAL Y TORNEOS CON RESPONSIVA ────────────────

  Widget _construirPestanaGradosYEventos(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    Alumno hijo,
  ) {
    final gradoActual = estado.motor.obtenerGradoPorId(hijo.gradoActualId);
    final historial = estado.motor.historialGrados
        .where((h) => h.alumnoId == hijo.id)
        .toList();
    final torneo = estado.motor.torneos.where((t) => t.abierto).firstOrNull ??
        estado.motor.torneos.firstOrNull;
    if (_pesoDeHijoId != hijo.id) {
      _pesoDeHijoId = hijo.id;
      _responsivaTorneoAceptada = false;
      _errorPeso = null;
      _pesoTorneoCtrl.text = hijo.pesoKgOpcional?.toString() ?? '';
    }
    final yaInscritoTorneo = torneo != null &&
        estado.motor.inscripcionesTorneo.any(
          (i) => i.torneoId == torneo.id && i.alumnoId == hijo.id,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _ContenedorSeccionMovil(
          titulo: 'Historial de cintas · ${hijo.nombre}',
          subtitulo: '${historial.length} grado(s) certificado(s) en dojang',
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              BeltWidget(grado: gradoActual),
              const SizedBox(height: 12),
              if (historial.isEmpty)
                Text(
                  'Aún no hay ascensos previos registrados.',
                  style: TipografiaDoyang.metadato(),
                )
              else
                for (final h in historial.reversed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: ColoresDoyang.papelDobok,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioInterno),
                        ),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          BeltWidget(
                            grado: estado.motor.obtenerGradoPorId(h.gradoId),
                            minimalista: true,
                          ),
                          Text(
                            h.esAjusteManual
                                ? '${fechaLegible(h.obtenidoEnIso)} · Ajuste manual'
                                : '${fechaLegible(h.obtenidoEnIso)} · ${h.sinodal}',
                            style: TipografiaDoyang.metadato(),
                          ),
                        ],
                      ),
                    ),
                  ),
              for (final insc in estado.motor.inscripcionesExamen.where((i) {
                if (i.alumnoId != hijo.id) return false;
                final conv = estado.motor.convocatoriasExamen
                    .where((c) => c.id == i.convocatoriaId)
                    .firstOrNull;
                if (conv == null || i.bloqueOpcional == null) return false;
                return conv.bloque(i.bloqueOpcional!)?.firmado ?? false;
              })) ...<Widget>[
                Builder(
                  builder: (context) {
                    final conv = estado.motor.convocatoriasExamen
                        .firstWhere((c) => c.id == insc.convocatoriaId);
                    final bloque = conv.bloque(insc.bloqueOpcional!);
                    final eval = insc.evaluacionOpcional;
                    final prom = eval?.promedioPara(conv.rubrosActivos);
                    final aprobado = eval?.aprobadoPara(conv.rubrosActivos) ?? false;
                    final esDestacado =
                        bloque?.destacadoInscripcionIdOpcional == insc.id;
                    final gActual =
                        estado.motor.obtenerGradoPorId(insc.gradoActualId);
                    final gAspirado =
                        estado.motor.obtenerGradoPorId(insc.gradoAspiradoId);
                    return Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: ColoresDoyang.bordePiedra),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            conv.titulo,
                            style: TipografiaDoyang.celda(peso: FontWeight.w700),
                          ),
                          Text(
                            fechaLegible(conv.fechaIso),
                            style: TipografiaDoyang.metadato(),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: aprobado
                                      ? ColoresDoyang.fondoJadeSuave
                                      : ColoresDoyang.fondoAmbarSuave,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${aprobado ? 'Aprobado' : 'No aprobado'}${prom != null ? ' · ${prom.toStringAsFixed(1)}' : ''}',
                                  style: TipografiaDoyang.metadato(
                                    color: aprobado
                                        ? ColoresDoyang.jadeAprobado
                                        : ColoresDoyang.ambarTatami,
                                    peso: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (esDestacado)
                                Text(
                                  '★ Destacado del grupo',
                                  style: TipografiaDoyang.metadato(
                                    color: ColoresDoyang.ambarTatami,
                                    peso: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${gActual.nombre} → ${gAspirado.nombre}',
                            style: TipografiaDoyang.metadato(),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              OutlinedButton(
                                key: Key('familia-ver-formato-${insc.id}'),
                                onPressed: () => mostrarVisorFormatoExamen(
                                  context,
                                  academia: estado.motor.academia,
                                  convocatoria: conv,
                                  inscripcion: insc,
                                  alumno: hijo,
                                  gradoActual: gActual,
                                  gradoAspirado: gAspirado,
                                  grupoNombre: hijo.horarioGrupo,
                                ),
                                child: const Text('Ver formato'),
                              ),
                              FilledButton(
                                key: Key('familia-descargar-pdf-${insc.id}'),
                                onPressed: () => descargarFormatoExamenPdf(
                                  context,
                                  academia: estado.motor.academia,
                                  convocatoria: conv,
                                  inscripcion: insc,
                                  alumno: hijo,
                                  gradoActual: gActual,
                                  gradoAspirado: gAspirado,
                                  grupoNombre: hijo.horarioGrupo,
                                ),
                                child: const Text('Descargar PDF'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        if (torneo != null) ...<Widget>[
          const SizedBox(height: 12),
          _ContenedorSeccionMovil(
            titulo: torneo.nombre,
            subtitulo:
                '${torneo.sede} · ${fechaLegible(torneo.fechaEventoIso)} · ${estado.motor.precioTorneoDe(hijo, torneo) == 0 ? "Sin costo" : "Cuota ${formatearMxn(estado.motor.precioTorneoDe(hijo, torneo))}"}',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (yaInscritoTorneo)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.fondoJadeSuave,
                      borderRadius: const BorderRadius.all(
                        Radius.circular(DimensionesDoyang.radioInterno),
                      ),
                      border: Border.all(color: ColoresDoyang.jadeAprobado),
                    ),
                    child: Text(
                      '${hijo.nombre} ya se encuentra inscrito en este torneo ✓',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.jadeAprobado,
                        peso: FontWeight.w700,
                      ),
                    ),
                  )
                else if (!torneo.abierto)
                  Text('Las inscripciones ya cerraron.', style: TipografiaDoyang.celda())
                else ...<Widget>[
                Text(
                  'Modalidad de competencia:',
                  style: TipografiaDoyang.etiqueta(
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final mod in ModalidadTorneo.values)
                      ChoiceChip(
                        label: Text(
                          EtiquetasDominioDoyang.modalidadTorneo(mod),
                        ),
                        selected: _modalidadTorneo == mod,
                        onSelected: (_) =>
                            setState(() => _modalidadTorneo = mod),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: Key('torneo-peso-padre-${hijo.id}'),
                  controller: _pesoTorneoCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Peso actual en kg',
                    errorText: _errorPeso,
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  key: Key('torneo-responsiva-padre-${hijo.id}'),
                  value: _responsivaTorneoAceptada,
                  onChanged: (v) =>
                      setState(() => _responsivaTorneoAceptada = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Acepto digitalmente la carta responsiva de participación como padre/tutor de ${hijo.nombre}.',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.tintaCinturonNegro,
                      peso: FontWeight.w600,
                    ),
                  ),
                ),
                FilledButton(
                  key: Key('btn-inscribir-torneo-padre-${hijo.id}'),
                  // Sin la carta responsiva aceptada no se puede inscribir.
                  onPressed: !_responsivaTorneoAceptada
                      ? null
                      : () {
                          final peso = double.tryParse(
                            _pesoTorneoCtrl.text.trim().replaceAll(',', '.'),
                          );
                          final bien = peso != null && peso >= 10 && peso <= 250;
                          setState(
                            () => _errorPeso =
                                bien ? null : 'Escribe su peso, por ejemplo 34.5.',
                          );
                          if (!bien) return;
                          ctrl.inscribirATorneo(
                            torneoId: torneo.id,
                            alumnoId: hijo.id,
                            modalidad: _modalidadTorneo,
                            pesoKg: peso,
                            // La división la decide la academia.
                            categoriaDivision: 'Por definir',
                            responsivaTutorAceptada: _responsivaTorneoAceptada,
                          );
                        },
                  child: Text('Inscribir a ${hijo.nombre} al torneo'),
                ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ── PESTAÑA 3: TIENDA DE EQUIPO DEL DOJANG ───────────────────────────────

  Widget _construirPestanaTiendaEquipo(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    Alumno hijo,
  ) {
    final pedidosHijo = estado.motor.pedidosEquipo
        .where((p) => p.alumnoId == hijo.id)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _ContenedorSeccionMovil(
          titulo: 'Equipo oficial para ${hijo.nombre}',
          subtitulo: 'Se aparta en recepción y se liquida en caja',
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final prod
                  in estado.motor.productosEquipo.where((p) => p.activo))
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: <Widget>[
                          Text(
                            prod.nombre,
                            style: TipografiaDoyang.cuerpo(
                              peso: FontWeight.w700,
                            ),
                          ),
                          Text(
                            formatearMxn(prod.precioCentavos),
                            style: TipografiaDoyang.tituloSeccion(
                              color: ColoresDoyang.azulChung,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Talla ${prod.talla} · ${prod.existencias > 0 ? "${prod.existencias} disponibles" : "Agotado"}',
                        style: TipografiaDoyang.metadato(
                          color: prod.existencias > 0
                              ? ColoresDoyang.tintaGrafito
                              : ColoresDoyang.selloHong,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        key: Key('btn-tienda-padre-${prod.id}'),
                        onPressed: prod.existencias <= 0
                            ? null
                            : () => ctrl.solicitarEquipo(
                                  alumnoId: hijo.id,
                                  productoId: prod.id,
                                ),
                        child: Text('Solicitar para ${hijo.nombre}'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ContenedorSeccionMovil(
          titulo: 'Mis pedidos (${pedidosHijo.length})',
          hijo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (pedidosHijo.isEmpty)
                Text(
                  'Aún no has solicitado equipo para ${hijo.nombre}.',
                  style: TipografiaDoyang.celda(
                    color: ColoresDoyang.tintaGrafito,
                  ),
                )
              else
                for (final p in pedidosHijo)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '• ${p.nombreProductoSnapshot} (${p.tallaSnapshot}): ${_textoEstadoPedidoPadre(p.estadoEntrega)}',
                      style: TipografiaDoyang.celda(peso: FontWeight.w700),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  // ── PESTAÑA 4: INSCRIPCIÓN / NUEVO INGRESO DE ALUMNO ────────────────────

  Widget _construirPestanaInscripcion(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
    TutorFamilia tutor,
  ) {
    final grados = estado.motor.grados;
    final gradoSeleccionado = grados.any((g) => g.id == _regGradoId)
        ? _regGradoId!
        : (grados.isNotEmpty ? grados.first.id : 'grado-10-kup');
    final tieneTutorActual = tutor.id.isNotEmpty && !tutor.bloqueadoArco;
    // Desde su app, la familia manda una solicitud; recepción da el alta.
    final desdeSuApp = estado.rolDeSesion == RolUsuario.tutor;
    final enRevision = estado.motor.solicitudesInscripcion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
          _ContenedorSeccionMovil(
            titulo: 'Inscripción · Nuevo ingreso',
            subtitulo:
                desdeSuApp
                    ? 'Manda los datos de tu hijo y ${estado.motor.academia.nombre} te confirma.'
                    : 'Registra los datos del alumno y del padre o tutor para darlo de alta en ${estado.motor.academia.nombre}.',
            hijo: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (desdeSuApp)
                  for (final s in enRevision)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${s.nombreCompleto}: solicitud enviada, en revisión.',
                        style: TipografiaDoyang.celda(peso: FontWeight.w700),
                      ),
                    ),
                if (tieneTutorActual && !desdeSuApp) ...<Widget>[
                  SwitchListTile.adaptive(
                    key: const Key('switch-inscripcion-familia-actual'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Agregar a mi familia actual (${tutor.nombreCompleto})',
                      style: TipografiaDoyang.celda(peso: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'Desactívalo si deseas registrar una familia distinta.',
                      style: TipografiaDoyang.metadato(),
                    ),
                    value: _usarFamiliaActual,
                    onChanged: (v) => setState(() => _usarFamiliaActual = v),
                  ),
                  const SizedBox(height: 8),
                ],
                if (!desdeSuApp && (!tieneTutorActual || !_usarFamiliaActual)) ...<Widget>[
                  TextField(
                    key: const Key('input-inscripcion-tutor'),
                    controller: _regTutorCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre completo del padre o tutor',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('input-inscripcion-whatsapp'),
                    controller: _regWhatsappCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Teléfono WhatsApp (10 dígitos)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('input-inscripcion-correo'),
                    controller: _regCorreoCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico (opcional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  key: const Key('input-inscripcion-nombre'),
                  controller: _regNombreAlumnoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre(s) del alumno',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('input-inscripcion-apellidos'),
                  controller: _regApellidosAlumnoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Apellidos del alumno',
                  ),
                ),
                const SizedBox(height: 8),
                CampoFechaCalendario(
                  campoKey: const Key('input-inscripcion-nacimiento'),
                  controller: _regNacimientoCtrl,
                  labelText: 'Fecha de nacimiento (DD/MM/AAAA)',
                  hintText: '15/08/2016',
                  esFechaNacimiento: true,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<SexoRama>(
                  initialValue: _regRama,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Rama'),
                  items: const <DropdownMenuItem<SexoRama>>[
                    DropdownMenuItem<SexoRama>(
                      value: SexoRama.varonil,
                      child: Text('Varonil'),
                    ),
                    DropdownMenuItem<SexoRama>(
                      value: SexoRama.femenil,
                      child: Text('Femenil'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _regRama = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: gradoSeleccionado,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Cinta / Grado inicial',
                  ),
                  items: <DropdownMenuItem<String>>[
                    for (final g in grados)
                      DropdownMenuItem<String>(
                        value: g.id,
                        child: Text(
                          '${g.codigo} · ${g.nombre}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _regGradoId = v),
                ),
                const SizedBox(height: 8),
                if (!desdeSuApp)
                TextField(
                  key: const Key('input-inscripcion-grupo'),
                  controller: _regGrupoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Grupo / Horario preferido',
                  ),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _regPatriaPotestad,
                  onChanged: (v) =>
                      setState(() => _regPatriaPotestad = v ?? false),
                  title: Text(
                    '[Obligatorio menores] Declaro ejercer la patria potestad o tutela legal del alumno.',
                    style: TipografiaDoyang.metadato(),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _regAvisoPrivacidad,
                  onChanged: (v) =>
                      setState(() => _regAvisoPrivacidad = v ?? false),
                  title: Text(
                    '[Obligatorio] Acepto el Aviso de Privacidad Integral (LFPDPPP 2025).',
                    style: TipografiaDoyang.metadato(),
                  ),
                ),
                const EnlaceAvisoPrivacidad(),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _regConsentimientoSalud,
                  onChanged: (v) =>
                      setState(() => _regConsentimientoSalud = v ?? false),
                  title: Text(
                    '[Opcional] Autorizo guardar tipo de sangre y alergias para emergencias en tatami.',
                    style: TipografiaDoyang.metadato(),
                  ),
                ),
                if (_regConsentimientoSalud) ...<Widget>[
                  const SizedBox(height: 6),
                  TextField(
                    key: const Key('input-inscripcion-sangre'),
                    controller: _regSangreCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de sangre (opcional)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('input-inscripcion-alergias'),
                    controller: _regAlergiasCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Alergias o cuidados médicos (opcional)',
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('btn-registrar-nuevo-ingreso-padre'),
                  onPressed: () {
                    final usarActual = tieneTutorActual && _usarFamiliaActual;
                    final ok = desdeSuApp
                        ? ctrl.solicitarInscripcion(
                            nombre: _regNombreAlumnoCtrl.text,
                            apellidos: _regApellidosAlumnoCtrl.text,
                            fechaNacimiento: _regNacimientoCtrl.text,
                            rama: _regRama,
                            gradoId: gradoSeleccionado,
                            patriaPotestad: _regPatriaPotestad,
                            aceptoAviso: _regAvisoPrivacidad,
                            consentimientoSalud: _regConsentimientoSalud,
                            tipoSangre: _regSangreCtrl.text,
                            alergias: _regAlergiasCtrl.text,
                          )
                        : ctrl.registrarFamiliaYAlumno(
                      tutorExistenteId: usarActual ? tutor.id : null,
                      nombreTutor:
                          usarActual ? tutor.nombreCompleto : _regTutorCtrl.text,
                      telefonoWhatsapp: usarActual
                          ? tutor.telefonoWhatsapp
                          : _regWhatsappCtrl.text,
                      correoTutor:
                          usarActual ? tutor.correo : _regCorreoCtrl.text,
                      parentesco: usarActual ? tutor.parentesco : 'Madre / Padre',
                      declaracionPatriaPotestad: _regPatriaPotestad,
                      aceptoAvisoIntegral: _regAvisoPrivacidad,
                      consentimientoSaludExpreso: _regConsentimientoSalud,
                      consentimientoFotoInterna: false,
                      consentimientoPromociones: false,
                      nombreAlumno: _regNombreAlumnoCtrl.text,
                      apellidosAlumno: _regApellidosAlumnoCtrl.text,
                      fechaNacimientoIso: _regNacimientoCtrl.text,
                      sexoRama: _regRama,
                      gradoActualId: gradoSeleccionado,
                      horarioGrupo: _regGrupoCtrl.text.trim().isEmpty
                          ? 'General'
                          : _regGrupoCtrl.text.trim(),
                      fechaUltimoGradoIso: hoyIso(),
                      tipoSangreOpcional:
                          _regConsentimientoSalud ? _regSangreCtrl.text : null,
                      alergiasCuidadosOpcional:
                          _regConsentimientoSalud ? _regAlergiasCtrl.text : null,
                    );
                    if (ok) {
                      _regNombreAlumnoCtrl.clear();
                      _regApellidosAlumnoCtrl.clear();
                      _regNacimientoCtrl.clear();
                      _regSangreCtrl.clear();
                      _regAlergiasCtrl.clear();
                      setState(() {
                        _regPatriaPotestad = false;
                        _regAvisoPrivacidad = false;
                        _regConsentimientoSalud = false;
                      });
                      if (!desdeSuApp) ctrl.cambiarPestanaPadre(0);
                    }
                  },
                  icon: const Icon(Icons.how_to_reg_rounded),
                  label: Text(desdeSuApp ? 'Mandar solicitud' : 'Registrar nuevo ingreso'),
                ),
                const SizedBox(
                  key: Key('fin-inscripcion-padre'),
                  height: 32,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PastillaHijoSelector extends StatelessWidget {
  final Key llave;
  final Alumno alumno;
  final GradoCinta grado;
  final bool activo;
  final Color primario;
  final VoidCallback alTocar;

  const _PastillaHijoSelector({
    required this.llave,
    required this.alumno,
    required this.grado,
    required this.activo,
    required this.primario,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: activo,
      child: activo
          ? FilledButton(
              key: llave,
              style: EstilosBotonDoyang.pastillaSeleccion(
                activo: true,
                primario: primario,
              ),
              onPressed: alTocar,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: ColoresDoyang.desdeHex(grado.colorBaseHex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: ColoresDoyang.superficieTatami,
                        width: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text('${alumno.nombre} (${alumno.calcularEdadAnios()})'),
                ],
              ),
            )
          : OutlinedButton(
              key: llave,
              style: EstilosBotonDoyang.pastillaSeleccion(
                activo: false,
                primario: primario,
              ),
              onPressed: alTocar,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: ColoresDoyang.desdeHex(grado.colorBaseHex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: ColoresDoyang.bordeCintaBlanca,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text('${alumno.nombre} (${alumno.calcularEdadAnios()})'),
                ],
              ),
            ),
    );
  }
}

class _ContenedorSeccionMovil extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final Widget hijo;

  const _ContenedorSeccionMovil({
    required this.titulo,
    this.subtitulo,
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
      padding: const EdgeInsets.all(14),
      child: Material(
        color: ColoresDoyang.transparente,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(titulo, style: TipografiaDoyang.subtituloSeccion()),
            if (subtitulo != null) ...<Widget>[
              const SizedBox(height: 2),
              Text(subtitulo!, style: TipografiaDoyang.metadato()),
            ],
            const SizedBox(height: 12),
            hijo,
          ],
        ),
      ),
    );
  }
}

class _BotonDestinoInferior extends StatelessWidget {
  final Key llave;
  final String etiqueta;
  final IconData iconoInactivo;
  final IconData iconoActivo;
  final bool activo;
  final VoidCallback alTocar;

  const _BotonDestinoInferior({
    required this.llave,
    required this.etiqueta,
    required this.iconoInactivo,
    required this.iconoActivo,
    required this.activo,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final primario = Theme.of(context).colorScheme.primary;
    final color = activo ? primario : ColoresDoyang.tintaGrafito;
    return Expanded(
      child: Semantics(
        button: true,
        selected: activo,
        label: etiqueta,
        child: InkWell(
          key: llave,
          onTap: alTocar,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: DimensionesDoyang.objetivoTactilMinimo,
            ),
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: activo
                  ? primario.withValues(alpha: 0.12)
                  : ColoresDoyang.transparente,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  activo ? iconoActivo : iconoInactivo,
                  color: color,
                  size: 21,
                ),
                const SizedBox(height: 2),
                // Se encoge un poco antes que cortar el nombre.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    etiqueta,
                    maxLines: 1,
                    style: TipografiaDoyang.metadato(
                      color: color,
                      peso: activo ? FontWeight.w700 : FontWeight.w500,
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

String _textoEstadoPedidoPadre(EstadoEntregaEquipo estado) {
  switch (estado) {
    case EstadoEntregaEquipo.pendientePago:
      return 'Pago pendiente';
    case EstadoEntregaEquipo.pagadoPendienteEntrega:
      return 'Pagado · Listo para recoger';
    case EstadoEntregaEquipo.entregado:
      return 'Pagado y Entregado';
    case EstadoEntregaEquipo.cancelado:
      return 'Cancelado';
  }
}
