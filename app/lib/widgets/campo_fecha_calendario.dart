import 'package:material_ui/material_ui.dart';

/// Campo de fecha accesible para Android y PC que abre un mini popup de
/// calendario (`showDatePicker`) al tocar el campo o su botón de calendario,
/// conservando la entrada manual en formato `DD/MM/AAAA` (o `AAAA-MM-DD`).
class CampoFechaCalendario extends StatelessWidget {
  final Key? campoKey;
  final TextEditingController controller;
  final String labelText;
  final String? hintText;
  final String? helperText;
  final bool esFechaNacimiento;
  final bool formatoIso;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final ValueChanged<String>? onChanged;

  const CampoFechaCalendario({
    super.key,
    this.campoKey,
    required this.controller,
    required this.labelText,
    this.hintText,
    this.helperText,
    this.esFechaNacimiento = false,
    this.formatoIso = false,
    this.firstDate,
    this.lastDate,
    this.onChanged,
  });

  static DateTime? parsearFecha(String texto) {
    final t = texto.trim();
    if (t.isEmpty) return null;
    final slash = t.split('/');
    if (slash.length == 3) {
      final d = int.tryParse(slash[0]);
      final m = int.tryParse(slash[1]);
      final y = int.tryParse(slash[2]);
      if (d != null && m != null && y != null && y >= 1900 && y <= 2100) {
        return DateTime(y, m, d);
      }
    }
    final iso = t.split('-');
    if (iso.length == 3) {
      final y = int.tryParse(iso[0]);
      final m = int.tryParse(iso[1]);
      final d = int.tryParse(iso[2]);
      if (d != null && m != null && y != null && y >= 1900 && y <= 2100) {
        return DateTime(y, m, d);
      }
    }
    return null;
  }

  Future<void> _abrirCalendario(BuildContext context) async {
    final ahora = DateTime.now();
    final minFecha =
        firstDate ?? (esFechaNacimiento ? DateTime(1920) : DateTime(2020));
    final maxFecha =
        lastDate ?? (esFechaNacimiento ? ahora : DateTime(2035, 12, 31));
    var inicial = parsearFecha(controller.text) ??
        (esFechaNacimiento ? DateTime(ahora.year - 8, 1, 1) : ahora);
    if (inicial.isBefore(minFecha)) inicial = minFecha;
    if (inicial.isAfter(maxFecha)) inicial = maxFecha;

    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: minFecha,
      lastDate: maxFecha,
      helpText: esFechaNacimiento ? 'Fecha de nacimiento' : 'Elegir fecha',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (elegida == null) return;
    final d = elegida.day.toString().padLeft(2, '0');
    final m = elegida.month.toString().padLeft(2, '0');
    final formateada = formatoIso ? '${elegida.year}-$m-$d' : '$d/$m/${elegida.year}';
    controller.text = formateada;
    onChanged?.call(formateada);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: campoKey,
      controller: controller,
      readOnly: false,
      onTap: () => _abrirCalendario(context),
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        helperText: helperText,
        suffixIcon: IconButton(
          tooltip: 'Elegir en calendario',
          icon: const Icon(Icons.calendar_month_outlined),
          onPressed: () => _abrirCalendario(context),
        ),
      ),
    );
  }
}
