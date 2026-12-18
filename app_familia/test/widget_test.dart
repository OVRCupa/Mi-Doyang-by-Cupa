import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mi_doyang_app/estado/controlador_doyang.dart';
import 'package:mi_doyang_core/mi_doyang_core.dart';
import 'package:mi_doyang_familia/main.dart';

void main() {
  testWidgets('Mi Doyang Familia muestra entrada con WhatsApp y abre Portal Padres al autenticar tutor', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MiDoyangFamiliaApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MI DOYANG FAMILIA'), findsOneWidget);
    expect(find.byKey(const Key('familia-whatsapp-input')), findsOneWidget);
    expect(find.byKey(const Key('familia-recibir-codigo')), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MiDoyangFamiliaApp)),
    );
    container
        .read(controladorDoyangProvider.notifier)
        .entrarConRolDeSesion(RolUsuario.tutor, tutorId: 'tutor-laura');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('nav-padre-inscripcion')), findsOneWidget);
  });
}
