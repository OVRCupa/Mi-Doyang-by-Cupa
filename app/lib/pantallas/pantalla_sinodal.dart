import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../estado/controlador_sinodal.dart';
import '../theme/tema_doyang.dart';
import '../widgets/calificar_por_fila.dart';

/// Lo que ve la tablet del sinodal: escanear su QR o, ya dentro, su examen.
class PantallaSinodal extends ConsumerWidget {
  const PantallaSinodal({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorSinodalProvider);
    return estado.examen == null
        ? const PantallaEntrarSinodal()
        : const PantallaExamenSinodal();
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

  @override
  void initState() {
    super.initState();
    if (widget.usarCamara) {
      _camara = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
      );
    }
  }

  @override
  void dispose() {
    _camara?.dispose();
    _enlace.dispose();
    super.dispose();
  }

  Future<void> _probar(String texto) async {
    if (_leyendo || texto.trim().isEmpty) return;
    setState(() => _leyendo = true);
    final ok =
        await ref.read(controladorSinodalProvider.notifier).entrarCon(texto.trim());
    if (!mounted) return;
    setState(() => _leyendo = false);
    if (ok) await _camara?.stop();
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorSinodalProvider);
    final ctrl = ref.read(controladorSinodalProvider.notifier);
    final camara = _camara;

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      appBar: AppBar(
        title: const Text('Entrar como sinodal'),
        leading: IconButton(
          key: const Key('sinodal-regresar'),
          tooltip: 'Regresar al inicio',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: ctrl.cerrar,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(DimensionesDoyang.espacioXl),
          children: <Widget>[
            Text(
              'Escanea el QR del sinodal',
              style: TipografiaDoyang.tituloSeccion(),
            ),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Text(
              'En la computadora de recepción: Exámenes y Cintas, '
              'y toca "QR del sinodal". La tablet tiene que estar en el mismo Wi-Fi. '
              'El QR solo sirve el día del examen.',
              style: TipografiaDoyang.cuerpo(color: ColoresDoyang.tintaGrafito),
            ),
            const SizedBox(height: DimensionesDoyang.espacioLg),
            if (camara != null)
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
                                  'Actívalo en Ajustes de la tablet, o pega el enlace abajo.'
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
            if (estado.error != null) ...<Widget>[
              const SizedBox(height: DimensionesDoyang.espacioMd),
              _Mensaje(texto: estado.error!, esError: true),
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

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      appBar: AppBar(
        title: Text(convocatoria.titulo),
        leading: IconButton(
          tooltip: 'Regresar al inicio (el examen se queda guardado)',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: ctrl.cerrar,
        ),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: DimensionesDoyang.espacioSm),
            child: Center(
              child: Text(
                key: const Key('sinodal-pendientes'),
                estado.enviando
                    ? 'Enviando…'
                    : pendientes == 0
                        ? 'Todo enviado'
                        : '$pendientes por enviar',
                style: TipografiaDoyang.metadato(peso: FontWeight.w600),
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
            onPressed: () => _terminar(ctrl, pendientes),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(DimensionesDoyang.espacioLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '${examen.academiaNombre} · Sinodal: ${examen.sesion.nombre}',
                style: TipografiaDoyang.metadato(),
              ),
              if (estado.error != null) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioSm),
                _Mensaje(texto: estado.error!, esError: true),
              ] else if (estado.aviso != null) ...<Widget>[
                const SizedBox(height: DimensionesDoyang.espacioSm),
                _Mensaje(texto: estado.aviso!),
              ],
              const SizedBox(height: DimensionesDoyang.espacioSm),
              if (bloques.isEmpty)
                Text(
                  'Este examen todavía no tiene alumnos con bloque y número. '
                  'Acomódalos en la computadora y vuelve a escanear.',
                  style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
                )
              else ...<Widget>[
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
                        _pedirComentario(ctrl, insc, seccion),
                  ),
                ),
                const SizedBox(height: DimensionesDoyang.espacioSm),
                if (datosBloque != null && !datosBloque.firmado)
                  FilledButton.icon(
                    key: const Key('sinodal-firmar'),
                    style: EstilosBotonDoyang.confirmacionJade(),
                    onPressed: () => _confirmarFirma(ctrl, examen, bloqueElegido),
                    icon: const Icon(Icons.draw_rounded),
                    label: Text('Firmar bloque $bloqueElegido'),
                  )
                else if (datosBloque != null)
                  Text(
                    'Bloque $bloqueElegido firmado por ${datosBloque.firmadoPorOpcional ?? ''}.',
                    style: TipografiaDoyang.celda(color: ColoresDoyang.jadeAprobado),
                  ),
              ],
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

  /// Comentario con el teclado o escribiendo con el S Pen en el campo.
  Future<void> _pedirComentario(
    ControladorSinodal ctrl,
    InscripcionExamen insc,
    SeccionExamen seccion,
  ) async {
    final campo = TextEditingController(
      text: insc.evaluacionOpcional?.notasPorSeccion[seccion] ?? '',
    );
    final texto = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${insc.numeroOpcional ?? ''} · ${seccion.descripcion}'),
        content: TextField(
          controller: campo,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'Escribe con el teclado o con el S Pen',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(campo.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    campo.dispose();
    if (texto == null) return;
    final valor = insc.evaluacionOpcional?.calificaciones[seccion];
    if (valor == null) {
      ctrl.comentar(insc.id, texto);
    } else {
      ctrl.calificar(insc.id, seccion, valor, nota: texto);
    }
  }

  Future<void> _confirmarFirma(
    ControladorSinodal ctrl,
    ExamenSinodal examen,
    int bloque,
  ) async {
    final sinCalificar = examen.inscripciones
        .where((i) =>
            i.bloqueOpcional == bloque &&
            !i.falto &&
            i.evaluacionOpcional == null)
        .length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Firmar bloque $bloque'),
        content: Text(
          'Firmas como ${examen.sesion.nombre}. Al firmar, las calificaciones del '
          'bloque ya no cambian y la computadora sube de grado a quien aprobó '
          'y ya pagó su examen.'
          '${sinCalificar > 0 ? '\n\nOjo: $sinCalificar alumno(s) de este bloque no tienen calificación.' : ''}',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('sinodal-confirmar-firma'),
            style: EstilosBotonDoyang.confirmacionJade(),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Firmar'),
          ),
        ],
      ),
    );
    if (ok == true) ctrl.firmarBloque(bloque);
  }

  Future<void> _terminar(ControladorSinodal ctrl, int pendientes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminar en esta tablet'),
        content: Text(
          pendientes == 0
              ? 'Todo ya está en la computadora. Se borra el examen de esta tablet.'
              : 'Faltan $pendientes cambio(s) por llegar a la computadora. Si '
                  'terminas ahora, se pierden. Mejor toca "Enviar ahora" con Wi-Fi.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Seguir calificando'),
          ),
          if (pendientes == 0)
            FilledButton(
              key: const Key('sinodal-confirmar-terminar'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Terminar'),
            )
          else
            OutlinedButton(
              key: const Key('sinodal-terminar-perdiendo'),
              style: EstilosBotonDoyang.destructivo(),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Terminar y perder cambios'),
            ),
        ],
      ),
    );
    if (ok == true) await ctrl.terminar(perderPendientes: pendientes > 0);
  }
}
