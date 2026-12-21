import 'dart:async';
import 'dart:convert';
import 'dart:math' show min;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../theme/belt_widget.dart';
import '../theme/tema_doyang.dart';

/// Datos de un alumno que la tarjeta necesita mostrar.
typedef DatosAlumnoExamen = ({String nombre, GradoCinta grado});

/// Calificación por fila para la Galaxy Tab del sinodal.
///
/// - Muestra 5 alumnos a la vez (3 o 1 si la pantalla es angosta) y una sección
///   de la hoja.
/// - Deslizar con el dedo hacia un lado pasa a los siguientes (o regresa).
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

  /// Guarda un comentario inline desde el tablero del examen.
  final void Function(
    InscripcionExamen insc,
    SeccionExamen seccion,
    String comentario,
  )? alGuardarComentario;

  /// Reordena los alumnos del bloque y persiste el nuevo orden.
  final void Function(List<String> inscripcionIdsEnOrden)? alReordenar;

  /// Marca o desmarca al alumno destacado del bloque.
  final void Function(String inscripcionId)? alMarcarDestacado;

  /// Guarda el comentario general del bloque.
  final void Function(String comentario)? alGuardarComentarioGeneral;

  final String? academiaNombre;
  final String? academiaLogoBase64;

  const CalificarPorFila({
    super.key,
    required this.convocatoria,
    required this.bloque,
    required this.inscripciones,
    required this.datosDe,
    required this.alCalificar,
    this.alComentar,
    this.alGuardarComentario,
    this.alReordenar,
    this.alMarcarDestacado,
    this.alGuardarComentarioGeneral,
    this.academiaNombre,
    this.academiaLogoBase64,
  });

  @override
  State<CalificarPorFila> createState() => CalificarPorFilaState();
}

class CalificarPorFilaState extends State<CalificarPorFila> {
  /// La vista con la que se quedó (Tablero o Por fila), mientras la app esté
  /// abierta. Al principio, Por fila: se califica rubro por rubro (20 dic).
  @visibleForTesting
  static bool ultimaVistaTablero = false;

  static const _duracion = Duration(milliseconds: 300);
  static const _curva = Curves.easeOutCubic;

  final _origen = _OrigenArrastre();
  late final PageController _paginas = PageController();
  SeccionExamen _seccion = SeccionExamen.soguiKisul;
  int _filaActual = 0;
  bool _modoTablero = false;
  String? _aviso;
  Timer? _ocultarAviso;

  @override
  void initState() {
    super.initState();
    _modoTablero = widget.alReordenar != null && ultimaVistaTablero;
    if (!widget.convocatoria.rubrosActivos.contains(_seccion)) {
      _seccion = widget.convocatoria.rubrosActivos.first;
    }
  }

  @override
  void didUpdateWidget(CalificarPorFila oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Otro bloque u otro examen: se empieza por la primera fila.
    if (oldWidget.bloque != widget.bloque ||
        oldWidget.convocatoria.id != widget.convocatoria.id) {
      _filaActual = 0;
      _aviso = null;
      _seccion = widget.convocatoria.rubrosActivos.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _paginas.hasClients) _paginas.jumpToPage(0);
      });
    }
  }

  @override
  void dispose() {
    _ocultarAviso?.cancel();
    _paginas.dispose();
    super.dispose();
  }

  int _porFila = alumnosPorFilaExamen;

  void _alCalificarEnTarjeta(
    InscripcionExamen insc,
    List<InscripcionExamen> alumnosFila,
    int indiceFila,
    int totalFilas,
    double valor,
  ) {
    // Ya no pasa solo al siguiente alumno (pedido del 19 dic): el sinodal
    // decide cuándo deslizar o tocar "Siguiente".
    widget.alCalificar(insc, _seccion, valor);
  }

  /// En una tarjeta más angosta los botones de 48 dp quedarían uno por renglón.
  static int _alumnosQueCaben(double ancho) => ancho >= 840
      ? alumnosPorFilaExamen
      : ancho >= 520
          ? 3
          : 1;

  /// Al girar la tablet se queda en la fila del mismo alumno.
  void _ajustarPorFila(int nuevo) {
    if (nuevo == _porFila) return;
    final primero = _filaActual * _porFila;
    _porFila = nuevo;
    _filaActual = primero ~/ nuevo;
    final destino = _filaActual;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _paginas.hasClients) _paginas.jumpToPage(destino);
    });
  }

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
      _aviso = '${_rango(f)} · '
          '${_porFila == 1 ? 'Alumno' : 'Fila'} ${fila + 1} de ${filas.length} · Sigues en ${_seccion.descripcion}';
    });
    _ocultarAviso?.cancel();
    _ocultarAviso = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _aviso = null);
    });
  }

  static String _rango(List<InscripcionExamen> fila) => fila.length == 1
      ? '${fila.first.numeroOpcional}'
      : '${fila.first.numeroOpcional} a ${fila.last.numeroOpcional}';

  SeccionExamen? get _siguienteSeccion {
    final activos = widget.convocatoria.rubrosActivos;
    final i = activos.indexOf(_seccion);
    return i >= 0 && i + 1 < activos.length ? activos[i + 1] : null;
  }

  void _cambiarSeccion(SeccionExamen seccion) {
    setState(() {
      _seccion = seccion;
      _filaActual = 0;
    });
    if (_paginas.hasClients) _paginas.jumpToPage(0);
  }

  void _elegirVista(bool tablero) {
    ultimaVistaTablero = tablero;
    setState(() {
      _modoTablero = tablero;
      _filaActual = 0;
    });
  }

  bool _tieneNota(InscripcionExamen i, SeccionExamen s) =>
      i.evaluacionOpcional?.calificaciones.containsKey(s) ?? false;

  /// Lleva con el siguiente alumno sin nota: primero en este rubro (después de
  /// la fila en pantalla y luego desde el principio) y si ya no falta nadie, en
  /// el siguiente rubro.
  void irAlSiguienteSinCalificar() {
    final filas = filasDeBloqueExamen(
      widget.inscripciones,
      widget.bloque,
      porFila: _porFila,
    );
    if (filas.isEmpty) return;
    final activos = widget.convocatoria.rubrosActivos;
    final desde = activos.indexOf(_seccion);
    for (var k = 0; k < activos.length; k++) {
      final s = activos[(desde + k) % activos.length];
      final inicio = k == 0 && !_modoTablero ? _filaActual + 1 : 0;
      for (var n = 0; n < filas.length; n++) {
        final f = (inicio + n) % filas.length;
        if (filas[f].every((i) => _tieneNota(i, s))) continue;
        setState(() {
          _modoTablero = false;
          _seccion = s;
          _filaActual = f;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _paginas.hasClients) _paginas.jumpToPage(f);
        });
        return;
      }
    }
  }

  /// 19 · Abre la ventana de calificar de un alumno. Al cerrarla se queda en la
  /// vista que se estaba usando (Tablero o Por fila), en el mismo lugar.
  Future<void> _abrirVentana(InscripcionExamen insc) {
    final celular = MediaQuery.sizeOf(context).width < 600;
    return showDialog<bool>(
      context: context,
      useSafeArea: !celular,
      builder: (_) => _VentanaCalificarAlumno(
        insc: insc,
        datos: widget.datosDe(insc),
        firmado: widget.convocatoria.bloque(widget.bloque)?.firmado ?? false,
        bloqueDatos: widget.convocatoria.bloque(widget.bloque),
        numeroBloque: widget.bloque,
        rubrosActivos: widget.convocatoria.rubrosActivos,
        academiaNombre: widget.academiaNombre,
        academiaLogoBase64: widget.academiaLogoBase64,
        convocatoriaTitulo: widget.convocatoria.titulo,
        pantallaCompleta: celular,
        alCalificar: widget.alCalificar,
        alGuardarComentario: widget.alGuardarComentario,
        alMarcarDestacado: widget.alMarcarDestacado,
      ),
    );
  }

  Future<void> _editarComentarioGeneral(String actual) async {
    final guardado = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoComentarioGeneralBloque(
        bloque: widget.bloque,
        inicial: actual,
      ),
    );
    if (guardado != null) {
      widget.alGuardarComentarioGeneral?.call(guardado);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, medidas) {
          _ajustarPorFila(_alumnosQueCaben(medidas.maxWidth));
          return _construir(
            context,
            angosto: medidas.maxWidth < 520,
            unRenglon: medidas.maxWidth < 1100,
          );
        },
      );

  Widget _construir(
    BuildContext context, {
    required bool angosto,
    required bool unRenglon,
  }) {
    final filas = filasDeBloqueExamen(
      widget.inscripciones,
      widget.bloque,
      porFila: _porFila,
    );
    final bloque = widget.convocatoria.bloque(widget.bloque);
    final firmado = bloque?.firmado ?? false;

    if (filas.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          widget.inscripciones.any((i) => i.bloqueOpcional == widget.bloque)
              ? 'Todos los alumnos de este bloque están marcados con falta. Si '
                  'alguno llegó, pide en recepción que lo corrijan.'
              : 'Este bloque todavía no tiene alumnos con número. '
                  'Acomódalos en la computadora de recepción.',
          style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
        ),
      );
    }
    final filaActual = _filaActual.clamp(0, filas.length - 1);
    final fila = filas[filaActual];
    final ultimaFila = filaActual == filas.length - 1;
    final siguiente = _siguienteSeccion;

    final delBloqueOrdenados = widget.inscripciones
        .where((i) => i.bloqueOpcional == widget.bloque && !i.falto)
        .toList()
      ..sort(
        (a, b) =>
            (a.numeroOpcional ?? 1 << 30).compareTo(b.numeroOpcional ?? 1 << 30),
      );

    if (_modoTablero) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Tablero · Bloque ${widget.bloque} (${delBloqueOrdenados.length} alumnos)',
                  style: TipografiaDoyang.subtituloSeccion(
                    color: ColoresDoyang.tintaPrincipal,
                  ),
                ),
              ),
              SegmentedButton<bool>(
                segments: const <ButtonSegment<bool>>[
                  ButtonSegment<bool>(
                    value: true,
                    icon: Icon(Icons.grid_view_rounded, size: 18),
                    label: Text('Tablero'),
                  ),
                  ButtonSegment<bool>(
                    value: false,
                    icon: Icon(Icons.view_carousel_outlined, size: 18),
                    label: Text('Por fila'),
                  ),
                ],
                selected: <bool>{_modoTablero},
                onSelectionChanged: (sel) => _elegirVista(sel.first),
              ),
            ],
          ),
          const SizedBox(height: DimensionesDoyang.espacioXs),
          _Avance(
            hechos: delBloqueOrdenados
                .where((i) =>
                    i.evaluacionOpcional?.tieneResultadoPara(
                      widget.convocatoria.rubrosActivos,
                    ) ??
                    false)
                .length,
            total: delBloqueOrdenados.length,
            alIrAlQueFalta: firmado ? null : irAlSiguienteSinCalificar,
          ),
          const SizedBox(height: DimensionesDoyang.espacioSm),
          Expanded(
            child: _TableroBloqueExamen(
              alumnos: delBloqueOrdenados,
              datosDe: widget.datosDe,
              firmado: firmado,
              numerosFijos: widget.convocatoria.numerosFijos,
              bloqueDatos: bloque,
              rubrosActivos: widget.convocatoria.rubrosActivos,
              alReordenar: widget.alReordenar,
              alMarcarDestacado: widget.alMarcarDestacado,
              alTocarAlumno: (indice) =>
                  _abrirVentana(delBloqueOrdenados[indice]),
            ),
          ),
          if (widget.alGuardarComentarioGeneral != null) ...<Widget>[
            const SizedBox(height: 8),
            _RecuadroComentarioGeneralBloque(
              comentario: bloque?.comentarioGeneralOpcional ?? '',
              bloqueado: firmado,
              onEditar: () => _editarComentarioGeneral(
                bloque?.comentarioGeneralOpcional ?? '',
              ),
            ),
          ],
        ],
      );
    }

    final cambiarVista = SegmentedButton<bool>(
              segments: const <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: true,
                  icon: Icon(Icons.grid_view_rounded, size: 18),
                  label: Text('Tablero'),
                ),
                ButtonSegment<bool>(
                  value: false,
                  icon: Icon(Icons.view_carousel_outlined, size: 18),
                  label: Text('Por fila'),
                ),
              ],
              selected: <bool>{_modoTablero},
              onSelectionChanged: (sel) => _elegirVista(sel.first),
            );
    final titulo = AnimatedSwitcher(
          duration: _sinAnimaciones ? Duration.zero : _duracion,
          layoutBuilder: (actual, anteriores) => Stack(
            alignment: Alignment.centerLeft,
            children: <Widget>[...anteriores, ?actual],
          ),
          child: Text(
            'Bloque ${widget.bloque} · ${_porFila == 1 ? 'Alumno' : 'Fila'} ${filaActual + 1} de ${filas.length} · ${_rango(fila)}',
            key: ValueKey<int>(filaActual),
            style: TipografiaDoyang.subtituloSeccion(),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Encabezado: bloque, fila, rango de números y la vista. En el celular no
        // caben en un renglón.
        Flex(
          direction: angosto ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: angosto
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          mainAxisSize: angosto ? MainAxisSize.min : MainAxisSize.max,
          children: <Widget>[
            if (widget.alReordenar != null && angosto)
              Align(alignment: Alignment.centerRight, child: cambiarVista),
            if (angosto) titulo else Expanded(child: titulo),
            if (widget.alReordenar != null && !angosto) cambiarVista,
          ],
        ),
        const SizedBox(height: 8),
        _SelectorSeccion(
          seccion: _seccion,
          rubrosActivos: widget.convocatoria.rubrosActivos,
          alElegir: _cambiarSeccion,
          enUnRenglon: unRenglon,
        ),
        const SizedBox(height: 8),
        _Avance(
          hechos:
              delBloqueOrdenados.where((i) => _tieneNota(i, _seccion)).length,
          total: delBloqueOrdenados.length,
          rubro: _seccion.descripcion,
          angosto: angosto,
          alIrAlQueFalta: firmado ||
                  delBloqueOrdenados.every((i) => widget
                      .convocatoria.rubrosActivos
                      .every((s) => _tieneNota(i, s)))
              ? null
              : irAlSiguienteSinCalificar,
        ),
        // En el celular el avance ya lo dice todo; solo sale si hay un aviso.
        if (!angosto || _aviso != null || firmado)
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                // Aquí y no en un renglón aparte, para no recorrer los botones.
                _aviso != null
                    ? _aviso!
                    : firmado
                    ? 'Bloque firmado: las calificaciones ya no cambian.'
                    : filas.length == 1
                    ? 'Toca un número para calificar.'
                    : angosto
                        ? 'Desliza para pasar al siguiente.'
                        : 'Desliza con el dedo para pasar a los siguientes. El S Pen solo escribe.',
                style: TipografiaDoyang.metadato(),
              ),
            ),
            if (!angosto) const SizedBox(width: DimensionesDoyang.espacioSm),
            if (!angosto) Flexible(
              child: _Paginador(
                unoPorFila: _porFila == 1,
                actual: filaActual,
                completas: <bool>[
                  for (final f in filas) filaCalificadaEnSeccion(f, _seccion),
                ],
              ),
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
                          for (var i = 0; i < _porFila; i++)
                            Expanded(
                              child: i < alumnosFila.length
                                  ? Transform.translate(
                                      offset: Offset(
                                        _sinAnimaciones ? 0 : -delta * i * 14,
                                        0,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 3),
                                        child: _TarjetaCalificacion(
                                          key: ValueKey<String>(
                                            '${alumnosFila[i].id}-${_seccion.clave}',
                                          ),
                                          insc: alumnosFila[i],
                                          datos: widget.datosDe(alumnosFila[i]),
                                          seccion: _seccion,
                                          bloqueado: firmado,
                                          alCalificar: (v) =>
                                              _alCalificarEnTarjeta(
                                            alumnosFila[i],
                                            alumnosFila,
                                            indiceFila,
                                            filas.length,
                                            v,
                                          ),
                                          alComentar: widget.alComentar == null
                                              ? null
                                              : () => widget.alComentar!(alumnosFila[i], _seccion),
                                          alAbrir: () =>
                                              _abrirVentana(alumnosFila[i]),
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
        const SizedBox(height: 10),
        // Botones para quien prefiera no deslizar
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: DimensionesDoyang.espacioSm,
          runSpacing: DimensionesDoyang.espacioSm,
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: filaActual == 0 ? null : () => _irAFila(filaActual - 1),
              icon: const Icon(Icons.chevron_left_rounded),
              label: Text(angosto ? 'Anterior' : 'Fila anterior'),
            ),
            if (!ultimaFila)
              FilledButton.icon(
                key: const Key('examen-siguiente'),
                onPressed: () => _irAFila(filaActual + 1),
                icon: const Icon(Icons.chevron_right_rounded),
                label: Text(
                  angosto
                      ? 'Sigue ${_rango(filas[filaActual + 1])}'
                      : 'Fila ${filaActual + 2} · ${_rango(filas[filaActual + 1])}',
                ),
              )
            else if (siguiente != null)
              FilledButton.icon(
                key: const Key('examen-siguiente'),
                onPressed: () => _cambiarSeccion(siguiente),
                icon: const Icon(Icons.chevron_right_rounded),
                label: Text(
                  angosto
                      ? siguiente.descripcion
                      : '${siguiente.descripcion} · desde la fila 1',
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Cuántos alumnos ya tienen nota y el botón para ir con el que falta.
class _Avance extends StatelessWidget {
  final int hechos;
  final int total;

  /// Rubro que se cuenta; sin él, son los alumnos ya completos.
  final String? rubro;
  final bool angosto;

  /// `null` si ya no falta nadie o el bloque está firmado.
  final VoidCallback? alIrAlQueFalta;

  const _Avance({
    required this.hechos,
    required this.total,
    required this.alIrAlQueFalta,
    this.rubro,
    this.angosto = false,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '$hechos de $total calificados${rubro == null ? '' : ' en $rubro'}',
                  key: const Key('examen-avance'),
                  style: TipografiaDoyang.celda(peso: FontWeight.w700),
                ),
                const SizedBox(height: DimensionesDoyang.espacioXs),
                ClipRRect(
                  borderRadius: BorderRadius.circular(DimensionesDoyang.espacioXs),
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : hechos / total,
                    minHeight: 6,
                    backgroundColor: ColoresDoyang.esqueletoCarga,
                    color: ColoresDoyang.jadeAprobado,
                  ),
                ),
              ],
            ),
          ),
          if (alIrAlQueFalta != null) ...<Widget>[
            const SizedBox(width: DimensionesDoyang.espacioSm),
            OutlinedButton(
              key: const Key('examen-ir-al-que-falta'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: alIrAlQueFalta,
              child: Text(angosto ? 'Sin calificar' : 'Ir al siguiente sin calificar'),
            ),
          ],
        ],
      );
}

/// Solo el dedo y el mouse deslizan la fila; el S Pen (stylus) nunca la mueve.
class _SoloDedo extends MaterialScrollBehavior {
  const _SoloDedo();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
      };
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
  final List<SeccionExamen> rubrosActivos;
  final ValueChanged<SeccionExamen> alElegir;
  final bool enUnRenglon;

  const _SelectorSeccion({
    required this.seccion,
    required this.rubrosActivos,
    required this.alElegir,
    required this.enUnRenglon,
  });

  @override
  Widget build(BuildContext context) {
    final opciones = <Widget>[
      for (final s in rubrosActivos)
        ChoiceChip(
          label: Text(
            enUnRenglon ? s.descripcion : '${s.nombre} · ${s.descripcion}',
          ),
          selected: s == seccion,
          onSelected: (_) => alElegir(s),
        ),
    ];
    if (!enUnRenglon) {
      return Wrap(spacing: 6, runSpacing: 6, children: opciones);
    }
    // En un celular, cinco opciones en varios renglones no dejan lugar a las
    // tarjetas: van en uno solo que se desliza.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(spacing: 6, children: opciones),
    );
  }
}

class _Paginador extends StatelessWidget {
  final int actual;
  final List<bool> completas;

  /// En el celular cada fila es un alumno, así que se cuenta por alumno.
  final bool unoPorFila;

  const _Paginador({
    required this.actual,
    required this.completas,
    required this.unoPorFila,
  });

  @override
  Widget build(BuildContext context) {
    final listas = completas.where((c) => c).length;
    return Semantics(
      label: '${unoPorFila ? 'Alumno' : 'Fila'} ${actual + 1} de ${completas.length}. '
          '$listas de ${completas.length} '
          '${unoPorFila ? 'alumnos ya calificados' : 'filas ya calificadas'} en esta sección.',
      excludeSemantics: true,
      // Con muchas filas los cuadritos ocuparían varios renglones y le quitarían
      // lugar a la tarjeta.
      child: completas.length > 8
          ? Text(
              '$listas de ${completas.length} '
              '${unoPorFila ? 'alumnos listos' : 'filas listas'}',
              textAlign: TextAlign.end,
              style: TipografiaDoyang.celda(peso: FontWeight.w700),
            )
          : Wrap(
        spacing: DimensionesDoyang.espacioXs,
        runSpacing: DimensionesDoyang.espacioXs,
        children: <Widget>[
          for (var i = 0; i < completas.length; i++)
            Container(
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              alignment: Alignment.center,
              width: 24,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(
                  Radius.circular(DimensionesDoyang.espacioXs),
                ),
                color: completas[i]
                    ? ColoresDoyang.fondoJadeSuave
                    : ColoresDoyang.superficieTatami,
                border: Border.all(
                  color: i == actual
                      ? ColoresDoyang.tintaCinturonNegro
                      : ColoresDoyang.bordeFuerte,
                  width: i == actual ? 2 : 1,
                ),
              ),
              // Completa = palomita; si no, el número de fila. No depende del color.
              child: completas[i]
                  ? const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: ColoresDoyang.jadeAprobado,
                    )
                  : Text('${i + 1}', style: TipografiaDoyang.metadato()),
            ),
        ],
      ),
    );
  }
}

class _TarjetaCalificacion extends StatefulWidget {
  final InscripcionExamen insc;
  final DatosAlumnoExamen datos;
  final SeccionExamen seccion;
  final bool bloqueado;
  final ValueChanged<double> alCalificar;
  final VoidCallback? alComentar;

  /// 19 · Abre la ventana de calificar de este alumno.
  final VoidCallback? alAbrir;

  const _TarjetaCalificacion({
    super.key,
    required this.insc,
    required this.datos,
    required this.seccion,
    required this.bloqueado,
    required this.alCalificar,
    this.alComentar,
    this.alAbrir,
  });

  @override
  State<_TarjetaCalificacion> createState() => _TarjetaCalificacionState();
}

class _TarjetaCalificacionState extends State<_TarjetaCalificacion> {
  /// Del 0 al 4 casi no se usan: se muestran solo cuando se piden, en lugar de
  /// las demás, para que los botones sigan cabiendo en dos renglones.
  /// `null`: las que correspondan a la nota puesta.
  bool? _verBajas;

  static const _botonesPorRenglon = 4;

  /// En la Galaxy Tab los botones caben de a cuatro solo si se juntan un poco.
  /// De a tres, el 10 y el +½ quedaban fuera de la tarjeta.
  static double _separacion(double ancho) {
    final libre =
        (ancho - _botonesPorRenglon * DimensionesDoyang.objetivoTactilMinimo) /
            (_botonesPorRenglon - 1);
    // Si ni juntos caben de a cuatro, juntarlos no sirve de nada.
    return libre < DimensionesDoyang.separacionMinimaTactil
        ? DimensionesDoyang.espacioXs
        : min(libre, DimensionesDoyang.espacioXs);
  }

  @override
  Widget build(BuildContext context) {
    final insc = widget.insc;
    final seccion = widget.seccion;
    final ev = insc.evaluacionOpcional;
    final valor = ev?.calificaciones[seccion];
    final nota = ev?.notasPorSeccion[seccion] ?? '';
    final general = ev?.observaciones ?? '';
    final entero = valor?.floor();
    final medio = valor != null && valor != valor.floorToDouble();
    final verBajas = _verBajas ?? (valor != null && valor < 5);
    final nombre = widget.datos.nombre;

    Widget boton(String texto, String accion, bool elegido, VoidCallback? alTocar) =>
        _BotonNota(
          texto: texto,
          etiqueta: '$accion a $nombre en ${seccion.descripcion}',
          elegido: elegido,
          alTocar: widget.bloqueado ? null : alTocar,
        );

    return Semantics(
      container: true,
      label: '${insc.numeroOpcional ?? ''}, $nombre, ${widget.datos.grado.nombre}. '
          '${valor == null ? 'Falta calificar' : 'Calificación ${_texto(valor)}'} '
          'en ${seccion.descripcion}.',
      child: Container(
        padding: const EdgeInsets.all(DimensionesDoyang.espacioSm),
        decoration: BoxDecoration(
          color: ColoresDoyang.superficieTatami,
          borderRadius:
              const BorderRadius.all(Radius.circular(DimensionesDoyang.radioBoton)),
          border: Border.all(
            color: valor == null
                ? ColoresDoyang.ambarTatami
                : ColoresDoyang.bordePiedra,
            width: valor == null ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: ExcludeSemantics(
                      child: Text(
                        '${insc.numeroOpcional ?? ''}',
                        style: TipografiaDoyang.marcadorPrincipal(),
                      ),
                    ),
                  ),
                ),
                if (widget.alComentar != null && !widget.bloqueado)
                  IconButton(
                    onPressed: widget.alComentar,
                    tooltip: 'Comentario para $nombre',
                    icon: const Icon(Icons.edit_note_rounded),
                  ),
              ],
            ),
            // Si no cabe (letra grande o nota larga) se desplaza solo esta parte;
            // el número y el estado de la calificación siempre quedan a la vista.
            Expanded(
              child: SingleChildScrollView(
                // Lugar para el anillo de foco, que va por fuera del botón.
                padding: const EdgeInsets.all(DimensionesDoyang.anilloFoco),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (widget.alAbrir != null)
                      InkWell(
                        key: Key('abrir-ventana-${insc.id}'),
                        onTap: widget.alAbrir,
                        borderRadius: BorderRadius.circular(6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              nombre,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TipografiaDoyang.celda(
                                peso: FontWeight.w700,
                              ).copyWith(decoration: TextDecoration.underline),
                            ),
                          ),
                        ),
                      )
                    else
                      ExcludeSemantics(
                        child: Text(
                          nombre,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.celda(peso: FontWeight.w700),
                        ),
                      ),
                    const SizedBox(height: DimensionesDoyang.espacioXs),
                    ExcludeSemantics(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: BeltWidget(
                          grado: widget.datos.grado,
                          minimalista: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: DimensionesDoyang.espacioSm),
                    LayoutBuilder(
                      builder: (context, c) => Wrap(
                        spacing: _separacion(c.maxWidth),
                        runSpacing: DimensionesDoyang.espacioXs,
                        children: <Widget>[
                          if (!verBajas)
                            boton(
                              '0–4',
                              'Ver calificaciones de 0 a 4 para calificar',
                              false,
                              () => setState(() => _verBajas = true),
                            )
                          else
                            boton(
                              '5–10',
                              'Ver calificaciones de 5 a 10 para calificar',
                              false,
                              () => setState(() => _verBajas = false),
                            ),
                          for (var v = verBajas ? 0 : 5; v <= (verBajas ? 4 : 10); v++)
                            boton(
                              '$v',
                              'Poner $v',
                              entero == v,
                              () {
                                setState(() => _verBajas = null);
                                widget.alCalificar(v.toDouble());
                              },
                            ),
                          boton(
                            '+½',
                            medio ? 'Quitar medio punto' : 'Sumar medio punto',
                            medio,
                            valor == null || valor >= 10
                                ? null
                                : () => widget.alCalificar(
                                      medio
                                          ? valor.floorToDouble()
                                          : valor + 0.5,
                                    ),
                          ),
                        ],
                      ),
                    ),
                    if (nota.isNotEmpty) ...<Widget>[
                      const SizedBox(height: DimensionesDoyang.espacioXs),
                      Text(
                        nota,
                        style: TipografiaDoyang.celda(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                    ],
                    if (general.isNotEmpty) ...<Widget>[
                      const SizedBox(height: DimensionesDoyang.espacioXs),
                      Text(
                        'General: $general',
                        style: TipografiaDoyang.metadato(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: DimensionesDoyang.espacioXs),
            ExcludeSemantics(
              child: Text(
                valor == null ? 'Falta calificar' : 'Calificado: ${_texto(valor)}',
                style: TipografiaDoyang.celda(
                  color: valor == null
                      ? ColoresDoyang.ambarTatami
                      : ColoresDoyang.jadeAprobado,
                  peso: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _texto(double v) => v.toStringAsFixed(1);
}

/// Un número que se toca para calificar: 48 dp, y el elegido se llena de color
/// con el número en blanco, para distinguirlo de lejos.
class _BotonNota extends StatefulWidget {
  final String texto;
  final String etiqueta;
  final bool elegido;
  final VoidCallback? alTocar;

  const _BotonNota({
    required this.texto,
    required this.etiqueta,
    required this.elegido,
    required this.alTocar,
  });

  @override
  State<_BotonNota> createState() => _BotonNotaState();
}

class _BotonNotaState extends State<_BotonNota> {
  bool _conFoco = false;

  @override
  Widget build(BuildContext context) {
    final _BotonNota(:texto, :etiqueta, :elegido, :alTocar) = widget;
    const forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(DimensionesDoyang.radioInterno)),
    );
    return Semantics(
      button: true,
      selected: elegido,
      enabled: alTocar != null,
      label: etiqueta,
      excludeSemantics: true,
      onTap: alTocar,
      child: Material(
        color: elegido
            ? ColoresDoyang.tintaCinturonNegro
            : alTocar == null
                ? ColoresDoyang.superficieAlterna
                : ColoresDoyang.papelDobok,
        shape: forma.copyWith(
          side: BorderSide(
            color: _conFoco
                ? ColoresDoyang.bordeActivo
                : elegido
                    ? ColoresDoyang.tintaCinturonNegro
                    : ColoresDoyang.bordeFuerte,
            width: _conFoco ? DimensionesDoyang.anilloFoco : 1,
            // Por fuera del botón: sobre el elegido, que es oscuro, no se vería.
            strokeAlign: _conFoco
                ? BorderSide.strokeAlignOutside
                : BorderSide.strokeAlignInside,
          ),
        ),
        child: InkWell(
          customBorder: forma,
          onFocusChange: (f) => setState(() => _conFoco = f),
          onTap: alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: DimensionesDoyang.objetivoTactilMinimo,
              minHeight: DimensionesDoyang.objetivoTactilMinimo,
              maxWidth: DimensionesDoyang.objetivoTactilMinimo,
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                texto,
                style: TipografiaDoyang.cuerpo(
                  color: elegido
                      ? ColoresDoyang.superficieTatami
                      : alTocar == null
                          ? ColoresDoyang.tintaGrafito
                          : ColoresDoyang.tintaPrincipal,
                  peso: FontWeight.w700,
                ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TableroBloqueExamen extends StatelessWidget {
  final List<InscripcionExamen> alumnos;
  final DatosAlumnoExamen Function(InscripcionExamen) datosDe;
  final bool firmado;
  final bool numerosFijos;
  final BloqueExamen? bloqueDatos;
  final List<SeccionExamen> rubrosActivos;
  final void Function(List<String> idsEnOrden)? alReordenar;
  final void Function(String inscripcionId)? alMarcarDestacado;
  final void Function(int indice) alTocarAlumno;

  const _TableroBloqueExamen({
    required this.alumnos,
    required this.datosDe,
    required this.firmado,
    required this.numerosFijos,
    this.bloqueDatos,
    this.rubrosActivos = SeccionExamen.values,
    required this.alReordenar,
    this.alMarcarDestacado,
    required this.alTocarAlumno,
  });

  void _mover(int origen, int destino) {
    if (alReordenar == null || origen == destino) return;
    if (origen < 0 ||
        origen >= alumnos.length ||
        destino < 0 ||
        destino >= alumnos.length) {
      return;
    }
    final ids = alumnos.map((a) => a.id).toList();
    final movido = ids.removeAt(origen);
    ids.insert(destino, movido);
    alReordenar!(ids);
  }

  @override
  Widget build(BuildContext context) {
    final puedeReordenar = !firmado && !numerosFijos && alReordenar != null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columnas = constraints.maxWidth >= 960
            ? 4
            : constraints.maxWidth >= 600
                ? 3
                : 2;
        return GridView.builder(
          key: const Key('grid-tablero-examen'),
          itemCount: alumnos.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columnas,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: constraints.maxWidth < 600 ? 0.92 : 1.15,
          ),
          itemBuilder: (context, index) {
            final insc = alumnos[index];
            final datos = datosDe(insc);
            final eval = insc.evaluacionOpcional;
            final calificados = rubrosActivos
                .where((r) => eval?.calificaciones.containsKey(r) ?? false)
                .length;
            final completo = calificados >= rubrosActivos.length;
            final promedio = eval?.promedioPara(rubrosActivos);
            final esDestacado =
                bloqueDatos?.destacadoInscripcionIdOpcional == insc.id;
            double? promedioAnterior;
            if (bloqueDatos?.reabierto == true) {
              final rawEvals =
                  bloqueDatos?.respaldoAntesReabrirOpcional?['evaluaciones'];
              if (rawEvals is Map && rawEvals[insc.id] is Map) {
                final prev = EvaluacionExamen.fromJson(
                  Map<String, dynamic>.from(rawEvals[insc.id] as Map),
                );
                promedioAnterior = prev.promedioPara(rubrosActivos);
              }
            }
            final fueEditado = promedioAnterior != null &&
                promedio != null &&
                (promedioAnterior - promedio).abs() > 0.01;

            final tarjeta = DragTarget<int>(
              onWillAcceptWithDetails: (d) =>
                  puedeReordenar && d.data != index,
              onAcceptWithDetails: (d) => _mover(d.data, index),
              builder: (context, candidatos, _) {
                final resaltado = candidatos.isNotEmpty;
                return Card(
                  key: Key('tarjeta-tablero-${insc.id}'),
                  elevation: resaltado ? 3 : 0,
                  color: esDestacado
                      ? ColoresDoyang.fondoAmbarSuave
                      : completo
                          ? ColoresDoyang.fondoJadeSuave
                          : ColoresDoyang.superficieTatami,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      DimensionesDoyang.radioContenedor,
                    ),
                    side: BorderSide(
                      color: resaltado
                          ? ColoresDoyang.azulChung
                          : esDestacado
                              ? ColoresDoyang.ambarTatami
                              : completo
                                  ? ColoresDoyang.jadeAprobado
                                  : ColoresDoyang.bordePiedra,
                      width: (resaltado || esDestacado) ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      DimensionesDoyang.radioContenedor,
                    ),
                    onTap: () => alTocarAlumno(index),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: ColoresDoyang.tintaCinturonNegro,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '#${insc.numeroOpcional ?? index + 1}',
                                  style: TipografiaDoyang.etiqueta(
                                    color: ColoresDoyang.superficieTatami,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  completo ? 'Calificado' : '$calificados/${rubrosActivos.length}',
                                  textAlign: TextAlign.end,
                                  style: TipografiaDoyang.etiqueta(
                                    color: completo
                                        ? ColoresDoyang.jadeAprobado
                                        : ColoresDoyang.tintaGrafito,
                                  ),
                                ),
                              ),
                              if (alMarcarDestacado != null) ...<Widget>[
                                const SizedBox(width: 2),
                                InkWell(
                                  key: Key('tablero-estrella-${insc.id}'),
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: firmado
                                      ? null
                                      : () => alMarcarDestacado!(insc.id),
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      esDestacado
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      size: 20,
                                      color: esDestacado
                                          ? ColoresDoyang.ambarTatami
                                          : ColoresDoyang.tintaGrafito,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            datos.nombre,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TipografiaDoyang.cuerpo(
                              color: ColoresDoyang.tintaPrincipal,
                              peso: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          BeltWidget(
                            grado: datos.grado,
                            minimalista: true,
                          ),
                          const Spacer(),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  fueEditado
                                      ? 'Editado · ${promedioAnterior!.toStringAsFixed(1)} → ${promedio.toStringAsFixed(1)}'
                                      : promedio == null
                                          ? 'Prom: —'
                                          : '${firmado ? '🔒 ' : ''}Prom: ${promedio.toStringAsFixed(1)}',
                                  style: TipografiaDoyang.celda(
                                    color: fueEditado
                                        ? ColoresDoyang.ambarTatami
                                        : ColoresDoyang.tintaPrincipal,
                                    peso: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (puedeReordenar) ...<Widget>[
                                IconButton(
                                  key: Key('tablero-subir-${insc.id}'),
                                  tooltip: 'Subir lugar',
                                  visualDensity: VisualDensity.compact,
                                  iconSize: 18,
                                  onPressed: index > 0
                                      ? () => _mover(index, index - 1)
                                      : null,
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                ),
                                IconButton(
                                  key: Key('tablero-bajar-${insc.id}'),
                                  tooltip: 'Bajar lugar',
                                  visualDensity: VisualDensity.compact,
                                  iconSize: 18,
                                  onPressed: index + 1 < alumnos.length
                                      ? () => _mover(index, index + 1)
                                      : null,
                                  icon: const Icon(Icons.arrow_downward_rounded),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );

            if (!puedeReordenar) return tarjeta;
            return LongPressDraggable<int>(
              data: index,
              feedback: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(
                  DimensionesDoyang.radioContenedor,
                ),
                child: SizedBox(
                  width: 180,
                  height: 110,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      '#${insc.numeroOpcional ?? index + 1} · ${datos.nombre}',
                      style: TipografiaDoyang.cuerpo(
                        color: ColoresDoyang.tintaPrincipal,
                        peso: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              child: tarjeta,
            );
          },
        );
      },
    );
  }
}

/// 19 · Ventana de calificar (opción W2): un rubro a la vez con números
/// grandes. Al tocar un número se apunta esa calificación y pasa sola al
/// siguiente rubro que falta. Nada se manda hasta "Guardar y volver"; al
/// guardar se cierra y regresa a la vista que se estaba usando (Tablero o
/// Por fila).
///
/// PC y tablet: dos columnas (rubros a la izquierda, teclado de 6 por fila a la
/// derecha). Celular (`< 600 px`): pantalla completa con los rubros en píldoras
/// y teclado de 4 columnas.
class _VentanaCalificarAlumno extends StatefulWidget {
  final InscripcionExamen insc;
  final DatosAlumnoExamen datos;
  final bool firmado;
  final BloqueExamen? bloqueDatos;
  final int numeroBloque;
  final List<SeccionExamen> rubrosActivos;
  final String? academiaNombre;
  final String? academiaLogoBase64;
  final String? convocatoriaTitulo;
  final bool pantallaCompleta;
  final void Function(InscripcionExamen insc, SeccionExamen seccion, double calificacion)
      alCalificar;
  final void Function(
    InscripcionExamen insc,
    SeccionExamen seccion,
    String comentario,
  )? alGuardarComentario;
  final void Function(String inscripcionId)? alMarcarDestacado;

  const _VentanaCalificarAlumno({
    required this.insc,
    required this.datos,
    required this.firmado,
    required this.bloqueDatos,
    required this.numeroBloque,
    required this.rubrosActivos,
    required this.academiaNombre,
    required this.academiaLogoBase64,
    required this.convocatoriaTitulo,
    required this.pantallaCompleta,
    required this.alCalificar,
    this.alGuardarComentario,
    this.alMarcarDestacado,
  });

  @override
  State<_VentanaCalificarAlumno> createState() => _VentanaCalificarAlumnoState();
}

class _VentanaCalificarAlumnoState extends State<_VentanaCalificarAlumno> {
  late final Map<SeccionExamen, double> _notasOriginales;
  late final Map<SeccionExamen, String> _comentariosOriginales;
  late final Map<SeccionExamen, double> _notas;
  late final Map<SeccionExamen, String> _comentarios;
  late SeccionExamen _actual;
  late bool _destacado;
  final _comentarioCtrl = TextEditingController();
  bool _medio = false;
  bool _preguntando = false;

  List<SeccionExamen> get _rubros => widget.rubrosActivos;

  @override
  void initState() {
    super.initState();
    final ev = widget.insc.evaluacionOpcional;
    _notasOriginales = <SeccionExamen, double>{
      for (final s in _rubros)
        s: ?ev?.calificaciones[s],
    };
    _comentariosOriginales = <SeccionExamen, String>{
      for (final s in _rubros) s: ev?.notasPorSeccion[s] ?? '',
    };
    _notas = Map<SeccionExamen, double>.of(_notasOriginales);
    _comentarios = Map<SeccionExamen, String>.of(_comentariosOriginales);
    _actual = _rubros.firstWhere(
      (s) => !_notas.containsKey(s),
      orElse: () => _rubros.first,
    );
    _comentarioCtrl.text = _comentarios[_actual] ?? '';
    _destacado =
        widget.bloqueDatos?.destacadoInscripcionIdOpcional == widget.insc.id;
  }

  @override
  void dispose() {
    _comentarioCtrl.dispose();
    super.dispose();
  }

  bool get _hayCambios {
    _comentarios[_actual] = _comentarioCtrl.text;
    for (final s in _rubros) {
      if (_notas[s] != _notasOriginales[s]) return true;
      if ((_comentarios[s] ?? '').trim() != (_comentariosOriginales[s] ?? '').trim()) {
        return true;
      }
    }
    return false;
  }

  void _irA(SeccionExamen s) {
    setState(() {
      _comentarios[_actual] = _comentarioCtrl.text;
      _actual = s;
      _medio = false;
      _comentarioCtrl.text = _comentarios[s] ?? '';
    });
  }

  void _tocarNumero(int n) {
    if (widget.firmado) return;
    final valor = n + (_medio && n < 10 ? 0.5 : 0.0);
    _notas[_actual] = valor;
    _comentarios[_actual] = _comentarioCtrl.text;
    final i = _rubros.indexOf(_actual);
    // El siguiente que falte, empezando después del actual.
    SeccionExamen? siguiente;
    for (var k = 1; k < _rubros.length; k++) {
      final s = _rubros[(i + k) % _rubros.length];
      if (!_notas.containsKey(s)) {
        siguiente = s;
        break;
      }
    }
    setState(() => _medio = false);
    if (siguiente != null) _irA(siguiente);
  }

  void _anterior() {
    final i = _rubros.indexOf(_actual);
    if (i > 0) _irA(_rubros[i - 1]);
  }

  void _guardar() {
    _comentarios[_actual] = _comentarioCtrl.text;
    if (!widget.firmado) {
      for (final s in _rubros) {
        final v = _notas[s];
        if (v != null && v != _notasOriginales[s]) {
          widget.alCalificar(widget.insc, s, v);
        }
        final c = (_comentarios[s] ?? '').trim();
        if (widget.alGuardarComentario != null &&
            c != (_comentariosOriginales[s] ?? '').trim()) {
          widget.alGuardarComentario!(widget.insc, s, c);
        }
      }
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _cerrar() async {
    if (widget.firmado || !_hayCambios) {
      Navigator.of(context).pop(false);
      return;
    }
    if (_preguntando) return;
    _preguntando = true;
    final guardar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Guardar los cambios de este alumno?'),
        content: Text(
          'Calificaste o comentaste a ${widget.datos.nombre} y todavía no se guarda.',
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('calificar-descartar'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('No guardar'),
          ),
          FilledButton(
            key: const Key('calificar-guardar-al-cerrar'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    _preguntando = false;
    if (!mounted || guardar == null) return;
    if (guardar) {
      _guardar();
    } else {
      Navigator.of(context).pop(false);
    }
  }

  double? get _promedioParcial {
    final vals = <double>[
      for (final s in _rubros)
        ?_notas[s],
    ];
    if (vals.isEmpty) return null;
    return vals.reduce((a, b) => a + b) / vals.length;
  }

  double? _firmadaAntes(SeccionExamen s) {
    if (widget.bloqueDatos?.reabierto != true) return null;
    final raw = widget.bloqueDatos?.respaldoAntesReabrirOpcional?['evaluaciones'];
    if (raw is! Map || raw[widget.insc.id] is! Map) return null;
    final prev = EvaluacionExamen.fromJson(
      Map<String, dynamic>.from(raw[widget.insc.id] as Map),
    );
    return prev.calificaciones[s];
  }

  static String _texto(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  // ── Piezas ────────────────────────────────────────────────────────────────

  Widget _encabezado({required bool celular}) {
    final insc = widget.insc;
    final datos = widget.datos;
    Uint8List? logo;
    final b64 = widget.academiaLogoBase64?.trim();
    if (b64 != null && b64.isNotEmpty) {
      try {
        logo = base64Decode(b64.contains(',') ? b64.split(',').last : b64);
      } on FormatException {
        logo = null;
      }
    }
    final nombreAcademia = (widget.academiaNombre ?? '').trim();
    final iniciales = nombreAcademia
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    final lado = celular ? 40.0 : 48.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Container(
          width: lado,
          height: lado,
          decoration: BoxDecoration(
            color: ColoresDoyang.fondoAzulSuave,
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          child: logo != null
              ? Image.memory(logo, width: lado, height: lado, fit: BoxFit.cover)
              : Text(
                  iniciales.isEmpty ? 'MD' : iniciales,
                  style: TipografiaDoyang.etiqueta(
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                <String>[
                  if (nombreAcademia.isNotEmpty) nombreAcademia,
                  '#${insc.numeroOpcional ?? ''}',
                  if ((widget.convocatoriaTitulo ?? '').isNotEmpty)
                    widget.convocatoriaTitulo!,
                  'Bloque ${widget.numeroBloque}',
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TipografiaDoyang.metadato(),
              ),
              Text(
                datos.nombre,
                key: const Key('calificar-nombre-alumno'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Oswald',
                  fontSize: celular ? 20 : 26,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: ColoresDoyang.tintaCinturonNegro,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: <Widget>[
                  MuestraCinta(grado: datos.grado),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${datos.grado.codigo} · ${datos.grado.nombre.replaceFirst('Cinta ', '')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.metadato(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (widget.alMarcarDestacado != null)
          IconButton(
            key: const Key('modal-destacado-bloque'),
            tooltip: _destacado
                ? 'Quitar como destacado del bloque'
                : '★ Destacado del bloque',
            isSelected: _destacado,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: widget.firmado
                ? null
                : () {
                    widget.alMarcarDestacado!(widget.insc.id);
                    setState(() => _destacado = !_destacado);
                  },
            icon: Icon(
              _destacado ? Icons.star_rounded : Icons.star_border_rounded,
              size: 28,
              color: _destacado
                  ? ColoresDoyang.ambarTatami
                  : ColoresDoyang.tintaGrafito,
            ),
          ),
        IconButton(
          key: const Key('calificar-cerrar'),
          tooltip: 'Cerrar',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: _cerrar,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }

  Widget _filaRubro(SeccionExamen s) {
    final nota = _notas[s];
    final actual = s == _actual;
    final fondo = actual
        ? ColoresDoyang.tintaCinturonNegro
        : nota != null
            ? ColoresDoyang.fondoJadeSuave
            : Colors.white;
    final tinta = actual
        ? Colors.white
        : nota != null
            ? ColoresDoyang.jadeAprobado
            : ColoresDoyang.tintaCinturonNegro;
    return Material(
      color: fondo,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: actual || nota != null
              ? Colors.transparent
              : ColoresDoyang.bordePiedra,
        ),
      ),
      child: InkWell(
        key: Key('modal-seccion-${s.clave}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _irA(s),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        s.descripcion,
                        style: TipografiaDoyang.celda(color: tinta, peso: FontWeight.w700),
                      ),
                      Text(
                        s.nombre,
                        style: TipografiaDoyang.metadato(
                          color: tinta.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  nota == null ? (actual ? '●' : '') : _texto(nota),
                  style: TextStyle(
                    fontFamily: 'Oswald',
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: tinta,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pildoraRubro(SeccionExamen s) {
    final nota = _notas[s];
    final actual = s == _actual;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: actual
            ? ColoresDoyang.tintaCinturonNegro
            : nota != null
                ? ColoresDoyang.fondoJadeSuave
                : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(
            color: actual || nota != null
                ? Colors.transparent
                : ColoresDoyang.bordePiedra,
          ),
        ),
        child: InkWell(
          key: Key('modal-seccion-${s.clave}'),
          customBorder: const StadiumBorder(),
          onTap: () => _irA(s),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                nota == null ? s.descripcion : '${s.descripcion} ${_texto(nota)}',
                style: TipografiaDoyang.celda(
                  color: actual
                      ? Colors.white
                      : nota != null
                          ? ColoresDoyang.jadeAprobado
                          : ColoresDoyang.tintaCinturonNegro,
                  peso: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _promedio() {
    final p = _promedioParcial;
    final hechos = _rubros.where(_notas.containsKey).length;
    return Container(
      key: const Key('calificar-promedio-parcial'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: ColoresDoyang.papelDobok,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '$hechos de ${_rubros.length} rubros · Promedio parcial',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            ),
          ),
          Text(
            p == null ? '—' : p.toStringAsFixed(1),
            style: const TextStyle(
              fontFamily: 'Oswald',
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: ColoresDoyang.jadeAprobado,
            ),
          ),
        ],
      ),
    );
  }

  Widget _teclado({required int columnas, required double alto}) {
    final nota = _notas[_actual];
    final botones = <Widget>[
      for (var n = 0; n <= 10; n++)
        _BotonTecladoNota(
          llave: Key('modal-nota-$n'),
          texto: '$n',
          etiqueta: 'Poner $n en ${_actual.descripcion}',
          elegido: nota != null && nota.floor() == n,
          alto: alto,
          alTocar: widget.firmado ? null : () => _tocarNumero(n),
        ),
      _BotonTecladoNota(
        llave: const Key('modal-nota-medio'),
        texto: '½',
        etiqueta: _medio
            ? 'Quitar el medio punto del siguiente número'
            : 'Sumar medio punto al siguiente número',
        elegido: _medio,
        medio: true,
        alto: alto,
        alTocar: widget.firmado ? null : () => setState(() => _medio = !_medio),
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        const separacion = 10.0;
        final ancho = (c.maxWidth - separacion * (columnas - 1)) / columnas;
        return Wrap(
          spacing: separacion,
          runSpacing: separacion,
          children: <Widget>[
            for (final b in botones) SizedBox(width: ancho, child: b),
          ],
        );
      },
    );
  }

  Widget _rubroActualTitulo({required bool celular}) {
    final i = _rubros.indexOf(_actual) + 1;
    final firmada = _firmadaAntes(_actual);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 8,
          children: <Widget>[
            Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(
                    text: _actual.descripcion,
                    style: TextStyle(
                      fontFamily: 'Oswald',
                      fontSize: celular ? 24 : 26,
                      fontWeight: FontWeight.w700,
                      color: ColoresDoyang.tintaCinturonNegro,
                    ),
                  ),
                  TextSpan(
                    text: ' · rubro $i de ${_rubros.length}',
                    style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
                  ),
                ],
              ),
            ),
            if (!celular)
              Text(
                widget.firmado
                    ? 'Bloque firmado: las calificaciones ya no cambian.'
                    : 'Al tocar un número pasa solo al siguiente rubro',
                style: TipografiaDoyang.metadato(),
              ),
          ],
        ),
        if (firmada != null) ...<Widget>[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: ColoresDoyang.fondoAmbarSuave,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Calificación firmada antes en ${_actual.descripcion}: ${_texto(firmada)}',
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.ambarTatami,
                peso: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _comentario() => TextField(
        key: const Key('modal-comentario-examen'),
        controller: _comentarioCtrl,
        enabled: !widget.firmado,
        minLines: 1,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: 'Comentario de ${_actual.descripcion} (opcional)',
        ),
      );

  Widget _botonesAbajo() => Row(
        children: <Widget>[
          Expanded(
            child: OutlinedButton(
              key: const Key('calificar-rubro-anterior'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: _rubros.indexOf(_actual) > 0 ? _anterior : null,
              child: const Text('‹ Rubro anterior'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              key: const Key('calificar-guardar-y-volver'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: ColoresDoyang.tintaCinturonNegro,
                foregroundColor: Colors.white,
              ),
              onPressed: widget.firmado ? () => Navigator.of(context).pop(false) : _guardar,
              child: Text(widget.firmado ? 'Volver' : 'Guardar y volver'),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final celular = widget.pantallaCompleta;
    final cuerpo = celular
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
                child: _encabezado(celular: true),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Row(children: <Widget>[for (final s in _rubros) _pildoraRubro(s)]),
              ),
              const Divider(height: 1),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _rubroActualTitulo(celular: true),
                      const SizedBox(height: 12),
                      _teclado(columnas: 4, alto: 64),
                      const SizedBox(height: 12),
                      _comentario(),
                      const SizedBox(height: 12),
                      _promedio(),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: _botonesAbajo(),
              ),
            ],
          )
        : Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _encabezado(celular: false),
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 250,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              for (final s in _rubros) ...<Widget>[
                                _filaRubro(s),
                                const SizedBox(height: 8),
                              ],
                              _promedio(),
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _rubroActualTitulo(celular: false),
                              const SizedBox(height: 14),
                              _teclado(columnas: 6, alto: 72),
                              const SizedBox(height: 14),
                              _comentario(),
                              const SizedBox(height: 14),
                              _botonesAbajo(),
                              const SizedBox(height: 6),
                              Text(
                                'Al guardar, la ventana se cierra y regresas a la vista que estabas usando.',
                                style: TipografiaDoyang.metadato(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cerrar();
      },
      child: celular
          ? Dialog.fullscreen(
              backgroundColor: Colors.white,
              child: SafeArea(child: cuerpo),
            )
          : Dialog(
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: cuerpo,
              ),
            ),
    );
  }
}

/// Botón grande del teclado de calificar (72 px en PC y tablet, 64 px en celular).
class _BotonTecladoNota extends StatelessWidget {
  final Key llave;
  final String texto;
  final String etiqueta;
  final bool elegido;
  final bool medio;
  final double alto;
  final VoidCallback? alTocar;

  const _BotonTecladoNota({
    required this.llave,
    required this.texto,
    required this.etiqueta,
    required this.elegido,
    required this.alto,
    required this.alTocar,
    this.medio = false,
  });

  @override
  Widget build(BuildContext context) {
    final fondo = elegido
        ? (medio ? ColoresDoyang.azulChung : ColoresDoyang.tintaCinturonNegro)
        : Colors.white;
    return Semantics(
      button: true,
      selected: elegido,
      label: etiqueta,
      excludeSemantics: true,
      child: Material(
        color: alTocar == null ? ColoresDoyang.superficieAlterna : fondo,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: elegido ? fondo : ColoresDoyang.bordeFuerte,
            width: 1.5,
          ),
        ),
        child: InkWell(
          key: llave,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onTap: alTocar,
          child: SizedBox(
            height: alto,
            child: Center(
              child: Text(
                texto,
                style: TextStyle(
                  fontFamily: 'Oswald',
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: elegido
                      ? Colors.white
                      : medio
                          ? ColoresDoyang.tintaGrafito
                          : ColoresDoyang.tintaCinturonNegro,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecuadroComentarioGeneralBloque extends StatelessWidget {
  final String comentario;
  final bool bloqueado;
  final VoidCallback onEditar;

  const _RecuadroComentarioGeneralBloque({
    required this.comentario,
    required this.bloqueado,
    required this.onEditar,
  });

  @override
  Widget build(BuildContext context) {
    final limpio = comentario.trim();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                  'Comentario general del bloque',
                  style: TipografiaDoyang.celda(peso: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  limpio.isEmpty ? 'Sin comentario aún.' : '"$limpio"',
                  style: TipografiaDoyang.metadato(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: const Key('btn-editar-comentario-bloque'),
            onPressed: bloqueado ? null : onEditar,
            child: const Text('Editar'),
          ),
        ],
      ),
    );
  }
}

class _DialogoComentarioGeneralBloque extends StatefulWidget {
  final int bloque;
  final String inicial;

  const _DialogoComentarioGeneralBloque({
    required this.bloque,
    required this.inicial,
  });

  @override
  State<_DialogoComentarioGeneralBloque> createState() =>
      _DialogoComentarioGeneralBloqueState();
}

class _DialogoComentarioGeneralBloqueState
    extends State<_DialogoComentarioGeneralBloque> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Comentario general del bloque ${widget.bloque}'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const Key('input-comentario-general-bloque'),
              controller: _ctrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText:
                    'Ej. Buen nivel de pateo. Falta trabajar las posiciones.',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Lo ven los sinodales y queda en el acta del examen. No se envía a los papás.',
              style: TipografiaDoyang.metadato(),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn-guardar-comentario-general-bloque'),
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: const Text('Guardar comentario'),
        ),
      ],
    );
  }
}
