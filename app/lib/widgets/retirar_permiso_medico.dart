import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';

import '../estado/controlador_doyang.dart';
import '../theme/tema_doyang.dart';

/// Pregunta y retira el permiso de datos médicos de una familia. El permiso es
/// uno por tutor, así que se borran los de todos sus hijos. `true` si se retiró.
Future<bool> confirmarRetirarPermisoMedico(
  BuildContext context, {
  required ControladorDoyang ctrl,
  required TutorFamilia tutor,
  required List<Alumno> hijos,
}) async {
  final nombres = hijos.map((h) => h.nombreCompleto).join(', ');
  final si = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Retirar permiso de datos médicos'),
      content: Text(
        'Se borran el tipo de sangre, las alergias, el seguro y los demás datos '
        'médicos de $nombres. La academia ya no los tendrá en una emergencia. '
        'No se puede deshacer; si cambian de opinión, hay que capturarlos otra vez.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('btn-confirmar-retirar-permiso'),
          style: FilledButton.styleFrom(backgroundColor: ColoresDoyang.selloHong),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Retirar y borrar'),
        ),
      ],
    ),
  );
  return si == true && ctrl.retirarPermisoMedico(tutor.id);
}
