import 'package:cladonia/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('without an account, the home screen explains pairing', (
    tester,
  ) async {
    await tester.pumpWidget(const CladoniaApp());
    await tester.pumpAndSettle();

    expect(find.text('No account yet'), findsOneWidget);
    expect(find.textContaining('pairing code'), findsOneWidget);
  });

  testWidgets('the home screen speaks French', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(const CladoniaApp());
    await tester.pumpAndSettle();

    expect(find.text("Aucun compte pour l'instant"), findsOneWidget);
  });
}
