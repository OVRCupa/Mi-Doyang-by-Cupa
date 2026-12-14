import 'almacen_doyang.dart';

AlmacenDoyang crearAlmacenPlataforma() => AlmacenMemoriaDoyang();

class AlmacenArchivoDoyang extends AlmacenMemoriaDoyang {
  AlmacenArchivoDoyang({this.nombreArchivo = 'mi_doyang_estado.json'});

  final String nombreArchivo;
}
