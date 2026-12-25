import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/tema_doyang.dart';
import 'buscador_alumno.dart';
import 'cobranza_doyang.dart' show montoEditable, montoOCero;

String _ver(int centavos) => centavos == 0 ? 'becado' : formatearMxn(centavos);

/// Lo que este alumno paga distinto a los demás.
String resumenCuotas(Alumno a) => <String>[
      if (a.cuotaMensualCentavosOpcional case final c?) 'Mensualidad: ${_ver(c)}',
      if (a.cuotaExamenCentavosOpcional case final c?) 'Examen: ${_ver(c)}',
      if (a.cuotaTorneoCentavosOpcional case final c?) 'Torneo: ${_ver(c)}',
    ].join(' · ');

/// Alumnos con beca o monto especial. Solo el dueño los cambia.
Future<void> mostrarBecas(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _DialogoBecas(),
    );

class _DialogoBecas extends ConsumerWidget {
  const _DialogoBecas();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorDoyangProvider);
    final motor = estado.motor;
    final lista = motor.alumnosActivos.where((a) => a.tieneCuotaEspecial).toList()
      ..sort((a, b) => a.nombreCompleto.compareTo(b.nombreCompleto));
    return AlertDialog(
      scrollable: true,
      title: const Text('Becas y cuotas'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (estado.esDueno)
              BuscadorAlumno(
                llave: 'becas',
                motor: motor,
                etiqueta: 'Agregar alumno',
                ocultar: <String>{for (final a in lista) a.id},
                alElegir: (a) => mostrarBecaAlumno(context, a.id),
              )
            else
              Text(
                'Solo el dueño puede cambiarlas.',
                style: TipografiaDoyang.metadato(),
              ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            if (lista.isEmpty)
              Text(
                'Todos los alumnos pagan lo normal.',
                style: TipografiaDoyang.cuerpo(),
              ),
            for (final a in lista) ...<Widget>[
              const Divider(height: 20),
              Row(
                key: Key('beca-${a.id}'),
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          a.nombreCompleto,
                          style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                        ),
                        Text(resumenCuotas(a), style: TipografiaDoyang.metadato()),
                      ],
                    ),
                  ),
                  if (estado.esDueno)
                    TextButton(
                      key: Key('btn-cambiar-beca-${a.id}'),
                      onPressed: () => mostrarBecaAlumno(context, a.id),
                      child: const Text('Cambiar'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

Future<void> mostrarBecaAlumno(BuildContext context, String alumnoId) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoBecaAlumno(alumnoId: alumnoId),
    );

enum _Pago { normal, becado, otro }

class _Renglon {
  final String llave;
  final String titulo;
  final TextEditingController monto;
  _Pago pago;
  String? error;

  _Renglon(this.llave, this.titulo, int? centavos)
      : pago = centavos == null
            ? _Pago.normal
            : (centavos == 0 ? _Pago.becado : _Pago.otro),
        monto = TextEditingController(
          text: (centavos ?? 0) == 0 ? '' : montoEditable(centavos!),
        );

  /// `null` también cuando el monto escrito no se entiende.
  int? get centavos => switch (pago) {
        _Pago.normal => null,
        _Pago.becado => 0,
        _Pago.otro => montoOCero(monto.text),
      };
}

class _DialogoBecaAlumno extends ConsumerStatefulWidget {
  final String alumnoId;

  const _DialogoBecaAlumno({required this.alumnoId});

  @override
  ConsumerState<_DialogoBecaAlumno> createState() => _DialogoBecaAlumnoState();
}

class _DialogoBecaAlumnoState extends ConsumerState<_DialogoBecaAlumno> {
  late final List<_Renglon> _renglones;
  bool _ajustar = false;

  @override
  void initState() {
    super.initState();
    final a =
        ref.read(controladorDoyangProvider).motor.obtenerAlumnoPorId(widget.alumnoId);
    _renglones = <_Renglon>[
      _Renglon('mensualidad', 'Mensualidad', a.cuotaMensualCentavosOpcional),
      _Renglon('examen', 'Examen', a.cuotaExamenCentavosOpcional),
      _Renglon('torneo', 'Torneo', a.cuotaTorneoCentavosOpcional),
    ];
  }

  @override
  void dispose() {
    for (final r in _renglones) {
      r.monto.dispose();
    }
    super.dispose();
  }

  void _guardar(bool hayPorAjustar) {
    setState(() {
      for (final r in _renglones) {
        r.error = r.pago == _Pago.otro && r.centavos == null
            ? 'Escribe cuánto paga, por ejemplo 350.'
            : null;
      }
    });
    if (_renglones.any((r) => r.error != null)) return;
    final ok = ref.read(controladorDoyangProvider.notifier).guardarCuotasAlumno(
          alumnoId: widget.alumnoId,
          mensualidadCentavos: _renglones[0].centavos,
          examenCentavos: _renglones[1].centavos,
          torneoCentavos: _renglones[2].centavos,
          ajustarSinPagar: _ajustar && hayPorAjustar,
        );
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final motor = ref.watch(controladorDoyangProvider).motor;
    final alumno = motor.obtenerAlumnoPorId(widget.alumnoId);
    final cuotas = <int?>[for (final r in _renglones) r.centavos];
    final porAjustar = motor.cobrosPorAjustar(
      alumno.copyWith(
        cuotaMensualCentavosOpcional: cuotas[0],
        limpiarCuotaMensual: cuotas[0] == null,
        cuotaExamenCentavosOpcional: cuotas[1],
        limpiarCuotaExamen: cuotas[1] == null,
        cuotaTorneoCentavosOpcional: cuotas[2],
        limpiarCuotaTorneo: cuotas[2] == null,
      ),
    );
    return AlertDialog(
      scrollable: true,
      title: Text('Qué paga ${alumno.nombreCompleto}'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final r in _renglones) ...<Widget>[
              Text(r.titulo, style: TipografiaDoyang.cuerpo(peso: FontWeight.w700)),
              const SizedBox(height: DimensionesDoyang.espacioSm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final (pago, texto) in const <(_Pago, String)>[
                    (_Pago.normal, 'Lo normal'),
                    (_Pago.becado, 'Becado, no paga'),
                    (_Pago.otro, 'Otro monto'),
                  ])
                    ChoiceChip(
                      key: Key('beca-${r.llave}-${pago.name}'),
                      label: Text(texto),
                      selected: r.pago == pago,
                      onSelected: (_) => setState(() {
                        r.pago = pago;
                        r.error = null;
                      }),
                    ),
                ],
              ),
              if (r.pago == _Pago.otro) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioSm),
                TextField(
                  key: Key('beca-${r.llave}-monto'),
                  controller: r.monto,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() => r.error = null),
                  decoration: InputDecoration(
                    labelText: 'Cuánto paga (MXN)',
                    errorText: r.error,
                  ),
                ),
              ],
              const SizedBox(height: DimensionesDoyang.espacioMd),
            ],
            if (porAjustar.isNotEmpty) ...<Widget>[
              CheckboxListTile(
                key: const Key('beca-ajustar'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _ajustar,
                onChanged: (v) => setState(() => _ajustar = v ?? false),
                title: const Text('Cambiar también lo que ya debe'),
                subtitle: Text(
                  <String>[
                    for (final c in porAjustar)
                      '${c.concepto}: ${formatearMxn(c.saldoCentavos)}',
                  ].join('\n'),
                ),
              ),
            ] else
              Text(
                'Se aplica a los próximos cobros.',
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
        FilledButton(
          key: const Key('btn-guardar-beca'),
          onPressed: () => _guardar(porAjustar.isNotEmpty),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
