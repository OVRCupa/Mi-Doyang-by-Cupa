import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../pantallas/pantalla_inicio_doyang.dart'
    show parsearMontoMxnACentavosSeguro;
import '../theme/belt_widget.dart';
import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';
import 'cuentas_doyang.dart';
import 'cobranza_doyang.dart' show montoEditable, montoOCero;
import 'aviso_privacidad.dart';
import 'respaldo_doyang.dart';
import 'selector_logo_academia.dart';

/// Sección de Ajustes rediseñada (Punto 17):
/// - Tarjeta superior "MI ACADEMIA" con botón "Editar"
/// - 5 filas: Datos del ticket, Mensualidad y descuentos, Plantilla y sueldos,
///   Color de la academia y Escalafón de cintas.
/// Cada fila abre su propia ventana modal con "Cancelar" y "Guardar".
class SeccionAjustesDoyang extends StatelessWidget {
  final EstadoAppDoyang estado;
  final ControladorDoyang ctrl;

  const SeccionAjustesDoyang({
    super.key,
    required this.estado,
    required this.ctrl,
  });

  @override
  Widget build(BuildContext context) {
    final acad = estado.motor.academia;
    final grados = estado.motor.grados;
    final kups = grados.where((g) => !g.esPoom && !g.codigo.contains('Dan')).length;
    final pooms = grados.where((g) => g.esPoom).length;
    final dans = grados.where((g) => g.codigo.contains('Dan')).length;

    final colorHex = acad.colorPrimarioHex;
    final colorNombre = _nombreColorPredefinido(colorHex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Tarjeta superior MI ACADEMIA
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ColoresDoyang.bordePiedra),
          ),
          child: Row(
            children: <Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 64),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: LogoAcademia(
                    logoBase64Opcional: acad.logoBase64Opcional,
                    nombreAcademia: acad.nombre,
                    sobreOscuro: false,
                    alto: 56,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'MI ACADEMIA',
                      style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                        color: ColoresDoyang.tintaGrafito,
                      ),
                    ),
                    Text(
                      acad.nombre.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TipografiaDoyang.tituloSeccion(
                        color: ColoresDoyang.tintaCinturonNegro,
                      ),
                    ),
                    if (acad.lema.trim().isNotEmpty)
                      Text(
                        acad.lema,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('btn-ajustes-editar-academia'),
                onPressed: () => _abrirModalMiAcademia(context, acad, ctrl),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: ColoresDoyang.tintaCinturonNegro,
                  side: const BorderSide(color: ColoresDoyang.bordeFuerte),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Editar'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'AJUSTES DE LA ACADEMIA',
          style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
            color: ColoresDoyang.tintaGrafito,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ColoresDoyang.bordePiedra),
          ),
          child: Column(
            children: <Widget>[
              _FilaAjuste(
                llave: const Key('fila-ajuste-ticket'),
                icono: Icons.receipt_long_outlined,
                titulo: 'Datos del ticket',
                resumen: acad.telefono.trim().isNotEmpty || acad.direccion.trim().isNotEmpty
                    ? '${acad.telefono} · ${acad.direccion}'
                    : 'Teléfono, dirección y leyenda',
                onTap: () => _abrirModalDatosTicket(context, acad, ctrl),
              ),
              const Divider(height: 1, color: ColoresDoyang.bordePiedra),
              _FilaAjuste(
                llave: const Key('fila-ajuste-mensualidad'),
                icono: Icons.payments_outlined,
                titulo: 'Mensualidad y descuentos',
                resumen:
                    '${formatearMxn(acad.mensualidadBaseCentavos).replaceAll(' MXN', '')} · hermanos ${acad.textoDescuentoHermano(1).replaceAll(' MXN', '')} y ${acad.textoDescuentoHermano(2).replaceAll(' MXN', '')}',
                onTap: () => _abrirModalMensualidad(context, acad, ctrl),
              ),
              const Divider(height: 1, color: ColoresDoyang.bordePiedra),
              _FilaAjuste(
                llave: const Key('fila-ajuste-plantilla'),
                icono: Icons.work_outline,
                titulo: 'Plantilla y sueldos',
                resumen:
                    '${acad.instructoresActivosCount} instructor${acad.instructoresActivosCount == 1 ? '' : 'es'} · ${formatearMxn(acad.sueldoSemanalPlantillaCentavos).replaceAll(' MXN', '')} por semana',
                onTap: () => _abrirModalPlantillaSueldos(context, acad, ctrl, estado.motor),
              ),
              const Divider(height: 1, color: ColoresDoyang.bordePiedra),
              _FilaAjuste(
                llave: const Key('fila-ajuste-color'),
                icono: Icons.palette_outlined,
                titulo: 'Color de la academia',
                resumenWidget: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Color(hexAArgb(colorHex)),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        colorNombre ?? colorHex,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.metadato(
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ),
                    ),
                  ],
                ),
                onTap: () => _abrirModalColorAcademia(context, acad, ctrl),
              ),
              const Divider(height: 1, color: ColoresDoyang.bordePiedra),
              _FilaAjuste(
                llave: const Key('fila-ajuste-escalafon'),
                icono: Icons.military_tech_outlined,
                titulo: 'Escalafón de cintas',
                resumen: '${grados.length} grados: $kups Kup, $pooms Poom y $dans Dan',
                onTap: () => _abrirPantallaEscalafon(context, estado, ctrl),
              ),
              const Divider(height: 1, color: ColoresDoyang.bordePiedra),
              _FilaAjuste(
                llave: const Key('fila-ajuste-formato-examen'),
                icono: Icons.description_outlined,
                titulo: 'Formato de examen y afiliación',
                resumen: (acad.plantillaFormatoBase64Opcional ?? '').isNotEmpty
                    ? 'Plantilla propia subida'
                    : (acad.afiliacionTextoOpcional ?? '').trim().isNotEmpty
                        ? acad.afiliacionTextoOpcional!.trim()
                        : 'Formato digital por defecto',
                onTap: () => _abrirModalFormatoExamen(context, acad, ctrl),
              ),
              if (estado.esDueno) ...<Widget>[
                const Divider(height: 1, color: ColoresDoyang.bordePiedra),
                _FilaAjuste(
                  llave: const Key('fila-ajuste-cuentas'),
                  icono: Icons.manage_accounts_outlined,
                  titulo: 'Cuentas y aparatos',
                  resumen: 'Recepción, instructores y sesiones abiertas',
                  onTap: () => mostrarCuentas(context),
                ),
                const Divider(height: 1, color: ColoresDoyang.bordePiedra),
                _FilaAjuste(
                  llave: const Key('fila-ajuste-respaldo'),
                  icono: Icons.save_outlined,
                  titulo: 'Respaldo',
                  resumen: textoUltimoRespaldo(estado.motor),
                  onTap: () => mostrarRespaldo(context),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Cada opción abre una ventana con sus campos. Los cambios se guardan con el botón Guardar de esa ventana.',
          style: TipografiaDoyang.metadato(
            color: ColoresDoyang.tintaGrafito,
          ),
        ),
        const SizedBox(height: 4),
        const EnlaceAvisoPrivacidad(texto: 'Aviso de privacidad'),
      ],
    );
  }
}

class _FilaAjuste extends StatelessWidget {
  final Key? llave;
  final IconData icono;
  final String titulo;
  final String? resumen;
  final Widget? resumenWidget;
  final VoidCallback onTap;

  const _FilaAjuste({
    this.llave,
    required this.icono,
    required this.titulo,
    this.resumen,
    this.resumenWidget,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: llave,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: ColoresDoyang.papelDobok,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icono, color: ColoresDoyang.tintaCinturonNegro, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      titulo,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: ColoresDoyang.tintaCinturonNegro,
                      ),
                    ),
                    const SizedBox(height: 2),
                    resumenWidget ??
                        Text(
                          resumen ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.tintaGrafito,
                          ),
                        ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: ColoresDoyang.tintaGrafito,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── CONTENEDOR COMÚN PARA VENTANAS MODALES DESDE ABAJO ─────────────────────────

Future<T?> _mostrarModalAbajo<T>(
  BuildContext context, {
  required String titulo,
  String? subtitulo,
  required Widget Function(BuildContext modalCtx) cuerpo,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
      return Container(
        margin: EdgeInsets.only(top: 24, bottom: bottomInset),
        decoration: const BoxDecoration(
          color: ColoresDoyang.papelDobok,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: ColoresDoyang.bordeFuerte,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          titulo.toUpperCase(),
                          style: TipografiaDoyang.tituloSeccion(
                            color: ColoresDoyang.tintaCinturonNegro,
                          ),
                        ),
                        if (subtitulo != null)
                          Text(
                            subtitulo,
                            style: TipografiaDoyang.metadato(
                              color: ColoresDoyang.tintaGrafito,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: ColoresDoyang.bordePiedra),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                child: cuerpo(ctx),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _BotonesModal extends StatelessWidget {
  final VoidCallback onCancelar;
  final VoidCallback onGuardar;
  final Key? keyGuardar;

  const _BotonesModal({
    required this.onCancelar,
    required this.onGuardar,
    this.keyGuardar,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          flex: 2,
          child: OutlinedButton(
            onPressed: onCancelar,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 56),
              foregroundColor: ColoresDoyang.tintaCinturonNegro,
              side: const BorderSide(color: ColoresDoyang.bordeFuerte),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('Cancelar'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 3,
          child: FilledButton.icon(
            key: keyGuardar,
            onPressed: onGuardar,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 56),
              backgroundColor: ColoresDoyang.tintaCinturonNegro,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Guardar'),
          ),
        ),
      ],
    );
  }
}

// ── 1.2 MI ACADEMIA (VENTANA) ─────────────────────────────────────────────────

void _abrirModalMiAcademia(
  BuildContext context,
  AcademiaConfig acad,
  ControladorDoyang ctrl,
) {
  final nombreCtrl = TextEditingController(text: acad.nombre);
  final lemaCtrl = TextEditingController(text: acad.lema);
  String? logoBase64 = acad.logoBase64Opcional;

  _mostrarModalAbajo<void>(
    context,
    titulo: 'MI ACADEMIA',
    subtitulo: 'Logo, nombre y lema',
    cuerpo: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: LogoAcademia(
                logoBase64Opcional: logoBase64,
                nombreAcademia: nombreCtrl.text.trim().isEmpty
                    ? acad.nombre
                    : nombreCtrl.text.trim(),
                sobreOscuro: false,
                alto: 112,
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () async {
                      final elegido = await seleccionarYAjustarLogoAcademia(
                        ctx,
                        nombreAcademia: acad.nombre,
                      );
                      if (elegido != null) {
                        setModalState(() => logoBase64 = elegido);
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Elegir foto del celular'),
                  ),
                  if (logoBase64 != null && logoBase64!.isNotEmpty)
                    TextButton(
                      onPressed: () => setModalState(() => logoBase64 = null),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: ColoresDoyang.selloHong,
                      ),
                      child: const Text('Quitar logo'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nombreCtrl,
              onChanged: (_) => setModalState(() {}),
              decoration: InputDecoration(
                labelText: 'Nombre de la academia',
                errorText: nombreCtrl.text.trim().isEmpty
                    ? 'Escribe el nombre de la academia.'
                    : null,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Se muestra en Inicio, recibos, credenciales y en Mi Doyang Familia.',
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.tintaGrafito,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: lemaCtrl,
              decoration: const InputDecoration(
                labelText: 'Lema (opcional)',
              ),
            ),
            const SizedBox(height: 20),
            _BotonesModal(
              keyGuardar: const Key('btn-guardar-mi-academia'),
              onCancelar: () => Navigator.of(ctx).pop(),
              onGuardar: () {
                final nombre = nombreCtrl.text.trim();
                if (nombre.isEmpty) return;
                ctrl.actualizarConfiguracionAcademia(
                  acad.copyWith(
                    nombre: nombre,
                    lema: lemaCtrl.text.trim(),
                    logoBase64Opcional: logoBase64,
                    limpiarLogo: logoBase64 == null || logoBase64!.isEmpty,
                  ),
                );
                Navigator.of(ctx).pop();
              },
            ),
          ],
        );
      },
    ),
  );
}

// ── 1.3 DATOS DEL TICKET (VENTANA) ────────────────────────────────────────────

void _abrirModalDatosTicket(
  BuildContext context,
  AcademiaConfig acad,
  ControladorDoyang ctrl,
) {
  final telCtrl = TextEditingController(text: acad.telefono);
  final dirCtrl = TextEditingController(text: acad.direccion);
  final leyCtrl = TextEditingController(text: acad.leyendaTicket);

  _mostrarModalAbajo<void>(
    context,
    titulo: 'DATOS DEL TICKET',
    subtitulo: 'Lo que sale impreso en cada ticket',
    cuerpo: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: telCtrl,
              keyboardType: TextInputType.phone,
              onChanged: (_) => setModalState(() {}),
              decoration: const InputDecoration(
                labelText: 'Teléfono',
                prefixIcon: Icon(Icons.phone_android_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: dirCtrl,
              onChanged: (_) => setModalState(() {}),
              decoration: const InputDecoration(
                labelText: 'Dirección',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: leyCtrl,
              maxLength: 80,
              maxLines: 3,
              onChanged: (_) => setModalState(() {}),
              decoration: const InputDecoration(
                labelText: 'Leyenda al pie',
                helperText: 'Hasta 80 letras. Se ajusta en varias líneas.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'ASÍ SE VE EL PIE DEL TICKET',
              style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                color: ColoresDoyang.tintaGrafito,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: ColoresDoyang.bordeFuerte,
                  style: BorderStyle.solid,
                ),
              ),
              child: Column(
                children: <Widget>[
                  Text(
                    acad.nombre.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  if (dirCtrl.text.trim().isNotEmpty)
                    Text(
                      dirCtrl.text.trim(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  if (telCtrl.text.trim().isNotEmpty)
                    Text(
                      'Tel. ${telCtrl.text.trim()}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '- - - - - - - - - - - - - -',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 11),
                    ),
                  ),
                  Text(
                    leyCtrl.text.trim().isEmpty
                        ? 'Comprobante interno de control escolar'
                        : leyCtrl.text.trim(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _BotonesModal(
              keyGuardar: const Key('btn-guardar-ticket-academia'),
              onCancelar: () => Navigator.of(ctx).pop(),
              onGuardar: () {
                ctrl.actualizarConfiguracionAcademia(
                  acad.copyWith(
                    telefono: telCtrl.text.trim(),
                    direccion: dirCtrl.text.trim(),
                    leyendaTicket: leyCtrl.text.trim(),
                  ),
                );
                Navigator.of(ctx).pop();
              },
            ),
          ],
        );
      },
    ),
  );
}

// ── 1.4 MENSUALIDAD Y DESCUENTOS (VENTANA) ────────────────────────────────────

void _abrirModalMensualidad(
  BuildContext context,
  AcademiaConfig acad,
  ControladorDoyang ctrl,
) {
  final mensCtrl = TextEditingController(
    text: (acad.mensualidadBaseCentavos / 100).toStringAsFixed(2),
  );
  final recargoCtrl = TextEditingController(text: montoEditable(acad.recargoMoraCentavos));
  final inscripcionCtrl =
      TextEditingController(text: montoEditable(acad.inscripcionCentavos));
  var diaLimite = acad.diaLimitePago;
  String? errorMonto;
  var d2 = acad.descuentoSegundoHermanoPct;
  var d3 = acad.descuentoTercerHermanoPct;
  final fijo2 = acad.descuentoSegundoHermanoCentavosOpcional;
  final fijo3 = acad.descuentoTercerHermanoCentavosOpcional;
  var enCantidad = fijo2 != null || fijo3 != null;
  // Al pasar a cantidad se empieza con lo mismo que hoy se descuenta.
  final fijo2Ctrl = TextEditingController(
    text: montoEditable(
      acad.descuentoHermanoCentavos(1, acad.mensualidadBaseCentavos),
    ),
  );
  final fijo3Ctrl = TextEditingController(
    text: montoEditable(
      acad.descuentoHermanoCentavos(2, acad.mensualidadBaseCentavos),
    ),
  );
  if (fijo2 != null) fijo2Ctrl.text = montoEditable(fijo2);
  if (fijo3 != null) fijo3Ctrl.text = montoEditable(fijo3);
  String? errorFijo;

  _mostrarModalAbajo<void>(
    context,
    titulo: 'MENSUALIDAD Y DESCUENTOS',
    subtitulo: 'Cuánto se cobra cada mes',
    cuerpo: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final baseCentavos =
            parsearMontoMxnACentavosSeguro(mensCtrl.text) ?? acad.mensualidadBaseCentavos;
        final c2 = enCantidad ? montoOCero(fijo2Ctrl.text) : null;
        final c3 = enCantidad ? montoOCero(fijo3Ctrl.text) : null;
        final conDescuentos = acad.copyWith(
          mensualidadBaseCentavos: baseCentavos,
          descuentoSegundoHermanoPct: d2,
          descuentoTercerHermanoPct: d3,
          descuentoSegundoHermanoCentavosOpcional: c2 ?? 0,
          descuentoTercerHermanoCentavosOpcional: c3 ?? 0,
          limpiarDescuentoFijoHermanos: !enCantidad,
        );
        final h2 =
            baseCentavos - conDescuentos.descuentoHermanoCentavos(1, baseCentavos);
        final h3 =
            baseCentavos - conDescuentos.descuentoHermanoCentavos(2, baseCentavos);
        final total3 = baseCentavos + h2 + h3;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: mensCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setModalState(() {}),
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w800),
              decoration: const InputDecoration(
                labelText: 'Mensualidad base',
                prefixText: '\$ ',
                helperText: 'Lo que paga un alumno al mes.',
              ),
            ),
            const SizedBox(height: 14),
            _StepperPorcentaje(
              titulo: 'Día límite de pago',
              subtitulo: 'De cada mes',
              valor: diaLimite,
              sufijo: '',
              onMenos: () =>
                  setModalState(() => diaLimite = (diaLimite - 1).clamp(1, 28)),
              onMas: () =>
                  setModalState(() => diaLimite = (diaLimite + 1).clamp(1, 28)),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('input-recargo-mora'),
              controller: recargoCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Recargo por pagar tarde',
                prefixText: '\$ ',
                helperText: 'Escribe 0 si no cobras recargo.',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('input-inscripcion-academia'),
              controller: inscripcionCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Inscripción de alumno nuevo',
                prefixText: '\$ ',
                helperText: 'Escribe 0 si no la cobras.',
                errorText: errorMonto,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Descuento por hermanos',
              style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
            ),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  key: const Key('desc-hermanos-porcentaje'),
                  label: const Text('Porcentaje'),
                  selected: !enCantidad,
                  onSelected: (_) => setModalState(() => enCantidad = false),
                ),
                ChoiceChip(
                  key: const Key('desc-hermanos-cantidad'),
                  label: const Text('Cantidad fija'),
                  selected: enCantidad,
                  onSelected: (_) => setModalState(() => enCantidad = true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (enCantidad) ...<Widget>[
              TextField(
                key: const Key('input-desc-hermano-2'),
                controller: fijo2Ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setModalState(() => errorFijo = null),
                decoration: const InputDecoration(
                  labelText: 'Se le descuenta al 2.° hermano',
                  prefixText: '\$ ',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('input-desc-hermano-3'),
                controller: fijo3Ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setModalState(() => errorFijo = null),
                decoration: InputDecoration(
                  labelText: 'Se le descuenta al 3.° y a los demás',
                  prefixText: '\$ ',
                  errorText: errorFijo,
                  errorMaxLines: 2,
                ),
              ),
            ] else ...<Widget>[
              _StepperPorcentaje(
                titulo: 'Descuento 2.° hermano',
                subtitulo: 'De 5 en 5',
                valor: d2,
                sufijo: '%',
                onMenos: () => setModalState(() => d2 = (d2 - 5).clamp(0, 100)),
                onMas: () => setModalState(() => d2 = (d2 + 5).clamp(0, 100)),
              ),
              const SizedBox(height: 10),
              _StepperPorcentaje(
                titulo: 'Descuento 3.° hermano',
                subtitulo: 'De 5 en 5',
                valor: d3,
                sufijo: '%',
                onMenos: () => setModalState(() => d3 = (d3 - 5).clamp(0, 100)),
                onMas: () => setModalState(() => d3 = (d3 + 5).clamp(0, 100)),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF3FA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'EJEMPLO CON 3 HERMANOS',
                    style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                      color: ColoresDoyang.tintaGrafito,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '1.° ${formatearMxn(baseCentavos).replaceAll(' MXN', '')} · 2.° ${formatearMxn(h2).replaceAll(' MXN', '')} · 3.° ${formatearMxn(h3).replaceAll(' MXN', '')}',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.tintaCinturonNegro,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Total al mes: ${formatearMxn(total3).replaceAll(' MXN', '')}',
                    style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _BotonesModal(
              keyGuardar: const Key('btn-guardar-mensualidad-academia'),
              onCancelar: () => Navigator.of(ctx).pop(),
              onGuardar: () {
                final recargo = montoOCero(recargoCtrl.text);
                final inscripcion = montoOCero(inscripcionCtrl.text);
                if (recargo == null || inscripcion == null) {
                  setModalState(
                    () => errorMonto = 'Revisa el recargo y la inscripción; pueden ser 0.',
                  );
                  return;
                }
                if (enCantidad &&
                    (c2 == null ||
                        c3 == null ||
                        c2 > baseCentavos ||
                        c3 > baseCentavos)) {
                  setModalState(
                    () => errorFijo =
                        'Revisa los descuentos; no pueden ser más que la mensualidad.',
                  );
                  return;
                }
                ctrl.actualizarConfiguracionAcademia(
                  conDescuentos.copyWith(
                    diaLimitePago: diaLimite,
                    recargoMoraCentavos: recargo,
                    inscripcionCentavos: inscripcion,
                  ),
                );
                Navigator.of(ctx).pop();
              },
            ),
          ],
        );
      },
    ),
  );
}

// ── 1.5 PLANTILLA Y SUELDOS (VENTANA) ─────────────────────────────────────────

void _abrirModalPlantillaSueldos(
  BuildContext context,
  AcademiaConfig acad,
  ControladorDoyang ctrl,
  MotorDoyang motor,
) {
  var instructores = acad.instructoresActivosCount;
  final sueldoCtrl = TextEditingController(
    text: (acad.sueldoSemanalPlantillaCentavos / 100).toStringAsFixed(2),
  );
  final semanas = motor.semanasDelMes();

  _mostrarModalAbajo<void>(
    context,
    titulo: 'PLANTILLA Y SUELDOS',
    subtitulo: 'Instructores y pago semanal',
    cuerpo: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final txt = sueldoCtrl.text.trim();
        final sueldoSemanal = (txt == '0' || txt == '0.00')
            ? 0
            : (parsearMontoMxnACentavosSeguro(txt) ??
                acad.sueldoSemanalPlantillaCentavos);
        final totalMes = sueldoSemanal * semanas;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _StepperPorcentaje(
              titulo: 'Instructores en plantilla',
              subtitulo: 'Toca − o + para quitar o agregar',
              valor: instructores,
              sufijo: '',
              onMenos: () => setModalState(() {
                if (instructores > 0) instructores--;
              }),
              onMas: () => setModalState(() => instructores++),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('input-ajustes-sueldos'),
              controller: sueldoCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setModalState(() {}),
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w800),
              decoration: const InputDecoration(
                labelText: 'Sueldo semanal de la plantilla',
                prefixText: '\$ ',
                helperText: 'El total que se paga cada semana a la plantilla.',
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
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
                          'ESTE MES',
                          style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                            color: ColoresDoyang.tintaGrafito,
                          ),
                        ),
                        Text(
                          '$semanas semanas × ${formatearMxn(sueldoSemanal).replaceAll(' MXN', '')}',
                          style: TipografiaDoyang.metadato(
                            color: ColoresDoyang.tintaGrafito,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    formatearMxn(totalMes).replaceAll(' MXN', ''),
                    style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _BotonesModal(
              keyGuardar: const Key('btn-guardar-plantilla-academia'),
              onCancelar: () => Navigator.of(ctx).pop(),
              onGuardar: () {
                final raw = sueldoCtrl.text.trim();
                final sueldoFinal = (raw == '0' || raw == '0.00')
                    ? 0
                    : (parsearMontoMxnACentavosSeguro(raw) ??
                        acad.sueldoSemanalPlantillaCentavos);
                ctrl.actualizarConfiguracionAcademia(
                  acad.copyWith(
                    instructoresActivosCount: instructores,
                    sueldoSemanalPlantillaCentavos: sueldoFinal,
                  ),
                );
                Navigator.of(ctx).pop();
              },
            ),
          ],
        );
      },
    ),
  );
}

// ── 1.6 COLOR DE LA ACADEMIA (VENTANA) ────────────────────────────────────────

const _coloresPredefinidos = <({String nombre, String hex})>[
  (nombre: 'CUPA Azul', hex: '#1F4FD1'),
  (nombre: 'Marino Dojang', hex: '#031D38'),
  (nombre: 'Rojo Hong', hex: '#B20602'),
  (nombre: 'Verde Tatami', hex: '#146C43'),
  (nombre: 'Naranja Tigre', hex: '#D94E0F'),
  (nombre: 'Grafito Negro', hex: '#1E242E'),
];

String? _nombreColorPredefinido(String hex) {
  final limpio = hex.trim().toUpperCase();
  for (final c in _coloresPredefinidos) {
    if (c.hex.toUpperCase() == limpio) return c.nombre;
  }
  return null;
}

void _abrirModalColorAcademia(
  BuildContext context,
  AcademiaConfig acad,
  ControladorDoyang ctrl,
) {
  var seleccionado = acad.colorPrimarioHex.toUpperCase();
  final hexCtrl = TextEditingController(text: seleccionado);

  _mostrarModalAbajo<void>(
    context,
    titulo: 'COLOR DE LA ACADEMIA',
    subtitulo: 'Toca un color para elegirlo',
    cuerpo: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        Color colorActual;
        try {
          colorActual = Color(hexAArgb(seleccionado));
        } catch (_) {
          colorActual = ColoresDoyang.azulChung;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.05,
              children: <Widget>[
                for (final item in _coloresPredefinidos)
                  InkWell(
                    onTap: () {
                      setModalState(() {
                        seleccionado = item.hex;
                        hexCtrl.text = item.hex;
                      });
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: seleccionado.toUpperCase() == item.hex
                              ? ColoresDoyang.tintaCinturonNegro
                              : ColoresDoyang.bordePiedra,
                          width: seleccionado.toUpperCase() == item.hex ? 2 : 1,
                        ),
                      ),
                      child: Stack(
                        children: <Widget>[
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Color(hexAArgb(item.hex)),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.nombre,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          if (seleccionado.toUpperCase() == item.hex)
                            const Positioned(
                              top: 0,
                              right: 0,
                              child: Icon(
                                Icons.check_circle,
                                size: 16,
                                color: ColoresDoyang.tintaCinturonNegro,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: hexCtrl,
              onChanged: (v) {
                try {
                  hexAArgb(v.trim());
                  setModalState(() => seleccionado = v.trim().toUpperCase());
                } catch (_) {}
              },
              decoration: const InputDecoration(
                labelText: 'Otro color (código)',
                hintText: '#1F4FD1',
                prefixIcon: Icon(Icons.colorize_outlined),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'VISTA PREVIA',
              style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                color: ColoresDoyang.tintaGrafito,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ColoresDoyang.bordePiedra),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colorActual,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Botón principal',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colorActual.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Etiqueta',
                      style: TextStyle(
                        color: colorActual,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _BotonesModal(
              keyGuardar: const Key('btn-guardar-color-academia'),
              onCancelar: () => Navigator.of(ctx).pop(),
              onGuardar: () {
                ctrl.actualizarConfiguracionAcademia(
                  acad.copyWith(colorPrimarioHex: seleccionado),
                );
                Navigator.of(ctx).pop();
              },
            ),
          ],
        );
      },
    ),
  );
}

// ── 3.1 Y 3.2 ESCALAFÓN DE CINTAS Y EDITAR GRADO ──────────────────────────────

void _abrirModalFormatoExamen(
  BuildContext context,
  AcademiaConfig acad,
  ControladorDoyang ctrl,
) {
  var afiliacion = acad.afiliacionTextoOpcional ?? '';
  var logo1 = acad.afiliacionLogo1Base64Opcional;
  var logo2 = acad.afiliacionLogo2Base64Opcional;
  var plantilla = acad.plantillaFormatoBase64Opcional;
  var limpiarPlantilla = false;

  Future<String?> elegirImagen() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    return base64Encode(bytes);
  }

  showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialog) => AlertDialog(
        title: const Text('Formato de examen y afiliación'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextFormField(
                  key: const Key('input-afiliacion-texto'),
                  initialValue: afiliacion,
                  onChanged: (v) => afiliacion = v,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Afiliación o asociación (opcional)',
                    hintText: 'Ej. Unión Nacional de Taekwondo · FMTKD',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: () async {
                        final b = await elegirImagen();
                        if (b != null) setStateDialog(() => logo1 = b);
                      },
                      icon: const Icon(Icons.image_outlined, size: 16),
                      label: Text(
                        (logo1 ?? '').isEmpty ? 'Logo asociación 1' : 'Cambiar logo 1',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final b = await elegirImagen();
                        if (b != null) setStateDialog(() => logo2 = b);
                      },
                      icon: const Icon(Icons.image_outlined, size: 16),
                      label: Text(
                        (logo2 ?? '').isEmpty ? 'Logo asociación 2' : 'Cambiar logo 2',
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Text(
                  'Plantilla de examen en blanco (opcional)',
                  style: TipografiaDoyang.celda(peso: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Si subes la imagen de tu formato en papel (tamaño carta), el PDF la usará de fondo. Si no, se usa el formato digital.',
                  style: TipografiaDoyang.metadato(),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton.icon(
                      key: const Key('btn-subir-plantilla-examen'),
                      onPressed: () async {
                        final b = await elegirImagen();
                        if (b != null) {
                          setStateDialog(() {
                            plantilla = b;
                            limpiarPlantilla = false;
                          });
                        }
                      },
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: Text(
                        (plantilla ?? '').isEmpty
                            ? 'Subir plantilla'
                            : 'Cambiar plantilla',
                      ),
                    ),
                    if ((plantilla ?? '').isNotEmpty)
                      TextButton(
                        onPressed: () => setStateDialog(() {
                          plantilla = null;
                          limpiarPlantilla = true;
                        }),
                        child: const Text('Quitar plantilla'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-guardar-formato-examen'),
            onPressed: () {
              ctrl.guardarAfiliacionYPlantilla(
                afiliacionTextoOpcional: afiliacion.trim(),
                afiliacionLogo1Base64Opcional: logo1,
                afiliacionLogo2Base64Opcional: logo2,
                plantillaFormatoBase64Opcional: plantilla,
                limpiarPlantillaFormato: limpiarPlantilla,
              );
              Navigator.of(ctx).pop();
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
}

void _abrirPantallaEscalafon(
  BuildContext context,
  EstadoAppDoyang estado,
  ControladorDoyang ctrl,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const _PantallaEscalafonCintas(),
    ),
  );
}

class _PantallaEscalafonCintas extends ConsumerStatefulWidget {
  const _PantallaEscalafonCintas();

  @override
  ConsumerState<_PantallaEscalafonCintas> createState() =>
      _PantallaEscalafonCintasState();
}

class _PantallaEscalafonCintasState
    extends ConsumerState<_PantallaEscalafonCintas> {
  String _tab = 'kup'; // 'kup' | 'poom' | 'dan'

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(controladorDoyangProvider);
    final ctrl = ref.read(controladorDoyangProvider.notifier);
    final grados = estado.motor.grados;
    final kups = grados
        .where((g) => !g.esPoom && !g.codigo.contains('Dan'))
        .toList();
    final pooms = grados.where((g) => g.esPoom).toList();
    final dans = grados.where((g) => g.codigo.contains('Dan')).toList();
    final lista = _tab == 'kup' ? kups : (_tab == 'poom' ? pooms : dans);

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      appBar: AppBar(
        backgroundColor: ColoresDoyang.tintaCinturonNegro,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'ESCALAFÓN DE CINTAS',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            Text(
              estado.motor.academia.nombre,
              style: const TextStyle(
                fontSize: 12,
                color: ColoresDoyang.papelDobok,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _ChipTabEscalafon(
                  etiqueta: 'Kup · ${kups.length}',
                  activo: _tab == 'kup',
                  onTap: () => setState(() => _tab = 'kup'),
                ),
                _ChipTabEscalafon(
                  etiqueta: 'Poom · ${pooms.length}',
                  activo: _tab == 'poom',
                  onTap: () => setState(() => _tab = 'poom'),
                ),
                _ChipTabEscalafon(
                  etiqueta: 'Dan · ${dans.length}',
                  activo: _tab == 'dan',
                  onTap: () => setState(() => _tab = 'dan'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Toca un grado para editarlo. A la derecha, el costo del examen.',
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.tintaGrafito,
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              itemCount: lista.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final g = lista[i];
                final req = g.orden == 1
                    ? 'Grado de inicio'
                    : 'Mín. ${g.porcentajeAsistenciaMinimo}% asistencia · ${g.mesesMinimos} meses';
                return InkWell(
                  onTap: () => _abrirModalEditarGrado(
                    context,
                    ctrl,
                    gradoExistente: g,
                    totalGrados: grados.length,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: ColoresDoyang.bordePiedra),
                    ),
                    child: Row(
                      children: <Widget>[
                        BeltWidget(
                          grado: g,
                          compacto: true,
                          mostrarEtiqueta: false,
                          minimalista: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                g.nombre.replaceFirst('Cinta ', ''),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: ColoresDoyang.tintaCinturonNegro,
                                ),
                              ),
                              Text(
                                g.codigo,
                                style: TipografiaDoyang.metadato(
                                  color: ColoresDoyang.tintaGrafito,
                                ),
                              ),
                              Text(
                                req,
                                style: TipografiaDoyang.metadato(
                                  color: ColoresDoyang.tintaGrafito,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '\$${(g.costoExamenCentavos / 100).round()}',
                          style: const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right,
                          color: ColoresDoyang.tintaGrafito,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _abrirModalEditarGrado(
                  context,
                  ctrl,
                  totalGrados: grados.length,
                  esPoomPorDefecto: _tab == 'poom',
                  esDanPorDefecto: _tab == 'dan',
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 56),
                  backgroundColor: ColoresDoyang.tintaCinturonNegro,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Agregar grado'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipTabEscalafon extends StatelessWidget {
  final String etiqueta;
  final bool activo;
  final VoidCallback onTap;

  const _ChipTabEscalafon({
    required this.etiqueta,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: DimensionesDoyang.objetivoTactilMinimo,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: activo ? ColoresDoyang.tintaCinturonNegro : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: activo
                ? ColoresDoyang.tintaCinturonNegro
                : ColoresDoyang.bordeFuerte,
          ),
        ),
        // Del ancho de su texto: así caben los tres en un renglón.
        child: Center(
          widthFactor: 1,
          child: Text(
            etiqueta,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: activo ? Colors.white : ColoresDoyang.tintaCinturonNegro,
            ),
          ),
        ),
      ),
    );
  }
}

const _coloresCintaOpciones = <String>[
  '#F4F2ED',
  '#EA580C',
  '#EAB308',
  '#16803C',
  '#1D4ED8',
  '#78350F',
  '#BC2220',
  '#14181F',
];

void _abrirModalEditarGrado(
  BuildContext context,
  ControladorDoyang ctrl, {
  GradoCinta? gradoExistente,
  required int totalGrados,
  bool esPoomPorDefecto = false,
  bool esDanPorDefecto = false,
}) {
  final esNuevo = gradoExistente == null;
  final codigoCtrl = TextEditingController(
    text: gradoExistente?.codigo ??
        (esPoomPorDefecto ? '2.º Poom' : (esDanPorDefecto ? '2.º Dan' : '')),
  );
  final nombreCtrl = TextEditingController(text: gradoExistente?.nombre ?? '');
  final costoCtrl = TextEditingController(
    text: gradoExistente != null
        ? (gradoExistente.costoExamenCentavos / 100).toStringAsFixed(2)
        : '500.00',
  );
  var colorBase = gradoExistente?.colorBaseHex ?? '#F4F2ED';
  String? colorFranja = gradoExistente?.colorPuntaHex;
  var asistenciaPct = gradoExistente?.porcentajeAsistenciaMinimo ?? 80;
  var mesesMinimos = gradoExistente?.mesesMinimos ?? 3;
  var revisado = false;
  var costoMal = false;

  _mostrarModalAbajo<void>(
    context,
    titulo: esNuevo ? 'AGREGAR GRADO' : 'EDITAR GRADO',
    subtitulo: esNuevo
        ? 'Nuevo grado en el escalafón'
        : 'Grado ${gradoExistente.orden} de $totalGrados',
    cuerpo: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final preview = GradoCinta(
          id: gradoExistente?.id ?? 'preview',
          orden: gradoExistente?.orden ?? (totalGrados + 1),
          codigo: codigoCtrl.text.trim().isEmpty ? 'Grado' : codigoCtrl.text.trim(),
          nombre: nombreCtrl.text.trim().isEmpty ? 'Cinta' : nombreCtrl.text.trim(),
          colorBaseHex: colorBase,
          colorPuntaHex: colorFranja,
          esPoom: gradoExistente?.esPoom ?? esPoomPorDefecto,
          mesesMinimos: mesesMinimos,
          asistenciasMinimas: gradoExistente?.asistenciasMinimas ?? 20,
          porcentajeAsistenciaMinimo: asistenciaPct,
          costoExamenCentavos: 0,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: BeltWidget(
                grado: preview,
                compacto: false,
                mostrarEtiqueta: false,
                minimalista: true,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Las cintas avanzadas llevan una franja al centro con el color del siguiente grado.',
              textAlign: TextAlign.center,
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.tintaGrafito,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: codigoCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Grado',
                      errorText: revisado && codigoCtrl.text.trim().isEmpty
                          ? 'Escribe el grado.'
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: nombreCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Nombre de la cinta',
                      errorText: revisado && nombreCtrl.text.trim().isEmpty
                          ? 'Escribe el nombre.'
                          : null,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Color de la cinta',
              style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                color: ColoresDoyang.tintaCinturonNegro,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final hex in _coloresCintaOpciones)
                  InkWell(
                    onTap: () => setModalState(() => colorBase = hex),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(hexAArgb(hex)),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colorBase.toUpperCase() == hex
                              ? ColoresDoyang.tintaCinturonNegro
                              : ColoresDoyang.bordeFuerte,
                          width: colorBase.toUpperCase() == hex ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Franja al centro',
              style: TipografiaDoyang.metadato(peso: FontWeight.w700, 
                color: ColoresDoyang.tintaCinturonNegro,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                InkWell(
                  onTap: () => setModalState(() => colorFranja = null),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 40,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: colorFranja == null
                            ? ColoresDoyang.tintaCinturonNegro
                            : ColoresDoyang.bordeFuerte,
                        width: colorFranja == null ? 2.5 : 1,
                      ),
                    ),
                    child: const Text(
                      'Sin',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                for (final hex in _coloresCintaOpciones)
                  InkWell(
                    onTap: () => setModalState(() => colorFranja = hex),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(hexAArgb(hex)),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colorFranja?.toUpperCase() == hex
                              ? ColoresDoyang.tintaCinturonNegro
                              : ColoresDoyang.bordeFuerte,
                          width: colorFranja?.toUpperCase() == hex ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _StepperPorcentaje(
              titulo: 'Asistencia mínima',
              subtitulo: 'De sus clases desde el último examen',
              valor: asistenciaPct,
              sufijo: '%',
              onMenos: () => setModalState(
                () => asistenciaPct = (asistenciaPct - 5).clamp(0, 100),
              ),
              onMas: () => setModalState(
                () => asistenciaPct = (asistenciaPct + 5).clamp(0, 100),
              ),
            ),
            const SizedBox(height: 10),
            _StepperPorcentaje(
              titulo: 'Meses mínimos',
              subtitulo: 'Desde su último examen',
              valor: mesesMinimos,
              sufijo: '',
              onMenos: () => setModalState(() {
                if (mesesMinimos > 0) mesesMinimos--;
              }),
              onMas: () => setModalState(() => mesesMinimos++),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: costoCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w800),
              decoration: InputDecoration(
                labelText: 'Costo del examen',
                prefixText: '\$ ',
                errorText: costoMal ? 'Escribe el costo; 0 si no cuesta.' : null,
              ),
            ),
            if (!esNuevo) ...<Widget>[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('Quitar grado'),
                      content: Text(
                        '¿Seguro que deseas quitar "${gradoExistente.nombre}" del escalafón?',
                      ),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () => Navigator.of(dCtx).pop(false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: ColoresDoyang.selloHong,
                          ),
                          onPressed: () => Navigator.of(dCtx).pop(true),
                          child: const Text('Quitar'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && ctx.mounted) {
                    if (ctrl.eliminarGradoPersonalizado(gradoExistente.id)) {
                      Navigator.of(ctx).pop();
                    }
                  }
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: ColoresDoyang.selloHong,
                ),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Quitar este grado'),
              ),
            ],
            const SizedBox(height: 16),
            _BotonesModal(
              onCancelar: () => Navigator.of(ctx).pop(),
              onGuardar: () {
                final codigo = codigoCtrl.text.trim();
                final nombre = nombreCtrl.text.trim();
                // 0 vale (examen sin costo); vacío o mal escrito, no.
                final costoCentavos =
                    parsearMontoMxnACentavosSeguro(costoCtrl.text) ??
                        (double.tryParse(costoCtrl.text.trim()) == 0 ? 0 : null);
                costoMal = costoCentavos == null;
                if (codigo.isEmpty || nombre.isEmpty || costoCentavos == null) {
                  setModalState(() => revisado = true);
                  return;
                }
                final nuevo = GradoCinta(
                  id: gradoExistente?.id ??
                      'grado-${DateTime.now().millisecondsSinceEpoch}',
                  orden: gradoExistente?.orden ?? (totalGrados + 1),
                  codigo: codigo,
                  nombre: nombre,
                  colorBaseHex: colorBase,
                  colorPuntaHex: colorFranja,
                  esPoom: gradoExistente?.esPoom ?? esPoomPorDefecto,
                  mesesMinimos: mesesMinimos,
                  asistenciasMinimas: gradoExistente?.asistenciasMinimas ?? 20,
                  porcentajeAsistenciaMinimo: asistenciaPct,
                  costoExamenCentavos: costoCentavos,
                );
                if (ctrl.guardarGradoPersonalizado(nuevo)) {
                  Navigator.of(ctx).pop();
                }
              },
            ),
          ],
        );
      },
    ),
  );
}

class _StepperPorcentaje extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final int valor;
  final String sufijo;
  final VoidCallback onMenos;
  final VoidCallback onMas;

  const _StepperPorcentaje({
    required this.titulo,
    required this.subtitulo,
    required this.valor,
    required this.sufijo,
    required this.onMenos,
    required this.onMas,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ColoresDoyang.bordePiedra),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: ColoresDoyang.tintaCinturonNegro,
                  ),
                ),
                Text(
                  subtitulo,
                  style: TipografiaDoyang.metadato(
                    color: ColoresDoyang.tintaGrafito,
                  ),
                ),
              ],
            ),
          ),
          _BotonStepper(icono: Icons.remove, onTap: onMenos),
          SizedBox(
            width: 58,
            child: Text(
              '$valor$sufijo',
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontWeight: FontWeight.w800),
            ),
          ),
          _BotonStepper(icono: Icons.add, onTap: onMas),
        ],
      ),
    );
  }
}

class _BotonStepper extends StatelessWidget {
  final IconData icono;
  final VoidCallback onTap;

  const _BotonStepper({required this.icono, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ColoresDoyang.papelDobok,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ColoresDoyang.bordeFuerte),
        ),
        child: Icon(icono, size: 20, color: ColoresDoyang.tintaCinturonNegro),
      ),
    );
  }
}

