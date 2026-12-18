import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/logo_mi_doyang.dart';
import '../theme/tema_doyang.dart';

/// Abre la hoja inferior "Logo de la academia" (Galería, Tomar foto, Archivos)
/// y luego la pantalla oscura "Ajusta tu logo" con zoom/encuadre, devolviendo
/// el Base64 listo para guardar.
Future<String?> seleccionarYAjustarLogoAcademia(
  BuildContext context, {
  required String nombreAcademia,
}) async {
  final opcion = await showModalBottomSheet<String>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(DimensionesDoyang.radioContenedor),
      ),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'LOGO DE LA ACADEMIA',
              style: TipografiaDoyang.tituloSeccion(),
            ),
            const SizedBox(height: 12),
            if (!kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.iOS)) ...<Widget>[
              ListTile(
                key: const Key('logo-opcion-galeria'),
                minTileHeight: DimensionesDoyang.altoFilaTactil,
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Galería de fotos'),
                subtitle: const Text('Elige una imagen guardada'),
                onTap: () => Navigator.of(ctx).pop('galeria'),
              ),
              ListTile(
                key: const Key('logo-opcion-camara'),
                minTileHeight: DimensionesDoyang.altoFilaTactil,
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Tomar foto'),
                subtitle: const Text('Usa la cámara del celular'),
                onTap: () => Navigator.of(ctx).pop('camara'),
              ),
            ],
            ListTile(
              key: const Key('logo-opcion-archivos'),
              minTileHeight: DimensionesDoyang.altoFilaTactil,
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('Archivos'),
              subtitle: const Text('Busca en tus descargas o en la nube'),
              onTap: () => Navigator.of(ctx).pop('archivos'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    ),
  );
  if (opcion == null || !context.mounted) return null;

  final picker = ImagePicker();
  final xfile = await picker.pickImage(
    source: opcion == 'camara' ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 800,
    imageQuality: 85,
  );
  if (xfile == null) return null;
  final bytes = await xfile.readAsBytes();
  if (bytes.isEmpty || !context.mounted) return null;

  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      builder: (_) => _PantallaAjustarLogo(
        bytesIniciales: bytes,
        nombreAcademia: nombreAcademia,
      ),
    ),
  );
}

class _PantallaAjustarLogo extends StatefulWidget {
  final Uint8List bytesIniciales;
  final String nombreAcademia;

  const _PantallaAjustarLogo({
    required this.bytesIniciales,
    required this.nombreAcademia,
  });

  @override
  State<_PantallaAjustarLogo> createState() => _PantallaAjustarLogoState();
}

class _PantallaAjustarLogoState extends State<_PantallaAjustarLogo> {
  late Uint8List _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = widget.bytesIniciales;
  }

  @override
  Widget build(BuildContext context) {
    final b64 = base64Encode(_bytes);
    return Scaffold(
      backgroundColor: ColoresDoyang.tintaCinturonNegro,
      appBar: AppBar(
        backgroundColor: ColoresDoyang.tintaCinturonNegro,
        foregroundColor: ColoresDoyang.superficieTatami,
        title: Text(
          'AJUSTA TU LOGO',
          style: TipografiaDoyang.tituloSeccion(
            color: ColoresDoyang.superficieTatami,
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: ColoresDoyang.superficieTatami,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InteractiveViewer(
                        minScale: 0.5,
                        maxScale: 4.0,
                        child: Image.memory(_bytes, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Mueve y acerca con dos dedos para que el logo quede dentro del cuadro.',
                textAlign: TextAlign.center,
                style: TipografiaDoyang.metadato(
                  color: ColoresDoyang.papelDobok,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    'Así se ve en el inicio:  ',
                    style: TipografiaDoyang.metadato(
                      color: ColoresDoyang.papelDobok,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: ColoresDoyang.azulMarinoMedio,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        LogoAcademia(
                          logoBase64Opcional: b64,
                          nombreAcademia: widget.nombreAcademia,
                          sobreOscuro: true,
                          alto: 32,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          widget.nombreAcademia,
                          style: TipografiaDoyang.celda(
                            color: ColoresDoyang.superficieTatami,
                            peso: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, DimensionesDoyang.altoBotonPrincipal),
                        foregroundColor: ColoresDoyang.superficieTatami,
                        side: const BorderSide(color: ColoresDoyang.superficieTatami),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Elegir otra'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      key: const Key('btn-usar-este-logo'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, DimensionesDoyang.altoBotonPrincipal),
                        backgroundColor: ColoresDoyang.superficieTatami,
                        foregroundColor: ColoresDoyang.tintaCinturonNegro,
                      ),
                      onPressed: () => Navigator.of(context).pop(b64),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Usar este logo'),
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
}
