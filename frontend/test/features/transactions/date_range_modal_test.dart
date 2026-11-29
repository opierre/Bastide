import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/features/transactions/presentation/date_range_modal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap({
  DateTime? from,
  DateTime? to,
  Locale locale = const Locale('fr'),
}) {
  return MaterialApp(
    locale: locale,
    theme: AppTheme.dark,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: DateRangeModal(from: from, to: to),
    ),
  );
}

Future<void> _type(WidgetTester tester, String field, String text) async {
  await tester.enterText(find.byKey(Key('transactionsDateRange$field')), text);
  await tester.pump();
}

/// Opens the modal the way the filter pill does, so the test sees the record it
/// hands back rather than only the dialog closing.
Future<(DateTime?, DateTime?)?> _openAndSubmit(
  WidgetTester tester,
  Future<void> Function(WidgetTester tester) fill, {
  DateTime? from,
  DateTime? to,
  bool submitWithEnter = false,
}) async {
  (DateTime?, DateTime?)? result;
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('fr'),
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showTransactionDateRange(
                context,
                from: from,
                to: to,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();

  await fill(tester);
  if (submitWithEnter) {
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  } else {
    await tester.tap(find.byKey(const Key('transactionsDateRangeApply')));
  }
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('applies the typed range', (tester) async {
    final result = await _openAndSubmit(tester, (t) async {
      await _type(t, 'From', '01/03/2026');
      await _type(t, 'To', '31/03/2026');
    });

    expect(result, (DateTime(2026, 3, 1), DateTime(2026, 3, 31)));
  });

  testWidgets('clearing both fields lifts the filter', (tester) async {
    final result = await _openAndSubmit(
      tester,
      (t) async {
        await _type(t, 'From', '');
        await _type(t, 'To', '');
      },
      from: DateTime(2026, 3, 1),
      to: DateTime(2026, 3, 31),
    );

    expect(result, (null, null));
  });

  testWidgets('refuses a range that runs backwards', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();

    await _type(tester, 'From', '31/03/2026');
    await _type(tester, 'To', '01/03/2026');
    await tester.tap(find.byKey(const Key('transactionsDateRangeApply')));
    await tester.pumpAndSettle();

    // The error sits under « Au » alone; « Du » keeps its place beside it.
    final error = find.text('La date de fin précède la date de début.');
    expect(error, findsOneWidget);
    final to = tester.getRect(find.byKey(const Key('transactionsDateRangeTo')));
    final from = tester.getRect(
      find.byKey(const Key('transactionsDateRangeFrom')),
    );
    expect(from.top, to.top);
    expect(tester.getTopLeft(error).dx, greaterThanOrEqualTo(to.left));
    expect(find.byType(DateRangeModal), findsOneWidget);
  });
}
