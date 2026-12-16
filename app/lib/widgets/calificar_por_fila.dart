import 'dart:async';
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
  bool _modoTablero = false;
  String? _aviso;
  Timer? _ocultarAviso;

  @override
  void initState() {
    super.initState();
    _modoTablero = widget.alReordenar != null;
  }

  @override
  void dispose() {
    _ocultarAviso?.cancel();
    _paginas.dispose();
    super.dispose();
  }

  int _porFila = alumnosPorFilaExamen;

  /// Todos los del bloque por número, también los que faltaron.
  List<InscripcionExamen> get _delBloque => widget.inscripciones
      .where((i) => i.bloqueOpcional == widget.bloque)
      .toList()
    ..sort(
      (a, b) =>
          (a.numeroOpcional ?? 1 << 30).compareTo(b.numeroOpcional ?? 1 << 30),
    );

  /// El tablero no muestra a quien faltó, pero conserva su lugar en el bloque:
  /// si llega tarde todavía puede pasar.
  void _reordenarPresentes(List<String> presentes) {
    final siguiente = presentes.iterator;
    widget.alReordenar!(<String>[
      for (final i in _delBloque)
        if (i.falto)
          i.id
        else if (siguiente.moveNext())
          siguiente.current,
    ]);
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
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, medidas) {
          _ajustarPorFila(_alumnosQueCaben(medidas.maxWidth));
          return _construir(
            context,
            angosto: medidas.maxWidth < 520,
            unRenglon: medidas.maxWidth < 840,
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

    final delBloqueOrdenados = _delBloque.where((i) => !i.falto).toList();
    // Con calificaciones puestas, cambiar los números confundiría a todos.
    final sinCalificar =
        _delBloque.every((i) => i.evaluacionOpcional == null);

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
                onSelectionChanged: (sel) {
                  setState(() => _modoTablero = sel.first);
                },
              ),
            ],
          ),
          const SizedBox(height: DimensionesDoyang.espacioSm),
          Expanded(
            child: _TableroBloqueExamen(
              alumnos: delBloqueOrdenados,
              datosDe: widget.datosDe,
              firmado: firmado,
              numerosFijos: widget.convocatoria.numerosFijos,
              alReordenar: widget.alReordenar == null || !sinCalificar
                  ? null
                  : _reordenarPresentes,
              alTocarAlumno: (indice) {
                showDialog<void>(
                  context: context,
                  builder: (_) => _DialogoCalificarAlumnoTablero(
                    alumnos: delBloqueOrdenados,
                    indiceInicial: indice,
                    vigente: (id) =>
                        widget.inscripciones.where((i) => i.id == id).firstOrNull,
                    datosDe: widget.datosDe,
                    estaFirmado: () =>
                        widget.convocatoria.bloque(widget.bloque)?.firmado ?? false,
                    alCalificar: widget.alCalificar,
                    alGuardarComentario: widget.alGuardarComentario,
                  ),
                );
              },
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.alReordenar != null) ...<Widget>[
          Align(
            alignment: Alignment.centerRight,
            child: SegmentedButton<bool>(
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
              onSelectionChanged: (sel) {
                setState(() => _modoTablero = sel.first);
              },
            ),
          ),
          const SizedBox(height: DimensionesDoyang.espacioXs),
        ],
        // Encabezado: bloque, fila y rango de números
        AnimatedSwitcher(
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
        ),
        const SizedBox(height: 8),
        _SelectorSeccion(
          seccion: _seccion,
          alElegir: _cambiarSeccion,
          enUnRenglon: unRenglon,
        ),
        const SizedBox(height: 8),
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
            const SizedBox(width: DimensionesDoyang.espacioSm),
            Flexible(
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
  final ValueChanged<SeccionExamen> alElegir;
  final bool enUnRenglon;

  const _SelectorSeccion({
    required this.seccion,
    required this.alElegir,
    required this.enUnRenglon,
  });

  @override
  Widget build(BuildContext context) {
    final opciones = <Widget>[
      for (final s in SeccionExamen.values)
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

  const _TarjetaCalificacion({
    super.key,
    required this.insc,
    required this.datos,
    required this.seccion,
    required this.bloqueado,
    required this.alCalificar,
    this.alComentar,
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
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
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
    );
  }
}

class _TableroBloqueExamen extends StatelessWidget {
  final List<InscripcionExamen> alumnos;
  final DatosAlumnoExamen Function(InscripcionExamen) datosDe;
  final bool firmado;
  final bool numerosFijos;
  final void Function(List<String> idsEnOrden)? alReordenar;
  final void Function(int indice) alTocarAlumno;

  const _TableroBloqueExamen({
    required this.alumnos,
    required this.datosDe,
    required this.firmado,
    required this.numerosFijos,
    required this.alReordenar,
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

  static String _etiquetaCortoSeccion(SeccionExamen s) {
    switch (s) {
      case SeccionExamen.soguiKisul:
        return 'Básicos';
      case SeccionExamen.balKisul:
        return 'Pateo';
      case SeccionExamen.poomsae:
        return 'Poomsae';
      case SeccionExamen.sonKisul:
        return 'Defensa';
      case SeccionExamen.kyokPa:
        return 'Kyok pa';
    }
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
            final calificados = eval?.calificaciones.length ?? 0;
            final completo =
                calificados >= SeccionExamen.values.length;
            final promedio = eval?.promedio;

            final tarjeta = DragTarget<int>(
              onWillAcceptWithDetails: (d) =>
                  puedeReordenar && d.data != index,
              onAcceptWithDetails: (d) => _mover(d.data, index),
              builder: (context, candidatos, _) {
                final resaltado = candidatos.isNotEmpty;
                return Card(
                  key: Key('tarjeta-tablero-${insc.id}'),
                  elevation: resaltado ? 3 : 0,
                  color: completo
                      ? ColoresDoyang.fondoJadeSuave
                      : ColoresDoyang.superficieTatami,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      DimensionesDoyang.radioContenedor,
                    ),
                    side: BorderSide(
                      color: resaltado
                          ? ColoresDoyang.azulChung
                          : completo
                              ? ColoresDoyang.jadeAprobado
                              : ColoresDoyang.bordePiedra,
                      width: resaltado ? 2 : 1,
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
                                  completo ? 'Calificado' : '$calificados/5',
                                  textAlign: TextAlign.end,
                                  style: TipografiaDoyang.etiqueta(
                                    color: completo
                                        ? ColoresDoyang.jadeAprobado
                                        : ColoresDoyang.tintaGrafito,
                                  ),
                                ),
                              ),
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
                                  promedio == null
                                      ? 'Prom: —'
                                      : 'Prom: ${promedio.toStringAsFixed(1)}',
                                  style: TipografiaDoyang.celda(
                                    color: ColoresDoyang.tintaPrincipal,
                                    peso: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (puedeReordenar) ...<Widget>[
                                IconButton(
                                  key: Key('tablero-subir-${insc.id}'),
                                  tooltip: 'Subir lugar',
                                  iconSize: 18,
                                  onPressed: index > 0
                                      ? () => _mover(index, index - 1)
                                      : null,
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                ),
                                IconButton(
                                  key: Key('tablero-bajar-${insc.id}'),
                                  tooltip: 'Bajar lugar',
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

class _DialogoCalificarAlumnoTablero extends StatefulWidget {
  final List<InscripcionExamen> alumnos;
  final int indiceInicial;

  /// La inscripción como está guardada ahora, no como estaba al abrir.
  final InscripcionExamen? Function(String id) vigente;
  final DatosAlumnoExamen Function(InscripcionExamen) datosDe;
  final bool Function() estaFirmado;
  final void Function(InscripcionExamen insc, SeccionExamen seccion, double calificacion)
      alCalificar;
  final void Function(
    InscripcionExamen insc,
    SeccionExamen seccion,
    String comentario,
  )? alGuardarComentario;

  const _DialogoCalificarAlumnoTablero({
    required this.alumnos,
    required this.indiceInicial,
    required this.vigente,
    required this.datosDe,
    required this.estaFirmado,
    required this.alCalificar,
    this.alGuardarComentario,
  });

  @override
  State<_DialogoCalificarAlumnoTablero> createState() =>
      _DialogoCalificarAlumnoTableroState();
}

class _DialogoCalificarAlumnoTableroState
    extends State<_DialogoCalificarAlumnoTablero> {
  late int _indiceAlumno;
  SeccionExamen _seccion = SeccionExamen.soguiKisul;
  late final TextEditingController _comentarioCtrl;
  String _comentarioGuardado = '';

  /// Medio punto elegido antes del número: 8 y medio se guarda de un toque.
  bool _medio = false;

  @override
  void initState() {
    super.initState();
    _indiceAlumno = widget.indiceInicial;
    _comentarioCtrl = TextEditingController();
    _cargarComentarioDeAlumno();
  }

  @override
  void dispose() {
    _comentarioCtrl.dispose();
    super.dispose();
  }

  InscripcionExamen get _alumnoActual {
    final alAbrir = widget.alumnos[_indiceAlumno];
    return widget.vigente(alAbrir.id) ?? alAbrir;
  }

  void _cargarComentarioDeAlumno() {
    final eval = _alumnoActual.evaluacionOpcional;
    final notaSeccion = eval?.notasPorSeccion[_seccion] ?? '';
    _comentarioCtrl.text =
        notaSeccion.isNotEmpty ? notaSeccion : (eval?.observaciones ?? '');
    _comentarioGuardado = _comentarioCtrl.text.trim();
  }

  /// Se guarda solo al cambiar de sección, de alumno o al cerrar.
  void _guardarComentario() {
    final texto = _comentarioCtrl.text.trim();
    if (texto == _comentarioGuardado || widget.estaFirmado()) return;
    _comentarioGuardado = texto;
    widget.alGuardarComentario?.call(_alumnoActual, _seccion, texto);
  }

  double? _calificacionActual(SeccionExamen s) =>
      _alumnoActual.evaluacionOpcional?.calificaciones[s];

  static String _texto(double v) =>
      v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  void _tocarMedio(double? actual) {
    if (actual == null) {
      setState(() => _medio = !_medio);
      return;
    }
    _seleccionarCalificacion(
      actual % 1 == 0 ? actual + 0.5 : actual.floorToDouble(),
      avanzar: false,
    );
  }

  void _seleccionarCalificacion(double valor, {bool avanzar = true}) {
    if (widget.estaFirmado()) return;
    _guardarComentario();
    final insc = _alumnoActual;
    final seccion = _seccion;
    widget.alCalificar(insc, seccion, valor);
    // Solo avanza si de verdad quedó guardada.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        if (!avanzar ||
            _alumnoActual.id != insc.id ||
            _seccion != seccion ||
            _calificacionActual(seccion) != valor) {
          return;
        }
        _medio = false;
        final i = SeccionExamen.values.indexOf(seccion);
        if (i + 1 < SeccionExamen.values.length) {
          _seccion = SeccionExamen.values[i + 1];
          _cargarComentarioDeAlumno();
        }
      });
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _cambiarAlumno(int nuevoIndice) {
    _guardarComentario();
    setState(() {
      _indiceAlumno = nuevoIndice;
      _seccion = SeccionExamen.soguiKisul;
      _medio = false;
      _cargarComentarioDeAlumno();
    });
  }

  @override
  Widget build(BuildContext context) {
    final insc = _alumnoActual;
    final datos = widget.datosDe(insc);
    final actual = _calificacionActual(_seccion);
    final firmado = widget.estaFirmado();

    return PopScope(
      // También al tocar afuera o con Atrás.
      onPopInvokedWithResult: (_, _) => _guardarComentario(),
      child: AlertDialog(
      title: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '#${insc.numeroOpcional ?? _indiceAlumno + 1} · ${datos.nombre}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                BeltWidget(grado: datos.grado, minimalista: true),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cerrar',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final s in SeccionExamen.values)
                    ChoiceChip(
                      key: Key('modal-seccion-${s.clave}'),
                      label: Text(
                        _TableroBloqueExamen._etiquetaCortoSeccion(s) +
                            (_calificacionActual(s) != null
                                ? ' (${_texto(_calificacionActual(s)!)})'
                                : ''),
                      ),
                      selected: _seccion == s,
                      onSelected: (_) {
                        _guardarComentario();
                        setState(() {
                          _seccion = s;
                          _medio = false;
                          _cargarComentarioDeAlumno();
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Calificación para ${_TableroBloqueExamen._etiquetaCortoSeccion(_seccion)}',
                style: TipografiaDoyang.celda(
                  color: ColoresDoyang.tintaPrincipal,
                  peso: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (var n = 0; n <= 10; n++)
                    ChoiceChip(
                      key: Key('modal-nota-$n'),
                      label: Text('$n'),
                      selected: actual?.floor() == n,
                      onSelected: firmado
                          ? null
                          : (_) => _seleccionarCalificacion(
                                _medio && n < 10 ? n + 0.5 : n.toDouble(),
                              ),
                    ),
                  ChoiceChip(
                    key: const Key('modal-medio-punto'),
                    label: const Text('+½'),
                    selected: actual == null ? _medio : actual % 1 != 0,
                    onSelected: firmado || (actual != null && actual >= 10)
                        ? null
                        : (_) => _tocarMedio(actual),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('modal-comentario-examen'),
                controller: _comentarioCtrl,
                maxLines: 2,
                enabled: !firmado,
                decoration: InputDecoration(
                  labelText: 'Comentario breve (opcional)',
                  suffixIcon: widget.alGuardarComentario == null || firmado
                      ? null
                      : IconButton(
                          key: const Key('modal-guardar-comentario'),
                          tooltip: 'Guardar comentario',
                          onPressed: _guardarComentario,
                          icon: const Icon(Icons.check_rounded),
                        ),
                ),
                onSubmitted: (_) => _guardarComentario(),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        OutlinedButton.icon(
          key: const Key('modal-alumno-anterior'),
          onPressed: _indiceAlumno > 0
              ? () => _cambiarAlumno(_indiceAlumno - 1)
              : null,
          icon: const Icon(Icons.chevron_left_rounded),
          label: const Text('Anterior'),
        ),
        OutlinedButton.icon(
          key: const Key('modal-alumno-siguiente'),
          onPressed: _indiceAlumno + 1 < widget.alumnos.length
              ? () => _cambiarAlumno(_indiceAlumno + 1)
              : null,
          icon: const Icon(Icons.chevron_right_rounded),
          label: const Text('Siguiente'),
        ),
      ],
      ),
    );
  }
}
