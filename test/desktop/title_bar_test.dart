import 'package:cladonia/desktop/title_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the app bar makes room for the title bar, and follows it', (
    tester,
  ) async {
    final height = ValueNotifier(28.0);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TitleBarInset(height: height, child: child!),
        home: Scaffold(appBar: AppBar(title: const Text('Cladonia'))),
      ),
    );

    expect(tester.getTopLeft(find.byType(NavigationToolbar)).dy, 28);

    height.value = 0;
    await tester.pump();

    expect(tester.getTopLeft(find.byType(NavigationToolbar)).dy, 0);
  });

  testWidgets('a dialog barrier still covers the title bar', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TitleBarInset(height: ValueNotifier(28), child: child!),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const SimpleDialog(title: Text('Add')),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byType(ModalBarrier).last).dy, 0);
  });
}
