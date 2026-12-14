import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';
import '../widgets/calificar_por_fila.dart';

/// Vista 3 · App Móvil Android — Instructor / Sabonim en Tatami (`docs/diseno.md` §6.4).
///
/// Rediseñada para operación con una sola mano de pie en el tatami (`360 dp`):
/// - **Modo 1 · Pase de lista rápido:** progreso de grupo en tiempo real,
///   filtro por horario, filas minimalistas con `BeltWidget(minimalista: true)`,
///   alertas médicas autorizadas y objetivos táctiles `>= 48 dp`.
/// - **Modo 2 · Día del examen:** calificación por fila (5 alumnos a la vez)
///   de las 5 secciones de la hoja, deslizando con el dedo para cambiar de
///   fila, sin exponer información financiera de la academia (`D-10`).
class VistaInstructorAndroid extends ConsumerStatefulWidget {
  const VistaInstructorAndroid({super.key});

  @override
  ConsumerState<VistaInstructorAndroid> createState() =>
      _VistaInstructorAndroidState();
}

class _VistaInstructorAndroidState
    extends ConsumerState<VistaInstructorAndroid> {
  static const _fechaHoyIso = '2026-11-23';

  int _submodoIndex = 0; // 0 = Pase de lista, 1 = Evaluar examen
  String _grupoSeleccionado = 'todos';
  int _bloqueExamen = 1;

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final primario = Theme.of(context).colorScheme.primary;
    final todosActivos = estado.motor.alumnosActivos;
    final gruposDisponibles = <String>{
      for (final a in todosActivos) a.horarioGrupo,
    }.toList();

    final terminoBusqueda = estado.filtroBusqueda.trim().toLowerCase();
    final alumnosFiltrados = todosActivos.where((a) {
      final coincideGrupo =
          _grupoSeleccionado == 'todos' || a.horarioGrupo == _grupoSeleccionado;
      final coincideTexto = terminoBusqueda.isEmpty ||
          a.nombreCompleto.toLowerCase().contains(terminoBusqueda) ||
          a.codigoQr.toLowerCase().contains(terminoBusqueda);
      return coincideGrupo && coincideTexto;
    }).toList();

    final presentesHoyIds = estado.motor.asistencias
        .where((a) => a.fechaDiaIso == _fechaHoyIso)
        .map((a) => a.alumnoId)
        .toSet();
    final progresoGrupo = todosActivos.isEmpty
        ? 0.0
        : (presentesHoyIds.length / todosActivos.length).clamp(0.0, 1.0);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Cabecera táctica de tatami + conmutador de modo (>= 48 dp)
          Container(
            decoration: BoxDecoration(
              color: ColoresDoyang.superficieTatami,
              borderRadius: const BorderRadius.all(
                Radius.circular(DimensionesDoyang.radioContenedor),
              ),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    Text(
                      'PASE DE LISTA EN TATAMI · $_fechaHoyIso',
                      style: TipografiaDoyang.tituloSeccion(),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: const BoxDecoration(
                        color: ColoresDoyang.fondoJadeSuave,
                        borderRadius: BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioPastilla),
                        ),
                      ),
                      child: Text(
                        'Presentes hoy: ${presentesHoyIds.length}/${todosActivos.length}',
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.jadeAprobado,
                          peso: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(6)),
                  child: LinearProgressIndicator(
                    value: progresoGrupo,
                    minHeight: 7,
                    backgroundColor: ColoresDoyang.esqueletoCarga,
                    color: ColoresDoyang.jadeAprobado,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    _submodoIndex == 0
                        ? FilledButton.icon(
                            style: EstilosBotonDoyang.pastillaSeleccion(
                              activo: true,
                              primario: primario,
                            ),
                            onPressed: () => setState(() => _submodoIndex = 0),
                            icon: const Icon(Icons.qr_code_scanner_rounded,
                                size: 18),
                            label: const Text('Asistencia en clase'),
                          )
                        : OutlinedButton.icon(
                            style: EstilosBotonDoyang.pastillaSeleccion(
                              activo: false,
                              primario: primario,
                            ),
                            onPressed: () => setState(() => _submodoIndex = 0),
                            icon: const Icon(Icons.qr_code_scanner_rounded,
                                size: 18),
                            label: const Text('Asistencia en clase'),
                          ),
                    _submodoIndex == 1
                        ? FilledButton.icon(
                            key: const Key('btn-modo-evaluar-tatami'),
                            style: EstilosBotonDoyang.pastillaSeleccion(
                              activo: true,
                              primario: primario,
                            ),
                            onPressed: () => setState(() => _submodoIndex = 1),
                            icon: const Icon(Icons.fact_check_rounded, size: 18),
                            label: const Text('Evaluar examen'),
                          )
                        : OutlinedButton.icon(
                            key: const Key('btn-modo-evaluar-tatami'),
                            style: EstilosBotonDoyang.pastillaSeleccion(
                              activo: false,
                              primario: primario,
                            ),
                            onPressed: () => setState(() => _submodoIndex = 1),
                            icon:
                                const Icon(Icons.fact_check_outlined, size: 18),
                            label: const Text('Evaluar examen'),
                          ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_submodoIndex == 0)
            _construirModoAsistencia(
              alumnosFiltrados: alumnosFiltrados,
              gruposDisponibles: gruposDisponibles,
              presentesHoyIds: presentesHoyIds,
              ctrl: ctrl,
              primario: primario,
            )
          else
            _construirModoEvaluacionExamen(estado, ctrl),
        ],
      ),
    );
  }

  Widget _construirModoAsistencia({
    required List<Alumno> alumnosFiltrados,
    required List<String> gruposDisponibles,
    required Set<String> presentesHoyIds,
    required ControladorDoyang ctrl,
    required Color primario,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (gruposDisponibles.length > 1) ...<Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('Todos los grupos'),
                    selected: _grupoSeleccionado == 'todos',
                    onSelected: (_) =>
                        setState(() => _grupoSeleccionado = 'todos'),
                  ),
                ),
                for (final g in gruposDisponibles)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(g),
                      selected: _grupoSeleccionado == g,
                      onSelected: (_) =>
                          setState(() => _grupoSeleccionado = g),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (alumnosFiltrados.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: ColoresDoyang.superficieTatami,
              borderRadius: const BorderRadius.all(
                Radius.circular(DimensionesDoyang.radioContenedor),
              ),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            child: Text(
              'No hay alumnos activos en este filtro o grupo.',
              textAlign: TextAlign.center,
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            ),
          )
        else
          for (final al in alumnosFiltrados) ...<Widget>[
            _TarjetaAsistenciaAlumno(
              alumno: al,
              grado: ref
                  .read(controladorDoyangProvider)
                  .motor
                  .obtenerGradoPorId(al.gradoActualId),
              presenteHoy: presentesHoyIds.contains(al.id),
              alMarcarPresente: () => ctrl.registrarAsistenciaAlumno(
                alumnoId: al.id,
                fechaDiaIso: _fechaHoyIso,
                metodo: MetodoAsistencia.qr,
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _construirModoEvaluacionExamen(
    EstadoAppDoyang estado,
    ControladorDoyang ctrl,
  ) {
    final convocatorias = estado.motor.convocatoriasExamen;
    if (convocatorias.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: ColoresDoyang.superficieTatami,
          borderRadius: const BorderRadius.all(
            Radius.circular(DimensionesDoyang.radioContenedor),
          ),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Text(
          'No hay convocatorias de examen abiertas en este momento.',
          style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
        ),
      );
    }

    final convocatoria = convocatorias.first;
    final inscripciones = estado.motor.inscripcionesExamen
        .where((i) => i.convocatoriaId == convocatoria.id)
        .toList();
    final bloques = convocatoria.bloques;
    final bloqueElegido = bloques.any((b) => b.numero == _bloqueExamen)
        ? _bloqueExamen
        : (bloques.isEmpty ? 1 : bloques.first.numero);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            convocatoria.titulo,
            style: TipografiaDoyang.subtituloSeccion(),
          ),
          Text(
            'Sinodal: ${convocatoria.sinodal} · Fecha: ${convocatoria.fechaIso}',
            style: TipografiaDoyang.metadato(),
          ),
          const SizedBox(height: 12),
          if (inscripciones.isEmpty)
            Text(
              'Aún no hay aspirantes inscritos en esta convocatoria desde Recepción.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else if (bloques.isEmpty)
            Text(
              'Este examen todavía no tiene bloques. Organízalos en la computadora de recepción.',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            )
          else ...<Widget>[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final b in bloques)
                  ChoiceChip(
                    label: Text(
                      'Bloque ${b.numero} · ${b.horaInicio} a ${b.horaFin}'
                      '${b.firmado ? ' · firmado' : ''}',
                    ),
                    selected: b.numero == bloqueElegido,
                    onSelected: (_) => setState(() => _bloqueExamen = b.numero),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 560,
              child: CalificarPorFila(
                key: ValueKey<int>(bloqueElegido),
                convocatoria: convocatoria,
                bloque: bloqueElegido,
                inscripciones: inscripciones,
                datosDe: (insc) => (
                  nombre: estado.motor.obtenerAlumnoPorId(insc.alumnoId).nombreCompleto,
                  grado: estado.motor.obtenerGradoPorId(insc.gradoActualId),
                ),
                alCalificar: (insc, seccion, valor) => ctrl.calificarSeccionExamen(
                  inscripcionExamenId: insc.id,
                  seccion: seccion,
                  calificacion: valor,
                ),
                alComentar: (insc, seccion) => _pedirComentario(ctrl, insc, seccion),
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final bloque = convocatoria.bloque(bloqueElegido);
                if (bloque == null || bloque.firmado) {
                  return const SizedBox.shrink();
                }
                return FilledButton.icon(
                  style: EstilosBotonDoyang.confirmacionJade(),
                  onPressed: () => _confirmarFirma(ctrl, convocatoria, bloqueElegido),
                  icon: const Icon(Icons.draw_rounded),
                  label: Text('Firmar bloque $bloqueElegido'),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  /// Comentario por sección: con el teclado o escribiendo con el S Pen en el
  /// campo (el teclado de Samsung convierte la letra a texto).
  Future<void> _pedirComentario(
    ControladorDoyang ctrl,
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
      ctrl.comentarExamen(
        inscripcionExamenId: insc.id,
        observaciones: texto,
      );
    } else {
      ctrl.calificarSeccionExamen(
        inscripcionExamenId: insc.id,
        seccion: seccion,
        calificacion: valor,
        nota: texto,
      );
    }
  }

  Future<void> _confirmarFirma(
    ControladorDoyang ctrl,
    ConvocatoriaExamen convocatoria,
    int bloque,
  ) async {
    final nombre = TextEditingController(text: convocatoria.sinodal);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Firmar bloque $bloque'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'Al firmar, las calificaciones del bloque ya no cambian y los '
              'alumnos aprobados con su examen pagado suben de grado.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nombre,
              decoration: const InputDecoration(labelText: 'Nombre de quien firma'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Firmar'),
          ),
        ],
      ),
    );
    final firmadoPor = nombre.text;
    nombre.dispose();
    if (ok != true) return;
    ctrl.firmarBloqueExamen(
      convocatoriaId: convocatoria.id,
      bloque: bloque,
      firmadoPor: firmadoPor,
    );
  }
}

class _TarjetaAsistenciaAlumno extends StatelessWidget {
  final Alumno alumno;
  final GradoCinta grado;
  final bool presenteHoy;
  final VoidCallback alMarcarPresente;

  const _TarjetaAsistenciaAlumno({
    required this.alumno,
    required this.grado,
    required this.presenteHoy,
    required this.alMarcarPresente,
  });

  String _iniciales(Alumno a) {
    final n = a.nombre.trim();
    final ap = a.apellidos.trim();
    final i1 = n.isNotEmpty ? n[0].toUpperCase() : '';
    final i2 = ap.isNotEmpty ? ap[0].toUpperCase() : '';
    return '$i1$i2';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(
        minHeight: DimensionesDoyang.altoFilaTactil,
      ),
      decoration: BoxDecoration(
        color: presenteHoy
            ? ColoresDoyang.fondoJadeSuave
            : ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioContenedor),
        ),
        border: Border.all(
          color: presenteHoy
              ? ColoresDoyang.jadeAprobado
              : ColoresDoyang.bordePiedra,
          width: presenteHoy ? 1.5 : 1.0,
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: ColoresDoyang.superficieAlterna,
                      borderRadius: const BorderRadius.all(Radius.circular(10)),
                    ),
                    child: Text(
                      _iniciales(alumno),
                      style: TipografiaDoyang.celda(peso: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          alumno.nombreCompleto,
                          style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            BeltWidget(grado: grado, minimalista: true),
                            Text(
                              '${alumno.horarioGrupo} · ${alumno.asistenciasEnGradoActual} clases',
                              style: TipografiaDoyang.metadato(),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              presenteHoy
                  ? FilledButton(
                      key: Key('btn-asistencia-${alumno.id}'),
                      onPressed: alMarcarPresente,
                      style: EstilosBotonDoyang.confirmacionJade(),
                      child: const Text('PRESENTE ✓'),
                    )
                  : OutlinedButton.icon(
                      key: Key('btn-asistencia-${alumno.id}'),
                      onPressed: alMarcarPresente,
                      icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                      label: const Text('Marcar presente'),
                    ),
            ],
          ),
          if (alumno.tieneDatosSaludSensibles) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: ColoresDoyang.fondoHongSuave,
                borderRadius: const BorderRadius.all(
                  Radius.circular(DimensionesDoyang.radioInterno),
                ),
                border: Border.all(
                  color: ColoresDoyang.selloHong.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.medical_services_outlined,
                    size: 16,
                    color: ColoresDoyang.selloHong,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Alerta médica: ${alumno.alergiasCuidadosOpcional ?? "Cuidado especial"} · Sangre: ${alumno.tipoSangreOpcional ?? "-"}',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.selloHong,
                        peso: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
