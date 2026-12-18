import 'academia.dart';
import 'examenes.dart';
import 'familia_alumnos.dart';

/// Alumnos que el sinodal califica de un solo vistazo en la Galaxy Tab.
const int alumnosPorFilaExamen = 5;

/// Ordena a los inscritos como se forman el día del examen: primero por cinta
/// (de la más baja a la más alta) y luego por edad (del más chico al más grande).
/// Si un alumno o grado no se encuentra, queda al final en su orden original.
List<InscripcionExamen> ordenarParaDiaExamen(
  List<InscripcionExamen> inscripciones, {
  required List<Alumno> alumnos,
  required List<GradoCinta> grados,
}) {
  final alumnoPorId = <String, Alumno>{for (final a in alumnos) a.id: a};
  final ordenGrado = <String, int>{for (final g in grados) g.id: g.orden};
  final posicionOriginal = <String, int>{
    for (var i = 0; i < inscripciones.length; i++) inscripciones[i].id: i,
  };

  final ordenadas = List<InscripcionExamen>.from(inscripciones);
  ordenadas.sort((a, b) {
    final gradoA = ordenGrado[a.gradoActualId] ?? 1 << 30;
    final gradoB = ordenGrado[b.gradoActualId] ?? 1 << 30;
    if (gradoA != gradoB) return gradoA.compareTo(gradoB);
    // Más chico primero = fecha de nacimiento más reciente primero.
    final nacA = alumnoPorId[a.alumnoId]?.fechaNacimientoIso ?? '';
    final nacB = alumnoPorId[b.alumnoId]?.fechaNacimientoIso ?? '';
    if (nacA != nacB) return nacB.compareTo(nacA);
    return posicionOriginal[a.id]!.compareTo(posicionOriginal[b.id]!);
  });
  return ordenadas;
}

/// Da número a los alumnos de un bloque en el orden recibido:
/// bloque 1 → 101, 102…; bloque 2 → 201, 202…
/// Devuelve un mapa `inscripcionId → número`.
Map<String, int> numerarBloqueExamen(int bloque, List<String> inscripcionIdsEnOrden) {
  if (bloque < 1 || bloque > 9) {
    throw ArgumentError.value(bloque, 'bloque', 'El bloque debe ser del 1 al 9.');
  }
  if (inscripcionIdsEnOrden.length > 99) {
    throw ArgumentError(
      'Un bloque admite hasta 99 alumnos; divide el grupo en más bloques.',
    );
  }
  if (inscripcionIdsEnOrden.toSet().length != inscripcionIdsEnOrden.length) {
    throw ArgumentError('Un alumno aparece dos veces en el mismo bloque.');
  }
  return <String, int>{
    for (var i = 0; i < inscripcionIdsEnOrden.length; i++)
      inscripcionIdsEnOrden[i]: bloque * 100 + i + 1,
  };
}

/// Filas de un bloque para calificar por fila, en orden de número: de 5 en la
/// tablet, de menos ([porFila]) en pantallas angostas.
/// Los que faltaron se saltan, así la fila siempre tiene alumnos presentes.
List<List<InscripcionExamen>> filasDeBloqueExamen(
  List<InscripcionExamen> inscripcionesDeLaConvocatoria,
  int bloque, {
  int porFila = alumnosPorFilaExamen,
}) {
  final delBloque = inscripcionesDeLaConvocatoria
      .where((i) => i.bloqueOpcional == bloque && !i.falto)
      .toList()
    ..sort((a, b) => (a.numeroOpcional ?? 1 << 30).compareTo(b.numeroOpcional ?? 1 << 30));
  final filas = <List<InscripcionExamen>>[];
  for (var i = 0; i < delBloque.length; i += porFila) {
    final fin = i + porFila > delBloque.length
        ? delBloque.length
        : i + porFila;
    filas.add(List<InscripcionExamen>.unmodifiable(delBloque.sublist(i, fin)));
  }
  return filas;
}

/// La fila ya tiene calificada esa sección en todos sus alumnos.
bool filaCalificadaEnSeccion(List<InscripcionExamen> fila, SeccionExamen seccion) {
  return fila.every(
    (i) => i.evaluacionOpcional?.calificaciones.containsKey(seccion) ?? false,
  );
}

/// Un alumno que se quedaría sin resultado si el bloque se firma ahora.
class FaltanteDeFirma {
  final InscripcionExamen inscripcion;
  final List<SeccionExamen> seccionesFaltantes;

  const FaltanteDeFirma(this.inscripcion, this.seccionesFaltantes);
}

/// Presentes del bloque que todavía no tienen resultado, y qué les falta.
/// Se revisa antes de firmar, tanto en la tablet como en la computadora.
List<FaltanteDeFirma> faltantesParaFirmar(
  List<InscripcionExamen> inscripcionesDeLaConvocatoria,
  int bloque, {
  List<SeccionExamen> rubrosActivos = SeccionExamen.values,
}) {
  return filasDeBloqueExamen(inscripcionesDeLaConvocatoria, bloque)
      .expand((fila) => fila)
      .where((i) =>
          !(i.evaluacionOpcional?.tieneResultadoPara(rubrosActivos) ?? false))
      .map((i) => FaltanteDeFirma(
            i,
            i.evaluacionOpcional?.seccionesFaltantesPara(rubrosActivos) ??
                rubrosActivos,
          ))
      .toList();
}

/// Resumen de lo que pasó al firmar un bloque.
class ResultadoFirmaBloque {
  final int bloque;
  final List<String> promovidos;
  final List<String> noAprobados;

  /// Aprobaron pero el derecho a examen tiene saldo: se promueven al pagar.
  final List<String> pendientesDePago;

  /// Presentes sin resultado: quedan sin promover.
  final List<String> sinCalificar;
  final List<String> ausentes;

  /// Aprobaron pero no suben: ya habían subido de grado con este examen o se
  /// dieron de baja antes de la firma.
  final List<String> sinCambioDeGrado;

  ResultadoFirmaBloque({
    required this.bloque,
    required List<String> promovidos,
    required List<String> noAprobados,
    required List<String> pendientesDePago,
    required List<String> sinCalificar,
    required List<String> ausentes,
    List<String> sinCambioDeGrado = const <String>[],
  })  : promovidos = List<String>.unmodifiable(promovidos),
        noAprobados = List<String>.unmodifiable(noAprobados),
        pendientesDePago = List<String>.unmodifiable(pendientesDePago),
        sinCalificar = List<String>.unmodifiable(sinCalificar),
        ausentes = List<String>.unmodifiable(ausentes),
        sinCambioDeGrado = List<String>.unmodifiable(sinCambioDeGrado);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'bloque': bloque,
        'promovidos': promovidos,
        'noAprobados': noAprobados,
        'pendientesDePago': pendientesDePago,
        'sinCalificar': sinCalificar,
        'ausentes': ausentes,
        'sinCambioDeGrado': sinCambioDeGrado,
      };
}
