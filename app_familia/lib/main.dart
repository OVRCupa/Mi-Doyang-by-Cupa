import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_app/pantallas/vista_padre_android.dart';
import 'package:mi_doyang_app/servicios/servicio_tickets_y_sync.dart';
import 'package:mi_doyang_app/theme/logo_mi_doyang.dart';
import 'package:mi_doyang_app/theme/tema_doyang.dart';
import 'package:mi_doyang_app/widgets/dialogos_servidor.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: MiDoyangFamiliaApp()));
}

/// Aplicación exclusiva para padres y tutores (Android e iOS).
class MiDoyangFamiliaApp extends ConsumerWidget {
  const MiDoyangFamiliaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorDoyangProvider);
    final conexion = ref.watch(conexionServidorProvider);
    final sesionActiva =
        conexion.estaConfigurado || estado.rolDeSesion == RolUsuario.tutor;

    return MaterialApp(
      title: 'Mi Doyang Familia',
      debugShowCheckedModeBanner: false,
      theme: construirTemaDoyang(
        colorPrimarioHex: estado.motor.academia.colorPrimarioHex,
      ),
      home: sesionActiva
          ? _PantallaPrincipalFamilia(
              academia: estado.motor.academia,
              tutor: estado.tutorActual,
            )
          : const _PantallaEntradaWhatsappFamilia(),
    );
  }
}

class _PantallaPrincipalFamilia extends StatelessWidget {
  final AcademiaConfig academia;
  final TutorFamilia? tutor;

  const _PantallaPrincipalFamilia({
    required this.academia,
    required this.tutor,
  });

  @override
  Widget build(BuildContext context) {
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
                ],
              ),
            ),
            const Expanded(child: VistaPadreAndroid()),
          ],
        ),
      ),
    );
  }
}

class _PantallaEntradaWhatsappFamilia extends ConsumerStatefulWidget {
  const _PantallaEntradaWhatsappFamilia();

  @override
  ConsumerState<_PantallaEntradaWhatsappFamilia> createState() =>
      _PantallaEntradaWhatsappFamiliaState();
}

class _PantallaEntradaWhatsappFamiliaState
    extends ConsumerState<_PantallaEntradaWhatsappFamilia> {
  final _whatsappCtrl = TextEditingController();
  final _codigoCtrl = TextEditingController();
  bool _esperandoCodigo = false;
  bool _cargando = false;
  String? _error;
  String? _aviso;

  @override
  void dispose() {
    _whatsappCtrl.dispose();
    _codigoCtrl.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _postJson(
    String ruta,
    Map<String, dynamic> cuerpo,
  ) async {
    final base = ConfigBackendDoyang.servidorFijoPorDefecto;
    final cliente = HttpClient();
    cliente.connectionTimeout = const Duration(seconds: 65);
    try {
      final req = await cliente.postUrl(Uri.parse('$base$ruta'));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(cuerpo));
      final res = await req.close().timeout(const Duration(seconds: 65));
      final texto = await utf8.decoder.bind(res).join();
      final json = jsonDecode(texto) as Map<String, dynamic>;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception(json['error'] ?? 'Error (${res.statusCode})');
      }
      return json;
    } finally {
      cliente.close(force: true);
    }
  }

  Future<void> _solicitarCodigo() async {
    final digitos = normalizarWhatsapp10Digitos(_whatsappCtrl.text);
    if (digitos == null) {
      setState(() => _error = 'Escribe tu WhatsApp a 10 dígitos.');
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
      _aviso = null;
    });
    try {
      final res = await _postJson('/api/v1/familia/otp/solicitar', <String, dynamic>{
        'telefonoWhatsapp': digitos,
      });
      if (!mounted) return;
      setState(() {
        _esperandoCodigo = true;
        _cargando = false;
        _aviso =
            'Código enviado para ${res['tutorNombre'] ?? 'tu cuenta'}. Ingrésalo abajo.';
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _verificarCodigo() async {
    final digitos = normalizarWhatsapp10Digitos(_whatsappCtrl.text);
    final codigo = _codigoCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (digitos == null || codigo.length != 6) {
      setState(() => _error = 'Ingresa el código de 6 dígitos.');
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final res = await _postJson('/api/v1/familia/otp/verificar', <String, dynamic>{
        'telefonoWhatsapp': digitos,
        'codigo': codigo,
      });
      final usuario = res['usuario'] as Map<String, dynamic>?;
      final tutorId = usuario?['tutorIdOpcional'] as String?;
      if (!mounted) return;
      ref
          .read(controladorDoyangProvider.notifier)
          .entrarConRolDeSesion(RolUsuario.tutor, tutorId: tutorId);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              color: ColoresDoyang.tintaCinturonNegro,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'MI DOYANG FAMILIA',
                    style: TipografiaDoyang.encabezadoPantalla(
                      color: ColoresDoyang.superficieTatami,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Para papás y tutores · iPhone y Android',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.papelDobok,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'ENTRA CON TU WHATSAPP',
                      style: TipografiaDoyang.tituloSeccion(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('familia-whatsapp-input'),
                      controller: _whatsappCtrl,
                      keyboardType: TextInputType.phone,
                      enabled: !_esperandoCodigo,
                      decoration: const InputDecoration(
                        labelText: 'Tu número de WhatsApp',
                        prefixText: '+52  ',
                        hintText: '662 123 4567',
                        helperText:
                            'El mismo que diste en la inscripción. Te mandamos un código de 6 dígitos.',
                      ),
                    ),
                    if (_esperandoCodigo) ...<Widget>[
                      const SizedBox(height: 14),
                      TextField(
                        key: const Key('familia-codigo-otp-input'),
                        controller: _codigoCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: const InputDecoration(
                          labelText: 'Código de 6 dígitos',
                          hintText: '123456',
                        ),
                      ),
                    ],
                    if (_aviso != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        _aviso!,
                        style: TipografiaDoyang.celda(
                          color: ColoresDoyang.jadeAprobado,
                        ),
                      ),
                    ],
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: TipografiaDoyang.celda(
                          color: ColoresDoyang.selloHong,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: <Widget>[
                            const Icon(Icons.groups_outlined),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Aquí ves a tus hijos, sus pagos y comprobantes, su avance de cinta y la credencial para pasar lista.',
                                style: TipografiaDoyang.celda(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      key: const Key('familia-abrir-login'),
                      onPressed: () => mostrarDialogoConexion(context),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('Entrar con código QR o enlace'),
                    ),
                    TextButton.icon(
                      key: const Key('familia-inscribir-qr'),
                      onPressed: () {
                        showDialog<void>(
                          context: context,
                          builder: (_) => const _DialogoInscripcionPorQr(),
                        );
                      },
                      icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                      label: const Text('Inscribirme con QR de academia'),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: FilledButton(
                key: const Key('familia-recibir-codigo'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    DimensionesDoyang.altoBotonPrincipal,
                  ),
                  backgroundColor: ColoresDoyang.tintaCinturonNegro,
                ),
                onPressed: _cargando
                    ? null
                    : (_esperandoCodigo ? _verificarCodigo : _solicitarCodigo),
                child: Text(
                  _cargando
                      ? 'Conectando...'
                      : (_esperandoCodigo ? 'Entrar' : 'Recibir código'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
  bool _guardando = false;
  String? _mensaje;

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
  }

  Future<void> _guardar() async {
    if (_alumnoId == null) return;
    setState(() {
      _guardando = true;
      _mensaje = null;
    });
    final conexion = ref.read(conexionServidorProvider);
    if (conexion.estaConfigurado && (conexion.tokenJwt?.isNotEmpty ?? false)) {
      try {
        final client = HttpClient();
        final uri = Uri.parse(
          '${conexion.apiUrl}/api/v1/familia/alumnos/salud',
        );
        final req = await client.patchUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('Authorization', 'Bearer ${conexion.tokenJwt}');
        req.write(
          jsonEncode(<String, dynamic>{
            'alumnoId': _alumnoId,
            'tipoSangreOpcional': _tipoSangre,
            'tipoSeguroOpcional': _tipoSeguro,
            'numeroSeguroOpcional':
                _numSeguroCtrl.text.trim().isEmpty ? null : _numSeguroCtrl.text.trim(),
            'alergiasCuidadosOpcional':
                _alergiasCtrl.text.trim().isEmpty ? null : _alergiasCtrl.text.trim(),
            'diagnosticoOpcional':
                _diagnosticoCtrl.text.trim().isEmpty ? null : _diagnosticoCtrl.text.trim(),
            'infoMedicaImportanteOpcional':
                _infoCtrl.text.trim().isEmpty ? null : _infoCtrl.text.trim(),
          }),
        );
        final res = await req.close();
        await res.drain<void>();
        client.close();
        if (res.statusCode >= 400) {
          throw Exception('No se pudo actualizar en el servidor.');
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _guardando = false;
            _mensaje = e.toString();
          });
        }
        return;
      }
    }
    if (mounted) {
      setState(() {
        _guardando = false;
        _mensaje = 'Datos médicos actualizados.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final motor = ref.watch(controladorDoyangProvider).motor;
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
              initialValue: _tipoSangre,
              decoration: const InputDecoration(labelText: 'Tipo de sangre'),
              items: _tiposSangre
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) => setState(() => _tipoSangre = v),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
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
            if (_mensaje != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _mensaje!,
                style: TipografiaDoyang.celda(color: ColoresDoyang.jadeAprobado),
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
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: Text(_guardando ? 'Guardando...' : 'Guardar'),
        ),
      ],
    );
  }
}

class _DialogoInscripcionPorQr extends StatefulWidget {
  const _DialogoInscripcionPorQr();

  @override
  State<_DialogoInscripcionPorQr> createState() =>
      _DialogoInscripcionPorQrState();
}

class _DialogoInscripcionPorQrState extends State<_DialogoInscripcionPorQr> {
  final _codigoCtrl = TextEditingController();
  final _tutorCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _nombresCtrl = TextEditingController();
  final _apellidosCtrl = TextEditingController();
  String? _academiaNombre;
  String? _error;
  bool _enviado = false;
  bool _cargando = false;

  @override
  void dispose() {
    _codigoCtrl.dispose();
    _tutorCtrl.dispose();
    _whatsappCtrl.dispose();
    _nombresCtrl.dispose();
    _apellidosCtrl.dispose();
    super.dispose();
  }

  Future<void> _validarQr() async {
    final codigo = _codigoCtrl.text.trim();
    if (codigo.isEmpty) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    final client = HttpClient();
    try {
      final uri = Uri.parse(
        '${ConfigBackendDoyang.servidorFijoPorDefecto}/api/v1/publico/inscripcion?codigo=${Uri.encodeQueryComponent(codigo)}',
      );
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 15));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        throw Exception(json['error'] ?? 'QR inválido');
      }
      if (!mounted) return;
      setState(() {
        _academiaNombre = (json['academia'] as Map<String, dynamic>)['nombre'] as String?;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.toString();
      });
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _enviar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final client = HttpClient();
    try {
      final uri = Uri.parse(
        '${ConfigBackendDoyang.servidorFijoPorDefecto}/api/v1/publico/inscripcion',
      );
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 15));
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode(<String, dynamic>{
          'codigo': _codigoCtrl.text.trim(),
          'nombreTutor': _tutorCtrl.text.trim(),
          'whatsappTutor': _whatsappCtrl.text.trim(),
          'nombresAlumno': _nombresCtrl.text.trim(),
          'apellidosAlumno': _apellidosCtrl.text.trim(),
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        throw Exception(json['error'] ?? 'No se pudo enviar');
      }
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _enviado = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.toString();
      });
    } finally {
      client.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_academiaNombre == null ? 'Inscribir con QR' : 'Inscripción · $_academiaNombre'),
      content: SingleChildScrollView(
        child: _enviado
            ? const Text(
                '¡Listo! Tu inscripción quedó pendiente de aprobar en la academia. En cuanto la aprueben podrás entrar con tu WhatsApp.',
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_academiaNombre == null) ...<Widget>[
                    TextField(
                      controller: _codigoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Código QR de la academia (ej. INS-...)',
                      ),
                    ),
                  ] else ...<Widget>[
                    TextField(
                      controller: _tutorCtrl,
                      decoration: const InputDecoration(labelText: 'Nombre del tutor'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _whatsappCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'WhatsApp (10 dígitos)'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nombresCtrl,
                      decoration: const InputDecoration(labelText: 'Nombre(s) del alumno'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _apellidosCtrl,
                      decoration: const InputDecoration(labelText: 'Apellidos del alumno'),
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
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        if (!_enviado)
          FilledButton(
            onPressed: _cargando
                ? null
                : (_academiaNombre == null ? _validarQr : _enviar),
            child: Text(
              _cargando
                  ? 'Procesando...'
                  : (_academiaNombre == null ? 'Continuar' : 'Enviar solicitud'),
            ),
          ),
      ],
    );
  }
}
