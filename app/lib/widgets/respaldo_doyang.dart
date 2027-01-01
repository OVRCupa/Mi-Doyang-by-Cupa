import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/archivo_respaldo.dart';
import '../servicios/utilidades_externas.dart' show ArchivoSeleccionado;
import '../theme/tema_doyang.dart';

const _diasParaRecordar = 7;

String textoUltimoRespaldo(MotorDoyang motor) {
  final iso = motor.ultimoRespaldoIso;
  return iso == null ? 'Todavía no hay ninguno' : 'Último: ${fechaLegible(iso)}';
}

/// Ya hay datos de verdad y pasó una semana sin respaldo.
bool tocaRespaldar(MotorDoyang motor) {
  if (motor.tieneDatosDeEjemplo || motor.alumnos.isEmpty) return false;
  final ultimo = DateTime.tryParse(motor.ultimoRespaldoIso ?? '');
  return ultimo == null ||
      relojDoyang().difference(ultimo).inDays >= _diasParaRecordar;
}

/// Guardar y restaurar los datos de la academia. Solo la abre el dueño.
Future<void> mostrarRespaldo(BuildContext context) => showDialog<void>(
      context: context,
      builder: (_) => const _DialogoRespaldo(),
    );

/// Aviso en Inicio cuando ya toca respaldar.
class RecordatorioRespaldo extends StatelessWidget {
  final EstadoAppDoyang estado;

  const RecordatorioRespaldo({super.key, required this.estado});

  @override
  Widget build(BuildContext context) {
    if (!estado.esDueno || !tocaRespaldar(estado.motor)) return const SizedBox.shrink();
    return Container(
      key: const Key('recordatorio-respaldo'),
      margin: const EdgeInsets.only(bottom: DimensionesDoyang.espacioMd),
      padding: const EdgeInsets.all(DimensionesDoyang.espacioMd),
      decoration: BoxDecoration(
        color: ColoresDoyang.fondoAmbarSuave,
        borderRadius: BorderRadius.circular(DimensionesDoyang.radioContenedor),
      ),
      child: Wrap(
        spacing: DimensionesDoyang.espacioMd,
        runSpacing: DimensionesDoyang.espacioSm,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: <Widget>[
          Text(
            estado.motor.ultimoRespaldoIso == null
                ? 'Tu academia todavía no tiene un respaldo.'
                : 'Tu último respaldo es del ${fechaLegible(estado.motor.ultimoRespaldoIso!)}.',
            style: TipografiaDoyang.cuerpo(color: ColoresDoyang.tintaCinturonNegro),
          ),
          TextButton(
            key: const Key('btn-recordatorio-respaldo'),
            onPressed: () => mostrarRespaldo(context),
            child: const Text('Hacer respaldo'),
          ),
        ],
      ),
    );
  }
}

class _DialogoRespaldo extends ConsumerStatefulWidget {
  const _DialogoRespaldo();

  @override
  ConsumerState<_DialogoRespaldo> createState() => _DialogoRespaldoState();
}

class _DialogoRespaldoState extends ConsumerState<_DialogoRespaldo> {
  bool _trabajando = false;
  String? _error;
  String? _aviso;

  Future<void> _hacer(Future<String?> Function() accion) async {
    setState(() {
      _trabajando = true;
      _error = null;
      _aviso = null;
    });
    try {
      final aviso = await accion();
      if (mounted) setState(() => _aviso = aviso);
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(e));
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _crear() async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _DialogoPasswordRespaldo(),
    );
    if (password == null || !mounted) return;
    await _hacer(() async {
      // Deja que se vea el avance antes de cifrar.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final motor = ref.read(controladorDoyangProvider).motor;
      final nombre = 'respaldo-mi-doyang-${hoyIso()}.zip';
      final ruta = await ref.read(archivosRespaldoProvider).guardar(
            nombre,
            cifrarRespaldo(motor, password: password, creadoEnIso: ahoraIso()),
          );
      ref.read(controladorDoyangProvider.notifier).registrarRespaldo();
      return 'Respaldo guardado: $ruta. Cópialo a una USB o a tu nube: si solo está '
          'en este aparato, se pierde con él.';
    });
  }

  Future<void> _restaurar() async {
    ArchivoSeleccionado? archivo;
    await _hacer(() async {
      archivo = await ref.read(archivosRespaldoProvider).elegir();
      return null;
    });
    final elegido = archivo;
    if (elegido == null || !mounted) return;
    final abierto = await showDialog<({MotorDoyang motor, ResumenRespaldo resumen})>(
          context: context,
          builder: (_) => _DialogoAbrirRespaldo(archivo: elegido),
        );
    if (abierto == null || !mounted) return;
    final si = await showDialog<bool>(
          context: context,
          builder: (_) => _DialogoConfirmarRestaurar(
            resumen: abierto.resumen,
            actual: ref.read(controladorDoyangProvider).motor,
          ),
        );
    if (si != true || !mounted) return;
    await _hacer(() async {
        final error = await ref
            .read(controladorDoyangProvider.notifier)
            .restaurarRespaldo(abierto.motor);
        if (error != null) throw FormatException(error);
        return 'Listo: la academia quedó como el ${fechaLegible(abierto.resumen.creadoEnIso)}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final motor = ref.watch(controladorDoyangProvider).motor;
    return AlertDialog(
      scrollable: true,
      title: const Text('Respaldo'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Guarda en un archivo con contraseña todo lo de la academia: alumnos, '
              'pagos, asistencias, exámenes y ajustes.',
              style: TipografiaDoyang.cuerpo(),
            ),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Text(textoUltimoRespaldo(motor), style: TipografiaDoyang.metadato()),
            if (_error != null) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioMd),
              Text(
                _error!,
                key: const Key('error-respaldo'),
                style: TipografiaDoyang.cuerpo(color: ColoresDoyang.selloHong),
              ),
            ],
            if (_aviso != null) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioMd),
              Text(
                _aviso!,
                key: const Key('aviso-respaldo'),
                style: TipografiaDoyang.cuerpo(color: ColoresDoyang.jadeAprobado),
              ),
            ],
            if (_trabajando)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: DimensionesDoyang.espacioMd),
                child: LinearProgressIndicator(),
              ),
            const SizedBox(height: DimensionesDoyang.espacioLg),
            FilledButton(
              key: const Key('btn-crear-respaldo'),
              onPressed: _trabajando ? null : _crear,
              child: const Text('Hacer respaldo ahora'),
            ),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            OutlinedButton(
              key: const Key('btn-restaurar-respaldo'),
              onPressed: _trabajando ? null : _restaurar,
              child: const Text('Restaurar un respaldo'),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _trabajando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

class _DialogoPasswordRespaldo extends StatefulWidget {
  const _DialogoPasswordRespaldo();

  @override
  State<_DialogoPasswordRespaldo> createState() => _DialogoPasswordRespaldoState();
}

class _DialogoPasswordRespaldoState extends State<_DialogoPasswordRespaldo> {
  final _una = TextEditingController();
  final _otra = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _una.dispose();
    _otra.dispose();
    super.dispose();
  }

  void _seguir() {
    final error = _una.text.length < 10
        ? 'Usa al menos 10 letras o números.'
        : _una.text != _otra.text
            ? 'Las dos contraseñas no son iguales.'
            : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_una.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Contraseña del respaldo'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Apúntala en papel. Sin ella nadie puede abrir el respaldo, tampoco Cupa.',
                style: TipografiaDoyang.cuerpo(),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('input-password-respaldo'),
                controller: _una,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Contraseña'),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('input-password-respaldo-2'),
                controller: _otra,
                obscureText: true,
                onSubmitted: (_) => _seguir(),
                decoration: InputDecoration(
                  labelText: 'Escríbela otra vez',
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
            key: const Key('btn-guardar-respaldo'),
            onPressed: _seguir,
            child: const Text('Guardar respaldo'),
          ),
        ],
      );
}

class _DialogoAbrirRespaldo extends StatefulWidget {
  final ArchivoSeleccionado archivo;

  const _DialogoAbrirRespaldo({required this.archivo});

  @override
  State<_DialogoAbrirRespaldo> createState() => _DialogoAbrirRespaldoState();
}

class _DialogoAbrirRespaldoState extends State<_DialogoAbrirRespaldo> {
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _abrir() {
    try {
      Navigator.of(context).pop(
        descifrarRespaldo(widget.archivo.bytes, password: _password.text),
      );
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Abrir respaldo'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(widget.archivo.nombre, style: TipografiaDoyang.cuerpo()),
              const SizedBox(height: DimensionesDoyang.espacioMd),
              TextField(
                key: const Key('input-abrir-respaldo'),
                controller: _password,
                obscureText: true,
                autofocus: true,
                onSubmitted: (_) => _abrir(),
                decoration: InputDecoration(
                  labelText: 'Contraseña del respaldo',
                  errorText: _error,
                  errorMaxLines: 3,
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
            key: const Key('btn-abrir-respaldo'),
            onPressed: _abrir,
            child: const Text('Abrir'),
          ),
        ],
      );
}

class _DialogoConfirmarRestaurar extends StatelessWidget {
  final ResumenRespaldo resumen;
  final MotorDoyang actual;

  const _DialogoConfirmarRestaurar({required this.resumen, required this.actual});

  @override
  Widget build(BuildContext context) {
    final fecha = fechaLegible(resumen.creadoEnIso);
    return AlertDialog(
      scrollable: true,
      title: const Text('Restaurar este respaldo'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '${resumen.academia}, $fecha',
              style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
            ),
            Text(
              'Trae alumnos activos: ${resumen.alumnosActivos}, '
              'familias: ${resumen.familias}, recibos: ${resumen.recibos}. '
              'Aquí hay alumnos activos: ${actual.alumnosActivos.length}, '
              'recibos: ${actual.tickets.length}.',
              style: TipografiaDoyang.cuerpo(),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            Text(
              'Lo que se registró después del $fecha, incluidos los cobros, deja de '
              'verse en la app. Este aparato guarda una copia de lo que hay ahora. '
              'Si usas otros aparatos en recepción, van a preguntar con qué datos '
              'seguir: elige los del servidor.',
              style: TipografiaDoyang.cuerpo(color: ColoresDoyang.selloHong),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn-confirmar-restaurar'),
          style: FilledButton.styleFrom(backgroundColor: ColoresDoyang.selloHong),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Restaurar'),
        ),
      ],
    );
  }
}
