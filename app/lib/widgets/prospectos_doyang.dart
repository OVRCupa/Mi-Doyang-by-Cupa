import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/utilidades_externas.dart' show abrirEnlaceExterno;
import '../theme/tema_doyang.dart';
import 'asistente_nuevo_alumno.dart';
import 'aviso_privacidad.dart';

/// Quienes preguntaron por clases: su clase muestra y en qué quedaron.
Future<void> mostrarProspectos(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _DialogoProspectos(),
    );

String _diaIso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Hora del grupo ese día, si entrena ese día.
String? _horaDeClase(GrupoAcademia? g, String? fechaIso) => fechaIso == null
    ? null
    : g?.horarioDelDia(DateTime.parse(fechaIso).weekday)?.rangoLegible;

/// Mensaje según en qué va.
String mensajeProspecto(MotorDoyang motor, Prospecto p) {
  final academia = motor.academia.nombre;
  final grupo =
      motor.gruposAcademia.where((g) => g.id == p.grupoIdOpcional).firstOrNull;
  final saludo = 'Hola, ${p.nombreContacto.split(' ').first}. Te escribimos de $academia.';
  switch (p.estado) {
    case EstadoProspecto.citado:
      final hora = _horaDeClase(grupo, p.fechaClaseIsoOpcional);
      return '$saludo Te esperamos en la clase muestra'
          '${p.nombreInteresado.isEmpty ? '' : ' de ${p.nombreInteresado}'} el '
          '${fechaLegible(p.fechaClaseIsoOpcional!)}${hora == null ? '' : ', $hora'}'
          '${grupo == null ? '' : ' (${grupo.nombre})'}. '
          'Ropa cómoda y agua es todo lo que necesitan.';
    case EstadoProspecto.asistio:
      return '$saludo ¿Qué les pareció la clase muestra? '
          'Si quieren inscribirse, con gusto les ayudamos.';
    case EstadoProspecto.nuevo || EstadoProspecto.inscrito || EstadoProspecto.descartado:
      return '$saludo ¿Qué día les queda bien para una clase muestra?';
  }
}

class _DialogoProspectos extends ConsumerWidget {
  const _DialogoProspectos();

  Future<void> _escribir(BuildContext context, MotorDoyang motor, Prospecto p) async {
    final avisos = ScaffoldMessenger.of(context);
    final texto = mensajeProspecto(motor, p);
    if (await abrirEnlaceExterno(
      'https://wa.me/52${p.whatsapp}?text=${Uri.encodeComponent(texto)}',
    )) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: texto));
    avisos.showSnackBar(
      const SnackBar(content: Text('No se abrió WhatsApp. El mensaje quedó copiado.')),
    );
  }

  Future<void> _noSeInscribio(BuildContext context, WidgetRef ref, Prospecto p) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('No se inscribió'),
        content: Text(
          'Se borran el nombre, el teléfono y las notas de ${p.nombreContacto}. Solo '
          'queda la cuenta para tu reporte. No se puede deshacer.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-confirmar-no-inscribio'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Borrar sus datos'),
          ),
        ],
      ),
    );
    if (si == true) {
      ref.read(controladorDoyangProvider.notifier).cerrarProspecto(p.id, inscrito: false);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final motor = ref.watch(controladorDoyangProvider).motor;
    final lista = motor.prospectosAbiertos;
    final hoy = hoyIso();
    return AlertDialog(
      scrollable: true,
      title: const Text('Prospectos'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (lista.isEmpty)
              Text(
                'Anota aquí a quien pregunte por clases, dale su clase muestra y dale '
                'seguimiento hasta que se inscriba.',
                style: TipografiaDoyang.cuerpo(),
              ),
            for (final p in lista) ...<Widget>[
              Text(
                '${p.quienTomaClase}'
                '${p.edadOpcional == null ? '' : ', ${p.edadOpcional} años'}',
                style: TipografiaDoyang.etiqueta(),
              ),
              Text(
                '${p.nombreInteresado.isEmpty ? '' : '${p.nombreContacto} · '}'
                '${p.whatsapp} · ${p.origen.etiqueta}',
                style: TipografiaDoyang.metadato(),
              ),
              Text(
                _situacion(motor, p, hoy),
                style: TipografiaDoyang.celda(
                  peso: FontWeight.w700,
                  color: p.estado == EstadoProspecto.citado &&
                          p.fechaClaseIsoOpcional!.compareTo(hoy) < 0
                      ? ColoresDoyang.ambarTatami
                      : ColoresDoyang.tintaPrincipal,
                ),
              ),
              if (p.notas.isNotEmpty) Text(p.notas, style: TipografiaDoyang.celda()),
              Wrap(
                children: <Widget>[
                  TextButton(
                    key: Key('btn-whatsapp-${p.id}'),
                    onPressed: () => _escribir(context, motor, p),
                    child: const Text('WhatsApp'),
                  ),
                  if (p.estado == EstadoProspecto.citado &&
                      p.fechaClaseIsoOpcional!.compareTo(hoy) <= 0)
                    TextButton(
                      key: Key('btn-vino-${p.id}'),
                      onPressed: () => ref
                          .read(controladorDoyangProvider.notifier)
                          .marcarProspectoAsistio(p.id),
                      child: const Text('Sí vino'),
                    ),
                  TextButton(
                    key: Key('btn-editar-${p.id}'),
                    onPressed: () => _abrirFormulario(context, p),
                    child: Text(
                      p.fechaClaseIsoOpcional == null ? 'Dar clase muestra' : 'Cambiar',
                    ),
                  ),
                  TextButton(
                    key: Key('btn-inscribir-${p.id}'),
                    onPressed: () => mostrarAsistenteNuevoAlumno(context, prospecto: p),
                    child: const Text('Inscribir'),
                  ),
                  TextButton(
                    key: Key('btn-no-inscribio-${p.id}'),
                    style: TextButton.styleFrom(foregroundColor: ColoresDoyang.selloHong),
                    onPressed: () => _noSeInscribio(context, ref, p),
                    child: const Text('No se inscribió'),
                  ),
                ],
              ),
              const Divider(color: ColoresDoyang.bordePiedra),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FilledButton(
          key: const Key('btn-nuevo-prospecto'),
          onPressed: () => _abrirFormulario(context, null),
          child: const Text('Nuevo prospecto'),
        ),
      ],
    );
  }

  static String _situacion(MotorDoyang motor, Prospecto p, String hoy) {
    final fecha = p.fechaClaseIsoOpcional;
    if (p.estado != EstadoProspecto.citado || fecha == null) return p.estado.etiqueta;
    final grupo =
        motor.gruposAcademia.where((g) => g.id == p.grupoIdOpcional).firstOrNull;
    final hora = _horaDeClase(grupo, fecha);
    final donde = '${grupo == null ? '' : ', ${grupo.nombre}'}${hora == null ? '' : ', $hora'}';
    if (fecha == hoy) return 'Clase muestra hoy$donde';
    return fecha.compareTo(hoy) < 0
        ? 'Su clase fue el ${fechaLegible(fecha)}. ¿Vino?'
        : 'Clase muestra el ${fechaLegible(fecha)}$donde';
  }
}

Future<void> _abrirFormulario(BuildContext context, Prospecto? p) => showDialog<void>(
      context: context,
      builder: (_) => _FormularioProspecto(prospecto: p),
    );

class _FormularioProspecto extends ConsumerStatefulWidget {
  final Prospecto? prospecto;

  const _FormularioProspecto({this.prospecto});

  @override
  ConsumerState<_FormularioProspecto> createState() => _FormularioProspectoState();
}

class _FormularioProspectoState extends ConsumerState<_FormularioProspecto> {
  late final _contacto = TextEditingController(text: widget.prospecto?.nombreContacto);
  late final _whatsapp = TextEditingController(text: widget.prospecto?.whatsapp);
  late final _interesado = TextEditingController(text: widget.prospecto?.nombreInteresado);
  late final _edad =
      TextEditingController(text: widget.prospecto?.edadOpcional?.toString());
  late final _notas = TextEditingController(text: widget.prospecto?.notas);
  late OrigenProspecto _origen = widget.prospecto?.origen ?? OrigenProspecto.recomendacion;
  late String? _fecha = widget.prospecto?.fechaClaseIsoOpcional;
  late String? _grupoId = widget.prospecto?.grupoIdOpcional;
  // Ya se le compartió si el prospecto existe; en uno nuevo nadie lo marca solo.
  late bool _aviso = widget.prospecto?.conocioAviso ?? false;
  String? _error;

  @override
  void dispose() {
    _contacto.dispose();
    _whatsapp.dispose();
    _interesado.dispose();
    _edad.dispose();
    _notas.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.parse(hoyIso());
    final actual = _fecha == null ? null : DateTime.parse(_fecha!);
    final elegida = await showDatePicker(
      context: context,
      initialDate: actual ?? hoy,
      firstDate: actual != null && actual.isBefore(hoy) ? actual : hoy,
      lastDate: DateTime(hoy.year + 1, hoy.month, hoy.day),
    );
    if (elegida != null && mounted) setState(() => _fecha = _diaIso(elegida));
  }

  void _guardar() {
    final edadTexto = _edad.text.trim();
    final edad = int.tryParse(edadTexto);
    if (edadTexto.isNotEmpty && edad == null) {
      setState(() => _error = 'Escribe la edad con números.');
      return;
    }
    final ok = ref.read(controladorDoyangProvider.notifier).guardarProspecto(
          id: widget.prospecto?.id,
          nombreContacto: _contacto.text,
          whatsapp: _whatsapp.text,
          nombreInteresado: _interesado.text,
          edad: edad,
          origen: _origen,
          fechaClaseIso: _fecha,
          grupoId: _grupoId,
          notas: _notas.text,
          conocioAviso: _aviso,
        );
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _error = ref.read(controladorDoyangProvider).avisoError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final grupos = ref
        .watch(controladorDoyangProvider)
        .motor
        .gruposAcademia
        .where((g) => g.activo)
        .toList();
    final grupo = grupos.where((g) => g.id == _grupoId).firstOrNull;
    final noEntrena = grupo != null &&
        _fecha != null &&
        grupo.horarioPorDia.isNotEmpty &&
        _horaDeClase(grupo, _fecha) == null;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.prospecto == null ? 'Nuevo prospecto' : 'Prospecto'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const Key('input-prospecto-contacto'),
              controller: _contacto,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Con quién hablaste',
                counterText: '',
                helperText: 'Si es menor, el nombre de su papá, mamá o tutor.',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            TextField(
              key: const Key('input-prospecto-whatsapp'),
              controller: _whatsapp,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'WhatsApp'),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            TextField(
              key: const Key('input-prospecto-interesado'),
              controller: _interesado,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Quién tomaría la clase (si es otra persona)',
                counterText: '',
              ),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            TextField(
              key: const Key('input-prospecto-edad'),
              controller: _edad,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Edad (opcional)'),
            ),
            const SizedBox(height: DimensionesDoyang.espacioLg),
            Text('Cómo se enteró', style: TipografiaDoyang.etiqueta()),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Wrap(
              spacing: DimensionesDoyang.espacioSm,
              runSpacing: DimensionesDoyang.espacioSm,
              children: <Widget>[
                for (final o in OrigenProspecto.values)
                  ChoiceChip(
                    label: Text(o.etiqueta),
                    selected: _origen == o,
                    onSelected: (_) => setState(() => _origen = o),
                  ),
              ],
            ),
            const SizedBox(height: DimensionesDoyang.espacioLg),
            Text('Clase muestra', style: TipografiaDoyang.etiqueta()),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    key: const Key('btn-prospecto-fecha'),
                    onPressed: _elegirFecha,
                    child: Text(_fecha == null ? 'Elegir día' : fechaLegible(_fecha!)),
                  ),
                ),
                if (_fecha != null)
                  TextButton(
                    onPressed: () => setState(() => _fecha = null),
                    child: const Text('Quitar'),
                  ),
              ],
            ),
            if (grupos.isNotEmpty) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioSm),
              Wrap(
                spacing: DimensionesDoyang.espacioSm,
                runSpacing: DimensionesDoyang.espacioSm,
                children: <Widget>[
                  for (final g in grupos)
                    ChoiceChip(
                      label: Text(g.nombre),
                      selected: _grupoId == g.id,
                      onSelected: (si) => setState(() => _grupoId = si ? g.id : null),
                    ),
                ],
              ),
            ],
            if (noEntrena)
              Padding(
                padding: const EdgeInsets.only(top: DimensionesDoyang.espacioSm),
                child: Text(
                  '${grupo.nombre} no entrena ese día.',
                  style: TipografiaDoyang.celda(
                    color: ColoresDoyang.ambarTatami,
                    peso: FontWeight.w700,
                  ),
                ),
              ),
            const SizedBox(height: DimensionesDoyang.espacioLg),
            TextField(
              key: const Key('input-prospecto-notas'),
              controller: _notas,
              maxLength: 300,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Notas',
                counterText: '',
                helperText: 'No anotes datos médicos; esos van al inscribirlo.',
                helperMaxLines: 2,
              ),
            ),
            CheckboxListTile(
              key: const Key('check-prospecto-aviso'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _aviso,
              onChanged: (v) => setState(() => _aviso = v ?? false),
              title: Text(
                'Le compartí el aviso de privacidad y está de acuerdo en que lo '
                'contactemos.',
                style: TipografiaDoyang.celda(),
              ),
            ),
            const EnlaceAvisoPrivacidad(),
            if (_error != null)
              Text(
                _error!,
                style: TipografiaDoyang.celda(
                  color: ColoresDoyang.selloHong,
                  peso: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn-guardar-prospecto'),
          onPressed: _guardar,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
