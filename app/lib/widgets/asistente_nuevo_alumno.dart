import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../estado/controlador_doyang.dart';
import '../servicios/cliente_red_doyang.dart';
import '../servicios/utilidades_externas.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';
import 'aviso_privacidad.dart';
import 'codigo_qr.dart';

/// Abre el diálogo de QR de inscripción pública para que el papá escanee.
Future<void> mostrarQrInscripcionAcademia(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _DialogoQrInscripcionAcademia(),
  );
}

/// Abre el asistente de inscripción de 5 pasos ("Nuevo alumno", PDF págs. 5–9)
/// desde la pantalla de Inicio.
///
/// Con [solicitud] llega lleno con lo que mandó la familia, para revisarlo. Con
/// [prospecto], con el nombre y teléfono de quien preguntó por clases.
Future<void> mostrarAsistenteNuevoAlumno(
  BuildContext context, {
  SolicitudInscripcion? solicitud,
  Prospecto? prospecto,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: ColoresDoyang.papelDobok,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(DimensionesDoyang.radioContenedor),
      ),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.94,
      child: _AsistenteNuevoAlumno(solicitud: solicitud, prospecto: prospecto),
    ),
  );
}

class _AsistenteNuevoAlumno extends ConsumerStatefulWidget {
  final SolicitudInscripcion? solicitud;
  final Prospecto? prospecto;

  const _AsistenteNuevoAlumno({this.solicitud, this.prospecto});

  @override
  ConsumerState<_AsistenteNuevoAlumno> createState() =>
      _AsistenteNuevoAlumnoState();
}

class _AsistenteNuevoAlumnoState extends ConsumerState<_AsistenteNuevoAlumno> {
  static const _titulosPaso = <String>[
    'Tutor',
    'Alumno',
    'Cinta',
    'Salud',
    'Revisar',
  ];

  int _paso = 0;
  String? _errorPaso;

  // Paso 1: Tutor
  final _nombreTutor = TextEditingController();
  final _whatsappTutor = TextEditingController();
  final _whatsappAlterno = TextEditingController();
  final _correoTutor = TextEditingController();

  // Paso 2: Alumno
  final _nombreAlumno = TextEditingController();
  final _apellidosAlumno = TextEditingController();
  final _fechaNac = TextEditingController();
  SexoRama _rama = SexoRama.varonil;

  // Paso 3: Cinta y grupo
  String? _gradoId;
  String? _grupoId;

  // Paso 4: Salud
  // Los datos médicos solo se guardan con el permiso expreso del tutor.
  bool _consentimientoSalud = false;
  String _tipoSangre = 'Sin dato';
  String _tipoSeguro = 'Ninguno';

  // Paso 5: autorizaciones del tutor, siempre sin marcar.
  bool _patriaPotestad = false;
  bool _aceptoAviso = false;
  bool _cobrarInscripcion = true;
  final _numeroSeguro = TextEditingController();
  final _alergias = TextEditingController();
  final _diagnostico = TextEditingController();
  final _infoImportante = TextEditingController();

  @override
  void initState() {
    super.initState();
    final p = widget.prospecto;
    if (p != null) {
      _nombreTutor.text = p.nombreContacto;
      _whatsappTutor.text = p.whatsapp;
      _nombreAlumno.text = p.quienTomaClase;
      _grupoId = p.grupoIdOpcional;
    }
    final s = widget.solicitud;
    if (s == null) return;
    final motor = ref.read(controladorDoyangProvider).motor;
    _nombreTutor.text = s.nombreTutor;
    _whatsappTutor.text = s.whatsappTutor;
    _correoTutor.text = s.correoTutor;
    _nombreAlumno.text = s.nombre;
    _apellidosAlumno.text = s.apellidos;
    final f = s.fechaNacimientoIso.split('-');
    if (f.length == 3) _fechaNac.text = '${f[2]}/${f[1]}/${f[0]}';
    _rama = s.rama;
    if (motor.grados.any((g) => g.id == s.gradoIdOpcional)) {
      _gradoId = s.gradoIdOpcional;
    }
    if (motor.gruposAcademia.any((g) => g.id == s.grupoIdOpcional)) {
      _grupoId = s.grupoIdOpcional;
    }
    // Estas casillas las marcó el propio tutor al mandar la solicitud.
    _patriaPotestad = s.declaracionPatriaPotestad;
    _aceptoAviso = s.aceptoAviso;
    _consentimientoSalud = s.consentimientoSalud;
    const tipos = <String>{'O+', 'O-', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-'};
    final sangre = (s.tipoSangreOpcional ?? '').toUpperCase();
    if (tipos.contains(sangre)) _tipoSangre = sangre;
    _alergias.text = s.alergiasOpcional ?? '';
    _diagnostico.text = s.diagnosticoOpcional ?? '';
    _infoImportante.text = s.infoImportanteOpcional ?? '';
  }

  @override
  void dispose() {
    _nombreTutor.dispose();
    _whatsappTutor.dispose();
    _whatsappAlterno.dispose();
    _correoTutor.dispose();
    _nombreAlumno.dispose();
    _apellidosAlumno.dispose();
    _fechaNac.dispose();
    _numeroSeguro.dispose();
    _alergias.dispose();
    _diagnostico.dispose();
    _infoImportante.dispose();
    super.dispose();
  }

  Future<void> _elegirFechaNacimiento() async {
    final ahora = DateTime.now();
    final inicial = DateTime(ahora.year - 8, 1, 1);
    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(1940),
      lastDate: ahora,
    );
    if (elegida != null) {
      final d = elegida.day.toString().padLeft(2, '0');
      final m = elegida.month.toString().padLeft(2, '0');
      _fechaNac.text = '$d/$m/${elegida.year}';
    }
  }

  bool _validarPasoActual() {
    setState(() => _errorPaso = null);
    if (_paso == 0) {
      if (_nombreTutor.text.trim().isEmpty) {
        setState(() => _errorPaso = 'Escribe el nombre completo del tutor.');
        return false;
      }
      if (normalizarWhatsapp10Digitos(_whatsappTutor.text) == null) {
        setState(
          () => _errorPaso = 'Escribe el WhatsApp del tutor a 10 dígitos.',
        );
        return false;
      }
      if (_whatsappAlterno.text.trim().isNotEmpty &&
          normalizarWhatsapp10Digitos(_whatsappAlterno.text) == null) {
        setState(
          () => _errorPaso = 'El WhatsApp alterno debe tener 10 dígitos.',
        );
        return false;
      }
    } else if (_paso == 1) {
      if (_nombreAlumno.text.trim().isEmpty ||
          _apellidosAlumno.text.trim().isEmpty) {
        setState(() => _errorPaso = 'Escribe nombre(s) y apellidos del alumno.');
        return false;
      }
      if (diaDeTexto(_fechaNac.text) == null) {
        setState(
          () => _errorPaso =
              'Escribe la fecha de nacimiento en formato DD/MM/AAAA.',
        );
        return false;
      }
    }
    return true;
  }

  void _siguiente(List<GradoCinta> grados) {
    if (!_validarPasoActual()) return;
    if (_paso == 2 && _gradoId == null && grados.isNotEmpty) {
      _gradoId = grados.first.id;
    }
    if (_paso < 4) {
      setState(() => _paso++);
    }
  }

  void _inscribir(EstadoAppDoyang estado, ControladorDoyang ctrl) {
    final grados = estado.motor.grados;
    final gradoElegido =
        _gradoId ?? (grados.isNotEmpty ? grados.first.id : null);
    final grupo = estado.motor.gruposAcademia
        .where((g) => g.id == _grupoId)
        .firstOrNull;
    if (!_patriaPotestad || !_aceptoAviso) {
      setState(
        () => _errorPaso =
            'Marca las dos casillas del tutor para poder inscribir al alumno.',
      );
      return;
    }
    final tieneSalud = _consentimientoSalud;
    String? salud(String texto) => tieneSalud ? texto : null;

    final ok = ctrl.registrarFamiliaYAlumno(
      nombreTutor: _nombreTutor.text,
      telefonoWhatsapp: _whatsappTutor.text,
      telefonoAlternoOpcional: _whatsappAlterno.text,
      correoTutor: _correoTutor.text,
      parentesco: widget.solicitud?.parentesco ?? 'Tutor legal',
      tutorExistenteId: widget.solicitud?.tutorIdOpcional,
      declaracionPatriaPotestad: _patriaPotestad,
      aceptoAvisoIntegral: _aceptoAviso,
      consentimientoSaludExpreso: tieneSalud,
      consentimientoFotoInterna: false,
      consentimientoPromociones: false,
      nombreAlumno: _nombreAlumno.text,
      apellidosAlumno: _apellidosAlumno.text,
      fechaNacimientoIso: _fechaNac.text,
      sexoRama: _rama,
      gradoActualId: gradoElegido,
      horarioGrupo: grupo != null
          ? '${grupo.nombre} · ${grupo.diasTexto} ${grupo.horaInicio}'
          : 'General',
      fechaUltimoGradoIso: hoyIso(),
      tipoSangreOpcional:
          !tieneSalud || _tipoSangre == 'Sin dato' ? null : _tipoSangre,
      alergiasCuidadosOpcional: salud(_alergias.text),
      tipoSeguroOpcional:
          !tieneSalud || _tipoSeguro == 'Ninguno' ? null : _tipoSeguro,
      numeroSeguroOpcional: salud(_numeroSeguro.text),
      diagnosticoOpcional: salud(_diagnostico.text),
      infoMedicaImportanteOpcional: salud(_infoImportante.text),
      inscripcionCentavos:
          _cobrarInscripcion ? estado.motor.academia.inscripcionCentavos : 0,
    );

    if (ok && grupo != null) {
      final nuevoAlumno = ref
          .read(controladorDoyangProvider)
          .motor
          .alumnosActivos
          .lastOrNull;
      if (nuevoAlumno != null) {
        ctrl.actualizarAlumnoEnGrupo(
          grupoId: grupo.id,
          alumnoId: nuevoAlumno.id,
          incluir: true,
        );
      }
    }
    if (ok && widget.prospecto != null) {
      ctrl.cerrarProspecto(widget.prospecto!.id, inscrito: true);
    }
    if (ok && widget.solicitud != null) {
      ctrl.atenderSolicitud(widget.solicitud!.id, inscrita: true);
    }
    if (ok && mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alumno inscrito')),
      );
    } else if (mounted) {
      final err = ref.read(controladorDoyangProvider).avisoError;
      if (err != null) setState(() => _errorPaso = err);
    }
  }

  Future<void> _mostrarQrInscripcion(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _DialogoQrInscripcionAcademia(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final grados = estado.motor.grados;
    final gradoId = _gradoId ?? (grados.isNotEmpty ? grados.first.id : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Encabezado del asistente
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ColoresDoyang.bordeFuerte,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'NUEVO ALUMNO',
                          style: TipografiaDoyang.tituloSeccion(),
                        ),
                        Text(
                          'Paso ${_paso + 1} de 5 · ${_titulosPaso[_paso]}',
                          style: TipografiaDoyang.metadato(),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn-qr-inscripcion-nuevo-alumno'),
                    onPressed: () => _mostrarQrInscripcion(context),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                    label: const Text('QR'),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    key: const Key('cerrar-nuevo-alumno'),
                    constraints: const BoxConstraints(
                      minWidth: DimensionesDoyang.objetivoTactilMinimo,
                      minHeight: DimensionesDoyang.objetivoTactilMinimo,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  for (var i = 0; i < 5; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i < 4 ? 6 : 0),
                        child: Column(
                          children: <Widget>[
                            Container(
                              height: 5,
                              decoration: BoxDecoration(
                                color: i < _paso
                                    ? ColoresDoyang.jadeAprobado
                                    : i == _paso
                                        ? ColoresDoyang.tintaCinturonNegro
                                        : ColoresDoyang.bordePiedra,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _titulosPaso[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TipografiaDoyang.metadato(
                                color: i == _paso
                                    ? ColoresDoyang.tintaCinturonNegro
                                    : ColoresDoyang.tintaGrafito,
                                peso: i == _paso
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (_errorPaso != null) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.fondoHongSuave,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: ColoresDoyang.selloHong),
                    ),
                    child: Text(
                      _errorPaso!,
                      style: TipografiaDoyang.celda(
                        color: ColoresDoyang.selloHong,
                        peso: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_paso == 0 && widget.solicitud?.tutorIdOpcional != null) ...<Widget>[
                  Text(
                    'Se agrega a su familia, que ya está registrada.',
                    style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  AbsorbPointer(child: _construirPasoTutor()),
                ] else if (_paso == 0)
                  _construirPasoTutor(),
                if (_paso == 1) _construirPasoAlumno(),
                if (_paso == 2) _construirPasoCinta(estado, gradoId),
                if (_paso == 3) _construirPasoSalud(),
                if (_paso == 4) _construirPasoRevisar(estado, gradoId),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
          decoration: const BoxDecoration(
            color: ColoresDoyang.superficieTatami,
            border: Border(top: BorderSide(color: ColoresDoyang.bordePiedra)),
          ),
          child: Row(
            children: <Widget>[
              if (_paso > 0) ...<Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('nuevo-alumno-atras'),
                    style: OutlinedButton.styleFrom(
                      minimumSize:
                          const Size(0, DimensionesDoyang.altoBotonPrincipal),
                    ),
                    onPressed: () => setState(() {
                      _errorPaso = null;
                      _paso--;
                    }),
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: const Text('Atrás'),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  key: const Key('nuevo-alumno-siguiente'),
                  style: FilledButton.styleFrom(
                    minimumSize:
                        const Size(0, DimensionesDoyang.altoBotonPrincipal),
                    backgroundColor: ColoresDoyang.tintaCinturonNegro,
                  ),
                  onPressed: _paso < 4
                      ? () => _siguiente(grados)
                      : () => _inscribir(estado, ctrl),
                  child: Text(
                    _paso < 4 ? 'Siguiente  >' : '✓  Inscribir alumno',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _construirPasoTutor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: const Key('asistente-nombre-tutor'),
          controller: _nombreTutor,
          decoration: const InputDecoration(
            labelText: 'Nombre completo del tutor',
            hintText: 'Laura López Ruiz',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('asistente-whatsapp-tutor'),
          controller: _whatsappTutor,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'WhatsApp del tutor',
            prefixText: '+52  ',
            hintText: '662 123 4567',
            helperText: 'Aquí le llegan los comprobantes de pago.',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('asistente-whatsapp-alterno'),
          controller: _whatsappAlterno,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'WhatsApp alterno (opcional)',
            prefixText: '+52  ',
            hintText: '10 dígitos',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('asistente-correo-tutor'),
          controller: _correoTutor,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Correo del tutor (opcional)',
            hintText: 'nombre@correo.com',
          ),
        ),
      ],
    );
  }

  Widget _construirPasoAlumno() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: const Key('asistente-nombre-alumno'),
          controller: _nombreAlumno,
          decoration: const InputDecoration(
            labelText: 'Nombre(s) del alumno',
            hintText: 'Mateo',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('asistente-apellidos-alumno'),
          controller: _apellidosAlumno,
          decoration: const InputDecoration(
            labelText: 'Apellidos del alumno',
            hintText: 'López Ruiz',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('asistente-nacimiento-alumno'),
          controller: _fechaNac,
          keyboardType: TextInputType.datetime,
          decoration: InputDecoration(
            labelText: 'Fecha de nacimiento',
            hintText: '14/03/2017',
            suffixIcon: IconButton(
              onPressed: _elegirFechaNacimiento,
              icon: const Icon(Icons.calendar_today_outlined),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text('Rama', style: TipografiaDoyang.etiqueta()),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: ChoiceChip(
                label: const SizedBox(
                  height: 36,
                  child: Center(child: Text('Varonil')),
                ),
                selected: _rama == SexoRama.varonil,
                onSelected: (_) => setState(() => _rama = SexoRama.varonil),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ChoiceChip(
                label: const SizedBox(
                  height: 36,
                  child: Center(child: Text('Femenil')),
                ),
                selected: _rama == SexoRama.femenil,
                onSelected: (_) => setState(() => _rama = SexoRama.femenil),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _construirPasoCinta(EstadoAppDoyang estado, String? gradoId) {
    final grados = estado.motor.grados;
    final grupos = estado.motor.gruposAcademia;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Cinta actual', style: TipografiaDoyang.etiqueta()),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: grados.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 2.7,
          ),
          itemBuilder: (_, i) {
            final g = grados[i];
            final seleccionado = g.id == gradoId;
            return InkWell(
              onTap: () => setState(() => _gradoId = g.id),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: seleccionado
                      ? ColoresDoyang.fondoAzulSuave
                      : ColoresDoyang.superficieTatami,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: seleccionado
                        ? ColoresDoyang.tintaCinturonNegro
                        : ColoresDoyang.bordePiedra,
                    width: seleccionado ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 20,
                      height: 12,
                      decoration: BoxDecoration(
                        color: ColoresDoyang.desdeHex(g.colorBaseHex),
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(color: ColoresDoyang.bordePiedra),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        g.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.celda(
                          peso: seleccionado ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String?>(
          initialValue: _grupoId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Grupo (opcional)'),
          items: <DropdownMenuItem<String?>>[
            const DropdownMenuItem(value: null, child: Text('Sin grupo por ahora')),
            for (final gr in grupos)
              DropdownMenuItem(
                value: gr.id,
                child: Text(
                  '${gr.nombre} · ${gr.diasTexto} ${gr.horaInicio}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() => _grupoId = v),
        ),
      ],
    );
  }

  Widget _construirPasoSalud() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ColoresDoyang.fondoAzulSuave,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              const Icon(Icons.lock_outline_rounded, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Solo lo ven el jefe general y el instructor de su grupo.',
                  style: TipografiaDoyang.celda(peso: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          key: const Key('nuevo-alumno-consentimiento-salud'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _consentimientoSalud,
          onChanged: (v) => setState(() => _consentimientoSalud = v ?? false),
          title: Text(
            'El tutor autoriza guardar los datos médicos del alumno para '
            'atenderlo en una emergencia (opcional).',
            style: TipografiaDoyang.celda(peso: FontWeight.w600),
          ),
          subtitle: Text(
            'Si no lo autoriza, puedes seguir sin llenar esta parte.',
            style: TipografiaDoyang.metadato(),
          ),
        ),
        if (_consentimientoSalud) ...<Widget>[
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _tipoSangre,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tipo de sangre'),
                items: const <String>[
                  'O+', 'O-', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'Sin dato',
                ]
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setState(() => _tipoSangre = v ?? 'Sin dato'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _tipoSeguro,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tipo de seguro'),
                items: const <String>[
                  'IMSS', 'ISSSTE', 'Privado', 'Otro', 'Ninguno',
                ]
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setState(() => _tipoSeguro = v ?? 'Ninguno'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _numeroSeguro,
          decoration: const InputDecoration(
            labelText: 'Número de seguro (opcional)',
            hintText: '1234 5678 901',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _alergias,
          decoration: const InputDecoration(
            labelText: 'Alergias (opcional)',
            hintText: 'Penicilina',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _diagnostico,
          decoration: const InputDecoration(
            labelText: 'Algún diagnóstico (opcional)',
            hintText: 'Asma leve',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _infoImportante,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Información importante (opcional)',
            hintText: 'Lleva su inhalador en la mochila.',
          ),
        ),
        ],
      ],
    );
  }

  Widget _construirPasoRevisar(EstadoAppDoyang estado, String? gradoId) {
    final grado = estado.motor.grados
        .where((g) => g.id == gradoId)
        .firstOrNull;
    final grupo = estado.motor.gruposAcademia
        .where((g) => g.id == _grupoId)
        .firstOrNull;

    Widget tarjeta(String titulo, int pasoDestino, List<(String, String)> filas) {
      return Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Text(titulo, style: TipografiaDoyang.etiqueta()),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _paso = pasoDestino),
                    child: const Text('Editar'),
                  ),
                ],
              ),
              for (final (k, v) in filas)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(k, style: TipografiaDoyang.metadato()),
                      Flexible(
                        child: Text(
                          v.isEmpty ? 'Sin dato' : v,
                          textAlign: TextAlign.end,
                          style: TipografiaDoyang.celda(peso: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: <Widget>[
        tarjeta('TUTOR', 0, <(String, String)>[
          ('Nombre', _nombreTutor.text.trim()),
          ('WhatsApp', '+52 ${_whatsappTutor.text.trim()}'),
          ('Alterno', _whatsappAlterno.text.trim()),
          ('Correo', _correoTutor.text.trim()),
        ]),
        tarjeta('ALUMNO', 1, <(String, String)>[
          (
            'Nombre',
            '${_nombreAlumno.text.trim()} ${_apellidosAlumno.text.trim()}',
          ),
          ('Nacimiento', _fechaNac.text.trim()),
          ('Rama', _rama == SexoRama.varonil ? 'Varonil' : 'Femenil'),
        ]),
        tarjeta('CINTA Y GRUPO', 2, <(String, String)>[
          ('Cinta', grado?.nombre ?? 'Blanca'),
          ('Grupo', grupo?.nombre ?? 'General'),
        ]),
        tarjeta('DATOS MÉDICOS', 3, <(String, String)>[
          if (!_consentimientoSalud)
            ('Autorización', 'No se guardan')
          else ...<(String, String)>[
            ('Sangre', _tipoSangre),
            ('Seguro', '$_tipoSeguro ${_numeroSeguro.text.trim()}'.trim()),
            ('Alergias', _alergias.text.trim()),
            ('Diagnóstico', _diagnostico.text.trim()),
          ],
        ]),
        if (estado.motor.academia.inscripcionCentavos > 0)
          SwitchListTile(
            key: const Key('nuevo-alumno-cobrar-inscripcion'),
            contentPadding: EdgeInsets.zero,
            value: _cobrarInscripcion,
            onChanged: (v) => setState(() => _cobrarInscripcion = v),
            title: Text(
              'Cargar la inscripción de '
              '${formatearMxn(estado.motor.academia.inscripcionCentavos)} a su cuenta',
              style: TipografiaDoyang.celda(),
            ),
          ),
        const SizedBox(height: 4),
        Text('AUTORIZACIÓN DEL TUTOR', style: TipografiaDoyang.etiqueta()),
        CheckboxListTile(
          key: const Key('nuevo-alumno-patria-potestad'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _patriaPotestad,
          onChanged: (v) => setState(() => _patriaPotestad = v ?? false),
          title: Text(
            'El tutor confirma que tiene la patria potestad o tutela del alumno '
            '(o el alumno es mayor de edad).',
            style: TipografiaDoyang.celda(),
          ),
        ),
        CheckboxListTile(
          key: const Key('nuevo-alumno-aviso'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _aceptoAviso,
          onChanged: (v) => setState(() => _aceptoAviso = v ?? false),
          title: Text(
            'El tutor leyó y acepta el aviso de privacidad.',
            style: TipografiaDoyang.celda(),
          ),
        ),
        const EnlaceAvisoPrivacidad(),
      ],
    );
  }
}

class _DialogoQrInscripcionAcademia extends ConsumerStatefulWidget {
  const _DialogoQrInscripcionAcademia();

  @override
  ConsumerState<_DialogoQrInscripcionAcademia> createState() =>
      _DialogoQrInscripcionAcademiaState();
}

class _DialogoQrInscripcionAcademiaState
    extends ConsumerState<_DialogoQrInscripcionAcademia> {
  String? _codigo;
  bool _cargando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _generarQr();
  }

  Future<void> _generarQr({bool renovar = false}) async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final conexion = ref.read(conexionServidorProvider);
    if (!conexion.estaConfigurado || (conexion.tokenJwt?.isEmpty ?? true)) {
      if (mounted) {
        setState(() {
          _cargando = false;
          _codigo = null;
          _error =
              'Conecta e inicia sesión en el servidor para generar un QR de inscripción válido.';
        });
      }
      return;
    }
    try {
      final codigoGenerado = await const ClienteRedDoyang().pedirQrInscripcion(
        conexion.apiUrl,
        conexion.tokenJwt!,
        renovar: renovar,
      );
      if (mounted) {
        setState(() {
          _codigo = codigoGenerado;
          _cargando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cargando = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _confirmarCambiarQr() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cambiar código QR?'),
        content: const Text(
          'El anterior deja de servir, y si ya lo imprimiste tendrás que imprimir el nuevo.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ColoresDoyang.selloHong,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sí, cambiar QR'),
          ),
        ],
      ),
    );
    if (confirmar == true) {
      await _generarQr(renovar: true);
    }
  }

  Future<void> _imprimirCartel(String nombreAcademia, String url, String codigo) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        build: (_) => pw.Center(
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: <pw.Widget>[
              pw.Text(
                nombreAcademia,
                style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                'Escanea para inscribir a tu hijo',
                style: const pw.TextStyle(fontSize: 16),
              ),
              pw.SizedBox(height: 24),
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: url,
                width: 260,
                height: 260,
              ),
              pw.SizedBox(height: 16),
              pw.Text(
                'Código: $codigo',
                style: const pw.TextStyle(fontSize: 13),
              ),
              pw.SizedBox(height: 24),
              pw.Text(
                'Hecho con Mi Doyang',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
      ),
    );
    final bytes = await doc.save();
    await descargarArchivoBinario(
      'Cartel_QR_Inscripcion.pdf',
      Uint8List.fromList(bytes),
      mimeType: 'application/pdf',
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cartel PDF generado para imprimir.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final acad = estado.motor.academia;
    final codigo = _codigo ?? '';
    final urlInscripcion =
        'https://mi-doyang-familia.administracion-f67.workers.dev/?codigo=${Uri.encodeQueryComponent(codigo)}&academiaId=${Uri.encodeQueryComponent(acad.id)}';
    final esAncho = MediaQuery.sizeOf(context).width >= 720;

    final bloqueQr = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ColoresDoyang.papelDobok,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (_cargando)
            const Padding(
              padding: EdgeInsets.all(48),
              child: CircularProgressIndicator(),
            )
          else if (codigo.isNotEmpty) ...<Widget>[
            CodigoQrDoyang(datos: urlInscripcion, tamano: 205),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: ColoresDoyang.fondoJadeSuave,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Activo',
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.jadeAprobado,
                  peso: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(
              codigo,
              style: TipografiaDoyang.dinero(tamano: 14),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: urlInscripcion));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Enlace copiado al portapapeles.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copiar enlace'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _imprimirCartel(acad.nombre, urlInscripcion, codigo),
                    icon: const Icon(Icons.print_outlined, size: 16),
                    label: const Text('Imprimir cartel'),
                  ),
                ),
              ],
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TipografiaDoyang.celda(color: ColoresDoyang.selloHong),
            ),
          ],
        ],
      ),
    );

    final bloqueInfo = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Cómo funciona',
          style: TipografiaDoyang.tituloSeccion(color: ColoresDoyang.tintaCinturonNegro),
        ),
        const SizedBox(height: 10),
        for (final paso in const <(String, String)>[
          ('1', 'El padre de familia escanea el QR con la cámara de su celular o Mi Doyang Familia.'),
          ('2', 'Llena los datos del alumno y acepta el aviso de privacidad en 5 pasos.'),
          ('3', 'La solicitud llega a Recepción para que la revises y apruebes con un clic.'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: ColoresDoyang.fondoAzulSuave,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    paso.$1,
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.azulChung,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    paso.$2,
                    style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            TextButton(
              onPressed: _cargando ? null : _confirmarCambiarQr,
              style: TextButton.styleFrom(foregroundColor: ColoresDoyang.selloHong),
              child: const Text('Cambiar QR'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Listo'),
            ),
          ],
        ),
      ],
    );

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: esAncho ? 780 : 420),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    LogoAcademia(
                      logoBase64Opcional: acad.logoBase64Opcional,
                      nombreAcademia: acad.nombre,
                      sobreOscuro: false,
                      alto: 32,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'QR de inscripción · ${acad.nombre}',
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.tituloSeccion(),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (esAncho)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(width: 300, child: bloqueQr),
                      const SizedBox(width: 22),
                      Expanded(child: bloqueInfo),
                    ],
                  )
                else ...<Widget>[
                  bloqueQr,
                  const SizedBox(height: 16),
                  bloqueInfo,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
