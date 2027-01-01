import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/utilidades_externas.dart' show abrirEnlaceExterno;
import '../theme/tema_doyang.dart';

/// Avisos a las familias: los que están a la vista y el botón para uno nuevo.
Future<void> mostrarAvisos(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _DialogoAvisos(),
    );

Future<void> mostrarNuevoAviso(BuildContext context, {String? grupoId}) =>
    _escribirYMandar(context, _DialogoEscribirAviso(grupoId: grupoId));

Future<void> mostrarEditarAviso(BuildContext context, EventoCalendario aviso) =>
    _escribirYMandar(context, _DialogoEscribirAviso(editar: aviso));

Future<void> _escribirYMandar(BuildContext context, Widget dialogo) async {
  final aviso = await showDialog<EventoCalendario>(
    context: context,
    builder: (_) => dialogo,
  );
  if (aviso != null && context.mounted) await _mostrarMandar(context, aviso);
}

Future<void> _mostrarMandar(BuildContext context, EventoCalendario aviso) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoMandarAviso(aviso: aviso),
    );

String _paraQuien(MotorDoyang motor, EventoCalendario aviso) {
  if (aviso.destino == DestinoEventoCalendario.general) return 'Toda la academia';
  final nombres = motor.gruposAcademia
      .where((g) => aviso.gruposIds.contains(g.id))
      .map((g) => g.nombre);
  return nombres.isEmpty ? 'Grupo que ya no existe' : nombres.join(', ');
}

class _DialogoAvisos extends ConsumerWidget {
  const _DialogoAvisos();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final motor = ref.watch(controladorDoyangProvider).motor;
    final avisos = motor.avisosVigentes(motor.eventosCalendario, hoyIso());
    return AlertDialog(
      scrollable: true,
      title: const Text('Avisos a familias'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (avisos.isEmpty)
              Text(
                'No hay avisos a la vista. Escribe uno para toda la academia o solo '
                'para un grupo.',
                style: TipografiaDoyang.cuerpo(),
              ),
            for (final a in avisos) ...<Widget>[
              Text(a.titulo, style: TipografiaDoyang.etiqueta()),
              if (a.descripcionOpcional != null)
                Text(a.descripcionOpcional!, style: TipografiaDoyang.cuerpo()),
              Text(
                '${_paraQuien(motor, a)}. Se ve hasta el ${fechaLegible(a.fechaFinIso)}.',
                style: TipografiaDoyang.metadato(),
              ),
              Wrap(
                children: <Widget>[
                  TextButton(
                    key: Key('btn-mandar-aviso-${a.id}'),
                    onPressed: () => _mostrarMandar(context, a),
                    child: const Text('Mandar'),
                  ),
                  TextButton(
                    onPressed: () => mostrarEditarAviso(context, a),
                    child: const Text('Corregir'),
                  ),
                  TextButton(
                    key: Key('btn-quitar-aviso-${a.id}'),
                    style: TextButton.styleFrom(
                      foregroundColor: ColoresDoyang.selloHong,
                    ),
                    onPressed: () =>
                        ref.read(controladorDoyangProvider.notifier).quitarAviso(a.id),
                    child: const Text('Quitar'),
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
          key: const Key('btn-nuevo-aviso'),
          onPressed: () => mostrarNuevoAviso(context),
          child: const Text('Nuevo aviso'),
        ),
      ],
    );
  }
}

class _DialogoEscribirAviso extends ConsumerStatefulWidget {
  final String? grupoId;
  final EventoCalendario? editar;

  const _DialogoEscribirAviso({this.grupoId, this.editar});

  @override
  ConsumerState<_DialogoEscribirAviso> createState() => _DialogoEscribirAvisoState();
}

class _DialogoEscribirAvisoState extends ConsumerState<_DialogoEscribirAviso> {
  static const _duraciones = <int, String>{
    3: '3 días',
    7: '1 semana',
    14: '2 semanas',
    30: '1 mes',
  };

  late final _titulo = TextEditingController(text: widget.editar?.titulo);
  late final _mensaje = TextEditingController(text: widget.editar?.descripcionOpcional);
  late final Set<String> _grupos = <String>{
    ...?widget.editar?.gruposIds,
    ?widget.grupoId,
  };
  late int? _dias = widget.editar == null ? 7 : null;
  String? _error;

  @override
  void dispose() {
    _titulo.dispose();
    _mensaje.dispose();
    super.dispose();
  }

  String get _hasta {
    final dias = _dias;
    if (dias == null) return widget.editar!.fechaFinIso;
    final hoy = DateTime.parse(hoyIso());
    return DateTime.utc(hoy.year, hoy.month, hoy.day + dias)
        .toIso8601String()
        .substring(0, 10);
  }

  void _publicar() {
    if (_titulo.text.trim().isEmpty || _mensaje.text.trim().isEmpty) {
      setState(() => _error = 'Escribe el título y el mensaje.');
      return;
    }
    final aviso = ref.read(controladorDoyangProvider.notifier).guardarAviso(
          id: widget.editar?.id,
          titulo: _titulo.text,
          mensaje: _mensaje.text,
          hastaIso: _hasta,
          gruposIds: _grupos,
        );
    if (aviso == null) {
      setState(() => _error = ref.read(controladorDoyangProvider).avisoError);
      return;
    }
    Navigator.of(context).pop(aviso);
  }

  @override
  Widget build(BuildContext context) {
    final grupos = ref
        .watch(controladorDoyangProvider)
        .motor
        .gruposAcademia
        .where((g) => g.activo)
        .toList();
    return AlertDialog(
      scrollable: true,
      title: Text(widget.editar == null ? 'Nuevo aviso' : 'Corregir aviso'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Para', style: TipografiaDoyang.etiqueta()),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Wrap(
              spacing: DimensionesDoyang.espacioSm,
              runSpacing: DimensionesDoyang.espacioSm,
              children: <Widget>[
                FilterChip(
                  key: const Key('aviso-para-todos'),
                  label: const Text('Toda la academia'),
                  selected: _grupos.isEmpty,
                  onSelected: (_) => setState(_grupos.clear),
                ),
                for (final g in grupos)
                  FilterChip(
                    key: Key('aviso-para-${g.id}'),
                    label: Text(g.nombre),
                    selected: _grupos.contains(g.id),
                    onSelected: (si) => setState(
                      () => si ? _grupos.add(g.id) : _grupos.remove(g.id),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            TextField(
              key: const Key('input-aviso-titulo'),
              controller: _titulo,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Título',
                hintText: 'No hay clase el viernes',
              ),
            ),
            TextField(
              key: const Key('input-aviso-mensaje'),
              controller: _mensaje,
              maxLength: 600,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: 'Mensaje',
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
            Text('Se muestra durante', style: TipografiaDoyang.etiqueta()),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Wrap(
              spacing: DimensionesDoyang.espacioSm,
              runSpacing: DimensionesDoyang.espacioSm,
              children: <Widget>[
                if (widget.editar != null)
                  ChoiceChip(
                    label: Text('Hasta el ${fechaLegible(widget.editar!.fechaFinIso)}'),
                    selected: _dias == null,
                    onSelected: (_) => setState(() => _dias = null),
                  ),
                for (final MapEntry(key: dias, value: texto) in _duraciones.entries)
                  ChoiceChip(
                    label: Text(texto),
                    selected: _dias == dias,
                    onSelected: (_) => setState(() => _dias = dias),
                  ),
              ],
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
          key: const Key('btn-publicar-aviso'),
          onPressed: _publicar,
          child: const Text('Publicar'),
        ),
      ],
    );
  }
}

/// Después de publicar: también por WhatsApp, al grupo o familia por familia.
class _DialogoMandarAviso extends ConsumerStatefulWidget {
  final EventoCalendario aviso;

  const _DialogoMandarAviso({required this.aviso});

  @override
  ConsumerState<_DialogoMandarAviso> createState() => _DialogoMandarAvisoState();
}

class _DialogoMandarAvisoState extends ConsumerState<_DialogoMandarAviso> {
  final _abiertos = <String>{};
  bool _copiado = false;

  Future<void> _copiar(String texto) async {
    await Clipboard.setData(ClipboardData(text: texto));
    if (mounted) setState(() => _copiado = true);
  }

  Future<void> _abrir(TutorFamilia t, String telefono, String texto) async {
    final abrio = await abrirEnlaceExterno(
      'https://wa.me/52$telefono?text=${Uri.encodeComponent(texto)}',
    );
    if (!mounted) return;
    if (!abrio) return _copiar(texto);
    setState(() => _abiertos.add(t.id));
  }

  @override
  Widget build(BuildContext context) {
    final motor = ref.watch(controladorDoyangProvider).motor;
    final familias = motor.familiasDeEvento(widget.aviso);
    final texto = '${widget.aviso.textoAvisoWhatsapp()}\n${motor.academia.nombre}';
    return AlertDialog(
      title: const Text('Mandar por WhatsApp'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Las familias con la app ya lo ven al abrirla. Para avisarles también por '
              'WhatsApp, cópialo a su grupo o mándalo a cada una.',
              style: TipografiaDoyang.cuerpo(),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            OutlinedButton(
              key: const Key('btn-copiar-aviso'),
              onPressed: () => _copiar(texto),
              child: Text(_copiado ? 'Copiado' : 'Copiar mensaje'),
            ),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            if (familias.isEmpty)
              Text(
                'No hay familias con alumnos activos ahí.',
                style: TipografiaDoyang.metadato(),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final t in familias)
                    if (normalizarWhatsapp10Digitos(t.telefonoWhatsapp) case final tel?)
                      ListTile(
                        key: Key('aviso-familia-${t.id}'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(t.nombreCompleto),
                        trailing: Text(
                          _abiertos.contains(t.id) ? 'Abierto' : 'Abrir WhatsApp',
                          style: TipografiaDoyang.metadato(
                            color: _abiertos.contains(t.id)
                                ? ColoresDoyang.jadeAprobado
                                : ColoresDoyang.azulChung,
                            peso: FontWeight.w700,
                          ),
                        ),
                        onTap: () => _abrir(t, tel, texto),
                      )
                    else
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t.nombreCompleto),
                        trailing: Text('Sin WhatsApp', style: TipografiaDoyang.metadato()),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        FilledButton(
          key: const Key('btn-listo-aviso'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Listo'),
        ),
      ],
    );
  }
}

/// Lo que ve la familia arriba de todo en su inicio.
class AvisosParaFamilia extends StatelessWidget {
  final List<EventoCalendario> avisos;

  const AvisosParaFamilia({super.key, required this.avisos});

  @override
  Widget build(BuildContext context) {
    if (avisos.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const Key('familia-avisos'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ColoresDoyang.fondoAmbarSuave,
        borderRadius: BorderRadius.circular(DimensionesDoyang.radioContenedor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Avisos de la academia', style: TipografiaDoyang.etiqueta()),
          for (final a in avisos) ...<Widget>[
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Text(a.titulo, style: TipografiaDoyang.cuerpo(peso: FontWeight.w700)),
            if (a.descripcionOpcional != null)
              Text(a.descripcionOpcional!, style: TipografiaDoyang.cuerpo()),
            Text(fechaLegible(a.fechaInicioIso), style: TipografiaDoyang.metadato()),
          ],
        ],
      ),
    );
  }
}
