import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../servicios/generador_pdf_credenciales.dart';
import '../servicios/pdf_comun.dart';
import '../theme/tema_doyang.dart';
import 'codigo_qr.dart';

/// PDF con la credencial de cada alumno del grupo, para imprimir y recortar.
Future<void> descargarCredenciales(
  BuildContext context,
  MotorDoyang motor,
  GrupoAcademia grupo,
) async {
  final alumnos = motor.alumnosActivos
      .where((a) => grupo.alumnosIds.contains(a.id))
      .toList()
    ..sort((a, b) => a.nombreCompleto.compareTo(b.nombreCompleto));
  if (alumnos.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Este grupo no tiene alumnos activos.')),
    );
    return;
  }
  await entregarArchivo(
    context,
    nombre: 'Credenciales-${nombreDeArchivo(grupo.nombre)}.pdf',
    generar: () => generarPdfCredenciales(
      academia: motor.academia,
      grupo: grupo.nombre,
      alumnos: alumnos,
    ),
  );
}

/// El QR del alumno en grande, para enseñarlo desde el celular de la familia.
Future<void> mostrarPaseQr(BuildContext context, Alumno alumno) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(alumno.nombreCompleto),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CodigoQrDoyang(
              datos: alumno.codigoQr,
              etiquetaAccesible: 'Código QR de asistencia de ${alumno.nombreCompleto}',
            ),
            const SizedBox(height: DimensionesDoyang.espacioSm),
            Text(
              'Sube el brillo de la pantalla para que lo lea más rápido.',
              textAlign: TextAlign.center,
              style: TipografiaDoyang.metadato(),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
