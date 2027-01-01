import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../pantallas/pantalla_inicio_doyang.dart' show parsearMontoMxnACentavosSeguro;
import '../servicios/utilidades_externas.dart';
import '../theme/tema_doyang.dart';
import 'becas_doyang.dart';
import 'reporte_mes_doyang.dart';

/// Importe escrito en centavos; acepta 0. `null` si no se entiende.
int? montoOCero(String texto) {
  final limpio = texto.trim().replaceAll(RegExp(r'[\$,\s]'), '');
  return double.tryParse(limpio) == 0 ? 0 : parsearMontoMxnACentavosSeguro(texto);
}

String montoEditable(int centavos) =>
    (centavos / 100).toStringAsFixed(centavos % 100 == 0 ? 0 : 2);

String _nombreMes(String periodo) {
  const meses = <String>[
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
    'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];
  final p = periodo.split('-');
  return '${meses[int.parse(p[1]) - 1]} ${p[0]}';
}

/// Lo que toca a toda la academia, no solo a la familia elegida.
class AccionesCobranza extends StatelessWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;

  const AccionesCobranza({super.key, required this.estado, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final adeudos = estado.motor.adeudosPorFamilia();
    final vencido = adeudos.fold<int>(0, (s, a) => s + a.vencidoCentavos);
    final vencidas = adeudos.where((a) => a.vencido).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          vencidas == 0
              ? 'Nadie tiene pagos vencidos.'
              : '$vencidas ${vencidas == 1 ? "familia debe" : "familias deben"} '
                  '${formatearMxn(vencido)} vencidos.',
          style: TipografiaDoyang.cuerpo(
            peso: FontWeight.w700,
            color: vencidas == 0 ? ColoresDoyang.jadeAprobado : ColoresDoyang.selloHong,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            FilledButton(
              key: const Key('btn-quien-debe'),
              onPressed: () => mostrarAdeudos(context),
              child: const Text('Quién debe'),
            ),
            OutlinedButton(
              key: const Key('btn-mensualidades-todos'),
              onPressed: () => _generarMes(context, estado, ctrl),
              child: const Text('Mensualidades de todos'),
            ),
            OutlinedButton(
              key: const Key('btn-aplicar-recargos'),
              onPressed: () => _aplicarRecargos(context, estado, ctrl),
              child: const Text('Aplicar recargos'),
            ),
            OutlinedButton(
              key: const Key('btn-becas'),
              onPressed: () => mostrarBecas(context),
              child: const Text('Becas y cuotas'),
            ),
            if (estado.esDueno)
              OutlinedButton(
                key: const Key('btn-reporte-mes'),
                onPressed: () => mostrarReporteMes(context),
                child: const Text('Reporte del mes'),
              ),
          ],
        ),
      ],
    );
  }
}

Future<bool> _confirmar(
  BuildContext context, {
  required String titulo,
  required String texto,
  String? accion,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: SingleChildScrollView(child: Text(texto)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(accion == null ? 'Cerrar' : 'Cancelar'),
          ),
          if (accion != null)
            FilledButton(
              key: const Key('btn-confirmar-cobranza'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(accion),
            ),
        ],
      ),
    ) ??
    false;

Future<void> _generarMes(
  BuildContext context,
  EstadoAppDoyang estado,
  ControladorDoyang ctrl,
) async {
  final periodo = periodoActual();
  final faltan = estado.motor.mensualidadesPorGenerar(periodo);
  final total = faltan.fold<int>(0, (s, c) => s + c.totalCentavos);
  final becados = estado.motor.alumnosActivos
      .where((a) => a.cuotaMensualCentavosOpcional == 0)
      .length;
  final textoBecados = becados == 0
      ? ''
      : ' $becados ${becados == 1 ? "becado no paga" : "becados no pagan"} mensualidad.';
  final si = await _confirmar(
    context,
    titulo: 'Mensualidades de ${_nombreMes(periodo)}',
    texto: faltan.isEmpty
        ? 'Todos los alumnos activos ya tienen su mensualidad de este mes.$textoBecados'
        : 'Se cargan ${faltan.length} mensualidades por ${formatearMxn(total)}. '
            'Vencen el ${fechaLegible(faltan.first.fechaVencimientoIso)}. Ya incluyen el '
            'descuento por hermanos y las cuotas especiales.$textoBecados',
    accion: faltan.isEmpty ? null : 'Cargar mensualidades',
  );
  if (si) ctrl.generarMensualidadesAcademia(periodo);
}

Future<void> _aplicarRecargos(
  BuildContext context,
  EstadoAppDoyang estado,
  ControladorDoyang ctrl,
) async {
  final recargo = estado.motor.academia.recargoMoraCentavos;
  final n = estado.motor.mensualidadesPorRecargar();
  final si = await _confirmar(
    context,
    titulo: 'Recargo por pago tardío',
    texto: recargo == 0
        ? 'La academia no cobra recargo. Se cambia en Ajustes, en Mensualidad y descuentos.'
        : n == 0
            ? 'No hay mensualidades vencidas sin recargo.'
            : 'Se agregan ${formatearMxn(recargo)} a $n '
                '${n == 1 ? "mensualidad vencida" : "mensualidades vencidas"}.',
    accion: n == 0 ? null : 'Aplicar recargo',
  );
  if (si) ctrl.aplicarMoraVencidos();
}

/// Mensaje que se abre en WhatsApp; recepción lo revisa y lo manda.
String mensajeRecordatorio(AdeudoFamilia a, String academia) => <String>[
      'Hola, ${a.tutor.nombreCompleto}. Te escribimos de $academia para recordarte '
          'tu saldo pendiente:',
      for (final c in a.cargos)
        '• ${c.concepto}: ${formatearMxn(c.saldoCentavos)} '
            '(${a.vencido ? "vencimiento" : "vence"}: ${fechaLegible(c.fechaVencimientoIso)})',
      'Total: ${formatearMxn(a.saldoCentavos)}',
      'Si ya pagaste, no tomes en cuenta este mensaje. Gracias.',
    ].join('\n');

Future<void> mostrarAdeudos(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _DialogoAdeudos(),
    );

class _DialogoAdeudos extends ConsumerStatefulWidget {
  const _DialogoAdeudos();

  @override
  ConsumerState<_DialogoAdeudos> createState() => _DialogoAdeudosState();
}

class _DialogoAdeudosState extends ConsumerState<_DialogoAdeudos> {
  bool _soloVencidos = true;

  Future<void> _recordar(AdeudoFamilia a, String academia) async {
    final tel = normalizarWhatsapp10Digitos(a.tutor.telefonoWhatsapp);
    final mensaje = mensajeRecordatorio(a, academia);
    if (tel == null) {
      await Clipboard.setData(ClipboardData(text: mensaje));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La familia no tiene WhatsApp. El mensaje se copió.'),
        ),
      );
      return;
    }
    await abrirEnlaceExterno(
      'https://wa.me/52$tel?text=${Uri.encodeComponent(mensaje)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final todos = estado.motor.adeudosPorFamilia();
    final lista = _soloVencidos ? todos.where((a) => a.vencido).toList() : todos;
    return AlertDialog(
      title: const Text('Quién debe'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: Text('Vencidos · ${todos.where((a) => a.vencido).length}'),
                  selected: _soloVencidos,
                  onSelected: (_) => setState(() => _soloVencidos = true),
                ),
                ChoiceChip(
                  label: Text('Todos · ${todos.length}'),
                  selected: !_soloVencidos,
                  onSelected: (_) => setState(() => _soloVencidos = false),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (lista.isEmpty)
              Text(
                _soloVencidos ? 'Nadie tiene pagos vencidos.' : 'Nadie debe nada.',
                style: TipografiaDoyang.cuerpo(),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: lista.length,
                  separatorBuilder: (_, _) => const Divider(height: 20),
                  itemBuilder: (_, i) {
                    final a = lista[i];
                    return Column(
                      key: Key('adeudo-${a.tutor.id}'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          a.tutor.nombreCompleto,
                          style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                        ),
                        Text(
                          '${a.vencido ? "Debe desde el" : "Vence el"} '
                          '${fechaLegible(a.desdeIso)} · ${a.cargos.length} '
                          '${a.cargos.length == 1 ? "cargo" : "cargos"}',
                          style: TipografiaDoyang.metadato(),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Text(
                              formatearMxn(a.saldoCentavos),
                              style: TipografiaDoyang.cuerpo(
                                peso: FontWeight.w700,
                                color: a.vencido
                                    ? ColoresDoyang.selloHong
                                    : ColoresDoyang.tintaCinturonNegro,
                              ),
                            ),
                            OutlinedButton(
                              key: Key('btn-recordar-${a.tutor.id}'),
                              onPressed: () => _recordar(a, estado.motor.academia.nombre),
                              child: const Text('Recordar por WhatsApp'),
                            ),
                            FilledButton(
                              key: Key('btn-cobrar-familia-${a.tutor.id}'),
                              onPressed: () {
                                ctrl.seleccionarTutor(a.tutor.id);
                                Navigator.of(context).pop();
                              },
                              child: const Text('Cobrar'),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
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

/// Pide un texto obligatorio, por ejemplo el motivo de una baja.
Future<String?> pedirMotivo(
  BuildContext context, {
  required String titulo,
  required String explicacion,
  required String etiqueta,
  required String accion,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _DialogoMotivo(
        titulo: titulo,
        explicacion: explicacion,
        etiqueta: etiqueta,
        accion: accion,
      ),
    );

class _DialogoMotivo extends StatefulWidget {
  final String titulo;
  final String explicacion;
  final String etiqueta;
  final String accion;

  const _DialogoMotivo({
    required this.titulo,
    required this.explicacion,
    required this.etiqueta,
    required this.accion,
  });

  @override
  State<_DialogoMotivo> createState() => _DialogoMotivoState();
}

class _DialogoMotivoState extends State<_DialogoMotivo> {
  final _texto = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.titulo),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(widget.explicacion),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input-motivo'),
                controller: _texto,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: widget.etiqueta,
                  errorText: _error,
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
            key: const Key('btn-confirmar-motivo'),
            onPressed: () {
              final t = _texto.text.trim();
              if (t.isEmpty) {
                setState(() => _error = 'Escribe el motivo.');
                return;
              }
              Navigator.of(context).pop(t);
            },
            child: Text(widget.accion),
          ),
        ],
      );
}

Future<void> anularCargoConMotivo(
  BuildContext context,
  ControladorDoyang ctrl,
  CargoCuenta cargo,
) async {
  final motivo = await pedirMotivo(
    context,
    titulo: 'Anular cargo',
    explicacion: '${cargo.concepto} por ${formatearMxn(cargo.totalCentavos)}. '
        'La familia deja de deberlo y queda guardado quién y por qué lo anuló.',
    etiqueta: 'Motivo',
    accion: 'Anular cargo',
  );
  if (motivo != null) ctrl.anularCargo(cargoId: cargo.id, motivo: motivo);
}

/// Cobro que no sale de otro módulo: inscripción u otro concepto.
Future<void> mostrarNuevoCargo(
  BuildContext context, {
  required EstadoAppDoyang estado,
  required ControladorDoyang ctrl,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoNuevoCargo(estado: estado, ctrl: ctrl),
    );

class _DialogoNuevoCargo extends StatefulWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;

  const _DialogoNuevoCargo({required this.estado, required this.ctrl});

  @override
  State<_DialogoNuevoCargo> createState() => _DialogoNuevoCargoState();
}

class _DialogoNuevoCargoState extends State<_DialogoNuevoCargo> {
  final _concepto = TextEditingController();
  final _importe = TextEditingController();
  TipoCargo _tipo = TipoCargo.otro;
  String? _alumnoId;
  String? _errorConcepto;
  String? _errorImporte;

  @override
  void dispose() {
    _concepto.dispose();
    _importe.dispose();
    super.dispose();
  }

  void _elegir(TipoCargo tipo) => setState(() {
        _tipo = tipo;
        final inscripcion = widget.estado.motor.academia.inscripcionCentavos;
        if (tipo == TipoCargo.inscripcion) {
          _concepto.text = 'Inscripción';
          _importe.text = inscripcion > 0 ? montoEditable(inscripcion) : '';
        } else {
          _concepto.clear();
          _importe.clear();
        }
      });

  void _guardar() {
    final monto = parsearMontoMxnACentavosSeguro(_importe.text);
    setState(() {
      _errorConcepto = _concepto.text.trim().isEmpty ? 'Escribe qué se cobra.' : null;
      _errorImporte = monto == null ? 'Escribe un importe mayor a cero.' : null;
    });
    if (_errorConcepto != null || monto == null) return;
    final ok = widget.ctrl.agregarCargo(
      tutorId: widget.estado.tutorActual.id,
      alumnoId: _alumnoId,
      tipo: _tipo,
      concepto: _concepto.text,
      montoCentavos: monto,
    );
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final hijos = widget.estado.hijosTutorActual;
    return AlertDialog(
      title: const Text('Otro cargo'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Se agrega a la cuenta de ${widget.estado.tutorActual.nombreCompleto}.',
                style: TipografiaDoyang.metadato(),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceChip(
                    key: const Key('cargo-tipo-inscripcion'),
                    label: const Text('Inscripción'),
                    selected: _tipo == TipoCargo.inscripcion,
                    onSelected: (_) => _elegir(TipoCargo.inscripcion),
                  ),
                  ChoiceChip(
                    label: const Text('Otro concepto'),
                    selected: _tipo == TipoCargo.otro,
                    onSelected: (_) => _elegir(TipoCargo.otro),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input-cargo-concepto'),
                controller: _concepto,
                decoration: InputDecoration(
                  labelText: 'Concepto',
                  errorText: _errorConcepto,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input-cargo-importe'),
                controller: _importe,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Importe (MXN)',
                  errorText: _errorImporte,
                ),
              ),
              if (hijos.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _alumnoId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Alumno'),
                  items: <DropdownMenuItem<String?>>[
                    const DropdownMenuItem<String?>(child: Text('Toda la familia')),
                    for (final h in hijos)
                      DropdownMenuItem<String?>(
                        value: h.id,
                        child: Text(h.nombreCompleto, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _alumnoId = v),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn-guardar-cargo'),
          onPressed: _guardar,
          child: const Text('Agregar cargo'),
        ),
      ],
    );
  }
}

/// Cierre del día contando el efectivo.
Future<void> mostrarCierreCaja(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _DialogoCierreCaja(),
    );

class _DialogoCierreCaja extends ConsumerStatefulWidget {
  const _DialogoCierreCaja();

  @override
  ConsumerState<_DialogoCierreCaja> createState() => _DialogoCierreCajaState();
}

class _DialogoCierreCajaState extends ConsumerState<_DialogoCierreCaja> {
  final _fondo = TextEditingController(text: '0');
  final _contado = TextEditingController();
  final _nota = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _fondo.dispose();
    _contado.dispose();
    _nota.dispose();
    super.dispose();
  }

  Widget _renglon(String etiqueta, String valor, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: <Widget>[
            Expanded(child: Text(etiqueta, style: TipografiaDoyang.cuerpo())),
            Text(
              valor,
              style: TipografiaDoyang.cuerpo(
                peso: FontWeight.w700,
                color: color ?? ColoresDoyang.tintaPrincipal,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final motor = estado.motor;
    final hoy = hoyIso();
    final cobrado = motor.calcularCorteCaja(fechaDiaIso: hoy).totalEfectivoCentavos;
    final gastado = motor.gastadoEfectivoDelDia(hoy);
    final fondo = montoOCero(_fondo.text);
    final contado = montoOCero(_contado.text);
    final esperado = (fondo ?? 0) + cobrado - gastado;
    final diferencia = contado == null ? null : contado - esperado;
    final anteriores = motor.cierresCaja.reversed.take(5).toList();

    return AlertDialog(
      title: const Text('Cerrar caja'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                key: const Key('input-cierre-fondo'),
                controller: _fondo,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Fondo con el que abriste (MXN)',
                ),
              ),
              const SizedBox(height: 10),
              _renglon('Cobrado en efectivo hoy', formatearMxn(cobrado)),
              _renglon('Gastos en efectivo hoy', formatearMxn(gastado)),
              _renglon('Debe haber en caja', formatearMxn(esperado)),
              const SizedBox(height: 10),
              TextField(
                key: const Key('input-cierre-contado'),
                controller: _contado,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Efectivo que contaste (MXN)',
                ),
              ),
              if (diferencia != null)
                _renglon(
                  diferencia == 0
                      ? 'Cuadra'
                      : (diferencia > 0 ? 'Sobra' : 'Falta'),
                  formatearMxn(diferencia.abs()),
                  color: diferencia == 0
                      ? ColoresDoyang.jadeAprobado
                      : ColoresDoyang.selloHong,
                ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('input-cierre-nota'),
                controller: _nota,
                decoration: InputDecoration(
                  labelText: diferencia == null || diferencia == 0
                      ? 'Nota (opcional)'
                      : 'Por qué no cuadra',
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error!,
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.selloHong,
                      peso: FontWeight.w700,
                    ),
                  ),
                ),
              if (anteriores.isNotEmpty) ...<Widget>[
                const Divider(height: 28),
                Text('Últimos cierres', style: TipografiaDoyang.etiqueta()),
                for (final c in anteriores)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '${fechaLegible(c.fechaDiaIso)} · ${c.cerradoPor}\n'
                      '${c.diferenciaCentavos == 0 ? "Cuadró" : "${c.diferenciaCentavos > 0 ? "Sobró" : "Faltó"} ${formatearMxn(c.diferenciaCentavos.abs())}"}'
                      '${c.nota.isEmpty ? "" : ". ${c.nota}"}',
                      style: TipografiaDoyang.cuerpo(),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn-guardar-cierre'),
          onPressed: () {
            if (fondo == null || contado == null) {
              setState(() => _error = 'Escribe el fondo y el efectivo que contaste.');
              return;
            }
            if (diferencia != 0 && _nota.text.trim().isEmpty) {
              setState(() => _error = 'No cuadra: escribe por qué para poder cerrar.');
              return;
            }
            final ok = ref.read(controladorDoyangProvider.notifier).cerrarCaja(
                  fondoInicialCentavos: fondo,
                  contadoCentavos: contado,
                  nota: _nota.text,
                );
            if (ok) Navigator.of(context).pop();
          },
          child: const Text('Cerrar caja'),
        ),
      ],
    );
  }
}
