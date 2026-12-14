import 'puente_local_web.dart' if (dart.library.io) 'puente_local_io.dart' as impl;

/// Lo que la app instalada en Windows (Electron) le da a la interfaz: guardar
/// en disco, la conexión a su propio servidor y abrirlo a las tablets.
///
/// `null` en el celular, en el navegador y en la app nativa.
abstract interface class PuenteLocal {
  Future<String?> leer(String nombre);
  Future<void> guardar(String nombre, String texto);
  Future<void> borrar(String nombre);

  /// Deja una copia del archivo actual, para no perderlo.
  Future<void> apartarCopia(String nombre);

  /// Dirección y credenciales del servidor que corre dentro de la app.
  Future<({String apiUrl, String correo, String password})?> conexion();

  /// Abre el servidor a la red de la academia y dice con qué direcciones llegan
  /// las tablets.
  Future<List<String>> permitirTablets();
}

PuenteLocal? obtenerPuenteLocal() => impl.obtenerPuenteLocal();
