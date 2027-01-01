import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../estado/controlador_doyang.dart';
import '../theme/tema_doyang.dart';
import 'avisos_doyang.dart';
import 'buscador_alumno.dart';

const List<String> _mesesEs = <String>[
  'ENERO',
  'FEBRERO',
  'MARZO',
  'ABRIL',
  'MAYO',
  'JUNIO',
  'JULIO',
  'AGOSTO',
  'SEPTIEMBRE',
  'OCTUBRE',
  'NOVIEMBRE',
  'DICIEMBRE',
];

const List<String> _diasCortosEs = <String>[
  'LUN',
  'MAR',
  'MIÉ',
  'JUE',
  'VIE',
  'SÁB',
  'DOM',
];

String _fmtFechaIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _fmtFechaLarga(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final diaSem = _diasCortosEs[d.weekday - 1];
  return '$diaSem ${d.day} DE ${_mesesEs[d.month - 1]}';
}

String _fmtHoraAmPm(String hhmm) {
  final partes = hhmm.split(':');
  if (partes.length != 2) return hhmm;
  final h = int.tryParse(partes[0]) ?? 9;
  final m = int.tryParse(partes[1]) ?? 0;
  final ampm = h >= 12 ? 'PM' : 'AM';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} $ampm';
}

/// Abre la pantalla completa del Calendario (Bocetos 1.1–1.8).
Future<void> abrirPantallaCalendario(BuildContext context) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const PantallaCalendarioDoyang()),
  );
}

/// Abre el modal de 2 pasos "Nuevo evento" (Bocetos 1.4–1.7).
Future<void> mostrarModalNuevoEvento(
  BuildContext context, {
  EventoCalendario? editar,
  String? fechaInicialIso,
}) async {
  if (editar != null && editar.esAviso) return mostrarEditarAviso(context, editar);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: ColoresDoyang.papelDobok,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(DimensionesDoyang.radioContenedor),
      ),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: _ModalNuevoEvento(
        editar: editar,
        fechaInicialIso: fechaInicialIso,
      ),
    ),
  );
}

/// Abre la pantalla de detalle de un evento (Bocetos 1.8 y 3.3).
Future<void> mostrarDetalleEvento(
  BuildContext context,
  EventoCalendario evento, {
  bool soloLecturaFamilia = false,
  String? nombreHijoContexto,
}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _PantallaDetalleEvento(
        evento: evento,
        soloLecturaFamilia: soloLecturaFamilia,
        nombreHijoContexto: nombreHijoContexto,
      ),
    ),
  );
}

/// Tarjeta compacta de calendario para el Inicio Móvil (debajo de Acciones rápidas).
class CalendarioResumenInicioMovil extends ConsumerStatefulWidget {
  const CalendarioResumenInicioMovil({super.key});

  @override
  ConsumerState<CalendarioResumenInicioMovil> createState() =>
      _CalendarioResumenInicioMovilState();
}

class _CalendarioResumenInicioMovilState
    extends ConsumerState<CalendarioResumenInicioMovil> {
  late DateTime _mes;
  late String _diaSeleccionado;

  @override
  void initState() {
    super.initState();
    final hoy = relojDoyang().toLocal();
    _mes = DateTime(hoy.year, hoy.month, 1);
    _diaSeleccionado = _fmtFechaIso(hoy);
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final eventos = estado.motor.eventosVisiblesPara(
      rolActor: estado.rolActivo,
      usuarioId: estado.rolActivo == RolUsuario.dueno ? 'dueno-1' : 'inst-1',
    );
    final eventosDia =
        eventos.where((e) => e.ocurreEnDia(_diaSeleccionado)).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: BorderRadius.circular(DimensionesDoyang.radioContenedor),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'CALENDARIO · ${_mesesEs[_mes.month - 1]} ${_mes.year}',
                  style: TipografiaDoyang.subtituloSeccion(),
                ),
              ),
              TextButton(
                key: const Key('btn-ver-calendario-completo'),
                onPressed: () => abrirPantallaCalendario(context),
                child: const Text('Ver calendario'),
              ),
            ],
          ),
          _CuadriculaMes(
            mes: _mes,
            diaSeleccionadoIso: _diaSeleccionado,
            eventos: eventos,
            alCambiarMes: (delta) => setState(() {
              _mes = DateTime(_mes.year, _mes.month + delta, 1);
            }),
            alElegirDia: (iso) => setState(() => _diaSeleccionado = iso),
          ),
          const SizedBox(height: 8),
          _LeyendaColoresCalendario(),
          const SizedBox(height: 10),
          Text(
            _fmtFechaLarga(_diaSeleccionado),
            style: TipografiaDoyang.etiqueta(),
          ),
          const SizedBox(height: 6),
          if (eventosDia.isEmpty)
            Text('Sin eventos este día.', style: TipografiaDoyang.metadato())
          else
            for (final ev in eventosDia)
              _TarjetaEventoLista(
                evento: ev,
                motor: estado.motor,
                alTocar: () => mostrarDetalleEvento(context, ev),
              ),
        ],
      ),
    );
  }
}

/// Calendario del mes al centro para Inicio de PC (Parte 2 · Boceto 2.1).
class CalendarioInicioPcDoyang extends ConsumerStatefulWidget {
  const CalendarioInicioPcDoyang({super.key});

  @override
  ConsumerState<CalendarioInicioPcDoyang> createState() =>
      _CalendarioInicioPcDoyangState();
}

class _CalendarioInicioPcDoyangState
    extends ConsumerState<CalendarioInicioPcDoyang> {
  late DateTime _mes;
  String? _filtroGrupoId;

  @override
  void initState() {
    super.initState();
    final hoy = relojDoyang().toLocal();
    _mes = DateTime(hoy.year, hoy.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final motor = estado.motor;
    final grupos = motor.gruposAcademia.where((g) => g.activo).toList();
    final eventos = motor
        .eventosVisiblesPara(
          rolActor: estado.rolActivo,
          usuarioId: estado.rolActivo == RolUsuario.dueno ? 'dueno-1' : 'inst-1',
        )
        .where((e) =>
            _filtroGrupoId == null ||
            e.destino == DestinoEventoCalendario.general ||
            e.gruposIds.contains(_filtroGrupoId))
        .toList();

    final primerDia = DateTime(_mes.year, _mes.month, 1);
    final offset = (primerDia.weekday - 1) % 7;
    final diasEnMes = DateTime(_mes.year, _mes.month + 1, 0).day;
    final totalCeldas = ((offset + diasEnMes + 6) ~/ 7) * 7;
    final hoyIsoStr = hoyIso();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: BorderRadius.circular(DimensionesDoyang.radioContenedor),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      'CALENDARIO · ${_mesesEs[_mes.month - 1]} ${_mes.year}',
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.tituloSeccion(),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Mes anterior',
                    onPressed: () => setState(
                      () => _mes = DateTime(_mes.year, _mes.month - 1, 1),
                    ),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  TextButton(
                    onPressed: () {
                      final hoy = relojDoyang().toLocal();
                      setState(() => _mes = DateTime(hoy.year, hoy.month, 1));
                    },
                    child: const Text('Hoy'),
                  ),
                  IconButton(
                    tooltip: 'Mes siguiente',
                    onPressed: () => setState(
                      () => _mes = DateTime(_mes.year, _mes.month + 1, 1),
                    ),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _filtroGrupoId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Grupo',
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<String?>>[
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Todos los grupos'),
                        ),
                        for (final g in grupos)
                          DropdownMenuItem(value: g.id, child: Text(g.nombre)),
                      ],
                      onChanged: (v) => setState(() => _filtroGrupoId = v),
                    ),
                  ),
                  if (estado.rolActivo == RolUsuario.dueno ||
                      estado.rolActivo == RolUsuario.instructor)
                    FilledButton.icon(
                      key: const Key('btn-pc-nuevo-evento'),
                      onPressed: () => mostrarModalNuevoEvento(context),
                      icon: const Icon(Icons.event_available_outlined, size: 18),
                      label: const Text('Nuevo evento'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              for (final d in const <String>['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                Expanded(
                  child: Center(
                    child: Text(d, style: TipografiaDoyang.metadato()),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCeldas,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 84,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
            ),
            itemBuilder: (ctx, idx) {
              final diaNum = idx - offset + 1;
              if (diaNum < 1 || diaNum > diasEnMes) {
                return Container(
                  decoration: BoxDecoration(
                    color: ColoresDoyang.papelDobok.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                  ),
                );
              }
              final fecha = DateTime(_mes.year, _mes.month, diaNum);
              final iso = _fmtFechaIso(fecha);
              final esHoy = iso == hoyIsoStr;
              final evs = eventos.where((e) => e.ocurreEnDia(iso)).toList();

              return InkWell(
                onTap: () => abrirPantallaCalendario(context),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: ColoresDoyang.superficieTatami,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: esHoy
                          ? ColoresDoyang.tintaCinturonNegro
                          : ColoresDoyang.bordePiedra,
                      width: esHoy ? 1.8 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: esHoy
                            ? BoxDecoration(
                                color: ColoresDoyang.tintaCinturonNegro,
                                borderRadius: BorderRadius.circular(10),
                              )
                            : null,
                        child: Text(
                          '$diaNum',
                          style: TipografiaDoyang.metadato(
                            color: esHoy
                                ? ColoresDoyang.superficieTatami
                                : ColoresDoyang.tintaPrincipal,
                            peso: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      for (final ev in evs.take(2))
                        InkWell(
                          onTap: () => mostrarDetalleEvento(context, ev),
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Color(ev.tipo.colorArgb)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              ev.titulo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Color(ev.tipo.colorArgb),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          _LeyendaColoresCalendario(),
        ],
      ),
    );
  }
}

/// Pantalla completa de Calendario (Bocetos 1.1, 1.2, 1.3).
class PantallaCalendarioDoyang extends ConsumerStatefulWidget {
  final bool soloLecturaFamilia;
  final String? filtroHijoIdInicial;

  const PantallaCalendarioDoyang({
    super.key,
    this.soloLecturaFamilia = false,
    this.filtroHijoIdInicial,
  });

  @override
  ConsumerState<PantallaCalendarioDoyang> createState() =>
      _PantallaCalendarioDoyangState();
}

class _PantallaCalendarioDoyangState
    extends ConsumerState<PantallaCalendarioDoyang> {
  bool _vistaAgenda = false;
  late DateTime _mes;
  late String _diaSeleccionado;
  String? _filtroGrupoId;
  TipoEventoCalendario? _filtroTipo;
  String? _filtroHijoId;

  @override
  void initState() {
    super.initState();
    final hoy = relojDoyang().toLocal();
    _mes = DateTime(hoy.year, hoy.month, 1);
    _diaSeleccionado = _fmtFechaIso(hoy);
    _filtroHijoId = widget.filtroHijoIdInicial;
  }

  Future<void> _abrirSelectorFecha(List<EventoCalendario> eventos) async {
    var mesDlg = _mes;
    var diaDlg = _diaSeleccionado;
    final elegido = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('ELEGIR FECHA'),
          content: SizedBox(
            width: 320,
            child: _CuadriculaMes(
              mes: mesDlg,
              diaSeleccionadoIso: diaDlg,
              eventos: eventos,
              alCambiarMes: (delta) => setDlg(() {
                mesDlg = DateTime(mesDlg.year, mesDlg.month + delta, 1);
              }),
              alElegirDia: (iso) => setDlg(() => diaDlg = iso),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                final hoy = relojDoyang().toLocal();
                setDlg(() {
                  mesDlg = DateTime(hoy.year, hoy.month, 1);
                  diaDlg = _fmtFechaIso(hoy);
                });
              },
              child: const Text('Hoy'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(diaDlg),
              child: const Text('Ir al día'),
            ),
          ],
        ),
      ),
    );
    if (elegido != null && mounted) {
      final d = DateTime.parse(elegido);
      setState(() {
        _diaSeleccionado = elegido;
        _mes = DateTime(d.year, d.month, 1);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final motor = estado.motor;
    final esFamilia = widget.soloLecturaFamilia || estado.rolActivo == RolUsuario.tutor;
    final puedeCrear = !esFamilia &&
        (estado.rolActivo == RolUsuario.dueno ||
            estado.rolActivo == RolUsuario.instructor);
    final gruposVisibles = motor.gruposVisiblesPara(
      rolActor: estado.rolActivo,
      instructorId: estado.rolActivo == RolUsuario.instructor ? 'inst-1' : null,
    );
    final hijos = esFamilia
        ? motor.hijosDeTutor(estado.tutorSeleccionadoId)
        : const <Alumno>[];

    final eventosBase = motor.eventosVisiblesPara(
      rolActor: esFamilia ? RolUsuario.tutor : estado.rolActivo,
      usuarioId: estado.rolActivo == RolUsuario.dueno ? 'dueno-1' : 'inst-1',
      tutorId: esFamilia ? estado.tutorSeleccionadoId : null,
      alumnoIdOpcional: _filtroHijoId,
    );
    final eventosFiltrados = eventosBase.where((e) {
      if (_filtroGrupoId != null &&
          e.destino != DestinoEventoCalendario.general &&
          !e.gruposIds.contains(_filtroGrupoId)) {
        return false;
      }
      if (_filtroTipo != null && e.tipo != _filtroTipo) return false;
      return true;
    }).toList();

    final eventosDia = eventosFiltrados
        .where((e) => e.ocurreEnDia(_diaSeleccionado))
        .toList();

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      appBar: AppBar(
        backgroundColor: ColoresDoyang.tintaCinturonNegro,
        foregroundColor: ColoresDoyang.superficieTatami,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('CALENDARIO'),
            Text(
              motor.academia.nombre,
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.papelDobok,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: !_vistaAgenda
                          ? ColoresDoyang.tintaCinturonNegro
                          : ColoresDoyang.superficieTatami,
                      foregroundColor: !_vistaAgenda
                          ? ColoresDoyang.superficieTatami
                          : ColoresDoyang.tintaCinturonNegro,
                    ),
                    onPressed: () => setState(() => _vistaAgenda = false),
                    icon: const Icon(Icons.calendar_view_month, size: 18),
                    label: const Text('Mes'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _vistaAgenda
                          ? ColoresDoyang.tintaCinturonNegro
                          : ColoresDoyang.superficieTatami,
                      foregroundColor: _vistaAgenda
                          ? ColoresDoyang.superficieTatami
                          : ColoresDoyang.tintaCinturonNegro,
                    ),
                    onPressed: () => setState(() => _vistaAgenda = true),
                    icon: const Icon(Icons.view_agenda_outlined, size: 18),
                    label: const Text('Agenda'),
                  ),
                ),
              ],
            ),
          ),
          if (esFamilia && hijos.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('Todos'),
                    selected: _filtroHijoId == null,
                    onSelected: (_) => setState(() => _filtroHijoId = null),
                  ),
                  const SizedBox(width: 8),
                  for (final h in hijos)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(h.nombre),
                        selected: _filtroHijoId == h.id,
                        onSelected: (_) => setState(() => _filtroHijoId = h.id),
                      ),
                    ),
                ],
              ),
            )
          else if (!esFamilia)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _filtroGrupoId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Grupo',
                      ),
                      items: <DropdownMenuItem<String?>>[
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Todos los grupos'),
                        ),
                        for (final g in gruposVisibles)
                          DropdownMenuItem(value: g.id, child: Text(g.nombre)),
                      ],
                      onChanged: (v) => setState(() => _filtroGrupoId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<TipoEventoCalendario?>(
                      initialValue: _filtroTipo,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Tipo',
                      ),
                      items: <DropdownMenuItem<TipoEventoCalendario?>>[
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Todos los tipos'),
                        ),
                        for (final t in TipoEventoCalendario.values)
                          DropdownMenuItem(value: t, child: Text(t.etiqueta)),
                      ],
                      onChanged: (v) => setState(() => _filtroTipo = v),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: <Widget>[
                if (!_vistaAgenda) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.superficieTatami,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: ColoresDoyang.bordePiedra),
                    ),
                    child: _CuadriculaMes(
                      mes: _mes,
                      diaSeleccionadoIso: _diaSeleccionado,
                      eventos: eventosFiltrados,
                      alCambiarMes: (delta) => setState(() {
                        _mes = DateTime(_mes.year, _mes.month + delta, 1);
                      }),
                      alElegirDia: (iso) =>
                          setState(() => _diaSeleccionado = iso),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _LeyendaColoresCalendario(),
                  const SizedBox(height: 12),
                  Text(
                    _fmtFechaLarga(_diaSeleccionado),
                    style: TipografiaDoyang.etiqueta(),
                  ),
                ] else ...<Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.superficieTatami,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: ColoresDoyang.bordePiedra),
                    ),
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          onPressed: () {
                            final d = DateTime.parse(_diaSeleccionado)
                                .subtract(const Duration(days: 1));
                            setState(() {
                              _diaSeleccionado = _fmtFechaIso(d);
                              _mes = DateTime(d.year, d.month, 1);
                            });
                          },
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () => _abrirSelectorFecha(eventosFiltrados),
                            child: Column(
                              children: <Widget>[
                                Text(
                                  _fmtFechaLarga(_diaSeleccionado),
                                  style: TipografiaDoyang.subtituloSeccion(),
                                ),
                                Text(
                                  'Toca la fecha para elegir otro día',
                                  style: TipografiaDoyang.metadato(),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            final d = DateTime.parse(_diaSeleccionado)
                                .add(const Duration(days: 1));
                            setState(() {
                              _diaSeleccionado = _fmtFechaIso(d);
                              _mes = DateTime(d.year, d.month, 1);
                            });
                          },
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (eventosDia.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'Sin eventos este día',
                        style: TipografiaDoyang.metadato(),
                      ),
                    ),
                  )
                else
                  for (final ev in eventosDia)
                    _TarjetaEventoLista(
                      evento: ev,
                      motor: motor,
                      soloFamilia: esFamilia,
                      alTocar: () => mostrarDetalleEvento(
                        context,
                        ev,
                        soloLecturaFamilia: esFamilia,
                      ),
                    ),
                if (esFamilia)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Ves los eventos de toda la academia y los de los grupos de tus hijos.',
                      style: TipografiaDoyang.metadato(),
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
          ),
          if (puedeCrear)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton.icon(
                key: const Key('btn-calendario-nuevo-evento'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(
                    double.infinity,
                    DimensionesDoyang.altoBotonPrincipal,
                  ),
                  backgroundColor: ColoresDoyang.tintaCinturonNegro,
                ),
                onPressed: () => mostrarModalNuevoEvento(
                  context,
                  fechaInicialIso: _diaSeleccionado,
                ),
                icon: const Icon(Icons.add),
                label: const Text('Nuevo evento'),
              ),
            ),
        ],
      ),
    );
  }
}

class _CuadriculaMes extends StatelessWidget {
  final DateTime mes;
  final String diaSeleccionadoIso;
  final List<EventoCalendario> eventos;
  final void Function(int delta) alCambiarMes;
  final void Function(String iso) alElegirDia;

  const _CuadriculaMes({
    required this.mes,
    required this.diaSeleccionadoIso,
    required this.eventos,
    required this.alCambiarMes,
    required this.alElegirDia,
  });

  @override
  Widget build(BuildContext context) {
    final primerDia = DateTime(mes.year, mes.month, 1);
    final offset = (primerDia.weekday - 1) % 7;
    final diasEnMes = DateTime(mes.year, mes.month + 1, 0).day;
    final totalCeldas = ((offset + diasEnMes + 6) ~/ 7) * 7;
    final hoyStr = hoyIso();

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              onPressed: () => alCambiarMes(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Center(
                child: Text(
                  '${_mesesEs[mes.month - 1]} ${mes.year}',
                  style: TipografiaDoyang.subtituloSeccion(),
                ),
              ),
            ),
            IconButton(
              onPressed: () => alCambiarMes(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Row(
          children: <Widget>[
            for (final d in const <String>['L', 'M', 'M', 'J', 'V', 'S', 'D'])
              Expanded(
                child: Center(
                  child: Text(d, style: TipografiaDoyang.metadato()),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCeldas,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: DimensionesDoyang.objetivoTactilMinimo,
          ),
          itemBuilder: (ctx, idx) {
            final diaNum = idx - offset + 1;
            if (diaNum < 1 || diaNum > diasEnMes) {
              return const SizedBox.shrink();
            }
            final iso = _fmtFechaIso(DateTime(mes.year, mes.month, diaNum));
            final esHoy = iso == hoyStr;
            final esSel = iso == diaSeleccionadoIso;
            final evs = eventos.where((e) => e.ocurreEnDia(iso)).toList();

            return InkWell(
              onTap: () => alElegirDia(iso),
              borderRadius: BorderRadius.circular(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: esSel
                          ? ColoresDoyang.tintaCinturonNegro
                          : ColoresDoyang.transparente,
                      shape: BoxShape.circle,
                      border: esHoy && !esSel
                          ? Border.all(
                              color: ColoresDoyang.tintaCinturonNegro,
                              width: 1.6,
                            )
                          : null,
                    ),
                    child: Text(
                      '$diaNum',
                      style: TipografiaDoyang.celda(
                        color: esSel
                            ? ColoresDoyang.superficieTatami
                            : ColoresDoyang.tintaPrincipal,
                        peso: esSel || esHoy ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      for (final ev in evs.take(3))
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: Color(ev.tipo.colorArgb),
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _LeyendaColoresCalendario extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: <Widget>[
        for (final t in TipoEventoCalendario.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: Color(t.colorArgb),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(t.etiqueta, style: TipografiaDoyang.metadato()),
            ],
          ),
      ],
    );
  }
}

class _TarjetaEventoLista extends StatelessWidget {
  final EventoCalendario evento;
  final MotorDoyang motor;
  final bool soloFamilia;
  final VoidCallback alTocar;

  const _TarjetaEventoLista({
    required this.evento,
    required this.motor,
    this.soloFamilia = false,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final color = Color(evento.tipo.colorArgb);
    final horario = evento.todoElDia
        ? 'Todo el día'
        : '${_fmtHoraAmPm(evento.horaInicioOpcional ?? '')} a ${_fmtHoraAmPm(evento.horaFinOpcional ?? '')}';
    final destinoTexto = evento.destino == DestinoEventoCalendario.general
        ? 'Toda la academia'
        : soloFamilia
            ? 'Para tu familia'
            : evento.destino == DestinoEventoCalendario.grupos
                ? motor.gruposAcademia
                    .where((g) => evento.gruposIds.contains(g.id))
                    .map((g) => g.nombre)
                    .join(', ')
                : '${evento.alumnosIds.length} alumno(s)';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: alTocar,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 4)),
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      evento.tipo.etiqueta,
                      style: TipografiaDoyang.metadato(
                        color: color,
                        peso: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      evento.titulo,
                      style: TipografiaDoyang.subtituloSeccion(),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      evento.lugarOpcional != null
                          ? '$horario · ${evento.lugarOpcional}'
                          : horario,
                      style: TipografiaDoyang.metadato(),
                    ),
                    if (destinoTexto.isNotEmpty)
                      Text(destinoTexto, style: TipografiaDoyang.metadato()),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModalNuevoEvento extends ConsumerStatefulWidget {
  final EventoCalendario? editar;
  final String? fechaInicialIso;

  const _ModalNuevoEvento({this.editar, this.fechaInicialIso});

  @override
  ConsumerState<_ModalNuevoEvento> createState() => _ModalNuevoEventoState();
}

class _ModalNuevoEventoState extends ConsumerState<_ModalNuevoEvento> {
  int _paso = 0;
  final _tituloCtrl = TextEditingController();
  final _lugarCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  TipoEventoCalendario _tipo = TipoEventoCalendario.claseEspecial;
  late String _fechaInicioIso;
  late String _fechaFinIso;
  bool _variosDias = false;
  bool _todoElDia = false;
  TimeOfDay _horaInicio = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _horaFin = const TimeOfDay(hour: 13, minute: 0);
  DestinoEventoCalendario _destino = DestinoEventoCalendario.general;
  final Set<String> _gruposSel = <String>{};
  final Set<String> _alumnosSel = <String>{};
  bool _avisarFamilias = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.editar;
    final baseFecha = widget.fechaInicialIso ?? hoyIso();
    if (e != null) {
      _tituloCtrl.text = e.titulo;
      _lugarCtrl.text = e.lugarOpcional ?? '';
      _descCtrl.text = e.descripcionOpcional ?? '';
      _tipo = e.tipo;
      _fechaInicioIso = e.fechaInicioIso;
      _fechaFinIso = e.fechaFinIso;
      _variosDias = e.fechaFinIso != e.fechaInicioIso;
      _todoElDia = e.todoElDia;
      _destino = e.destino;
      _gruposSel.addAll(e.gruposIds);
      _alumnosSel.addAll(e.alumnosIds);
      _avisarFamilias = e.avisarFamilias;
    } else {
      _fechaInicioIso = baseFecha;
      _fechaFinIso = baseFecha;
    }
  }

  @override
  void dispose() {
    _tituloCtrl.dispose();
    _lugarCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  String _fmtHora24(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _elegirFecha(bool esInicio) async {
    final base = DateTime.tryParse(esInicio ? _fechaInicioIso : _fechaFinIso) ??
        relojDoyang().toLocal();
    final elegida = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (elegida != null && mounted) {
      setState(() {
        final iso = _fmtFechaIso(elegida);
        if (esInicio) {
          _fechaInicioIso = iso;
          if (!_variosDias || _fechaFinIso.compareTo(iso) < 0) {
            _fechaFinIso = iso;
          }
        } else {
          _fechaFinIso = iso;
        }
      });
    }
  }

  Future<void> _elegirHora(bool esInicio) async {
    final elegida = await showTimePicker(
      context: context,
      initialTime: esInicio ? _horaInicio : _horaFin,
    );
    if (elegida != null && mounted) {
      setState(() {
        if (esInicio) {
          _horaInicio = elegida;
        } else {
          _horaFin = elegida;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final motor = estado.motor;
    final esInstructor = estado.rolActivo == RolUsuario.instructor;
    final grupos = motor.gruposVisiblesPara(
      rolActor: estado.rolActivo,
      instructorId: esInstructor ? 'inst-1' : null,
    );
    if (esInstructor && _destino == DestinoEventoCalendario.general) {
      _destino = DestinoEventoCalendario.grupos;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.editar == null ? 'NUEVO EVENTO' : 'EDITAR EVENTO',
                      style: TipografiaDoyang.tituloSeccion(),
                    ),
                    Text(
                      _paso == 0 ? 'Paso 1 de 2 · Datos' : 'Paso 2 de 2 · Para quién',
                      style: TipografiaDoyang.metadato(),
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
        ),
        LinearProgressIndicator(value: _paso == 0 ? 0.5 : 1.0),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: _paso == 0
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      TextField(
                        controller: _tituloCtrl,
                        decoration: const InputDecoration(labelText: 'Título del evento *'),
                      ),
                      const SizedBox(height: 12),
                      Text('Tipo', style: TipografiaDoyang.etiqueta()),
                      const SizedBox(height: 6),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 2,
                        childAspectRatio: 3.3,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        children: <Widget>[
                          for (final t in TipoEventoCalendario.values)
                            if (t != TipoEventoCalendario.aviso)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                backgroundColor: _tipo == t
                                    ? Color(t.colorArgb).withValues(alpha: 0.14)
                                    : null,
                                side: BorderSide(
                                  color: _tipo == t
                                      ? Color(t.colorArgb)
                                      : ColoresDoyang.bordePiedra,
                                  width: _tipo == t ? 2 : 1,
                                ),
                              ),
                              onPressed: () => setState(() => _tipo = t),
                              icon: Icon(
                                Icons.circle,
                                size: 12,
                                color: Color(t.colorArgb),
                              ),
                              label: Text(
                                t.etiqueta,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: () => _elegirFecha(true),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: _variosDias ? 'Fecha inicio' : 'Fecha',
                            suffixIcon: const Icon(Icons.calendar_today_outlined),
                          ),
                          child: Text(_fechaInicioIso),
                        ),
                      ),
                      CheckboxListTile(
                        value: _variosDias,
                        title: const Text('Dura varios días'),
                        onChanged: (v) => setState(() => _variosDias = v ?? false),
                      ),
                      if (_variosDias)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            onTap: () => _elegirFecha(false),
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'Fecha fin',
                                suffixIcon: Icon(Icons.calendar_today_outlined),
                              ),
                              child: Text(_fechaFinIso),
                            ),
                          ),
                        ),
                      CheckboxListTile(
                        value: _todoElDia,
                        title: const Text('Todo el día'),
                        onChanged: (v) => setState(() => _todoElDia = v ?? false),
                      ),
                      if (!_todoElDia)
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: InkWell(
                                onTap: () => _elegirHora(true),
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Empieza',
                                    suffixIcon: Icon(Icons.access_time),
                                  ),
                                  child: Text(_fmtHoraAmPm(_fmtHora24(_horaInicio))),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: InkWell(
                                onTap: () => _elegirHora(false),
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Termina',
                                    suffixIcon: Icon(Icons.access_time),
                                  ),
                                  child: Text(_fmtHoraAmPm(_fmtHora24(_horaFin))),
                                ),
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _lugarCtrl,
                        decoration: const InputDecoration(labelText: 'Lugar (opcional)'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Descripción (opcional)'),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          if (!esInstructor)
                            Expanded(
                              child: ChoiceChip(
                                label: const Text('General'),
                                selected: _destino == DestinoEventoCalendario.general,
                                onSelected: (_) => setState(
                                  () => _destino = DestinoEventoCalendario.general,
                                ),
                              ),
                            ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('Grupos'),
                              selected: _destino == DestinoEventoCalendario.grupos,
                              onSelected: (_) => setState(
                                () => _destino = DestinoEventoCalendario.grupos,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ChoiceChip(
                              label: const Text('Alumnos'),
                              selected: _destino == DestinoEventoCalendario.alumnos,
                              onSelected: (_) => setState(
                                () => _destino = DestinoEventoCalendario.alumnos,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_destino == DestinoEventoCalendario.grupos)
                        for (final g in grupos)
                          CheckboxListTile(
                            value: _gruposSel.contains(g.id),
                            title: Text(g.nombre),
                            subtitle: Text('${g.diasTexto} · ${g.horaInicio}-${g.horaFin} (${g.alumnosIds.length} alumnos)'),
                            onChanged: (v) => setState(() {
                              if (v == true) {
                                _gruposSel.add(g.id);
                              } else {
                                _gruposSel.remove(g.id);
                              }
                            }),
                          ),
                      if (_destino == DestinoEventoCalendario.alumnos)
                        ...<Widget>[
                          BuscadorAlumno(
                            llave: 'evento',
                            motor: motor,
                            etiqueta: 'Agregar alumno',
                            ocultar: _alumnosSel,
                            alElegir: (al) =>
                                setState(() => _alumnosSel.add(al.id)),
                          ),
                          const SizedBox(height: DimensionesDoyang.espacioSm),
                          Text(
                            _alumnosSel.isEmpty
                                ? 'Nadie elegido todavía.'
                                : _alumnosSel.length == 1
                                    ? '1 alumno elegido'
                                    : '${_alumnosSel.length} alumnos elegidos',
                            style: TipografiaDoyang.metadato(),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: <Widget>[
                              for (final al in motor.alumnosActivos
                                  .where((a) => _alumnosSel.contains(a.id)))
                                InputChip(
                                  key: Key('evento-alumno-${al.id}'),
                                  label: Text(al.nombreCompleto),
                                  deleteButtonTooltipMessage: 'Quitar',
                                  onDeleted: () =>
                                      setState(() => _alumnosSel.remove(al.id)),
                                ),
                            ],
                          ),
                        ],
                      SwitchListTile(
                        value: _avisarFamilias,
                        title: const Text('Avisar a las familias'),
                        subtitle: const Text('Notificación en Mi Doyang Familia'),
                        onChanged: (v) => setState(() => _avisarFamilias = v),
                      ),
                    ],
                  ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Text(
              _error!,
              style: TipografiaDoyang.celda(color: ColoresDoyang.selloHong),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            children: <Widget>[
              if (_paso == 1) ...<Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _paso = 0),
                    child: const Text('Atrás'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(
                      double.infinity,
                      DimensionesDoyang.altoBotonPrincipal,
                    ),
                    backgroundColor: ColoresDoyang.tintaCinturonNegro,
                  ),
                  onPressed: () {
                    if (_paso == 0) {
                      if (_tituloCtrl.text.trim().isEmpty) {
                        setState(() => _error = 'Escribe el título del evento.');
                        return;
                      }
                      if (!_todoElDia &&
                          _fechaFinIso == _fechaInicioIso &&
                          _fmtHora24(_horaFin).compareTo(_fmtHora24(_horaInicio)) <= 0) {
                        setState(() => _error = 'La hora de fin debe ser después del inicio.');
                        return;
                      }
                      setState(() {
                        _error = null;
                        _paso = 1;
                      });
                      return;
                    }
                    final ok = ctrl.guardarEventoCalendario(
                      id: widget.editar?.id,
                      titulo: _tituloCtrl.text,
                      tipo: _tipo,
                      fechaInicioIso: _fechaInicioIso,
                      fechaFinIso: _variosDias ? _fechaFinIso : _fechaInicioIso,
                      todoElDia: _todoElDia,
                      horaInicioOpcional: _todoElDia ? null : _fmtHora24(_horaInicio),
                      horaFinOpcional: _todoElDia ? null : _fmtHora24(_horaFin),
                      lugarOpcional: _lugarCtrl.text,
                      descripcionOpcional: _descCtrl.text,
                      destino: _destino,
                      gruposIds: _gruposSel.toList(),
                      alumnosIds: _alumnosSel.toList(),
                      avisarFamilias: _avisarFamilias,
                    );
                    if (ok && mounted) {
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Evento guardado')),
                      );
                    } else if (mounted) {
                      setState(() => _error = ref.read(controladorDoyangProvider).avisoError);
                    }
                  },
                  child: Text(_paso == 0 ? 'Siguiente' : 'Guardar evento'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PantallaDetalleEvento extends ConsumerWidget {
  final EventoCalendario evento;
  final bool soloLecturaFamilia;
  final String? nombreHijoContexto;

  const _PantallaDetalleEvento({
    required this.evento,
    this.soloLecturaFamilia = false,
    this.nombreHijoContexto,
  });

  Future<void> _exportarIcs(BuildContext context, String academiaNombre) async {
    final ics = evento.generarIcs(nombreAcademia: academiaNombre);
    if (kIsWeb) {
      await Clipboard.setData(ClipboardData(text: ics));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Evento .ics copiado')),
        );
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    final archivo = File('${dir.path}/evento_${evento.id}.ics');
    await archivo.writeAsString(ics);
    await Share.shareXFiles(<XFile>[XFile(archivo.path, mimeType: 'text/calendar')]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final puedeEditar = !soloLecturaFamilia &&
        puedeModificarEventoCalendario(
          evento: evento,
          rolActor: estado.rolActivo,
          actorUsuarioId: estado.rolActivo == RolUsuario.dueno ? 'dueno-1' : 'inst-1',
        );

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      appBar: AppBar(
        backgroundColor: ColoresDoyang.tintaCinturonNegro,
        foregroundColor: ColoresDoyang.superficieTatami,
        title: const Text('EVENTO'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          Text(
            evento.tipo.etiqueta,
            style: TipografiaDoyang.etiqueta(color: Color(evento.tipo.colorArgb)),
          ),
          const SizedBox(height: 4),
          Text(evento.titulo.toUpperCase(), style: TipografiaDoyang.tituloSeccion()),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Fecha: ${evento.fechaInicioIso == evento.fechaFinIso ? _fmtFechaLarga(evento.fechaInicioIso) : '${evento.fechaInicioIso} al ${evento.fechaFinIso}'}'),
                  const SizedBox(height: 6),
                  Text('Hora: ${evento.todoElDia ? 'Todo el día' : '${_fmtHoraAmPm(evento.horaInicioOpcional ?? '')} a ${_fmtHoraAmPm(evento.horaFinOpcional ?? '')}'}'),
                  if (evento.lugarOpcional != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Text('Lugar: ${evento.lugarOpcional}'),
                  ],
                  if (evento.descripcionOpcional != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Text('Descripción: ${evento.descripcionOpcional}'),
                  ],
                  if (nombreHijoContexto != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Text('Para: $nombreHijoContexto'),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (soloLecturaFamilia)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, DimensionesDoyang.altoBotonPrincipal),
                backgroundColor: ColoresDoyang.tintaCinturonNegro,
              ),
              onPressed: () => _exportarIcs(context, estado.motor.academia.nombre),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Agregar a mi calendario'),
            )
          else ...<Widget>[
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: evento.textoAvisoWhatsapp()),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Aviso copiado para WhatsApp')),
                  );
                }
              },
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copiar aviso para WhatsApp'),
            ),
            if (puedeEditar) ...<Widget>[
              const SizedBox(height: 8),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: ColoresDoyang.selloHong),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('Eliminar evento'),
                      content: Text('¿Eliminar "${evento.titulo}"?'),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () => Navigator.of(dCtx).pop(false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: ColoresDoyang.selloHong),
                          onPressed: () => Navigator.of(dCtx).pop(true),
                          child: const Text('Eliminar'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted) {
                    ctrl.eliminarEventoCalendario(evento.id);
                    Navigator.of(context).pop();
                  }
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Eliminar evento'),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, DimensionesDoyang.altoBotonPrincipal),
                  backgroundColor: ColoresDoyang.tintaCinturonNegro,
                ),
                onPressed: () => mostrarModalNuevoEvento(context, editar: evento),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar evento'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
