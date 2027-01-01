import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/generador_pdf_diploma.dart';
import '../servicios/pdf_comun.dart';
import '../theme/tema_doyang.dart';
import 'resumen_examen_compartir.dart';
import 'visor_formato_examen.dart';

/// Diplomas de quienes subieron de grado; con [inscripcion], solo el suyo.
Future<void> _descargarDiplomas(
  BuildContext context,
  MotorDoyang motor,
  ConvocatoriaExamen convocatoria, {
  InscripcionExamen? inscripcion,
}) {
  final diplomas =
      diplomasDeExamen(motor, convocatoria, inscripcionId: inscripcion?.id);
  final deQuien = inscripcion == null ? convocatoria.titulo : diplomas.first.alumno;
  return entregarArchivo(
    context,
    nombre: 'Diploma-${nombreDeArchivo(deQuien)}.pdf',
    generar: () => generarPdfDiplomas(
      academia: motor.academia,
      examen: convocatoria,
      diplomas: diplomas,
    ),
  );
}

/// Historial de todos los exámenes de la academia (Tatami › Exámenes).
///
/// Del más reciente al más antiguo. Al abrir uno se ve su resumen, que se
/// puede volver a compartir, y la lista de alumnos con su formato de examen.
class HistorialExamenesDoyang extends StatelessWidget {
  final MotorDoyang motor;

  const HistorialExamenesDoyang({super.key, required this.motor});

  @override
  Widget build(BuildContext context) {
    final examenes = List<ConvocatoriaExamen>.from(motor.convocatoriasExamen)
      ..sort((a, b) => b.fechaIso.compareTo(a.fechaIso));
    if (examenes.isEmpty) {
      return Text(
        'Todavía no hay exámenes. Crea el primero con "Nuevo examen".',
        style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final c in examenes) _FilaExamen(motor: motor, convocatoria: c),
      ],
    );
  }
}

class _FilaExamen extends StatelessWidget {
  final MotorDoyang motor;
  final ConvocatoriaExamen convocatoria;

  const _FilaExamen({required this.motor, required this.convocatoria});

  @override
  Widget build(BuildContext context) {
    final inscs = motor.inscripcionesExamen
        .where((i) => i.convocatoriaId == convocatoria.id)
        .toList();
    final aprobados = inscs
        .where((i) => i.evaluacionOpcional?.aprobadoPara(convocatoria.rubrosActivos) ?? false)
        .length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: ColoresDoyang.superficieTatami,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: ColoresDoyang.bordePiedra),
        ),
        child: InkWell(
          key: Key('historial-examen-${convocatoria.id}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PantallaDetalleExamen(motor: motor, convocatoria: convocatoria),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(convocatoria.titulo, style: TipografiaDoyang.etiqueta()),
                        const SizedBox(height: 2),
                        Text(
                          '${fechaLegible(convocatoria.fechaIso)} · ${inscs.length} '
                          '${inscs.length == 1 ? 'alumno' : 'alumnos'} · $aprobados '
                          '${aprobados == 1 ? 'aprobado' : 'aprobados'}',
                          style: TipografiaDoyang.metadato(),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: ColoresDoyang.tintaGrafito),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un examen del historial: resumen para compartir y alumnos que lo presentaron.
class PantallaDetalleExamen extends StatelessWidget {
  final MotorDoyang motor;
  final ConvocatoriaExamen convocatoria;

  const PantallaDetalleExamen({super.key, required this.motor, required this.convocatoria});

  @override
  Widget build(BuildContext context) {
    final inscs = motor.inscripcionesExamen
        .where(
          (i) =>
              i.convocatoriaId == convocatoria.id &&
              !motor.obtenerAlumnoPorId(i.alumnoId).bloqueadoArco,
        )
        .toList()
      ..sort((a, b) => (a.numeroOpcional ?? 9999).compareTo(b.numeroOpcional ?? 9999));
    final conDiploma = inscs.where(motor.yaSubioConExamen).length;
    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      appBar: AppBar(title: Text(convocatoria.titulo)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ResumenExamenCompartible(
                  academia: motor.academia,
                  convocatoria: convocatoria,
                  resumen: motor.resumenDeExamen(convocatoria.id),
                ),
                const SizedBox(height: 18),
                Text('Alumnos', style: TipografiaDoyang.subtituloSeccion()),
                const SizedBox(height: 8),
                if (conDiploma > 0) ...<Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const Key('btn-diplomas-todos'),
                      onPressed: () => _descargarDiplomas(context, motor, convocatoria),
                      icon: const Icon(Icons.workspace_premium_outlined, size: 20),
                      label: Text(
                        conDiploma == 1 ? 'Diploma (1)' : 'Diplomas ($conDiploma)',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (inscs.isEmpty)
                  Text(
                    'Nadie se inscribió a este examen.',
                    style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
                  ),
                for (final i in inscs) FilaExamenDeAlumno(motor: motor, convocatoria: convocatoria, inscripcion: i),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Un alumno en un examen: grado, promedio y botón para ver su formato
/// (calificaciones, comentarios y firma).
class FilaExamenDeAlumno extends StatelessWidget {
  final MotorDoyang motor;
  final ConvocatoriaExamen convocatoria;
  final InscripcionExamen inscripcion;

  /// En la ficha del alumno se muestra el examen en vez del nombre.
  final bool mostrarExamen;

  const FilaExamenDeAlumno({
    super.key,
    required this.motor,
    required this.convocatoria,
    required this.inscripcion,
    this.mostrarExamen = false,
  });

  @override
  Widget build(BuildContext context) {
    final alumno = motor.obtenerAlumnoPorId(inscripcion.alumnoId);
    final gActual = motor.obtenerGradoPorId(inscripcion.gradoActualId);
    final gAspirado = motor.obtenerGradoPorId(inscripcion.gradoAspiradoId);
    final eval = inscripcion.evaluacionOpcional;
    final promedio = eval?.promedioPara(convocatoria.rubrosActivos);
    final aprobado = eval?.aprobadoPara(convocatoria.rubrosActivos) ?? false;
    final falto = inscripcion.presenteOpcional == false;
    final estadoTexto = falto
        ? 'Faltó'
        : eval == null
            ? 'Sin calificar'
            : '${promedio?.toStringAsFixed(1) ?? '-'} · ${aprobado ? 'Aprobado' : 'No aprobado'}';
    final colorEstado = falto || eval == null
        ? ColoresDoyang.tintaGrafito
        : aprobado
            ? ColoresDoyang.jadeAprobado
            : ColoresDoyang.ambarTatami;
    final titulo = mostrarExamen
        ? '${convocatoria.titulo} · ${fechaLegible(convocatoria.fechaIso)}'
        : '${inscripcion.numeroOpcional != null ? '${inscripcion.numeroOpcional}. ' : ''}'
            '${alumno.nombre} ${alumno.apellidos}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: ColoresDoyang.superficieTatami,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(titulo, style: TipografiaDoyang.etiqueta()),
                  Text(
                    '${gActual.nombre} → ${gAspirado.nombre}',
                    style: TipografiaDoyang.metadato(),
                  ),
                  Text(estadoTexto, style: TipografiaDoyang.metadato(color: colorEstado, peso: FontWeight.w700)),
                ],
              ),
            ),
            if (motor.yaSubioConExamen(inscripcion))
              IconButton(
                key: Key('btn-diploma-${inscripcion.id}'),
                tooltip: 'Diploma',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                color: ColoresDoyang.azulChung,
                onPressed: () => _descargarDiplomas(
                  context,
                  motor,
                  convocatoria,
                  inscripcion: inscripcion,
                ),
                icon: const Icon(Icons.workspace_premium_outlined),
              ),
            if (eval != null)
              TextButton.icon(
                key: Key('ver-formato-${inscripcion.id}'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => mostrarVisorFormatoExamen(
                  context,
                  academia: motor.academia,
                  convocatoria: convocatoria,
                  inscripcion: inscripcion,
                  alumno: alumno,
                  gradoActual: gActual,
                  gradoAspirado: gAspirado,
                  grupoNombre: alumno.horarioGrupo,
                ),
                icon: const Icon(Icons.description_outlined, size: 18),
                label: const Text('Formato'),
              ),
          ],
        ),
      ),
    );
  }
}
