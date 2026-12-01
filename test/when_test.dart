import 'package:cladonia/screens/when.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(initializeDateFormatting);

  Future<String> format(
    WidgetTester tester,
    DateTime at, {
    required Locale locale,
    required bool hours24,
  }) async {
    late String text;
    await tester.pumpWidget(
      Localizations(
        locale: locale,
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: MediaQuery(
          data: MediaQueryData(alwaysUse24HourFormat: hours24),
          child: Builder(
            builder: (context) {
              text = formatWhen(context, at);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    return text;
  }

  testWidgets('the time follows the 12 or 24-hour setting', (tester) async {
    final now = DateTime.now();
    final at = DateTime(now.year, now.month, now.day, 17, 22);
    const en = Locale('en');

    expect(await format(tester, at, locale: en, hours24: false), '5:22 PM');
    expect(await format(tester, at, locale: en, hours24: true), '17:22');
    expect(
      await format(tester, at, locale: const Locale('fr'), hours24: false),
      '17:22',
    );
  });
}
