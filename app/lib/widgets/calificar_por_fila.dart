import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../theme/tema_doyang.dart';

/// Datos de un alumno que la tarjeta necesita mostrar.
typedef DatosAlumnoExamen = ({String nombre, GradoCinta grado});

/// Calificación por fila para la Galaxy Tab del sinodal.
///
/// - Muestra 5 alumnos a la vez y una sección de la hoja.
/// - Deslizar con el dedo hacia un lado pasa a los siguientes 5 (o regresa).
/// - El S Pen solo escribe: nunca mueve la fila.
/// - Si se suelta antes de un cuarto de pantalla, la fila regresa a su lugar.
/// - En la última fila se ofrece pasar a la siguiente sección desde la fila 1.
class CalificarPorFila extends StatefulWidget {
  final ConvocatoriaExamen convocatoria;
  final int bloque;

  /// Todas las inscripciones de la convocatoria (se filtran por bloque).
  final List<InscripcionExamen> inscripciones;
  final DatosAlumnoExamen Function(InscripcionExamen) datosDe;
  final void Function(InscripcionExamen insc, SeccionExamen seccion, double calificacion)
      alCalificar;

  /// Toca la tarjeta de un alumno para escribir un comentario (teclado o S Pen).
  final void Function(InscripcionExamen insc, SeccionExamen seccion)? alComentar;

  const CalificarPorFila({
    super.key,
    required this.convocatoria,
    required this.bloque,
    required this.inscripciones,
    required this.datosDe,
    required this.alCalificar,
    this.alComentar,
  });

  @override
  State<CalificarPorFila> createState() => _CalificarPorFilaState();
}

class _CalificarPorFilaState extends State<CalificarPorFila> {
  static const _duracion = Duration(milliseconds: 300);
  static const _curva = Curves.easeOutCubic;

  final _origen = _OrigenArrastre();
  late final PageController _paginas = PageController();
  SeccionExamen _seccion = SeccionExamen.soguiKisul;
  int _filaActual = 0;
  String? _aviso;
  Timer? _ocultarAviso;

  @override
  void dispose() {
    _ocultarAviso?.cancel();
    _paginas.dispose();
    super.dispose();
  }

  List<List<InscripcionExamen>> get _filas =>
      filasDeBloqueExamen(widget.inscripciones, widget.bloque);

  bool get _sinAnimaciones => MediaQuery.of(context).disableAnimations;

  void _irAFila(int fila) {
    if (_sinAnimaciones) {
      _paginas.jumpToPage(fila);
    } else {
      _paginas.animateToPage(fila, duration: _duracion, curve: _curva);
    }
  }

  void _alCambiarFila(int fila, List<List<InscripcionExamen>> filas) {
    HapticFeedback.selectionClick();
    final f = filas[fila];
    setState(() {
      _filaActual = fila;
      _aviso = '${f.first.numeroOpcional} a ${f.last.numeroOpcional} · '
          'Fila ${fila + 1} de ${filas.length} · Sigues en ${_seccion.descripcion}';
    });
    _ocultarAviso?.cancel();
    _ocultarAviso = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _aviso = null);
    });
  }

  SeccionExamen? get _siguienteSeccion {
    final i = SeccionExamen.values.indexOf(_seccion);
    return i + 1 < SeccionExamen.values.length ? SeccionExamen.values[i + 1] : null;
  }

  void _cambiarSeccion(SeccionExamen seccion) {
    setState(() {
      _seccion = seccion;
      _filaActual = 0;
    });
    if (_paginas.hasClients) _paginas.jumpToPage(0);
  }

  @override
  Widget build(BuildContext context) {
    final filas = _filas;
    final bloque = widget.convocatoria.bloque(widget.bloque);
    final firmado = bloque?.firmado ?? false;

    if (filas.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          'Este bloque todavía no tiene alumnos con número. '
          'Acomódalos en la computadora de recepción.',
          style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
        ),
      );
    }
    final filaActual = _filaActual.clamp(0, filas.length - 1);
    final fila = filas[filaActual];
    final ultimaFila = filaActual == filas.length - 1;
    final siguiente = _siguienteSeccion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Encabezado: bloque, fila y rango de números
        AnimatedSwitcher(
          duration: _sinAnimaciones ? Duration.zero : _duracion,
          child: Text(
            'Bloque ${widget.bloque} · Fila ${filaActual + 1} de ${filas.length} · '
            '${fila.first.numeroOpcional} a ${fila.last.numeroOpcional}',
            key: ValueKey<int>(filaActual),
            style: TipografiaDoyang.subtituloSeccion(),
          ),
        ),
        const SizedBox(height: 8),
        _SelectorSeccion(seccion: _seccion, alElegir: _cambiarSeccion),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                firmado
                    ? 'Bloque firmado: las calificaciones ya no cambian.'
                    : 'Desliza con el dedo para pasar a los siguientes 5. El S Pen solo escribe.',
                style: TipografiaDoyang.metadato(),
              ),
            ),
            _Paginador(
              actual: filaActual,
              completas: <bool>[
                for (final f in filas) filaCalificadaEnSeccion(f, _seccion),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (aviso) {
              // El desplazamiento dentro de una tarjeta no es un cambio de fila.
              if (aviso.depth != 0) return false;
              if (_paginas.hasClients && _paginas.position.haveDimensions) {
                _origen.pagina = (_paginas.page ?? 0).roundToDouble();
              }
              return false;
            },
            child: ScrollConfiguration(
              behavior: const _SoloDedo(),
              child: PageView.builder(
                controller: _paginas,
                // Sin esto PageView pone su propia física encima y exige media pantalla.
                pageSnapping: false,
                physics: _FisicaUnCuarto(origen: _origen),
                itemCount: filas.length,
                onPageChanged: (i) => _alCambiarFila(i, filas),
                itemBuilder: (context, indiceFila) {
                  final alumnosFila = filas[indiceFila];
                  return AnimatedBuilder(
                    animation: _paginas,
                    builder: (context, _) {
                      // Efecto escalonado: cada tarjeta se desplaza un poco más
                      // que la anterior al entrar o salir (unos 35 ms de diferencia).
                      final pagina = _paginas.hasClients && _paginas.position.haveDimensions
                          ? (_paginas.page ?? 0)
                          : 0.0;
                      final delta = pagina - indiceFila;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (var i = 0; i < alumnosPorFilaExamen; i++)
                            Expanded(
                              child: i < alumnosFila.length
                                  ? Transform.translate(
                                      offset: Offset(
                                        _sinAnimaciones ? 0 : -delta * i * 14,
                                        0,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 5),
                                        child: _TarjetaCalificacion(
                                          insc: alumnosFila[i],
                                          datos: widget.datosDe(alumnosFila[i]),
                                          seccion: _seccion,
                                          bloqueado: firmado,
                                          alCalificar: (v) =>
                                              widget.alCalificar(alumnosFila[i], _seccion, v),
                                          alComentar: widget.alComentar == null
                                              ? null
                                              : () => widget.alComentar!(alumnosFila[i], _seccion),
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
        if (_aviso != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _aviso!,
              textAlign: TextAlign.center,
              style: TipografiaDoyang.celda(peso: FontWeight.w600),
            ),
          ),
        const SizedBox(height: 10),
        // Botones para quien prefiera no deslizar
        Row(
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: filaActual == 0 ? null : () => _irAFila(filaActual - 1),
              icon: const Icon(Icons.chevron_left_rounded),
              label: const Text('Fila anterior'),
            ),
            const Spacer(),
            if (!ultimaFila)
              FilledButton.icon(
                onPressed: () => _irAFila(filaActual + 1),
                icon: const Icon(Icons.chevron_right_rounded),
                label: Text(
                  'Fila ${filaActual + 2} · '
                  '${filas[filaActual + 1].first.numeroOpcional} a '
                  '${filas[filaActual + 1].last.numeroOpcional}',
                ),
              )
            else if (siguiente != null)
              FilledButton.icon(
                onPressed: () => _cambiarSeccion(siguiente),
                icon: const Icon(Icons.chevron_right_rounded),
                label: Text('${siguiente.descripcion} · desde la fila 1'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Solo el dedo desliza la fila; el S Pen (stylus) y el mouse no.
class _SoloDedo extends MaterialScrollBehavior {
  const _SoloDedo();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{PointerDeviceKind.touch};
}

/// Página en la que empezó el arrastre (la llena el NotificationListener).
class _OrigenArrastre {
  double? pagina;
}

/// Cambia de fila al pasar un cuarto de pantalla o con un deslizón rápido;
/// si no, la fila regresa a su lugar. Animación corta (unos 300 ms).
class _FisicaUnCuarto extends PageScrollPhysics {
  final _OrigenArrastre origen;

  const _FisicaUnCuarto({required this.origen, super.parent});

  @override
  _FisicaUnCuarto applyTo(ScrollPhysics? ancestor) =>
      _FisicaUnCuarto(origen: origen, parent: buildParent(ancestor));

  @override
  SpringDescription get spring =>
      SpringDescription.withDampingRatio(mass: 0.5, stiffness: 320, ratio: 1.0);

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if ((velocity <= 0.0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0.0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final ancho = position.viewportDimension;
    if (ancho <= 0) return super.createBallisticSimulation(position, velocity);
    final tolerancia = toleranceFor(position);
    final pagina = position.pixels / ancho;
    final inicio = origen.pagina ?? pagina.roundToDouble();
    double destino;
    if (velocity > tolerancia.velocity * 20) {
      destino = inicio + 1;
    } else if (velocity < -tolerancia.velocity * 20) {
      destino = inicio - 1;
    } else if (pagina - inicio >= 0.25) {
      destino = inicio + 1;
    } else if (inicio - pagina >= 0.25) {
      destino = inicio - 1;
    } else {
      destino = inicio;
    }
    final maxPagina = position.maxScrollExtent / ancho;
    destino = destino.clamp(0.0, maxPagina);
    final objetivo = destino * ancho;
    if ((objetivo - position.pixels).abs() < tolerancia.distance) return null;
    return ScrollSpringSimulation(spring, position.pixels, objetivo, velocity, tolerance: tolerancia);
  }
}

class _SelectorSeccion extends StatelessWidget {
  final SeccionExamen seccion;
  final ValueChanged<SeccionExamen> alElegir;

  const _SelectorSeccion({required this.seccion, required this.alElegir});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (final s in SeccionExamen.values)
          ChoiceChip(
            label: Text('${s.nombre} · ${s.descripcion}'),
            selected: s == seccion,
            onSelected: (_) => alElegir(s),
          ),
      ],
    );
  }
}

class _Paginador extends StatelessWidget {
  final int actual;
  final List<bool> completas;

  const _Paginador({required this.actual, required this.completas});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < completas.length; i++)
          Container(
            margin: const EdgeInsets.only(left: 4),
            width: i == actual ? 22 : 12,
            height: 8,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(4)),
              color: i == actual
                  ? ColoresDoyang.azulChung
                  : completas[i]
                      ? ColoresDoyang.jadeAprobado
                      : ColoresDoyang.ambarTatami,
            ),
          ),
      ],
    );
  }
}

class _TarjetaCalificacion extends StatelessWidget {
  static const _valores = <double>[5, 6, 7, 8, 9, 10];

  final InscripcionExamen insc;
  final DatosAlumnoExamen datos;
  final SeccionExamen seccion;
  final bool bloqueado;
  final ValueChanged<double> alCalificar;
  final VoidCallback? alComentar;

  const _TarjetaCalificacion({
    required this.insc,
    required this.datos,
    required this.seccion,
    required this.bloqueado,
    required this.alCalificar,
    this.alComentar,
  });

  @override
  Widget build(BuildContext context) {
    final ev = insc.evaluacionOpcional;
    final valor = ev?.calificaciones[seccion];
    final nota = ev?.notasPorSeccion[seccion];
    final double actual = valor ?? -1;
    final falta = actual < 0;
    final double entero = falta ? -1 : actual.floorToDouble();
    final medio = !falta && actual != entero;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(Radius.circular(DimensionesDoyang.radioBoton)),
        border: Border.all(
          color: falta ? ColoresDoyang.ambarTatami : ColoresDoyang.bordePiedra,
          width: falta ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${insc.numeroOpcional ?? ''}',
                  style: TipografiaDoyang.marcadorPrincipal(),
                ),
              ),
              if (alComentar != null && !bloqueado)
                IconButton(
                  onPressed: alComentar,
                  tooltip: 'Comentario',
                  icon: const Icon(Icons.edit_note_rounded),
                ),
            ],
          ),
          // Si no cabe (letra grande o nota larga) se desplaza solo esta parte;
          // el número y el estado de la calificación siempre quedan a la vista.
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    datos.nombre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TipografiaDoyang.celda(peso: FontWeight.w700),
                  ),
                  Text(datos.grado.nombre, style: TipografiaDoyang.metadato()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: <Widget>[
                      for (final v in _valores)
                        ChoiceChip(
                          label: Text(v.toStringAsFixed(0)),
                          selected: entero == v,
                          onSelected: bloqueado ? null : (_) => alCalificar(v),
                        ),
                      ChoiceChip(
                        label: const Text('+½'),
                        tooltip: 'Sumar medio punto',
                        selected: medio,
                        onSelected: bloqueado || falta || entero >= 10
                            ? null
                            : (_) => alCalificar(medio ? entero : entero + 0.5),
                      ),
                    ],
                  ),
                  if (nota != null && nota.isNotEmpty)
                    Text(
                      nota,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.metadato(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            falta ? 'Falta calificar' : 'Calificado: ${actual.toStringAsFixed(1)}',
            style: TipografiaDoyang.metadato(
              color: falta ? ColoresDoyang.ambarTatami : ColoresDoyang.jadeAprobado,
              peso: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
