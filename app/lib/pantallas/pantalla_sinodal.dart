import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../estado/controlador_doyang.dart';
import '../estado/controlador_sinodal.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';
import '../widgets/calificar_por_fila.dart';
import '../widgets/dialogos_examen.dart';
import '../widgets/encabezado_movil_doyang.dart';
import 'vista_instructor_android.dart';

/// Lo que ve la tablet del sinodal: escanear su QR o, ya dentro, su examen.
class PantallaSinodal extends ConsumerWidget {
  const PantallaSinodal({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorSinodalProvider);
    return PopScope(
      // El botón Atrás regresa al inicio de la app; no la cierra.
      canPop: false,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) ref.read(controladorSinodalProvider.notifier).cerrar();
      },
      child: estado.examen == null
          ? const PantallaEntrarSinodal()
          : const PantallaExamenSinodal(),
    );
  }
}

// ── 1. Escanear el QR ─────────────────────────────────────────────────────

class PantallaEntrarSinodal extends ConsumerStatefulWidget {
  /// Las pruebas no tienen cámara: se apaga y queda solo pegar el enlace.
  final bool usarCamara;

  const PantallaEntrarSinodal({super.key, this.usarCamara = true});

  @override
  ConsumerState<PantallaEntrarSinodal> createState() =>
      _PantallaEntrarSinodalState();
}

class _PantallaEntrarSinodalState extends ConsumerState<PantallaEntrarSinodal> {
  MobileScannerController? _camara;
  final _enlace = TextEditingController();
  bool _leyendo = false;
  bool _evaluarAqui = false;

  bool get _soportaCamara =>
      widget.usarCamara &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void dispose() {
    _camara?.dispose();
    _enlace.dispose();
    super.dispose();
  }

  /// La cámara ya no se abre sola: se prende hasta tocar "Escanear QR".
  void _abrirCamara() {
    if (_camara != null) return;
    setState(() {
      _camara = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
      );
    });
  }

  void _cerrarCamara() {
    final camara = _camara;
    if (camara == null) return;
    setState(() => _camara = null);
    camara.dispose();
  }

  Future<void> _probar(String texto) async {
    if (_leyendo || texto.trim().isEmpty) return;
    setState(() => _leyendo = true);
    final ok =
        await ref.read(controladorSinodalProvider.notifier).entrarCon(texto.trim());
    if (!mounted) return;
    setState(() => _leyendo = false);
    if (ok) _cerrarCamara();
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorSinodalProvider);
    final ctrl = ref.read(controladorSinodalProvider.notifier);
    final doyang = ref.watch(controladorDoyangProvider);
    final camara = _camara;
    // Evaluar sin QR es solo para el dueño (o el aparato sin sesión de otro rol).
    final puedeEvaluarAqui =
        doyang.rolDeSesion == null || doyang.rolDeSesion == RolUsuario.dueno;
    final hayExamenes = doyang.motor.convocatoriasExamen.isNotEmpty;

    final esMovilSinodal = MediaQuery.sizeOf(context).width < 600;
    final acad = doyang.motor.academia;

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      // En tablet y PC ya está la barra de la app arriba: no se pone otra.
      appBar: esMovilSinodal
          ? AppBar(
              toolbarHeight: 72,
              backgroundColor: ColoresDoyang.tintaCinturonNegro,
              foregroundColor: Colors.white,
              automaticallyImplyLeading: false,
              titleSpacing: 12,
              title: EncabezadoComunMovilDoyang(
                nombreAcademia: acad.nombre,
                logoBase64Opcional: acad.logoBase64Opcional,
                etiquetaSesion: 'Sinodal',
                sincronizadoOk: true,
                mostrarQr: false,
                mostrarAjustes: false,
                regresarKey: const Key('sinodal-regresar'),
                alRegresar: _evaluarAqui
                    ? () => setState(() => _evaluarAqui = false)
                    : ctrl.cerrar,
              ),
            )
          : null,
      body: SafeArea(
        child: _evaluarAqui
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
                    child: Row(
                      children: <Widget>[
                        TextButton.icon(
                          key: const Key('sinodal-volver-opciones'),
                          onPressed: () => setState(() => _evaluarAqui = false),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: const Text('Sinodal'),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Evaluar en este aparato',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TipografiaDoyang.subtituloSeccion(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Expanded(
                    child: VistaInstructorAndroid(soloEvaluacion: true),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.all(DimensionesDoyang.espacioXl),
                children: <Widget>[
                  Text('Sinodal', style: TipografiaDoyang.tituloSeccion()),
                  const SizedBox(height: DimensionesDoyang.espacioSm),
                  Text(
                    'Califica el examen en este aparato o entra con el QR que da recepción.',
                    style: TipografiaDoyang.cuerpo(color: ColoresDoyang.tintaGrafito),
                  ),
                  const SizedBox(height: DimensionesDoyang.espacioLg),
                  if (puedeEvaluarAqui) ...<Widget>[
                    _TarjetaOpcionSinodal(
                      icono: Icons.fact_check_outlined,
                      titulo: 'Evaluar en este aparato',
                      texto: hayExamenes
                          ? 'Elige el examen de hoy y el bloque, y califica con el Tablero '
                              'o Por fila. Lo calificado se guarda en esta academia.'
                          : 'Todavía no hay exámenes. Créalo en Recepción › Exámenes.',
                      boton: FilledButton.icon(
                        key: const Key('sinodal-evaluar-aqui'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          backgroundColor: ColoresDoyang.tintaCinturonNegro,
                        ),
                        onPressed: hayExamenes
                            ? () {
                                _cerrarCamara();
                                setState(() => _evaluarAqui = true);
                              }
                            : null,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Iniciar evaluación'),
                      ),
                    ),
                    const SizedBox(height: DimensionesDoyang.espacioMd),
                  ],
                  _TarjetaOpcionSinodal(
                    icono: Icons.qr_code_scanner_rounded,
                    titulo: 'Entrar con el QR del sinodal',
                    texto: 'En recepción: Exámenes, y toca "QR del sinodal". '
                        'El QR solo sirve el día del examen y para un solo aparato.',
                    boton: _soportaCamara
                        ? (camara == null
                            ? OutlinedButton.icon(
                                key: const Key('sinodal-escanear'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                ),
                                onPressed: _abrirCamara,
                                icon: const Icon(Icons.qr_code_scanner_rounded),
                                label: const Text('Escanear QR'),
                              )
                            : OutlinedButton.icon(
                                key: const Key('sinodal-cerrar-camara'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                ),
                                onPressed: _cerrarCamara,
                                icon: const Icon(Icons.close_rounded),
                                label: const Text('Cerrar cámara'),
                              ))
                        : null,
                  ),
                  if (camara != null) ...<Widget>[
                    const SizedBox(height: DimensionesDoyang.espacioMd),
                    ClipRRect(
                      borderRadius: const BorderRadius.all(
                        Radius.circular(DimensionesDoyang.radioContenedor),
                      ),
                      child: SizedBox(
                        height: 320,
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            MobileScanner(
                              key: const Key('sinodal-camara'),
                              controller: camara,
                              onDetect: (captura) {
                                for (final codigo in captura.barcodes) {
                                  final texto = codigo.rawValue;
                                  if (texto != null && texto.isNotEmpty) {
                                    _probar(texto);
                                    return;
                                  }
                                }
                              },
                              errorBuilder: (context, error) => _AvisoCamara(
                                texto: error.errorCode ==
                                        MobileScannerErrorCode.permissionDenied
                                    ? 'Mi Doyang no tiene permiso de usar la cámara. '
                                        'Actívalo en Ajustes del aparato, o pega el enlace abajo.'
                                    : 'No se pudo abrir la cámara. Pega el enlace abajo.',
                              ),
                            ),
                            if (estado.cargando || _leyendo)
                              const ColoredBox(
                                color: ColoresDoyang.sombraElevada,
                                child: Center(child: CircularProgressIndicator()),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (estado.error != null) ...<Widget>[
                    const SizedBox(height: DimensionesDoyang.espacioMd),
                    _Mensaje(texto: estado.error!, esError: true),
                  ] else if (estado.aviso != null) ...<Widget>[
                    const SizedBox(height: DimensionesDoyang.espacioMd),
                    _Mensaje(texto: estado.aviso!),
                  ],
                  const SizedBox(height: DimensionesDoyang.espacioXl),
                  Text(
                    '¿No abre la cámara? Pega el enlace del QR',
                    style: TipografiaDoyang.subtituloSeccion(),
                  ),
                  const SizedBox(height: DimensionesDoyang.espacioSm),
                  TextField(
                    key: const Key('sinodal-enlace'),
                    controller: _enlace,
                    // El autocorrector cambia letras del enlace y deja de servir.
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      hintText: 'midoyang://entrar?servidor=...',
                    ),
                    onSubmitted: _probar,
                  ),
                  const SizedBox(height: DimensionesDoyang.espacioSm),
                  FilledButton(
                    key: const Key('sinodal-entrar'),
                    onPressed: estado.cargando ? null : () => _probar(_enlace.text),
                    child: const Text('Entrar al examen'),
                  ),
                ],
              ),
      ),
    );
  }
}

class _TarjetaOpcionSinodal extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String texto;
  final Widget? boton;

  const _TarjetaOpcionSinodal({
    required this.icono,
    required this.titulo,
    required this.texto,
    this.boton,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(DimensionesDoyang.espacioLg),
        decoration: BoxDecoration(
          color: ColoresDoyang.superficieTatami,
          borderRadius: const BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioContenedor),
          ),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icono, color: ColoresDoyang.tintaCinturonNegro),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(titulo, style: TipografiaDoyang.subtituloSeccion()),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(texto, style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito)),
            if (boton != null) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioMd),
              boton!,
            ],
          ],
        ),
      );
}

class _AvisoCamara extends StatelessWidget {
  final String texto;

  const _AvisoCamara({required this.texto});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: ColoresDoyang.superficieAlterna,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(DimensionesDoyang.espacioXl),
            child: Text(
              texto,
              textAlign: TextAlign.center,
              style: TipografiaDoyang.cuerpo(),
            ),
          ),
        ),
      );
}

class _Mensaje extends StatelessWidget {
  final String texto;
  final bool esError;

  const _Mensaje({required this.texto, this.esError = false});

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(DimensionesDoyang.espacioMd),
          decoration: BoxDecoration(
            color: esError ? ColoresDoyang.fondoHongSuave : ColoresDoyang.fondoJadeSuave,
            borderRadius: const BorderRadius.all(
              Radius.circular(DimensionesDoyang.radioContenedor),
            ),
          ),
          child: Text(
            texto,
            style: TipografiaDoyang.celda(
              color: esError ? ColoresDoyang.selloHong : ColoresDoyang.jadeAprobado,
            ),
          ),
        ),
      );
}

/// Los avisos toman el lugar de los datos del examen, sin empujar las tarjetas:
/// si la pantalla se recorre mientras el sinodal toca, pone otra calificación.
class _RenglonDeAvisos extends StatelessWidget {
  final String sinAvisos;
  final String? aviso;
  final String? error;

  const _RenglonDeAvisos({required this.sinAvisos, this.aviso, this.error});

  @override
  Widget build(BuildContext context) {
    final mensaje = error ?? aviso;
    final esError = error != null;
    return Semantics(
      liveRegion: mensaje != null,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: DimensionesDoyang.espacioSm,
          vertical: DimensionesDoyang.espacioXs,
        ),
        decoration: mensaje == null
            ? null
            : BoxDecoration(
                color: esError
                    ? ColoresDoyang.fondoHongSuave
                    : ColoresDoyang.fondoJadeSuave,
                borderRadius: const BorderRadius.all(
                  Radius.circular(DimensionesDoyang.radioBoton),
                ),
              ),
        child: Text(
          mensaje ?? sinAvisos,
          style: mensaje == null
              ? TipografiaDoyang.metadato()
              : TipografiaDoyang.metadato(
                  color: esError
                      ? ColoresDoyang.selloHong
                      : ColoresDoyang.jadeAprobado,
                  peso: FontWeight.w700,
                ),
        ),
      ),
    );
  }
}

// ── 2. Calificar ───────────────────────────────────────────────────────────

class PantallaExamenSinodal extends ConsumerStatefulWidget {
  const PantallaExamenSinodal({super.key});

  @override
  ConsumerState<PantallaExamenSinodal> createState() =>
      _PantallaExamenSinodalState();
}

class _PantallaExamenSinodalState extends ConsumerState<PantallaExamenSinodal> {
  int? _bloque;

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorSinodalProvider);
    final ctrl = ref.read(controladorSinodalProvider.notifier);
    final examen = estado.examen!;
    final convocatoria = examen.convocatoria;
    final bloques = examen.bloquesConAlumnos;
    final bloqueElegido = bloques.contains(_bloque)
        ? _bloque!
        : (bloques.isEmpty ? 1 : bloques.first);
    final datosBloque = convocatoria.bloque(bloqueElegido);
    final pendientes = estado.pendientes;
    final faltantes = examen.faltantesDelBloque(bloqueElegido);

    final esTabletHorizontal = MediaQuery.sizeOf(context).width >= 960;
    final esMovilSinodal = MediaQuery.sizeOf(context).width < 600;
    final acad = esTabletHorizontal
        ? ref.watch(controladorDoyangProvider).motor.academia
        : null;
    final logoB64 = acad?.logoBase64Opcional;
    final grupoExamenNombre = datosBloque != null && datosBloque.horaInicio.isNotEmpty
        ? '${datosBloque.horaInicio}–${datosBloque.horaFin}'
        : null;

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      // Solo se escribe dentro de diálogos: el teclado no debe aplastar la hoja.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        toolbarHeight: esTabletHorizontal ? 64 : (esMovilSinodal ? 72 : kToolbarHeight),
        backgroundColor: ColoresDoyang.tintaCinturonNegro,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        titleSpacing: esMovilSinodal ? 12 : null,
        leading: esMovilSinodal
            ? null
            : IconButton(
                tooltip: 'Regresar al inicio (el examen se queda guardado)',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: ctrl.cerrar,
              ),
        title: esMovilSinodal
            ? EncabezadoComunMovilDoyang(
                nombreAcademia: examen.academiaNombre.isNotEmpty
                    ? examen.academiaNombre
                    : 'Mi Doyang',
                logoBase64Opcional: logoB64,
                etiquetaSesion: 'Sesión de Sinodal',
                sincronizadoOk: true,
                mostrarQr: false,
                mostrarAjustes: false,
                alRegresar: ctrl.cerrar,
              )
            : esTabletHorizontal
            ? Row(
                children: <Widget>[
                  if (logoB64 != null && logoB64.isNotEmpty)
                    Builder(
                      builder: (_) {
                        try {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              base64Decode(logoB64),
                              width: 40,
                              height: 40,
                              fit: BoxFit.cover,
                            ),
                          );
                        } catch (_) {
                          return const SizedBox.shrink();
                        }
                      },
                    ),
                  if (logoB64 != null && logoB64.isNotEmpty)
                    const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          examen.academiaNombre.isNotEmpty
                              ? examen.academiaNombre
                              : (acad?.nombre ?? 'Mi Doyang'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.etiqueta(color: Colors.white),
                        ),
                        Text(
                          '${convocatoria.titulo} · ${fechaLegible(convocatoria.fechaIso)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.metadato(
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : Text(convocatoria.titulo, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          if (MediaQuery.sizeOf(context).width >= 960) ...<Widget>[
            if (bloques.isNotEmpty)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  grupoExamenNombre != null && grupoExamenNombre.isNotEmpty
                      ? 'Bloque $bloqueElegido de ${bloques.length} · $grupoExamenNombre'
                      : 'Bloque $bloqueElegido de ${bloques.length}',
                  style: TipografiaDoyang.metadato(color: Colors.white),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              // 3 · La marca Mi Doyang en chico a la derecha, siempre como imagen.
              child: const Center(child: LogoMiDoyangImagen(alto: 24)),
            ),
          ],
          if (MediaQuery.sizeOf(context).width >= 420)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: DimensionesDoyang.espacioSm),
              child: Center(
                child: Text(
                  key: const Key('sinodal-pendientes'),
                  pendientes == 0
                      ? 'Todo enviado'
                      : estado.enviando
                          ? 'Enviando…'
                          : '$pendientes por enviar',
                  style: TipografiaDoyang.metadato(
                    color: Colors.white,
                    peso: FontWeight.w600,
                  ),
                ),
              ),
            ),
          IconButton(
            key: const Key('sinodal-enviar'),
            tooltip: 'Enviar ahora a la computadora',
            icon: const Icon(Icons.cloud_upload_rounded),
            onPressed: estado.enviando ? null : () => ctrl.enviarPendientes(),
          ),
          IconButton(
            key: const Key('sinodal-terminar'),
            tooltip: 'Terminar en esta tablet',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => _terminar(ctrl),
          ),
        ],
      ),
      body: SafeArea(
        child: _HojaConEncabezado(
          encabezado: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _RenglonDeAvisos(
                sinAvisos:
                    '${convocatoria.titulo} · ${examen.academiaNombre} · Sinodal: ${examen.sesion.nombre}',
                aviso: estado.aviso,
                error: estado.error,
              ),
              if (examen.rechazados.isNotEmpty) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioSm),
                _AvisoRechazados(
                  cantidad: examen.rechazados.length,
                  alVer: () => _verRechazados(ctrl, examen),
                ),
              ],
              if (bloques.isNotEmpty && examen.alumnosSinBloque > 0) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioSm),
                Text(
                  examen.alumnosSinBloque == 1
                      ? '1 alumno sin bloque: pide en recepción que le asignen uno.'
                      : '${examen.alumnosSinBloque} alumnos sin bloque: pide en '
                          'recepción que les asignen uno.',
                  style: TipografiaDoyang.celda(color: ColoresDoyang.ambarTatami),
                ),
              ],
              const SizedBox(height: DimensionesDoyang.espacioSm),
              if (bloques.isEmpty)
                Text(
                  'Este examen todavía no tiene alumnos con bloque y número. '
                  'Cuando los acomoden en la computadora aparecen aquí solos.',
                  style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final n in bloques)
                      ChoiceChip(
                        key: Key('sinodal-bloque-$n'),
                        label: Text(_etiquetaBloque(convocatoria, n)),
                        selected: n == bloqueElegido,
                        onSelected: (_) => setState(() => _bloque = n),
                      ),
                  ],
                ),
              const SizedBox(height: DimensionesDoyang.espacioSm),
            ],
          ),
          hoja: bloques.isEmpty ? null : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
                Expanded(
                  child: CalificarPorFila(
                    key: ValueKey<int>(bloqueElegido),
                    convocatoria: convocatoria,
                    bloque: bloqueElegido,
                    inscripciones: examen.inscripciones,
                    datosDe: (insc) => (
                      nombre: examen.nombreDe(insc.alumnoId),
                      grado: examen.gradoDe(insc.gradoActualId),
                    ),
                    alCalificar: (insc, seccion, valor) =>
                        ctrl.calificar(insc.id, seccion, valor),
                    alComentar: (insc, seccion) =>
                        _pedirComentario(ctrl, examen, insc, seccion),
                  ),
                ),
                const SizedBox(height: DimensionesDoyang.espacioSm),
                if (datosBloque != null && !datosBloque.firmado)
                  BotonFirmarBloque(
                    bloque: bloqueElegido,
                    faltantes: faltantes.length,
                    presentes: examen.inscripciones
                        .where((i) =>
                            i.bloqueOpcional == bloqueElegido && !i.falto)
                        .length,
                    alFirmar: () =>
                        _confirmarFirma(ctrl, examen, bloqueElegido),
                  )
                else if (datosBloque != null)
                  Text(
                    'Bloque $bloqueElegido firmado por ${datosBloque.firmadoPorOpcional ?? ''}.',
                    style: TipografiaDoyang.celda(color: ColoresDoyang.jadeAprobado),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  String _etiquetaBloque(ConvocatoriaExamen convocatoria, int n) {
    final b = convocatoria.bloque(n);
    if (b == null) return 'Bloque $n';
    return 'Bloque $n · ${b.horaInicio} a ${b.horaFin}${b.firmado ? ' · firmado' : ''}';
  }

  Future<void> _pedirComentario(
    ControladorSinodal ctrl,
    ExamenSinodal examen,
    InscripcionExamen insc,
    SeccionExamen seccion,
  ) async {
    final texto = await pedirComentarioExamen(
      context,
      insc: insc,
      nombreAlumno: examen.nombreDe(insc.alumnoId),
      seccion: seccion,
    );
    if (texto != null) ctrl.comentar(insc.id, texto, seccion: seccion);
  }

  Future<void> _confirmarFirma(
    ControladorSinodal ctrl,
    ExamenSinodal examen,
    int bloque,
  ) async {
    final firmante = await confirmarFirmaBloque(
      context,
      bloque: bloque,
      firmante: examen.sesion.nombre,
      puedeCambiarFirmante: false,
      faltantes: examen.faltantesDelBloque(bloque),
      nombreDe: examen.nombreDe,
    );
    if (firmante != null) ctrl.firmarBloque(bloque);
  }

  Future<void> _verRechazados(
    ControladorSinodal ctrl,
    ExamenSinodal examen,
  ) async {
    String deQuien(CambioOmitido c) {
      for (final i in examen.inscripciones) {
        if (i.id == c.entidadId) {
          return '${i.numeroOpcional ?? ''} · ${examen.nombreDe(i.alumnoId)}';
        }
      }
      return c.tipoOperacion == 'FIRMAR_BLOQUE_EXAMEN' ? 'Firma de bloque' : 'Examen';
    }

    final leidos = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Cambios que no entraron'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final c in examen.rechazados)
              Padding(
                padding: const EdgeInsets.only(bottom: DimensionesDoyang.espacioSm),
                child: Text(
                  '${deQuien(c)}: ${c.motivo}',
                  style: TipografiaDoyang.cuerpo(),
                ),
              ),
            Text(
              'Revísalo con recepción antes de seguir.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            key: const Key('sinodal-avisos-leidos'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ya lo revisé'),
          ),
        ],
      ),
    );
    if (leidos == true) ctrl.marcarAvisosLeidos();
  }

  Future<void> _terminar(ControladorSinodal ctrl) async {
    // `true` = se aceptó perder lo que falta; sin valor = seguir calificando.
    final perder = await showDialog<bool>(
      context: context,
      // Se sigue enviando mientras el diálogo está abierto: los textos se
      // actualizan para no ofrecer perder algo que ya llegó.
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final pendientes = ref.watch(
            controladorSinodalProvider.select((s) => s.pendientes),
          );
          final sinLeer = ref.watch(
            controladorSinodalProvider.select((s) => s.sinLeer),
          );
          return AlertDialog(
            scrollable: true,
            title: const Text('Terminar en esta tablet'),
            content: Text(
              pendientes == 0 && sinLeer > 0
                  ? '${noEntraron(sinLeer)} a la computadora. Si terminas ahora, se '
                      'borra la lista. Regresa, toca "Ver cuáles" y revísalo con '
                      'recepción.'
                  : pendientes == 0
                  ? 'Todo ya está en la computadora. Se borra el examen de esta tablet.'
                  : '${faltanCambios(pendientes)} por llegar a la computadora. Si '
                      'terminas ahora, se ${pendientes == 1 ? 'pierde' : 'pierden'}. Mejor acércate al Wi-Fi y espera '
                      'a que diga "Todo enviado".'
                      '${sinLeer > 0 ? ' Además, ${noEntraron(sinLeer)}: toca "Ver cuáles" antes de terminar.' : ''}',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Seguir calificando'),
              ),
              if (pendientes == 0 && sinLeer == 0)
                FilledButton(
                  key: const Key('sinodal-confirmar-terminar'),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Terminar'),
                )
              else
                OutlinedButton(
                  key: const Key('sinodal-terminar-perdiendo'),
                  style: EstilosBotonDoyang.destructivo(),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(
                    pendientes == 0
                        ? 'Terminar sin revisar'
                        : 'Terminar y perder cambios',
                  ),
                ),
            ],
          );
        },
      ),
    );
    if (perder != null) await ctrl.terminar(perderPendientes: perder);
  }
}

class _AvisoRechazados extends StatelessWidget {
  final int cantidad;
  final VoidCallback alVer;

  const _AvisoRechazados({required this.cantidad, required this.alVer});

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('sinodal-rechazados'),
        padding: const EdgeInsets.symmetric(
          horizontal: DimensionesDoyang.espacioMd,
        ),
        decoration: const BoxDecoration(
          color: ColoresDoyang.fondoAmbarSuave,
          borderRadius: BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioBoton),
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                cantidad == 1
                    ? '1 cambio no entró en la computadora'
                    : '$cantidad cambios no entraron en la computadora',
                style: TipografiaDoyang.celda(
                  color: ColoresDoyang.ambarTatami,
                  peso: FontWeight.w700,
                ),
              ),
            ),
            TextButton(onPressed: alVer, child: const Text('Ver cuáles')),
          ],
        ),
      );
}

/// Llena la pantalla; si es muy baja (celular acostado) se desplaza
/// en vez de encimar las cosas.
class _HojaConEncabezado extends StatelessWidget {
  /// Avisos y bloques: miden lo que necesiten.
  final Widget encabezado;

  /// Las tarjetas: ocupan lo que sobra, sin bajar de [_minimo].
  final Widget? hoja;

  const _HojaConEncabezado({required this.encabezado, this.hoja});

  /// En pantallas angostas los botones ocupan más renglones; con letra grande
  /// todo crece. Con esto las tarjetas siempre conservan lugar para calificar,
  /// aunque arriba haya varios avisos.
  static double _minimo(BuildContext context, double ancho) =>
      (ancho < 840 ? 660 : 500) * MediaQuery.textScalerOf(context).scale(16) / 16;

  @override
  Widget build(BuildContext context) {
    const margen = DimensionesDoyang.espacioLg;
    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(margen, margen, margen, 0),
          sliver: SliverToBoxAdapter(child: encabezado),
        ),
        if (hoja != null)
          SliverLayoutBuilder(
            builder: (context, medidas) => SliverToBoxAdapter(
              child: Container(
                height: math.max(
                  _minimo(context, medidas.crossAxisExtent),
                  medidas.viewportMainAxisExtent - medidas.precedingScrollExtent,
                ),
                padding: const EdgeInsets.fromLTRB(margen, 0, margen, margen),
                child: hoja,
              ),
            ),
          ),
      ],
    );
  }
}
