import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../theme/tema_doyang.dart';

/// Comentario de una sección, con el teclado o escribiendo con el S Pen en el
/// campo (el teclado de Samsung convierte la letra a texto). `null` = cancelar.
Future<String?> pedirComentarioExamen(
  BuildContext context, {
  required InscripcionExamen insc,
  required String nombreAlumno,
  required SeccionExamen seccion,
}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _DialogoComentario(
        titulo: '${insc.numeroOpcional ?? ''} · $nombreAlumno',
        seccion: seccion,
        inicial: insc.evaluacionOpcional?.notasPorSeccion[seccion] ?? '',
      ),
    );

class _DialogoComentario extends StatefulWidget {
  final String titulo;
  final SeccionExamen seccion;
  final String inicial;

  const _DialogoComentario({
    required this.titulo,
    required this.seccion,
    required this.inicial,
  });

  @override
  State<_DialogoComentario> createState() => _DialogoComentarioState();
}

class _DialogoComentarioState extends State<_DialogoComentario> {
  // Vive con el diálogo: se libera cuando termina su animación de salida.
  late final _campo = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.titulo),
        content: TextField(
          key: const Key('examen-comentario'),
          controller: _campo,
          autofocus: true,
          maxLines: 4,
          minLines: 2,
          decoration: InputDecoration(
            labelText: 'Comentario de ${widget.seccion.descripcion}',
            hintText: 'Escribe con el teclado o con el S Pen',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('examen-comentario-guardar'),
            onPressed: () => Navigator.of(context).pop(_campo.text),
            child: const Text('Guardar comentario'),
          ),
        ],
      );
}

/// Confirma la firma de un bloque: dice a quién le falta calificación y qué.
/// Regresa el nombre de quien firma, o `null` si se canceló.
Future<String?> confirmarFirmaBloque(
  BuildContext context, {
  required int bloque,
  required String firmante,
  required bool puedeCambiarFirmante,
  required List<FaltanteDeFirma> faltantes,
  required String Function(String alumnoId) nombreDe,
}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _DialogoFirma(
        bloque: bloque,
        firmante: firmante,
        puedeCambiarFirmante: puedeCambiarFirmante,
        faltantes: faltantes,
        nombreDe: nombreDe,
      ),
    );

class _DialogoFirma extends StatefulWidget {
  final int bloque;
  final String firmante;
  final bool puedeCambiarFirmante;
  final List<FaltanteDeFirma> faltantes;
  final String Function(String alumnoId) nombreDe;

  const _DialogoFirma({
    required this.bloque,
    required this.firmante,
    required this.puedeCambiarFirmante,
    required this.faltantes,
    required this.nombreDe,
  });

  @override
  State<_DialogoFirma> createState() => _DialogoFirmaState();
}

class _DialogoFirmaState extends State<_DialogoFirma> {
  late final _nombre = TextEditingController(text: widget.firmante);
  bool _sinNombre = false;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _firmar() {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) {
      setState(() => _sinNombre = true);
      return;
    }
    Navigator.of(context).pop(nombre);
  }

  String _loQueFalta(FaltanteDeFirma f) {
    final alumno =
        '${f.inscripcion.numeroOpcional ?? ''} · ${widget.nombreDe(f.inscripcion.alumnoId)}';
    final faltan = f.seccionesFaltantes;
    return faltan.length == SeccionExamen.values.length
        ? '$alumno: no tiene ninguna calificación'
        : '$alumno: falta ${faltan.map((s) => s.descripcion).join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final faltantes = widget.faltantes;
    return AlertDialog(
      scrollable: true,
      title: Text('Firmar bloque ${widget.bloque}'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (faltantes.isNotEmpty) ...<Widget>[
              Container(
                key: const Key('firma-faltantes'),
                padding: const EdgeInsets.all(DimensionesDoyang.espacioMd),
                decoration: const BoxDecoration(
                  color: ColoresDoyang.fondoAmbarSuave,
                  borderRadius: BorderRadius.all(
                    Radius.circular(DimensionesDoyang.radioBoton),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      faltantes.length == 1
                          ? 'A 1 alumno le falta calificación y no subirá de grado:'
                          : 'A ${faltantes.length} alumnos les falta calificación y no '
                              'subirán de grado:',
                      style: TipografiaDoyang.celda(
                        color: ColoresDoyang.ambarTatami,
                        peso: FontWeight.w700,
                      ),
                    ),
                    for (final f in faltantes)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: DimensionesDoyang.espacioXs,
                        ),
                        child: Text(_loQueFalta(f), style: TipografiaDoyang.celda()),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: DimensionesDoyang.espacioMd),
            ],
            Text(
              'Al firmar, las calificaciones ya no cambian. Sube de grado quien '
              'aprobó y ya pagó su examen; quien deba, sube al pagar.',
              style: TipografiaDoyang.cuerpo(),
            ),
            const SizedBox(height: DimensionesDoyang.espacioMd),
            if (widget.puedeCambiarFirmante)
              TextField(
                key: const Key('firma-nombre'),
                controller: _nombre,
                decoration: InputDecoration(
                  labelText: 'Nombre de quien firma',
                  errorText: _sinNombre ? 'Escribe quién firma el bloque.' : null,
                ),
                onSubmitted: (_) => _firmar(),
              )
            else
              Text(
                'Firmas como ${widget.firmante}.',
                style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(faltantes.isEmpty ? 'Cancelar' : 'Seguir calificando'),
        ),
        FilledButton(
          key: const Key('sinodal-confirmar-firma'),
          style: EstilosBotonDoyang.confirmacionJade(),
          onPressed: _firmar,
          child: Text(faltantes.isEmpty ? 'Firmar bloque' : 'Firmar así'),
        ),
      ],
    );
  }
}

/// Botón para firmar. Solo llama la atención cuando el bloque ya está completo;
/// mientras falte algo queda discreto, para no firmar por accidente.
class BotonFirmarBloque extends StatelessWidget {
  final int bloque;
  final int faltantes;

  /// Presentes en el bloque. Sin nadie no hay nada que firmar.
  final int presentes;
  final VoidCallback alFirmar;

  const BotonFirmarBloque({
    super.key,
    required this.bloque,
    required this.faltantes,
    required this.presentes,
    required this.alFirmar,
  });

  @override
  Widget build(BuildContext context) => presentes == 0
      ? Text(
          'El bloque $bloque no tiene alumnos presentes que calificar.',
          style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
        )
      : faltantes == 0
      ? FilledButton.icon(
          key: const Key('sinodal-firmar'),
          style: EstilosBotonDoyang.confirmacionJade(),
          onPressed: alFirmar,
          icon: const Icon(Icons.draw_rounded),
          label: Text('Firmar bloque $bloque'),
        )
      : OutlinedButton.icon(
          key: const Key('sinodal-firmar'),
          onPressed: alFirmar,
          icon: const Icon(Icons.draw_rounded),
          label: Text(
            'Firmar bloque $bloque · falta calificar a $faltantes',
          ),
        );
}
