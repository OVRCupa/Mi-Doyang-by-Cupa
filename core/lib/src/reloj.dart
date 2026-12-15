/// Reloj de dominio de **Mi Doyang**.
///
/// Usa la hora real del equipo ([DateTime.now]) por defecto. En pruebas puede
/// sustituirse temporalmente y restaurarse a [DateTime.now] en `tearDown`.
DateTime Function() relojDoyang = DateTime.now;

/// Instante actual en UTC en formato ISO-8601 (ej. `2026-11-23T18:00:00.000Z`).
String ahoraIso() => relojDoyang().toUtc().toIso8601String();

/// Fecha del día local actual en formato `AAAA-MM-DD`.
String hoyIso() {
  final local = relojDoyang().toLocal();
  final anio = local.year.toString().padLeft(4, '0');
  final mes = local.month.toString().padLeft(2, '0');
  final dia = local.day.toString().padLeft(2, '0');
  return '$anio-$mes-$dia';
}

/// Periodo mensual local actual en formato `AAAA-MM`.
String periodoActual() {
  final local = relojDoyang().toLocal();
  final anio = local.year.toString().padLeft(4, '0');
  final mes = local.month.toString().padLeft(2, '0');
  return '$anio-$mes';
}
