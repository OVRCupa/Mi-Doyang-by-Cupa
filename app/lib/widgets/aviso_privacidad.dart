import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/tema_doyang.dart';

/// Dirección pública del aviso de privacidad de OVR CUPA.
const String urlAvisoPrivacidad = 'https://www.ovrcupa.com/legal';

/// Abre el aviso en el navegador. Si no se puede, enseña la dirección.
Future<void> abrirAvisoPrivacidad(BuildContext context) async {
  final abrio = await launchUrl(
    Uri.parse(urlAvisoPrivacidad),
    mode: LaunchMode.externalApplication,
  ).catchError((_) => false);
  if (!abrio && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Abre en tu navegador: $urlAvisoPrivacidad'),
      ),
    );
  }
}

/// Botón "Leer el aviso de privacidad".
class EnlaceAvisoPrivacidad extends StatelessWidget {
  final String texto;

  const EnlaceAvisoPrivacidad({
    super.key,
    this.texto = 'Leer el aviso de privacidad',
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const Key('enlace-aviso-privacidad'),
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: ColoresDoyang.azulChung,
        ),
        onPressed: () => abrirAvisoPrivacidad(context),
        icon: const Icon(Icons.open_in_new_rounded, size: 18),
        label: Text(texto),
      ),
    );
  }
}

/// Pregunta antes de registrar una autorización del padre o tutor que se dio
/// fuera de la app (en papel o en persona). Devuelve `true` solo si se confirma.
Future<bool> confirmarAutorizacionTutor(
  BuildContext context, {
  required String titulo,
  required String detalle,
  required String textoBoton,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Text(
          '$detalle\n\nConfirma solo si ya tienes la autorización del padre, '
          'madre o tutor (o del alumno, si es mayor de edad).',
        ),
        actions: <Widget>[
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirmar-autorizacion-tutor'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(textoBoton),
          ),
        ],
      ),
    ) ??
    false;
