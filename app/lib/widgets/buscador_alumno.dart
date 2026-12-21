import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../theme/tema_doyang.dart';

/// Minúsculas y sin acentos, para que "jose" encuentre a "José".
String textoParaBuscar(String texto) {
  const con = 'áàäâãéèëêíìïîóòöôõúùüûñ';
  const sin = 'aaaaaeeeeiiiiooooouuuun';
  final b = StringBuffer();
  for (final c in texto.toLowerCase().trim().split('')) {
    final i = con.indexOf(c);
    b.write(i < 0 ? c : sin[i]);
  }
  return b.toString();
}

/// `true` si cada palabra de [consulta] aparece en alguno de los [campos].
bool coincideBusqueda(String consulta, Iterable<String> campos) {
  final junto = textoParaBuscar(campos.join(' '));
  return textoParaBuscar(consulta)
      .split(RegExp(r'\s+'))
      .every((palabra) => junto.contains(palabra));
}

/// Busca a un alumno por nombre, apellido, familia o teléfono y sugiere
/// mientras se escribe. Nadie viene elegido: así no se le carga algo a otro.
class BuscadorAlumno extends StatefulWidget {
  /// Distingue las llaves cuando hay más de un buscador en la app.
  final String llave;
  final MotorDoyang motor;
  final String etiqueta;

  /// Alumno elegido, o `null` si todavía no se elige.
  final String? elegidoId;
  final ValueChanged<Alumno> alElegir;
  final VoidCallback? alQuitar;

  /// Alumnos que ya no se sugieren (por ejemplo, los que ya se agregaron).
  final Set<String> ocultar;

  const BuscadorAlumno({
    super.key,
    required this.llave,
    required this.motor,
    required this.etiqueta,
    required this.alElegir,
    this.elegidoId,
    this.alQuitar,
    this.ocultar = const <String>{},
  });

  static const int maximoSugerencias = 6;

  @override
  State<BuscadorAlumno> createState() => _BuscadorAlumnoState();
}

class _BuscadorAlumnoState extends State<BuscadorAlumno> {
  final _texto = TextEditingController();
  final _foco = FocusNode();

  @override
  void dispose() {
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _elegir(Alumno al) {
    _texto.clear();
    setState(() {});
    widget.alElegir(al);
  }

  String _familia(Alumno al) =>
      widget.motor.tutores
          .where((t) => t.id == al.tutorId)
          .firstOrNull
          ?.nombreCompleto ??
      '';

  @override
  Widget build(BuildContext context) {
    final activos = widget.motor.alumnosActivos;
    final elegido =
        activos.where((a) => a.id == widget.elegidoId).firstOrNull;
    if (elegido != null) {
      return Container(
        key: Key('elegido-${widget.llave}'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: ColoresDoyang.fondoAzulSuave,
          borderRadius: BorderRadius.circular(DimensionesDoyang.radioBoton),
          border: Border.all(color: ColoresDoyang.bordeActivo),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    elegido.nombreCompleto,
                    style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                  ),
                  Text(
                    'Familia: ${_familia(elegido)}',
                    style: TipografiaDoyang.metadato(),
                  ),
                ],
              ),
            ),
            if (widget.alQuitar != null)
              TextButton(
                key: Key('cambiar-${widget.llave}'),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: widget.alQuitar,
                child: const Text('Cambiar'),
              ),
          ],
        ),
      );
    }

    final consulta = _texto.text.trim();
    final encontrados = consulta.isEmpty
        ? <Alumno>[]
        : activos.where((a) {
            if (widget.ocultar.contains(a.id)) return false;
            final tutor = widget.motor.tutores
                .where((t) => t.id == a.tutorId)
                .firstOrNull;
            return coincideBusqueda(consulta, <String>[
              a.nombreCompleto,
              tutor?.nombreCompleto ?? '',
              tutor?.telefonoWhatsapp ?? '',
            ]);
          }).toList()
      ..sort((a, b) => a.nombreCompleto.compareTo(b.nombreCompleto));
    final visibles =
        encontrados.take(BuscadorAlumno.maximoSugerencias).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: Key('buscador-${widget.llave}'),
          controller: _texto,
          focusNode: _foco,
          onChanged: (_) => setState(() {}),
          // Enter solo elige cuando no hay duda de quién es.
          onSubmitted: (_) {
            if (encontrados.length == 1) {
              _elegir(encontrados.single);
            } else {
              _foco.requestFocus();
            }
          },
          decoration: InputDecoration(
            labelText: widget.etiqueta,
            hintText: 'Nombre, apellido, familia o teléfono',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: consulta.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpiar búsqueda',
                    onPressed: () => setState(_texto.clear),
                    icon: const Icon(Icons.clear_rounded, size: 18),
                  ),
          ),
        ),
        if (consulta.isNotEmpty) ...<Widget>[
          const SizedBox(height: DimensionesDoyang.espacioXs),
          if (encontrados.isEmpty)
            Text(
              'Nadie coincide con "$consulta".',
              style: TipografiaDoyang.celda(color: ColoresDoyang.tintaGrafito),
            ),
          for (final al in visibles)
            Material(
              color: ColoresDoyang.superficieTatami,
              shape: const Border(
                bottom: BorderSide(color: ColoresDoyang.bordePiedra),
              ),
              child: InkWell(
                key: Key('opcion-${widget.llave}-${al.id}'),
                onTap: () => _elegir(al),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          al.nombreCompleto,
                          style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                        ),
                        Text(
                          '${widget.motor.obtenerGradoPorId(al.gradoActualId).nombre}'
                          ' · Familia: ${_familia(al)}',
                          style: TipografiaDoyang.metadato(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (encontrados.length > visibles.length)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Y ${encontrados.length - visibles.length} más. Escribe más letras.',
                style: TipografiaDoyang.metadato(),
              ),
            ),
        ],
      ],
    );
  }
}
