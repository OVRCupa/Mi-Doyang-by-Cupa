import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../estado/controlador_doyang.dart';
import '../servicios/cliente_red_doyang.dart';
import '../theme/tema_doyang.dart';
import 'asistente_nuevo_alumno.dart';
import 'codigo_qr.dart';

/// Portal de las familias en el navegador (iPhone, Android o computadora).
const urlPortalFamilia =
    'https://mi-doyang-familia.administracion-f67.workers.dev';

/// QR y enlace para que una familia vea a sus hijos desde su celular.
Future<void> mostrarInvitacionFamilia(BuildContext context, TutorFamilia tutor) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DialogoInvitacionFamilia(tutor: tutor),
    );

class _DialogoInvitacionFamilia extends ConsumerStatefulWidget {
  final TutorFamilia tutor;

  const _DialogoInvitacionFamilia({required this.tutor});

  @override
  ConsumerState<_DialogoInvitacionFamilia> createState() =>
      _DialogoInvitacionFamiliaState();
}

class _DialogoInvitacionFamiliaState
    extends ConsumerState<_DialogoInvitacionFamilia> {
  late Future<String> _enlace = _pedir();

  Future<String> _pedir() async {
    final r = await ref
        .read(controladorDoyangProvider.notifier)
        .generarQrDispositivo(tutorId: widget.tutor.id);
    // El portal web solo habla con el servidor de la nube.
    return ClienteRedDoyang.esServidorNube(r.enlace.servidor)
        ? r.enlace.aEnlaceFamilia(urlPortalFamilia)
        : r.enlace.aTexto();
  }

  Future<void> _mandar(String enlace) async {
    final academia = ref.read(controladorDoyangProvider).motor.academia.nombre;
    final tel = normalizarWhatsapp10Digitos(widget.tutor.telefonoWhatsapp);
    final mensaje = 'Hola, ${widget.tutor.nombreCompleto}. Con este enlace ves los '
        'pagos, el avance y el calendario de tus hijos en $academia. Es personal, '
        'sirve una vez y vence en 3 días: $enlace';
    await launchUrl(
      Uri.parse(
        'https://wa.me/${tel == null ? "" : "52$tel"}'
        '?text=${Uri.encodeComponent(mensaje)}',
      ),
      mode: LaunchMode.externalApplication,
    ).catchError((_) => false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text('Acceso de ${widget.tutor.nombreCompleto}'),
        content: SizedBox(
          width: 380,
          child: FutureBuilder<String>(
            future: _enlace,
            builder: (context, r) {
              if (r.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (r.hasError) {
                return Text(
                  mensajeDeError(r.error!),
                  style: TipografiaDoyang.cuerpo(color: ColoresDoyang.selloHong),
                );
              }
              final enlace = r.data!;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Que lo escanee con su celular. Es solo para esta familia: sirve '
                    'una vez y vence en 3 días.',
                    style: TipografiaDoyang.cuerpo(),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: CodigoQrDoyang(
                      key: const Key('qr-familia'),
                      datos: enlace,
                      tamano: 220,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => _mandar(enlace),
                    child: const Text('Mandar por WhatsApp'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Clipboard.setData(ClipboardData(text: enlace)),
                    child: const Text('Copiar enlace'),
                  ),
                ],
              );
            },
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () => setState(() => _enlace = _pedir()),
            child: const Text('Nuevo QR'),
          ),
        ],
      );
}

/// Inscripciones que mandaron las familias y faltan de revisar.
Future<void> mostrarSolicitudesInscripcion(BuildContext context) =>
    showDialog<void>(
      context: context,
      builder: (_) => const _DialogoSolicitudes(),
    );

class _DialogoSolicitudes extends ConsumerWidget {
  const _DialogoSolicitudes();

  Future<void> _descartar(
    BuildContext context,
    WidgetRef ref,
    SolicitudInscripcion s,
  ) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Descartar solicitud'),
        content: Text(
          'Se borran los datos que mandaron de ${s.nombreCompleto}. No se puede '
          'deshacer.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('btn-confirmar-descartar'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (si == true) {
      ref
          .read(controladorDoyangProvider.notifier)
          .atenderSolicitud(s.id, inscrita: false);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista =
        ref.watch(controladorDoyangProvider).motor.solicitudesInscripcion;
    return AlertDialog(
      scrollable: true,
      title: const Text('Solicitudes de inscripción'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (lista.isEmpty)
              Text('No hay solicitudes por revisar.', style: TipografiaDoyang.cuerpo()),
            for (final s in lista)
              Padding(
                key: Key('solicitud-${s.id}'),
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      s.nombreCompleto,
                      style: TipografiaDoyang.cuerpo(peso: FontWeight.w700),
                    ),
                    Text(
                      'Nació el ${fechaLegible(s.fechaNacimientoIso)}\n'
                      '${s.nombreTutor} · ${s.whatsappTutor}'
                      '${s.tutorIdOpcional == null ? "" : "\nYa es familia de la academia"}',
                      style: TipografiaDoyang.metadato(),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        FilledButton(
                          key: Key('btn-inscribir-${s.id}'),
                          onPressed: () =>
                              mostrarAsistenteNuevoAlumno(context, solicitud: s),
                          child: const Text('Revisar e inscribir'),
                        ),
                        TextButton(
                          key: Key('btn-descartar-${s.id}'),
                          onPressed: () => _descartar(context, ref, s),
                          child: const Text('Descartar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
