import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/generador_pdf_ticket.dart';
import '../servicios/utilidades_externas.dart';
import '../theme/tema_doyang.dart';

/// Pantalla de confirmación tras cobrar un pago (PDF págs. 17–18):
/// muestra el monto cobrado, cambio, datos del ticket y permite enviar el PDF
/// angosto por WhatsApp o abrirlo.
Future<void> mostrarPantallaPagoRegistrado(
  BuildContext context, {
  required TicketPago ticket,
  required AcademiaConfig academia,
  required TutorFamilia tutor,
  required String nombreAlumno,
  required VoidCallback alVerPdf,
}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _PantallaPagoRegistrado(
        ticket: ticket,
        academia: academia,
        tutor: tutor,
        nombreAlumno: nombreAlumno,
        alVerPdf: alVerPdf,
      ),
    ),
  );
}

class _PantallaPagoRegistrado extends StatelessWidget {
  final TicketPago ticket;
  final AcademiaConfig academia;
  final TutorFamilia tutor;
  final String nombreAlumno;
  final VoidCallback alVerPdf;

  const _PantallaPagoRegistrado({
    required this.ticket,
    required this.academia,
    required this.tutor,
    required this.nombreAlumno,
    required this.alVerPdf,
  });

  @override
  Widget build(BuildContext context) {
    final esEfectivo = ticket.metodoPago == MetodoPago.efectivo;
    final subtituloMetodo = esEfectivo
        ? (ticket.cambioCentavosOpcional != null
            ? 'en efectivo · cambio ${formatearMxn(ticket.cambioCentavosOpcional!)}'
            : 'en efectivo')
        : 'por transferencia';
    final conceptos = ticket.lineas.map((l) => l.concepto).join(', ');
    final folioCorto = ticket.folio.split('-').last;
    final primerNombreTutor = tutor.nombreCompleto.split(' ').first;
    final mensajeWhatsApp =
        'Hola $primerNombreTutor, te mandamos el comprobante del pago de $nombreAlumno (${formatearMxn(ticket.totalPagadoCentavos)}). ${academia.nombre}.';

    return Scaffold(
      backgroundColor: ColoresDoyang.papelDobok,
      appBar: AppBar(
        backgroundColor: ColoresDoyang.tintaCinturonNegro,
        foregroundColor: ColoresDoyang.superficieTatami,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'PAGO REGISTRADO',
              style: TipografiaDoyang.tituloSeccion(
                color: ColoresDoyang.superficieTatami,
              ),
            ),
            Text(
              'Folio ${ticket.folio}',
              style: TipografiaDoyang.metadato(
                color: ColoresDoyang.papelDobok,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: const BoxDecoration(
                                      color: ColoresDoyang.fondoJadeSuave,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.check_rounded,
                                      color: ColoresDoyang.jadeAprobado,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          formatearMxn(
                                            ticket.totalPagadoCentavos,
                                          ),
                                          style: TipografiaDoyang.dinero(
                                            tamano: 22,
                                          ),
                                        ),
                                        Text(
                                          subtituloMetodo,
                                          style: TipografiaDoyang.metadato(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 22),
                              _fila('Alumno', nombreAlumno),
                              _fila('Tutor', tutor.nombreCompleto),
                              _fila('Concepto', conceptos),
                              _fila(
                                'Cobró',
                                ticket.cobradoPorNombreOpcional ??
                                    ticket.cajeroUsuarioId,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'LO QUE RECIBE ${primerNombreTutor.toUpperCase()}',
                        style: TipografiaDoyang.etiqueta(),
                      ),
                      const SizedBox(height: 8),
                      Card(
                        color: ColoresDoyang.superficieAlterna,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: ColoresDoyang.superficieTatami,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    const Icon(
                                      Icons.picture_as_pdf_outlined,
                                      color: ColoresDoyang.tintaCinturonNegro,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            'Comprobante-$folioCorto.pdf',
                                            style: TipografiaDoyang.celda(
                                              peso: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            'Ticket angosto · 1 página',
                                            style: TipografiaDoyang.metadato(),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                mensajeWhatsApp,
                                style: TipografiaDoyang.celda(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('pago-registrado-whatsapp'),
                style: FilledButton.styleFrom(
                  minimumSize:
                      const Size(0, DimensionesDoyang.altoBotonPrincipal),
                  backgroundColor: ColoresDoyang.tintaCinturonNegro,
                ),
                onPressed: () async {
                  await GeneradorPdfTicket.compartirPdfWhatsApp(
                    ticket: ticket,
                    academia: academia,
                    nombreTutor: tutor.nombreCompleto,
                    nombreAlumno: nombreAlumno,
                    mensaje: mensajeWhatsApp,
                  );
                  final tel10 =
                      normalizarWhatsapp10Digitos(tutor.telefonoWhatsapp);
                  if (tel10 != null) {
                    await abrirEnlaceExterno(
                      'https://wa.me/52$tel10?text=${Uri.encodeComponent(mensajeWhatsApp)}',
                    );
                  }
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: Text('Enviar por WhatsApp a $primerNombreTutor'),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          DimensionesDoyang.altoBotonPrincipal,
                        ),
                      ),
                      onPressed: alVerPdf,
                      child: const Text('Ver PDF'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('pago-registrado-terminar'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          DimensionesDoyang.altoBotonPrincipal,
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Terminar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fila(String etiqueta, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(etiqueta, style: TipografiaDoyang.metadato()),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              valor,
              textAlign: TextAlign.end,
              style: TipografiaDoyang.celda(peso: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
