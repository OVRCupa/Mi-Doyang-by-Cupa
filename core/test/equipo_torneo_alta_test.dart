import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:test/test.dart';

void main() {
  CambioRemoto cambio(int n, String tipo, String id, Map<String, dynamic> datos,
          {String rol = 'recepcion'}) =>
      CambioRemoto(
        secuencia: n,
        id: 'otro-$n',
        tipoOperacion: tipo,
        entidadId: id,
        payload: datos,
        rolOrigen: rol,
        usuarioOrigen: 'otro',
        creadoEnIso: '2099-01-01T10:00:00Z',
      );

  test('artículo: alta, edición y repetido', () {
    final m = MotorDoyang.demo();
    ProductoEquipo guardar({String? id, int piezas = 3}) => m.guardarProductoEquipo(
          productoId: id,
          nombre: ' Careta ',
          categoria: CategoriaEquipo.casco,
          talla: '',
          precioCentavos: 85000,
          existencias: piezas,
        );
    final p = guardar();
    expect(p.nombre, 'Careta');
    expect(p.talla, 'Única');
    expect(guardar, throwsArgumentError);
    expect(guardar(id: p.id, piezas: 9).existencias, 9);
    expect(m.productosEquipo.where((x) => x.id == p.id), hasLength(1));
  });

  test('lo que da de alta recepción llega a la otra computadora', () {
    final a = MotorDoyang.demo();
    final b = MotorDoyang.demo();
    final p = a.guardarProductoEquipo(
      nombre: 'Careta',
      categoria: CategoriaEquipo.casco,
      talla: 'M',
      precioCentavos: 85000,
      existencias: 3,
    );
    final t = a.guardarTorneo(
      nombre: 'Copa',
      sede: 'Hermosillo',
      fechaEventoIso: '2099-05-10',
      fechaLimiteInscripcionIso: '2099-05-01',
      cuotaCentavos: 75000,
    );
    final e = a.crearExamen(titulo: 'E', fechaIso: '2099-06-01', sinodal: 'S');
    final tipos = a.colaOutbox.map((x) => x.tipoOperacion).toList();
    expect(
      tipos,
      containsAll(<String>[
        'GUARDAR_PRODUCTO_EQUIPO',
        'CREAR_TORNEO',
        'CREAR_CONVOCATORIA_EXAMEN',
      ]),
    );
    final r = b.aplicarCambiosRemotos(<CambioRemoto>[
      cambio(1, 'GUARDAR_PRODUCTO_EQUIPO', p.id, p.toJson()),
      cambio(2, 'CREAR_TORNEO', t.id, t.toJson()),
      cambio(3, 'CREAR_CONVOCATORIA_EXAMEN', e.id, e.toJson()),
      cambio(4, 'CREAR_TORNEO', 'x', t.toJson(), rol: 'instructor'),
    ]);
    expect(r.aplicados, 3);
    expect(r.omitidos, hasLength(1));
    expect(b.productosEquipo.any((x) => x.id == p.id), isTrue);
    expect(b.torneos.any((x) => x.id == t.id), isTrue);
    expect(b.convocatoriasExamen.any((x) => x.id == e.id), isTrue);
  });
}
