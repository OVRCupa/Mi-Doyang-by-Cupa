import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/pantallas/vista_padre_android.dart';
import 'package:mi_doyang_app/estado/vista_familia.dart';
import 'package:mi_doyang_app/theme/logo_mi_doyang.dart';
import 'package:mi_doyang_app/theme/tema_doyang.dart';
import 'package:mi_doyang_app/widgets/lector_qr.dart';
import 'package:mi_doyang_app/widgets/retirar_permiso_medico.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      overrides: [esAppFamiliaProvider.overrideWithValue(true)],
      child: const MiDoyangFamiliaApp(),
    ),
  );
}

/// Aplicación exclusiva para padres y tutores (Android e iOS).
class MiDoyangFamiliaApp extends ConsumerWidget {
  const MiDoyangFamiliaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorDoyangProvider);
    final conDatos = esVistaFamilia(estado.motor);

    return MaterialApp(
      title: 'Mi Doyang Familia',
      debugShowCheckedModeBanner: false,
      theme: construirTemaDoyang(
        colorPrimarioHex:
            conDatos ? estado.motor.academia.colorPrimarioHex : '#1644AD',
      ),
      home: estado.rolDeSesion != RolUsuario.tutor
          ? const _PantallaEntradaFamilia()
          : !conDatos
          ? const _PantallaBajandoDatos()
          : _PantallaPrincipalFamilia(
              academia: estado.motor.academia,
              tutor: estado.tutorActual,
            ),
    );
  }
}

class _PantallaPrincipalFamilia extends ConsumerWidget {
  final AcademiaConfig academia;
  final TutorFamilia? tutor;

  const _PantallaPrincipalFamilia({
    required this.academia,
    required this.tutor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final primerNombre = (tutor?.nombreCompleto ?? 'Familia')
        .trim()
        .split(' ')
        .first
        .toUpperCase();

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              color: ColoresDoyang.tintaCinturonNegro,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: <Widget>[
                  LogoAcademia(
                    logoBase64Opcional: academia.logoBase64Opcional,
                    nombreAcademia: academia.nombre,
                    sobreOscuro: true,
                    alto: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          'HOLA, $primerNombre',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.tituloSeccion(
                            color: ColoresDoyang.superficieTatami,
                          ),
                        ),
                        Text(
                          academia.nombre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.papelDobok,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('familia-btn-salud'),
                    tooltip: 'Datos médicos de mi hijo',
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (_) => const _DialogoDatosMedicosHijo(),
                      );
                    },
                    icon: const Icon(
                      Icons.medical_information_outlined,
                      color: ColoresDoyang.superficieTatami,
                    ),
                  ),
                  IconButton(
                    key: const Key('familia-btn-salir'),
                    tooltip: 'Cerrar sesión',
                    onPressed: () => _cerrarSesion(context, ref),
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: ColoresDoyang.superficieTatami,
                    ),
                  ),
                ],
              ),
            ),
            const _AvisoFamilia(),
            const Expanded(child: VistaPadreAndroid()),
          ],
        ),
      ),
    );
  }
}

/// La familia entra con el QR o enlace personal que le da recepción.
class _PantallaEntradaFamilia extends ConsumerStatefulWidget {
  const _PantallaEntradaFamilia();

  @override
  ConsumerState<_PantallaEntradaFamilia> createState() =>
      _PantallaEntradaFamiliaState();
}

class _PantallaEntradaFamiliaState
    extends ConsumerState<_PantallaEntradaFamilia> {
  final _enlace = TextEditingController();
  bool _cargando = false;
  String? _error;

  @override
  void dispose() {
    _enlace.dispose();
    super.dispose();
  }

  Future<void> _entrar([String? leido]) async {
    if (_cargando) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    final error = await ref
        .read(controladorDoyangProvider.notifier)
        .conectarConQr(leido ?? _enlace.text, nombreDispositivo: 'Celular de familia');
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _error = error;
    });
  }

  Future<void> _escanear() async {
    final texto = await leerQrConCamara(context);
    if (texto != null && mounted) await _entrar(texto);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: ColoresDoyang.papelDobok,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                color: ColoresDoyang.tintaCinturonNegro,
                padding: const EdgeInsets.all(20),
                child: Text(
                  'MI DOYANG FAMILIA',
                  style: TipografiaDoyang.encabezadoPantalla(
                    color: ColoresDoyang.superficieTatami,
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Entra con el QR de tu familia',
                        style: TipografiaDoyang.tituloSeccion(),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Pídelo en recepción. Es personal y sirve una sola vez.',
                        style: TipografiaDoyang.cuerpo(),
                      ),
                      const SizedBox(height: 20),
                      if (hayLectorQr) ...<Widget>[
                        FilledButton(
                          key: const Key('familia-escanear-qr'),
                          onPressed: _cargando ? null : _escanear,
                          child: const Text('Escanear QR'),
                        ),
                        const SizedBox(height: 20),
                      ],
                      TextField(
                        key: const Key('familia-enlace-input'),
                        controller: _enlace,
                        decoration: InputDecoration(
                          labelText: 'O pega aquí el enlace que te mandaron',
                          errorText: _error,
                          errorMaxLines: 4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        key: const Key('familia-entrar'),
                        onPressed: _cargando ? null : _entrar,
                        child: Text(_cargando ? 'Entrando…' : 'Entrar con el enlace'),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        '¿Tu hijo todavía no está inscrito? Abre la cámara de tu '
                        'celular y escanea el QR de inscripción de la academia.',
                        style: TipografiaDoyang.metadato(),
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

/// Mientras llegan los datos: nunca se enseñan los de ejemplo.
class _PantallaBajandoDatos extends ConsumerStatefulWidget {
  const _PantallaBajandoDatos();

  @override
  ConsumerState<_PantallaBajandoDatos> createState() =>
      _PantallaBajandoDatosState();
}

class _PantallaBajandoDatosState extends ConsumerState<_PantallaBajandoDatos> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bajar());
  }

  void _bajar() {
    if (!mounted) return;
    ref.read(controladorDoyangProvider.notifier).sincronizarConServidorDoyang();
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final error = estado.sincronizando ? null : estado.avisoError;
    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (error == null) const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  error ?? 'Bajando los datos de tu familia…',
                  textAlign: TextAlign.center,
                  style: TipografiaDoyang.cuerpo(),
                ),
                if (error != null) ...<Widget>[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _bajar,
                    child: const Text('Intentar otra vez'),
                  ),
                  TextButton(
                    onPressed: ref
                        .read(controladorDoyangProvider.notifier)
                        .cerrarSesion,
                    child: const Text('Entrar con otro QR'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lo último que pasó: solicitud enviada, sin conexión, etc.
class _AvisoFamilia extends ConsumerWidget {
  const _AvisoFamilia();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorDoyangProvider);
    final texto = estado.avisoError ?? estado.avisoExito;
    if (texto == null) return const SizedBox.shrink();
    final mal = estado.avisoError != null;
    return Container(
      key: const Key('familia-aviso'),
      color: mal ? ColoresDoyang.fondoAmbarSuave : ColoresDoyang.fondoJadeSuave,
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(texto, style: TipografiaDoyang.celda())),
          IconButton(
            tooltip: 'Cerrar aviso',
            onPressed:
                ref.read(controladorDoyangProvider.notifier).limpiarAvisos,
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }
}

Future<void> _cerrarSesion(BuildContext context, WidgetRef ref) async {
  final si = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Cerrar sesión'),
      content: const Text(
        'Se borran de este celular los datos de tu familia. Para volver a entrar '
        'necesitas otro QR de recepción.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Cerrar sesión'),
        ),
      ],
    ),
  );
  if (si == true) ref.read(controladorDoyangProvider.notifier).cerrarSesion();
}

class _DialogoDatosMedicosHijo extends ConsumerStatefulWidget {
  const _DialogoDatosMedicosHijo();

  @override
  ConsumerState<_DialogoDatosMedicosHijo> createState() =>
      _DialogoDatosMedicosHijoState();
}

class _DialogoDatosMedicosHijoState
    extends ConsumerState<_DialogoDatosMedicosHijo> {
  static const List<String> _tiposSangre = <String>[
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
    'No sé',
  ];
  static const List<String> _tiposSeguro = <String>[
    'IMSS',
    'ISSSTE',
    'Seguro privado',
    'Otro',
    'Sin seguro',
  ];

  String? _alumnoId;
  String? _tipoSangre;
  String? _tipoSeguro;
  final _numSeguroCtrl = TextEditingController();
  final _alergiasCtrl = TextEditingController();
  final _diagnosticoCtrl = TextEditingController();
  final _infoCtrl = TextEditingController();
  bool _autoriza = false;

  @override
  void dispose() {
    _numSeguroCtrl.dispose();
    _alergiasCtrl.dispose();
    _diagnosticoCtrl.dispose();
    _infoCtrl.dispose();
    super.dispose();
  }

  void _cargarAlumno(Alumno al) {
    _alumnoId = al.id;
    _tipoSangre = _tiposSangre.contains(al.tipoSangreOpcional)
        ? al.tipoSangreOpcional
        : null;
    _tipoSeguro = _tiposSeguro.contains(al.tipoSeguroOpcional)
        ? al.tipoSeguroOpcional
        : null;
    _numSeguroCtrl.text = al.numeroSeguroOpcional ?? '';
    _alergiasCtrl.text = al.alergiasCuidadosOpcional ?? '';
    _diagnosticoCtrl.text = al.diagnosticoOpcional ?? '';
    _infoCtrl.text = al.infoMedicaImportanteOpcional ?? '';
    _autoriza = ref
        .read(controladorDoyangProvider)
        .tutorActual
        .consentimiento
        .consentimientoSaludExpreso;
  }

  void _guardar() {
    final ok = ref.read(controladorDoyangProvider.notifier).guardarSaludFamilia(
      alumnoId: _alumnoId!,
      autoriza: _autoriza,
      salud: <String, String?>{
        'tipoSangreOpcional': _tipoSangre,
        'tipoSeguroOpcional': _tipoSeguro,
        'numeroSeguroOpcional': _numSeguroCtrl.text,
        'alergiasCuidadosOpcional': _alergiasCtrl.text,
        'diagnosticoOpcional': _diagnosticoCtrl.text,
        'infoMedicaImportanteOpcional': _infoCtrl.text,
      },
    );
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final motor = estado.motor;
    final tutor = estado.tutorActual;
    final alumnos = motor.alumnosActivos;
    if (_alumnoId == null && alumnos.isNotEmpty) {
      _cargarAlumno(alumnos.first);
    }

    return AlertDialog(
      title: const Text('Datos médicos de mi hijo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'Solo tú, el jefe general y el instructor de su grupo ven esta información.',
            ),
            const SizedBox(height: 10),
            if (alumnos.length > 1) ...<Widget>[
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _alumnoId,
                decoration: const InputDecoration(labelText: 'Hijo'),
                items: alumnos
                    .map(
                      (a) => DropdownMenuItem(
                        value: a.id,
                        child: Text(a.nombreCompleto),
                      ),
                    )
                    .toList(),
                onChanged: (id) {
                  final al = alumnos.where((a) => a.id == id).firstOrNull;
                  if (al != null) {
                    setState(() => _cargarAlumno(al));
                  }
                },
              ),
              const SizedBox(height: 10),
            ],
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _tipoSangre,
              decoration: const InputDecoration(labelText: 'Tipo de sangre'),
              items: _tiposSangre
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) => setState(() => _tipoSangre = v),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _tipoSeguro,
              decoration: const InputDecoration(labelText: 'Tipo de seguro'),
              items: _tiposSeguro
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) => setState(() => _tipoSeguro = v),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _numSeguroCtrl,
              decoration: const InputDecoration(labelText: 'Número de seguro (opcional)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _alergiasCtrl,
              decoration: const InputDecoration(labelText: 'Alergias (opcional)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _diagnosticoCtrl,
              decoration: const InputDecoration(labelText: 'Algún diagnóstico (opcional)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _infoCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Información importante (opcional)'),
            ),
            CheckboxListTile(
              key: const Key('familia-autoriza-salud'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _autoriza,
              onChanged: (v) => setState(() => _autoriza = v ?? false),
              title: const Text(
                'Autorizo a la academia a guardar estos datos médicos para atender '
                'a mi hijo en una emergencia.',
              ),
            ),
            if (tutor.consentimiento.consentimientoSaludExpreso)
              TextButton(
                key: const Key('familia-retirar-permiso'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: ColoresDoyang.selloHong,
                ),
                onPressed: () async {
                  final ok = await confirmarRetirarPermisoMedico(
                    context,
                    ctrl: ref.read(controladorDoyangProvider.notifier),
                    tutor: tutor,
                    hijos: motor.hijosDeTutor(tutor.id),
                  );
                  if (ok && context.mounted) Navigator.of(context).pop();
                },
                child: const Text('Retirar mi permiso y borrar los datos'),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FilledButton(
          key: const Key('familia-guardar-salud'),
          onPressed: _autoriza && _alumnoId != null ? _guardar : null,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
