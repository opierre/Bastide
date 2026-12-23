import 'package:bastide/core/l10n/formats.dart';
import 'package:bastide/core/theme/tokens.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_icon.dart';
import 'package:bastide/features/networth/presentation/networth_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bastide/features/networth/domain/networth_summary.dart';
import 'package:bastide/features/properties/domain/property.dart';

import '../../support/fake_api.dart';
import '../../support/networth_api.dart';

import '../../support/networth_fixtures.dart';
import '../../support/properties_fixtures.dart';
import '../../support/pump_panel.dart';

String _money(int amountMinor, {String locale = 'fr'}) =>
    AppFormats.forLocale(locale).money(amountMinor, currency: 'EUR');

Widget _wrap({
  NetWorthSummary? summary,
  List<Property>? properties,
  bool fails = false,
  Locale locale = const Locale('fr'),
  ThemeMode? theme,
}) {
  final api = FakeApi();
  NetworthApi(
    api,
    summary: summary ?? testNetworthSummary(),
    failSummary: fails,
  );
  PropertiesApi(api, properties: properties ?? [testProperty(), testStudio()]);
  return panelApp(
    const Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          NetworthTopBarActions(),
          Expanded(child: NetworthScreen()),
        ],
      ),
    ),
    api: api,
    locale: locale,
    theme: theme,
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

/// The text inside the widget at [key]: an [AmountText], a note.
Text _inner(WidgetTester tester, String key) => tester.widget<Text>(
  find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
);

void main() {
  group('equation line', () {
    testWidgets('reads assets minus liabilities equals net worth, neutral', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap());
      await tester.pumpAndSettle();

      final value = _inner(tester, 'networthValue');
      expect(value.data, _money(28267079));
      expect(value.style!.color, AppColors.dark.text);
      expect(value.style!.fontSize, 40);

      final assets = _inner(tester, 'networthAssets');
      expect(assets.data, _money(51680000));
      expect(assets.style!.fontSize, 28);
      expect(
        _text(tester, 'networthAssetsCaption'),
        'Comptes ${_money(2430000)} · Biens ${_money(49250000)}',
      );
      expect(_inner(tester, 'networthLiabilities').data, _money(23412921));
      expect(
        _text(tester, 'networthLiabilitiesCaption'),
        '2 crédits, capital restant dû',
      );
      for (final operator in const ['−', '=']) {
        final glyph = tester.widget<Text>(find.text(operator));
        expect(glyph.style!.color, AppColors.dark.textTertiary);
      }
      expect(find.text('Patrimoine net'), findsNWidgets(2));

      // Read left to right: Actif, then Passif. (The test font draws every
      // glyph a full em wide, so the net worth may wrap here.)
      double left(String key) => tester.getTopLeft(find.byKey(Key(key))).dx;
      expect(left('networthAssets'), lessThan(left('networthLiabilities')));
    });

    testWidgets('reads the same in English', (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap(locale: const Locale('en')));
      await tester.pumpAndSettle();

      expect(find.text('Assets'), findsOneWidget);
      expect(find.text('Liabilities'), findsOneWidget);
      expect(find.text('Net worth'), findsNWidgets(2));
      expect(
        _text(tester, 'networthAssetsCaption'),
        'Accounts ${_money(2430000, locale: 'en')} · '
        'Properties ${_money(49250000, locale: 'en')}',
      );
      expect(
        _text(tester, 'networthLiabilitiesCaption'),
        '2 loans, outstanding principal',
      );
      expect(find.text('vs April'), findsOneWidget);
    });

    testWidgets('the net worth trend reads as on the dashboard', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      for (final (deltaPct, icon) in [
        (2.1, AppIcons.trendingUp),
        (-2.1, AppIcons.trendingDown),
        (0.0, AppIcons.minus),
      ]) {
        await tester.pumpWidget(
          KeyedSubtree(
            key: UniqueKey(),
            child: _wrap(summary: testNetworthSummary(monthDeltaPct: deltaPct)),
          ),
        );
        await tester.pumpAndSettle();

        final trend = find.byKey(const Key('networthDelta'));
        Finder inTrend(Finder matching) =>
            find.descendant(of: trend, matching: matching);
        expect(
          tester.widget<AppIcon>(inTrend(find.byType(AppIcon))).icon,
          icon,
        );
        expect(
          inTrend(
            find.text(
              AppFormats.forLocale(
                'fr',
              ).ratioPercent(deltaPct.abs() / 100, digits: 1),
            ),
          ),
          findsOneWidget,
        );
        expect(inTrend(find.text('vs avril')), findsOneWidget);
      }
    });

    testWidgets('no percent to state shows no trend', (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(
        _wrap(summary: testNetworthSummary(monthDeltaPct: null)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('networthValue')), findsOneWidget);
      expect(find.byKey(const Key('networthDelta')), findsNothing);
      expect(find.textContaining('vs '), findsNothing);
    });
  });

  group('composition', () {
    testWidgets('lists the slices by descending amount, hues by rank', (
      tester,
    ) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap());
      await tester.pumpAndSettle();

      const order = [
        'property-primary_residence',
        'property-rental',
        'account-savings',
        'account-checking',
      ];
      final tops = [
        for (final key in order)
          tester.getTopLeft(find.byKey(Key('compositionRow-$key'))).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));

      for (final (rank, key) in order.indexed) {
        final segment = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(Key('compositionSegment-$key')),
            matching: find.byType(DecoratedBox),
          ),
        );
        expect(
          (segment.decoration as BoxDecoration).color,
          CategoryColors.dark.forRank(rank),
        );
      }
      expect(
        tester.getSize(find.byKey(const Key('compositionBar'))).height,
        AppChart.compositionBarHeight,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('compositionRow-property-rental')),
          matching: find.text('Locatif, part détenue'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(
            const Key('compositionRow-property-primary_residence'),
          ),
          matching: find.text(AppFormats.forLocale('fr').percent(8130)),
        ),
        findsOneWidget,
      );
      expect(
        _text(tester, 'compositionPartNote-p2'),
        'Un bien compte pour la part détenue : Studio Villeurbanne, '
        '${_money(7250000)} sur ${_money(14500000)}.',
      );
      expect(find.byKey(const Key('compositionPartNote-p1')), findsNothing);
    });
  });

  group('notes', () {
    testWidgets('say what is not counted, under « À savoir »', (tester) async {
      _useDesktopSurface(tester);
      await tester.pumpWidget(_wrap());
      await tester.pumpAndSettle();

      expect(find.text('À savoir'), findsOneWidget);
      expect(find.text('À SAVOIR'), findsNothing);
      expect(
        _inner(tester, 'networthNoteGoals').data,
        'Les objectifs réservent de l’argent déjà présent sur un compte. '
        'Ils ne sont pas comptés une seconde fois.',
      );
      expect(
        _inner(tester, 'networthNoteSubscriptions').data,
        'Un abonnement est une dépense à venir, pas une dette due '
        'aujourd’hui.',
      );
      expect(find.byKey(const Key('networthNoteHeldFlat')), findsOneWidget);
    });
  });

  testWidgets('nothing at all shows the empty state', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(
      _wrap(summary: testEmptySummary(), properties: const []),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('networthEmptyState')), findsOneWidget);
    expect(find.text('Aucun compte, bien ou crédit'), findsOneWidget);
    expect(find.text('Aller aux imports'), findsOneWidget);
    expect(find.byKey(const Key('networthEmptyAddProperty')), findsOneWidget);
    expect(find.byKey(const Key('networthPage')), findsNothing);
    expect(find.byKey(const Key('networthErrorText')), findsNothing);
  });

  testWidgets('a load failure shows the retry state', (tester) async {
    _useDesktopSurface(tester);
    await tester.pumpWidget(_wrap(fails: true));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('networthErrorText')), findsOneWidget);
    expect(find.byKey(const Key('networthRetryButton')), findsOneWidget);
  });
}
