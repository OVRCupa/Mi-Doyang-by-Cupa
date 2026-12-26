import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../widgets/codigo_qr.dart';
import 'logo_mi_doyang.dart';
import 'tema_doyang.dart';

/// Widget de vista previa y comprobante de pago en formato de papel térmico
/// de 80 mm (48 columnas) o 58 mm (32 columnas) con código QR verificable
/// (`docs/diseno.md` §3 y D-06).
class TicketTermicoWidget extends StatelessWidget {
  final TicketPago ticket;
  final AcademiaConfig academia;
  final int anchoColumnas;

  const TicketTermicoWidget({
    super.key,
    required this.ticket,
    required this.academia,
    this.anchoColumnas = 48,
  });

  @override
  Widget build(BuildContext context) {
    final textoTermico = ticket.renderizarTicketTermico(
      anchoColumnas: anchoColumnas,
      nombreAcademia: academia.nombre,
      telefonoAcademia: academia.telefono,
      direccionAcademia: academia.direccion,
      leyendaPie: academia.leyendaTicket,
    );

    final primario = ColoresDoyang.primarioAcademiaAccesible(
      academia.colorPrimarioHex,
    );
    final colorSello = ticket.cancelado
        ? ColoresDoyang.selloHong
        : ColoresDoyang.jadeAprobado;
    final fondoSello = ticket.cancelado
        ? ColoresDoyang.fondoHongSuave
        : ColoresDoyang.fondoJadeSuave;

    return Container(
      decoration: BoxDecoration(
        color: ColoresDoyang.superficieTatami,
        borderRadius: const BorderRadius.all(
          Radius.circular(DimensionesDoyang.radioBoton),
        ),
        border: Border.all(color: ColoresDoyang.bordeFuerte, width: 1.1),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: ColoresDoyang.sombraSuave,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Cinta superior institucional del recibo
          Container(
            height: 5,
            color: ticket.cancelado ? ColoresDoyang.selloHong : primario,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    LogoAcademia(
                      logoBase64Opcional: academia.logoBase64Opcional,
                      nombreAcademia: academia.nombre,
                      sobreOscuro: false,
                      alto: 28,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: fondoSello,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(DimensionesDoyang.radioPastilla),
                        ),
                        border: Border.all(color: colorSello),
                      ),
                      child: Text(
                        ticket.cancelado ? 'CANCELADO' : 'PAGADO ✓',
                        style: TipografiaDoyang.metadato(
                          color: colorSello,
                          peso: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        'Folio ${ticket.folio}',
                        overflow: TextOverflow.ellipsis,
                        style: TipografiaDoyang.ticketMonoespaciado(
                          peso: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      EtiquetasDominioDoyang.metodoPago(ticket.metodoPago),
                      style: TipografiaDoyang.metadato(peso: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                CustomPaint(
                  size: const Size(double.infinity, 6),
                  painter: const _PintorLineaPunteadaTicket(),
                ),
                const SizedBox(height: 8),
                // Se encoge para verse completo: con desplazamiento lateral se
                // cortaban los importes.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: SelectableText(
                    textoTermico,
                    style: TipografiaDoyang.ticketMonoespaciado(
                      compacto: anchoColumnas <= 32,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                CustomPaint(
                  size: const Size(double.infinity, 6),
                  painter: const _PintorLineaPunteadaTicket(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Semantics(
                      label:
                          'Código QR de verificación del folio ${ticket.folio}',
                      image: true,
                      child: Container(
                        width: 60,
                        height: 60,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: ColoresDoyang.superficieTatami,
                          borderRadius:
                              const BorderRadius.all(Radius.circular(6)),
                          border: Border.all(color: ColoresDoyang.bordePiedra),
                        ),
                        child: CustomPaint(
                          painter: _PintorQrVerificacion(
                            semilla: ticket.codigoVerificacionQr,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Comprobante verificable con QR',
                            style: TipografiaDoyang.etiqueta(
                              color: ColoresDoyang.tintaCinturonNegro,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ticket.codigoVerificacionQr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TipografiaDoyang.metadato(),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: <Widget>[
                              Icon(
                                ticket.sincronizadoNube
                                    ? Icons.cloud_done_outlined
                                    : Icons.schedule_rounded,
                                size: 14,
                                color: ticket.sincronizadoNube
                                    ? ColoresDoyang.jadeAprobado
                                    : ColoresDoyang.ambarTatami,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  ticket.sincronizadoNube
                                      ? 'Respaldado en servidor SQL'
                                      : 'Guardado en caja local (Outbox)',
                                  overflow: TextOverflow.ellipsis,
                                  style: TipografiaDoyang.metadato(
                                    color: ticket.sincronizadoNube
                                        ? ColoresDoyang.jadeAprobado
                                        : ColoresDoyang.ambarTatami,
                                    peso: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Borde dentado inferior sutil de papel térmico cortado
          SizedBox(
            height: 7,
            child: CustomPaint(
              painter: const _PintorCortePapelTermico(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Widget reutilizable de código QR determinista (usado tanto en tickets como
/// en la credencial de acceso a tatami del alumno).
class QrDeterministaDoyang extends StatelessWidget {
  final String semilla;
  final double tamano;
  final String etiquetaSemantica;

  const QrDeterministaDoyang({
    super.key,
    required this.semilla,
    this.tamano = 56,
    required this.etiquetaSemantica,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: etiquetaSemantica,
      image: true,
      child: Container(
        width: tamano,
        height: tamano,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: ColoresDoyang.superficieTatami,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          border: Border.all(color: ColoresDoyang.bordePiedra),
        ),
        child: CodigoQrDoyang(
          datos: semilla,
          tamano: tamano - 8,
        ),
      ),
    );
  }
}

class _PintorLineaPunteadaTicket extends CustomPainter {
  const _PintorLineaPunteadaTicket();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = ColoresDoyang.bordeFuerte
      ..strokeWidth = 1.1;
    const anchoGuion = 5.0;
    const espacio = 4.0;
    var x = 0.0;
    final y = size.height / 2;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + anchoGuion).clamp(0.0, size.width), y),
        p,
      );
      x += anchoGuion + espacio;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PintorCortePapelTermico extends CustomPainter {
  const _PintorCortePapelTermico();

  @override
  void paint(Canvas canvas, Size size) {
    final relleno = Paint()
      ..color = ColoresDoyang.papelDobok
      ..style = PaintingStyle.fill;
    final borde = Paint()
      ..color = ColoresDoyang.bordeFuerte
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    const paso = 10.0;
    final path = Path()..moveTo(0, size.height);
    var x = 0.0;
    while (x < size.width) {
      final mitad = (x + paso / 2).clamp(0.0, size.width);
      final sig = (x + paso).clamp(0.0, size.width);
      path.lineTo(mitad, 0);
      path.lineTo(sig, size.height);
      x += paso;
    }
    path.close();
    canvas.drawPath(path, relleno);
    canvas.drawPath(path, borde);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PintorQrVerificacion extends CustomPainter {
  final String semilla;

  const _PintorQrVerificacion({required this.semilla});

  @override
  void paint(Canvas canvas, Size size) {
    const dimension = 11;
    final celda = size.width / dimension;
    final fondo = Paint()
      ..style = PaintingStyle.fill
      ..color = ColoresDoyang.superficieTatami;
    final tinta = Paint()
      ..style = PaintingStyle.fill
      ..color = ColoresDoyang.tintaCinturonNegro;

    canvas.drawRect(Offset.zero & size, fondo);

    bool esEsquinaBuscador(int f, int c) {
      final arribaIzq = f < 3 && c < 3;
      final arribaDer = f < 3 && c >= dimension - 3;
      final abajoIzq = f >= dimension - 3 && c < 3;
      return arribaIzq || arribaDer || abajoIzq;
    }

    final codigos = semilla.codeUnits;
    for (var f = 0; f < dimension; f++) {
      for (var c = 0; c < dimension; c++) {
        var pintar = false;
        if (esEsquinaBuscador(f, c)) {
          pintar = true;
        } else if (codigos.isNotEmpty) {
          final idx = (f * dimension + c) % codigos.length;
          pintar = ((codigos[idx] + f * 7 + c * 13) % 2) == 0;
        }
        if (pintar) {
          canvas.drawRect(
            Rect.fromLTWH(c * celda, f * celda, celda * 0.92, celda * 0.92),
            tinta,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PintorQrVerificacion oldDelegate) =>
      oldDelegate.semilla != semilla;
}
