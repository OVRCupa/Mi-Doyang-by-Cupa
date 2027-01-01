import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';
import 'alta_masiva_doyang.dart';
import 'asistente_nuevo_alumno.dart';
import 'becas_doyang.dart';
import 'campo_fecha_calendario.dart';
import 'cobranza_doyang.dart' show pedirMotivo;
import 'editar_atleta_doyang.dart';
import 'familias_recepcion.dart';
import 'historial_examenes_doyang.dart';
import 'prospectos_doyang.dart';
import 'retirar_permiso_medico.dart';

/// Parte 2 · Integrantes (PDF páginas 9-12):
/// - Dos tarjetas arriba: "QR de inscripción" y "Alta masiva"
/// - Buscador por nombre + chips horizontales de grupo
/// - Lista paginada de 8 en 8 con "Mostrando X de Y" y "Ver 8 más"
/// - Fila final "Solicitudes de datos (ARCO)" y botón principal "+ Nuevo alumno"
/// - Ficha del alumno en ventana modal con porcentaje de asistencia y marca mínima
class SeccionIntegrantesDoyang extends StatefulWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;
  final VoidCallback onAbrirImportarExcel;

  const SeccionIntegrantesDoyang({
    super.key,
    required this.estado,
    required this.ctrl,
    required this.onAbrirImportarExcel,
  });

  @override
  State<SeccionIntegrantesDoyang> createState() =>
      _SeccionIntegrantesDoyangState();
}

class _SeccionIntegrantesDoyangState extends State<SeccionIntegrantesDoyang> {
  final _busquedaCtrl = TextEditingController();
  String _grupoFiltroId = 'todos';
  int _limite = 8;

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motor = widget.estado.motor;
    final todosActivos = motor.alumnos
        .where((a) => a.activo && !a.bloqueadoArco)
        .toList()
      ..sort((a, b) => a.nombreCompleto.compareTo(b.nombreCompleto));

    final grupos = motor.gruposVisiblesPara(
      rolActor: widget.estado.rolActivo,
      instructorId: widget.estado.usuarioIdActual,
    );

    final sinGrupoIds = todosActivos
        .where((a) => !grupos.any((g) => g.alumnosIds.contains(a.id)))
        .map((a) => a.id)
        .toSet();

    final conRevision = todosActivos.where((a) => a.revisionNecesaria).toList();
    List<String> faltantesDe(Alumno a) {
      final tutor = motor.tutores.where((t) => t.id == a.tutorId).firstOrNull;
      return a.faltantesRevision(tutor);
    }

    final inactivos = motor.alumnos
        .where((a) => !a.activo && !a.bloqueadoArco)
        .toList()
      ..sort((a, b) => a.nombreCompleto.compareTo(b.nombreCompleto));
    final viendoInactivos = _grupoFiltroId == 'inactivos';

    final query = _busquedaCtrl.text.trim().toLowerCase();
    final filtrados = (viendoInactivos ? inactivos : todosActivos).where((a) {
      if (_grupoFiltroId == 'revision_necesaria') {
        if (!a.revisionNecesaria) return false;
      } else if (_grupoFiltroId == 'sin_grupo') {
        if (!sinGrupoIds.contains(a.id)) return false;
      } else if (_grupoFiltroId != 'todos' && !viendoInactivos) {
        final grp = grupos.where((g) => g.id == _grupoFiltroId).firstOrNull;
        if (grp == null || !grp.alumnosIds.contains(a.id)) return false;
      }
      if (query.isNotEmpty) {
        final coincide = a.nombreCompleto.toLowerCase().contains(query) ||
            a.codigoQr.toLowerCase().contains(query) ||
            a.horarioGrupo.toLowerCase().contains(query);
        if (!coincide) return false;
      }
      return true;
    }).toList();

    // Si hay búsqueda, se muestran hasta _limite resultados de TODOS los filtrados
    final visibles = filtrados.take(_limite).toList();
    final restantes = filtrados.length - visibles.length;
    final bloqueadosArco = motor.alumnos.where((a) => a.bloqueadoArco).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Dos tarjetas arriba: QR de inscripción y Alta masiva
        Row(
          children: <Widget>[
            Expanded(
              child: _TarjetaAccionIntegrantes(
                key: const Key('btn-pc-qr-inscripcion'),
                icono: Icons.qr_code_2_rounded,
                titulo: 'QR de inscripción',
                subtitulo: 'Los papás llenan desde su celular',
                onTap: () => mostrarQrInscripcionAcademia(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TarjetaAccionIntegrantes(
                key: const Key('btn-integrantes-alta-masiva'),
                icono: Icons.upload_rounded,
                titulo: 'Alta masiva',
                subtitulo: 'Varios alumnos desde Excel',
                onTap: () => _abrirModalAltaMasiva(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('btn-prospectos'),
          onPressed: () => mostrarProspectos(context),
          icon: const Icon(Icons.person_search_outlined, size: 20),
          label: Text(
            motor.prospectosAbiertos.isEmpty
                ? 'Prospectos y clase muestra'
                : 'Prospectos y clase muestra: ${motor.prospectosAbiertos.length}',
          ),
        ),
        const SizedBox(height: 12),
        if (motor.solicitudesInscripcion.isNotEmpty) ...<Widget>[
          FilledButton.icon(
            key: const Key('btn-solicitudes-inscripcion'),
            onPressed: () => mostrarSolicitudesInscripcion(context),
            icon: const Icon(Icons.how_to_reg_outlined, size: 20),
            label: Text(
              'Solicitudes de inscripción por revisar: '
              '${motor.solicitudesInscripcion.length}',
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (conRevision.isNotEmpty) ...<Widget>[
          Container(
            key: const Key('aviso-revision-necesaria'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: ColoresDoyang.fondoAmbarSuave,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: ColoresDoyang.ambarTatami.withValues(alpha: 0.35),
              ),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.pending_actions_rounded,
                      color: ColoresDoyang.ambarTatami,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${conRevision.length} ${conRevision.length == 1 ? "alumno" : "alumnos"} con revisión necesaria',
                      style: TipografiaDoyang.celda(
                        color: ColoresDoyang.ambarTatami,
                        peso: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                OutlinedButton(
                  key: const Key('btn-completar-uno-por-uno'),
                  onPressed: () => mostrarVentanaCompletarDatosRevision(
                    context,
                    estado: widget.estado,
                    ctrl: widget.ctrl,
                    pendientes: conRevision,
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: ColoresDoyang.ambarTatami,
                  ),
                  child: const Text('Completar uno por uno'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        // Buscador por nombre
        TextField(
          key: const Key('input-buscar-integrantes'),
          controller: _busquedaCtrl,
          onChanged: (_) => setState(() => _limite = 8),
          decoration: InputDecoration(
            hintText: 'Buscar por nombre',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _busquedaCtrl.text.isNotEmpty
                ? IconButton(
                    onPressed: () => setState(() {
                      _busquedaCtrl.clear();
                      _limite = 8;
                    }),
                    icon: const Icon(Icons.close),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 10),
        // Chips de grupo horizontales
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              _ChipGrupoFiltro(
                etiqueta: 'Todos · ${todosActivos.length}',
                activo: _grupoFiltroId == 'todos',
                onTap: () => setState(() {
                  _grupoFiltroId = 'todos';
                  _limite = 8;
                }),
              ),
              if (conRevision.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                _ChipGrupoFiltro(
                  key: const Key('chip-filtro-revision-necesaria'),
                  etiqueta: 'Revisión necesaria · ${conRevision.length}',
                  activo: _grupoFiltroId == 'revision_necesaria',
                  onTap: () => setState(() {
                    _grupoFiltroId = 'revision_necesaria';
                    _limite = 8;
                  }),
                ),
              ],
              if (sinGrupoIds.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                _ChipGrupoFiltro(
                  etiqueta: 'Sin grupo · ${sinGrupoIds.length}',
                  activo: _grupoFiltroId == 'sin_grupo',
                  onTap: () => setState(() {
                    _grupoFiltroId = 'sin_grupo';
                    _limite = 8;
                  }),
                ),
              ],
              if (inactivos.isNotEmpty || viendoInactivos) ...<Widget>[
                const SizedBox(width: 8),
                _ChipGrupoFiltro(
                  key: const Key('chip-filtro-inactivos'),
                  etiqueta: 'Inactivos · ${inactivos.length}',
                  activo: viendoInactivos,
                  onTap: () => setState(() {
                    _grupoFiltroId = 'inactivos';
                    _limite = 8;
                  }),
                ),
              ],
              for (final g in grupos) ...<Widget>[
                const SizedBox(width: 8),
                _ChipGrupoFiltro(
                  etiqueta: '${g.nombre} · ${g.alumnosIds.length}',
                  activo: _grupoFiltroId == g.id,
                  onTap: () => setState(() {
                    _grupoFiltroId = g.id;
                    _limite = 8;
                  }),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Lista de alumnos
        if (filtrados.isEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            child: Text(
              viendoInactivos && query.isEmpty
                  ? 'No hay alumnos inactivos.'
                  : todosActivos.isEmpty
                  ? 'Aún no hay alumnos registrados. Toca "+ Nuevo alumno" para inscribir al primero.'
                  : 'Ningún alumno coincide con tu búsqueda.',
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.tintaGrafito,
              ),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            child: Column(
              children: <Widget>[
                for (var i = 0; i < visibles.length; i++) ...<Widget>[
                  if (i > 0)
                    const Divider(height: 1, color: ColoresDoyang.bordePiedra),
                  _FilaAlumnoIntegrante(
                    alumno: visibles[i],
                    grado: motor.obtenerGradoPorId(visibles[i].gradoActualId),
                    grupo: grupos
                        .where((g) => g.alumnosIds.contains(visibles[i].id))
                        .firstOrNull,
                    sinGrupo: sinGrupoIds.contains(visibles[i].id),
                    tieneAlertaMedica: _tieneAlertaMedica(visibles[i]),
                    faltantesRevision: visibles[i].revisionNecesaria
                        ? faltantesDe(visibles[i])
                        : const <String>[],
                    onCompletar: visibles[i].revisionNecesaria
                        ? () => mostrarVentanaCompletarDatosRevision(
                              context,
                              estado: widget.estado,
                              ctrl: widget.ctrl,
                              pendientes: <Alumno>[visibles[i]],
                            )
                        : null,
                    onTap: () => _abrirFichaAlumno(context, visibles[i]),
                  ),
                ],
              ],
            ),
          ),
        if (filtrados.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Text(
                'Mostrando ${visibles.length} de ${filtrados.length}',
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.tintaGrafito,
                ),
              ),
              const Spacer(),
              if (restantes > 0)
                OutlinedButton.icon(
                  key: const Key('btn-ver-8-mas'),
                  onPressed: () => setState(() => _limite += 8),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: Colors.white,
                    foregroundColor: ColoresDoyang.tintaCinturonNegro,
                    side: const BorderSide(color: ColoresDoyang.bordePiedra),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.keyboard_arrow_down),
                  label: Text('Ver ${restantes > 8 ? 8 : restantes} más'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        // Solicitudes de datos (ARCO)
        InkWell(
          key: const Key('fila-solicitudes-arco'),
          onTap: () => _abrirModalArco(context),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ColoresDoyang.bordePiedra),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: ColoresDoyang.papelDobok,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'Solicitudes de datos (ARCO)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: ColoresDoyang.tintaCinturonNegro,
                        ),
                      ),
                      Text(
                        bloqueadosArco == 0
                            ? 'Ninguna pendiente'
                            : '$bloqueadosArco baja(s) ARCO registradas',
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: ColoresDoyang.tintaGrafito,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Botón principal "+ Nuevo alumno"
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('btn-pc-asistente-nuevo-alumno'),
            onPressed: () => mostrarAsistenteNuevoAlumno(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 56),
              backgroundColor: ColoresDoyang.tintaCinturonNegro,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Nuevo alumno'),
          ),
        ),
      ],
    );
  }

  bool _tieneAlertaMedica(Alumno a) {
    return (a.alergiasCuidadosOpcional?.trim().isNotEmpty ?? false) ||
        (a.diagnosticoOpcional?.trim().isNotEmpty ?? false) ||
        (a.infoMedicaImportanteOpcional?.trim().isNotEmpty ?? false);
  }

  // ── ALTA MASIVA (VENTANA 3 PASOS) ───────────────────────────────────────────

  void _abrirModalAltaMasiva(BuildContext context) {
    mostrarModalAltaMasiva(
      context,
      ctrl: widget.ctrl,
      onVerFichaAlumno: (id) {
        final al = widget.estado.motor.alumnosActivos
            .where((a) => a.id == id)
            .firstOrNull;
        if (al != null) {
          _abrirFichaAlumno(context, al);
        }
      },
    );
  }

  // ── FICHA DEL ALUMNO (VENTANA) ──────────────────────────────────────────────

  void _abrirFichaAlumno(BuildContext context, Alumno alumno) {
    final motor = widget.estado.motor;
    final grado = motor.obtenerGradoPorId(alumno.gradoActualId);
    final siguiente = motor.obtenerSiguienteGrado(alumno.gradoActualId);
    final resumen = motor.calcularAsistenciaAlumno(alumno.id);
    final minPct = siguiente?.porcentajeAsistenciaMinimo ?? 0;
    final cumplePct = resumen.porcentaje >= minPct;

    final grupo = motor.gruposAcademia
        .where((g) => g.activo && g.alumnosIds.contains(alumno.id))
        .firstOrNull;
    final tutor = motor.tutores.where((t) => t.id == alumno.tutorId).firstOrNull;
    final adeudo = motor.cargos
        .where(
          (c) =>
              c.alumnoId == alumno.id &&
              c.tipo == TipoCargo.mensualidad &&
              (c.estado == EstadoCargo.pendiente ||
                  c.estado == EstadoCargo.abonadoParcial),
        )
        .fold<int>(0, (s, c) => s + c.saldoCentavos);

    final puedeVerSalud = widget.estado.rolActivo == RolUsuario.dueno ||
        (widget.estado.rolActivo == RolUsuario.instructor &&
            grupo != null &&
            grupo.tieneInstructor(widget.estado.usuarioIdActual));
    final textoAlertaSalud = <String>[
      if (alumno.alergiasCuidadosOpcional?.trim().isNotEmpty ?? false)
        alumno.alergiasCuidadosOpcional!.trim(),
      if (alumno.diagnosticoOpcional?.trim().isNotEmpty ?? false)
        alumno.diagnosticoOpcional!.trim(),
      if (alumno.infoMedicaImportanteOpcional?.trim().isNotEmpty ?? false)
        alumno.infoMedicaImportanteOpcional!.trim(),
    ].join(' · ');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.only(top: 24),
        decoration: const BoxDecoration(
          color: ColoresDoyang.papelDobok,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'ALUMNO',
                          style: TipografiaDoyang.tituloSeccion(
                            color: ColoresDoyang.tintaCinturonNegro,
                          ),
                        ),
                        Text(
                          grupo?.nombre ?? 'Sin grupo',
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.tintaGrafito,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(height: 16, color: ColoresDoyang.bordePiedra),
              Row(
                children: <Widget>[
                  _AvatarIniciales(nombre: alumno.nombreCompleto, tamano: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          alumno.nombreCompleto.toUpperCase(),
                          style: TipografiaDoyang.tituloSeccion(
                            color: ColoresDoyang.tintaCinturonNegro,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: <Widget>[
                            BeltWidget(
                              grado: grado,
                              compacto: true,
                              mostrarEtiqueta: false,
                              minimalista: true,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '${grado.codigo} · ${grado.nombre.replaceFirst('Cinta ', '')}',
                                style: TipografiaDoyang.metadato(
                                  color: ColoresDoyang.tintaGrafito,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (alumno.revisionNecesaria) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoAmbarSuave,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.pending_actions_rounded,
                        color: ColoresDoyang.ambarTatami,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Revisión necesaria: faltan datos por completar.',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ColoresDoyang.ambarTatami,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          mostrarVentanaCompletarDatosRevision(
                            context,
                            estado: widget.estado,
                            ctrl: widget.ctrl,
                            pendientes: <Alumno>[alumno],
                          );
                        },
                        child: const Text('Completar'),
                      ),
                    ],
                  ),
                ),
              ],
              if (puedeVerSalud && textoAlertaSalud.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3DC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: ColoresDoyang.ambarTatami.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Icon(
                        Icons.error_outline,
                        color: ColoresDoyang.ambarTatami,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'Alerta médica',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: ColoresDoyang.ambarTatami,
                              ),
                            ),
                            Text(
                              '$textoAlertaSalud. Solo la ven el jefe y su instructor.',
                              style: TipografiaDoyang.metadato(
                                color: ColoresDoyang.tintaCinturonNegro,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              // Tarjeta de asistencia
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: ColoresDoyang.bordePiedra),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          'ASISTENCIA',
                          style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                            color: ColoresDoyang.tintaGrafito,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${resumen.porcentaje}%',
                          style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _BarraAsistenciaConMarca(
                      porcentaje: resumen.porcentaje,
                      minimoRequerido: minPct,
                      cumple: cumplePct,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${resumen.presentes} de ${resumen.totalComputables} clases desde su último examen.'
                      '${siguiente != null ? ' Para su siguiente cinta necesita $minPct%.' : ''}',
                      style: TipografiaDoyang.metadato(
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Datos de grupo, tutor, teléfono, mensualidad
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: ColoresDoyang.bordePiedra),
                ),
                child: Column(
                  children: <Widget>[
                    _FilaDatoFicha(
                      etiqueta: 'Grupo',
                      valor: grupo != null
                          ? '${grupo.nombre} · ${grupo.resumenHorariosAgrupados().join(', ')}'
                          : 'Sin grupo asignado',
                    ),
                    const Divider(height: 16, color: ColoresDoyang.bordePiedra),
                    _FilaDatoFicha(
                      etiqueta: 'Tutor',
                      valor: tutor?.nombreCompleto ?? '—',
                    ),
                    const Divider(height: 16, color: ColoresDoyang.bordePiedra),
                    _FilaDatoFicha(
                      etiqueta: 'Teléfono',
                      valor: tutor?.telefonoWhatsapp ?? '—',
                    ),
                    const Divider(height: 16, color: ColoresDoyang.bordePiedra),
                    Row(
                      children: <Widget>[
                        Text(
                          'Mensualidad',
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.tintaGrafito,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: adeudo == 0
                                ? ColoresDoyang.fondoJadeSuave
                                : const Color(0xFFFEF3DC),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            adeudo == 0 ? 'Al día' : 'Pendiente ${formatearMxn(adeudo)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: adeudo == 0
                                  ? ColoresDoyang.jadeAprobado
                                  : ColoresDoyang.ambarTatami,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (alumno.tieneCuotaEspecial &&
                        (widget.estado.rolActivo == RolUsuario.dueno ||
                            widget.estado.rolActivo == RolUsuario.recepcion)) ...<Widget>[
                      const Divider(height: 16, color: ColoresDoyang.bordePiedra),
                      _FilaDatoFicha(
                        etiqueta: 'Beca o cuota',
                        valor: resumenCuotas(alumno),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Builder(
                builder: (bCtx) {
                  final inscsEval = widget.estado.motor.inscripcionesExamen
                      .where(
                        (i) =>
                            i.alumnoId == alumno.id &&
                            i.evaluacionOpcional != null,
                      )
                      .toList()
                      .reversed
                      .toList();
                  if (inscsEval.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Exámenes que ha presentado',
                        style: TipografiaDoyang.etiqueta(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final insc in inscsEval)
                        if (widget.estado.motor.convocatoriasExamen
                                .where((c) => c.id == insc.convocatoriaId)
                                .firstOrNull
                            case final conv?)
                          FilaExamenDeAlumno(
                            key: Key('examen-alumno-${insc.id}'),
                            motor: widget.estado.motor,
                            convocatoria: conv,
                            inscripcion: insc,
                            mostrarExamen: true,
                          ),
                      const SizedBox(height: 6),
                    ],
                  );
                },
              ),
              if (!alumno.activo) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.fondoAmbarSuave,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Inactivo${alumno.fechaBajaIsoOpcional == null ? "" : " desde el ${fechaLegible(alumno.fechaBajaIsoOpcional!)}"}'
                    '${(alumno.motivoBajaOpcional ?? "").isEmpty ? "" : ". Motivo: ${alumno.motivoBajaOpcional}"}',
                    style: TipografiaDoyang.cuerpo(color: ColoresDoyang.ambarTatami),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (widget.estado.rolActivo == RolUsuario.dueno ||
                  widget.estado.rolActivo == RolUsuario.recepcion) ...<Widget>[
                OutlinedButton.icon(
                  key: Key('btn-editar-alumno-${alumno.id}'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    mostrarEditarAtleta(
                      context,
                      estado: widget.estado,
                      ctrl: widget.ctrl,
                      alumno: alumno,
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    backgroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar atleta'),
                ),
                const SizedBox(height: 10),
                if (widget.estado.esDueno && !alumno.bloqueadoArco) ...<Widget>[
                  OutlinedButton.icon(
                    key: Key('btn-beca-${alumno.id}'),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      mostrarBecaAlumno(context, alumno.id);
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                      backgroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.savings_outlined, size: 18),
                    label: const Text('Beca o cuota especial'),
                  ),
                  const SizedBox(height: 10),
                ],
                if (tutor != null && !tutor.bloqueadoArco) ...<Widget>[
                  OutlinedButton.icon(
                    key: Key('btn-acceso-familia-${alumno.id}'),
                    onPressed: () => mostrarInvitacionFamilia(ctx, tutor),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                      backgroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.family_restroom_outlined, size: 18),
                    label: const Text('Dar acceso a la familia'),
                  ),
                  const SizedBox(height: 10),
                ],
                if (widget.estado.esDueno &&
                    tutor != null &&
                    tutor.consentimiento.consentimientoSaludExpreso) ...<Widget>[
                  OutlinedButton.icon(
                    key: Key('btn-retirar-permiso-medico-${alumno.id}'),
                    onPressed: () async {
                      final ok = await confirmarRetirarPermisoMedico(
                        ctx,
                        ctrl: widget.ctrl,
                        tutor: tutor,
                        hijos: widget.estado.motor.hijosDeTutor(tutor.id),
                      );
                      if (ok && ctx.mounted) Navigator.of(ctx).pop();
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                      backgroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.health_and_safety_outlined, size: 18),
                    label: const Text('Retirar permiso de datos médicos'),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        if (tutor != null) {
                          widget.ctrl.seleccionarTutor(tutor.id);
                          widget.ctrl.abrirRecepcionSeccion(0);
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Ver pagos'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: Key('btn-cambiar-activo-${alumno.id}'),
                      onPressed: () async {
                        if (!alumno.activo) {
                          widget.ctrl.reactivarAlumno(alumno.id);
                          Navigator.of(ctx).pop();
                          return;
                        }
                        final motivo = await pedirMotivo(
                          ctx,
                          titulo: 'Dar de baja a ${alumno.nombreCompleto}',
                          explicacion: 'Deja de aparecer en listas y no se le cargan '
                              'mensualidades. Su historial y lo que debe se conservan, '
                              'y lo puedes reactivar desde Inactivos.',
                          etiqueta: 'Motivo de la baja',
                          accion: 'Dar de baja',
                        );
                        if (motivo == null || !ctx.mounted) return;
                        widget.ctrl.darDeBajaAlumno(
                          alumnoId: alumno.id,
                          motivo: motivo,
                        );
                        Navigator.of(ctx).pop();
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: Colors.white,
                        foregroundColor: alumno.activo
                            ? ColoresDoyang.selloHong
                            : ColoresDoyang.jadeAprobado,
                      ),
                      icon: Icon(
                        alumno.activo
                            ? Icons.person_off_outlined
                            : Icons.person_add_alt_1_outlined,
                        size: 18,
                      ),
                      label: Text(alumno.activo ? 'Dar de baja' : 'Reactivar'),
                    ),
                  ),
                ],
              ),
              TextButton(
                key: Key('btn-borrar-datos-${alumno.id}'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  foregroundColor: ColoresDoyang.selloHong,
                ),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('Borrar sus datos'),
                      content: Text(
                        'Úsalo solo si la familia pidió eliminar los datos de '
                        '${alumno.nombreCompleto}. No se puede deshacer. Si solo dejó '
                        'de venir, usa "Dar de baja".',
                      ),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () => Navigator.of(dCtx).pop(false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: ColoresDoyang.selloHong,
                          ),
                          onPressed: () => Navigator.of(dCtx).pop(true),
                          child: const Text('Borrar datos'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && ctx.mounted) {
                    widget.ctrl.ejecutarBajaArco(alumnoId: alumno.id);
                    Navigator.of(ctx).pop();
                  }
                },
                child: const Text('Borrar sus datos (derechos ARCO)'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 56),
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _abrirModalArco(BuildContext context) {
    final motor = widget.estado.motor;
    final tutores = motor.tutores.where((t) => !t.bloqueadoArco).toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.only(top: 24),
        decoration: const BoxDecoration(
          color: ColoresDoyang.papelDobok,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'SOLICITUDES DE DATOS (ARCO)',
                    style: TipografiaDoyang.tituloSeccion(
                      color: ColoresDoyang.tintaCinturonNegro,
                    ),
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const Divider(height: 16, color: ColoresDoyang.bordePiedra),
            if (tutores.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No hay tutores activos para exportar.'),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: tutores.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final t = tutores[i];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: ColoresDoyang.bordePiedra),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  t.nombreCompleto,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  t.telefonoWhatsapp,
                                  style: TipografiaDoyang.metadato(
                                    color: ColoresDoyang.tintaGrafito,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () {
                              final json =
                                  widget.ctrl.exportarExpedienteArco(t.id);
                              Navigator.of(ctx).pop();
                              showDialog<void>(
                                context: context,
                                builder: (expCtx) => AlertDialog(
                                  title: Text(
                                    'Expediente ARCO · ${t.nombreCompleto}',
                                  ),
                                  content: SizedBox(
                                    width: 520,
                                    height: 320,
                                    child: SingleChildScrollView(
                                      child: SelectableText(json),
                                    ),
                                  ),
                                  actions: <Widget>[
                                    TextButton(
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: json),
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Expediente ARCO copiado al portapapeles.',
                                            ),
                                          ),
                                        );
                                      },
                                      child: const Text('Copiar JSON'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.of(expCtx).pop(),
                                      child: const Text('Cerrar'),
                                    ),
                                  ],
                                ),
                              );
                            },
                            child: const Text('Exportar ARCO'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TarjetaAccionIntegrantes extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String subtitulo;
  final VoidCallback onTap;

  const _TarjetaAccionIntegrantes({
    super.key,
    required this.icono,
    required this.titulo,
    required this.subtitulo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icono, color: ColoresDoyang.tintaCinturonNegro, size: 22),
            const SizedBox(height: 8),
            Text(
              titulo,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: ColoresDoyang.tintaCinturonNegro,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitulo,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.tintaGrafito,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipGrupoFiltro extends StatelessWidget {
  final String etiqueta;
  final bool activo;
  final VoidCallback onTap;

  const _ChipGrupoFiltro({
    super.key,
    required this.etiqueta,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: activo ? ColoresDoyang.tintaCinturonNegro : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: activo
                ? ColoresDoyang.tintaCinturonNegro
                : ColoresDoyang.bordeFuerte,
          ),
        ),
        child: Text(
          etiqueta,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: activo ? Colors.white : ColoresDoyang.tintaCinturonNegro,
          ),
        ),
      ),
    );
  }
}

class _AvatarIniciales extends StatelessWidget {
  final String nombre;
  final double tamano;

  const _AvatarIniciales({required this.nombre, this.tamano = 40});

  @override
  Widget build(BuildContext context) {
    final partes = nombre.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final iniciales = partes.isEmpty
        ? '?'
        : (partes.length == 1
            ? partes.first[0].toUpperCase()
            : '${partes.first[0]}${partes.last[0]}'.toUpperCase());
    return Container(
      width: tamano,
      height: tamano,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ColoresDoyang.papelDobok,
        shape: BoxShape.circle,
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Text(
        iniciales,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          color: ColoresDoyang.tintaCinturonNegro,
        ),
      ),
    );
  }
}

class _FilaAlumnoIntegrante extends StatelessWidget {
  final Alumno alumno;
  final GradoCinta grado;
  final GrupoAcademia? grupo;
  final bool sinGrupo;
  final bool tieneAlertaMedica;
  final List<String> faltantesRevision;
  final VoidCallback? onCompletar;
  final VoidCallback onTap;

  const _FilaAlumnoIntegrante({
    required this.alumno,
    required this.grado,
    required this.grupo,
    required this.sinGrupo,
    required this.tieneAlertaMedica,
    this.faltantesRevision = const <String>[],
    this.onCompletar,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 62),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              _AvatarIniciales(nombre: alumno.nombreCompleto),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      alumno.nombreCompleto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: ColoresDoyang.tintaCinturonNegro,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: <Widget>[
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 36),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: BeltWidget(
                              grado: grado,
                              compacto: true,
                              mostrarEtiqueta: false,
                              minimalista: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${grupo?.nombre ?? 'Sin grupo'} · ${grado.nombre.replaceFirst('Cinta ', '')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.tintaGrafito,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (faltantesRevision.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: ColoresDoyang.fondoAmbarSuave,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Revisión necesaria',
                              style: TipografiaDoyang.metadato(
                                color: ColoresDoyang.ambarTatami,
                                peso: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            'Falta: ${faltantesRevision.join(', ')}',
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.ambarTatami,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (onCompletar != null)
                TextButton(
                  onPressed: onCompletar,
                  child: const Text('Completar'),
                ),
              if (sinGrupo || tieneAlertaMedica)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(
                    Icons.error_outline,
                    size: 18,
                    color: sinGrupo
                        ? ColoresDoyang.ambarTatami
                        : ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
              const Icon(
                Icons.chevron_right,
                color: ColoresDoyang.tintaGrafito,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarraAsistenciaConMarca extends StatelessWidget {
  final int porcentaje;
  final int minimoRequerido;
  final bool cumple;

  const _BarraAsistenciaConMarca({
    required this.porcentaje,
    required this.minimoRequerido,
    required this.cumple,
  });

  @override
  Widget build(BuildContext context) {
    final progreso = (porcentaje.clamp(0, 100)) / 100.0;
    final marca = (minimoRequerido.clamp(0, 100)) / 100.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final ancho = constraints.maxWidth;
        final posMarca = (ancho * marca).clamp(2.0, ancho - 4.0);
        return SizedBox(
          height: 18,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: <Widget>[
              Container(
                height: 8,
                decoration: BoxDecoration(
                  color: ColoresDoyang.papelDobok,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              FractionallySizedBox(
                widthFactor: progreso,
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: cumple
                        ? ColoresDoyang.jadeAprobado
                        : ColoresDoyang.ambarTatami,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              if (minimoRequerido > 0)
                Positioned(
                  left: posMarca,
                  child: Container(
                    width: 2.5,
                    height: 16,
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _FilaDatoFicha extends StatelessWidget {
  final String etiqueta;
  final String valor;

  const _FilaDatoFicha({required this.etiqueta, required this.valor});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          etiqueta,
          style: TipografiaDoyang.metadato(color: ColoresDoyang.tintaGrafito),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            valor,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: ColoresDoyang.tintaCinturonNegro,
            ),
          ),
        ),
      ],
    );
  }
}

/// Abre la ventana "Completar datos" (Boceto 5.7) para alumnos con Revisión necesaria.
/// En PC se muestra como diálogo; en celular sube como hoja modal desde abajo.
Future<void> mostrarVentanaCompletarDatosRevision(
  BuildContext context, {
  required EstadoAppDoyang estado,
  required ControladorDoyang ctrl,
  required List<Alumno> pendientes,
}) async {
  if (pendientes.isEmpty) return;
  final esPc = MediaQuery.sizeOf(context).width >= 720;
  if (esPc) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: _VentanaCompletarDatosRevision(
            estado: estado,
            ctrl: ctrl,
            pendientes: pendientes,
          ),
        ),
      ),
    );
  } else {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.only(top: 24),
        decoration: const BoxDecoration(
          color: ColoresDoyang.papelDobok,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: _VentanaCompletarDatosRevision(
          estado: estado,
          ctrl: ctrl,
          pendientes: pendientes,
        ),
      ),
    );
  }
}

class _VentanaCompletarDatosRevision extends StatefulWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;
  final List<Alumno> pendientes;

  const _VentanaCompletarDatosRevision({
    required this.estado,
    required this.ctrl,
    required this.pendientes,
  });

  @override
  State<_VentanaCompletarDatosRevision> createState() =>
      _VentanaCompletarDatosRevisionState();
}

class _VentanaCompletarDatosRevisionState
    extends State<_VentanaCompletarDatosRevision> {
  int _indice = 0;
  late TextEditingController _fechaCtrl;
  late TextEditingController _tutorCtrl;
  late TextEditingController _waCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fechaCtrl = TextEditingController();
    _tutorCtrl = TextEditingController();
    _waCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _fechaCtrl.dispose();
    _tutorCtrl.dispose();
    _waCtrl.dispose();
    super.dispose();
  }

  String? _normalizarFecha(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return '';
    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
    int? y;
    int? m;
    int? d;
    if (isoMatch != null) {
      y = int.tryParse(isoMatch.group(1)!);
      m = int.tryParse(isoMatch.group(2)!);
      d = int.tryParse(isoMatch.group(3)!);
    } else {
      final dmy = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(t);
      if (dmy != null) {
        d = int.tryParse(dmy.group(1)!);
        m = int.tryParse(dmy.group(2)!);
        y = int.tryParse(dmy.group(3)!);
      }
    }
    if (y == null || m == null || d == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime.tryParse(
      '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
    );
    if (dt == null || dt.year != y || dt.month != m || dt.day != d) return null;
    return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
  }

  bool _guardarActual() {
    final alumno = widget.pendientes[_indice];
    final motor = widget.estado.motor;
    final tutor = motor.tutores.where((t) => t.id == alumno.tutorId).firstOrNull;
    final faltantes = alumno.faltantesRevision(tutor);

    String? fechaIso;
    if (faltantes.contains('Fecha de nacimiento') &&
        _fechaCtrl.text.trim().isNotEmpty) {
      fechaIso = _normalizarFecha(_fechaCtrl.text);
      if (fechaIso == null) {
        setState(
          () => _error = 'Fecha inválida. Usa DD/MM/AAAA o AAAA-MM-DD.',
        );
        return false;
      }
    }

    String? nombreT;
    if (faltantes.contains('Nombre del tutor') &&
        _tutorCtrl.text.trim().isNotEmpty) {
      nombreT = _tutorCtrl.text.trim();
    }

    String? waT;
    if (faltantes.contains('WhatsApp del tutor') &&
        _waCtrl.text.trim().isNotEmpty) {
      final dig = _waCtrl.text.replaceAll(RegExp(r'\D'), '');
      if (dig.length != 10) {
        setState(() => _error = 'El WhatsApp debe tener exactamente 10 dígitos.');
        return false;
      }
      waT = dig;
    }

    widget.ctrl.completarDatosRevisionAlumno(
      alumnoId: alumno.id,
      fechaNacimientoIso: fechaIso,
      nombreTutor: nombreT,
      whatsappTutor: waT,
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final alumno = widget.pendientes[_indice];
    final motor = widget.estado.motor;
    final tutor = motor.tutores.where((t) => t.id == alumno.tutorId).firstOrNull;
    final grado = motor.obtenerGradoPorId(alumno.gradoActualId);
    final grupo = motor.gruposAcademia
        .where((g) => g.alumnosIds.contains(alumno.id))
        .firstOrNull;
    final faltantes = alumno.faltantesRevision(tutor);
    final haySiguiente = _indice + 1 < widget.pendientes.length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        16,
        18,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        alumno.nombreCompleto,
                        style: TipografiaDoyang.tituloSeccion(
                          color: ColoresDoyang.tintaCinturonNegro,
                        ),
                      ),
                      Text(
                        'Alumno ${_indice + 1} de ${widget.pendientes.length} por completar',
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const Divider(height: 16, color: ColoresDoyang.bordePiedra),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ColoresDoyang.papelDobok,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ColoresDoyang.bordePiedra),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Ya tiene',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.tintaGrafito,
                      peso: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Rama: ${alumno.sexoRama == SexoRama.femenil ? "Femenil" : "Varonil"} · Cinta: ${grado.nombre} · Grupo: ${grupo?.nombre ?? alumno.horarioGrupo}',
                    style: TipografiaDoyang.celda(
                      color: ColoresDoyang.tintaCinturonNegro,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ColoresDoyang.bordePiedra),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Le falta',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.ambarTatami,
                      peso: FontWeight.w700,
                    ),
                  ),
                  if (faltantes.contains('Fecha de nacimiento')) ...<Widget>[
                    const SizedBox(height: 8),
                    CampoFechaCalendario(
                      campoKey: const Key('input-completar-fecha'),
                      controller: _fechaCtrl,
                      labelText: 'Fecha de nacimiento (DD/MM/AAAA)',
                      esFechaNacimiento: true,
                    ),
                  ],
                  if (faltantes.contains('Nombre del tutor')) ...<Widget>[
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('input-completar-tutor'),
                      controller: _tutorCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del tutor',
                      ),
                    ),
                  ],
                  if (faltantes.contains('WhatsApp del tutor')) ...<Widget>[
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('input-completar-whatsapp'),
                      controller: _waCtrl,
                      keyboardType: TextInputType.phone,
                      maxLength: 10,
                      decoration: const InputDecoration(
                        labelText: 'WhatsApp del tutor (10 dígitos)',
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TipografiaDoyang.metadato(color: ColoresDoyang.selloHong),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Después'),
                ),
                OutlinedButton(
                  key: const Key('btn-guardar-completar-datos'),
                  onPressed: () {
                    if (_guardarActual()) {
                      Navigator.of(context).pop();
                    }
                  },
                  child: const Text('Guardar'),
                ),
                if (haySiguiente)
                  FilledButton(
                    key: const Key('btn-guardar-siguiente-completar'),
                    onPressed: () {
                      if (_guardarActual()) {
                        setState(() {
                          _indice++;
                          _fechaCtrl.clear();
                          _tutorCtrl.clear();
                          _waCtrl.clear();
                          _error = null;
                        });
                      }
                    },
                    child: const Text('Guardar y seguir con el siguiente'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

