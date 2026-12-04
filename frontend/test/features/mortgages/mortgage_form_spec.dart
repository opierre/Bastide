import 'package:bastide/core/theme/app_theme.dart';
import 'package:bastide/core/widgets/amount_text.dart';
import 'package:bastide/core/widgets/app_button.dart';
import 'package:bastide/core/widgets/app_modal.dart';
import 'package:bastide/core/api/api_client_provider.dart';
import 'package:bastide/features/mortgages/application/mortgages_controller.dart';
import 'package:bastide/features/mortgages/domain/mortgage.dart';
import 'package:bastide/features/mortgages/presentation/mortgage_form_modal.dart';
import 'package:bastide/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/mortgages_fixtures.dart';
import '../../support/fake_api.dart';
import '../../support/mortgages_api.dart';

Widget _wrap({required MortgagesApi controller, Mortgage? initial}) {
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(controller.api)],
    child: MaterialApp(
      locale: const Locale('fr'),
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: MortgageFormModal(initial: initial)),
    ),
  );
}

void _useDesktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// The frame's worked example: the Prêt travaux, typed the way a French user
/// reads it.
Future<void> _fillWorksLoan(WidgetTester tester, {String rate = '4,90'}) async {
  await tester.enterText(
    find.byKey(const Key('mortgageFormLabel')),
    'Travaux cuisine',
  );
  await tester.enterText(
    find.byKey(const Key('mortgageFormLender')),
    'Crédit Agricole',
  );
  await tester.enterText(
    find.byKey(const Key('mortgageFormPrincipal')),
    '15000',
  );
  await tester.enterText(find.byKey(const Key('mortgageFormRate')), rate);
  await _setTerm(tester, 60);
  await tester.enterText(
    find.descendant(
      of: find.byKey(const Key('mortgageFormFirstPayment')),
      matching: find.byType(EditableText),
    ),
    '01/03/2025',
  );
}

String _eur(int minor) =>
    formatAmount(amountMinor: minor, currency: 'EUR', locale: 'fr');

/// Moves the term slider as a drag ending on [months] would.
Future<void> _setTerm(WidgetTester tester, int months) async {
  tester
      .widget<Slider>(
        find.descendant(
          of: find.byKey(const Key('mortgageFormTerm')),
          matching: find.byType(Slider),
        ),
      )
      .onChanged!(months.toDouble());
  await tester.pump();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

/// Lets the plate's debounce elapse and its request resolve.
Future<void> _settlePreview(WidgetTester tester) async {
  await tester.pump(
    LoanInstalmentPreview.debounce + const Duration(milliseconds: 50),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a comma-typed rate is submitted as bps, and Type writes only the kind',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = MortgagesApi(FakeApi());
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      await _fillWorksLoan(tester, rate: '3,45');
      await tester.tap(find.byKey(const Key('mortgageFormKind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prêt travaux').last);
      await tester.pumpAndSettle();
      await _settlePreview(tester);

      await tester.tap(find.byKey(const Key('mortgageFormSubmit')));
      await tester.pumpAndSettle();

      expect(controller.created.single, {
        'label': 'Travaux cuisine',
        'lender': 'Crédit Agricole',
        'kind': 'works',
        'repayment_type': 'constant_payment',
        'principal_minor': 1500000,
        'annual_rate_bps': 345,
        'insurance_monthly_minor': 0,
        'term_months': 60,
        'first_payment_date': '2025-03-01',
        'upfront_fees_minor': 0,
      });
    },
  );

  testWidgets(
    'the reading pane follows the compute endpoint as fields change',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = MortgagesApi(FakeApi());
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      // Before a principal and a rate, the Simulateur's dashes and a caption
      // naming what is missing.
      expect(_text(tester, 'resultInstalment'), '—');
      expect(
        _text(tester, 'resultInstalmentCaption'),
        'Renseignez le capital et le taux pour voir l’échéance.',
      );
      expect(find.byKey(const Key('projectionEmpty')), findsOneWidget);

      await _fillWorksLoan(tester);
      await _settlePreview(tester);

      expect(_text(tester, 'resultInstalment'), _eur(28238));
      expect(_text(tester, 'resultCost'), _eur(194280));
      expect(_text(tester, 'resultTaeg'), contains('5,01'));
      expect(_text(tester, 'resultInstalmentCaption'), contains('échéances'));
      expect(find.byKey(const Key('projectionPlot')), findsOneWidget);
      expect(controller.api.callsTo('POST', '/simulations/compute').last.json, {
        'principal_minor': 1500000,
        'annual_rate_bps': 490,
        'insurance_monthly_minor': 0,
        'term_months': 60,
        'upfront_fees_minor': 0,
      });

      controller.monthlyMinor = 28307;
      await tester.enterText(find.byKey(const Key('mortgageFormRate')), '5');
      await _settlePreview(tester);

      expect(_text(tester, 'resultInstalment'), _eur(28307));
    },
  );

  testWidgets(
    'a degenerate loan is explained inline under the rate, not in a toast',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = MortgagesApi(FakeApi());
      controller.api.fail(
        'POST',
        '/mortgages',
        code: 'MORTGAGE_NON_AMORTIZING',
        message: 'no',
      );
      await tester.pumpWidget(_wrap(controller: controller));
      await tester.pumpAndSettle();

      await _fillWorksLoan(tester);
      await _settlePreview(tester);
      await tester.tap(find.byKey(const Key('mortgageFormSubmit')));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Ce crédit ne se rembourse pas : l’échéance ne couvre pas les intérêts du premier '
          'mois. Modifiez le taux, le capital ou la durée.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('mortgageFormError')), findsNothing);
      expect(find.byKey(const Key('mortgageFormSubmit')), findsOneWidget);
    },
  );

  testWidgets(
    'editing prefills the form, and deleting asks a destructive confirmation',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = MortgagesApi(FakeApi(), mortgages: [testMortgage()]);
      await tester.pumpWidget(
        _wrap(controller: controller, initial: testMortgage()),
      );
      await tester.pumpAndSettle();
      await _settlePreview(tester);

      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('mortgageFormRate')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        '3,45',
      );

      // A ghost « Supprimer » set apart on the footer's left, before
      // « Annuler » and « Enregistrer ».
      final delete = tester.widget<AppButton>(
        find.byKey(const Key('mortgageFormDelete')),
      );
      expect(delete.variant, AppButtonVariant.ghost);
      expect(delete.label, 'Supprimer');
      expect(
        tester.getCenter(find.byKey(const Key('mortgageFormDelete'))).dx,
        lessThan(
          tester.getCenter(find.byKey(const Key('mortgageFormCancel'))).dx,
        ),
      );
      expect(find.text('Enregistrer'), findsOneWidget);

      await tester.tap(find.byKey(const Key('mortgageFormDelete')));
      await tester.pumpAndSettle();
      // The title names the loan; the lead says what goes and what stays.
      expect(
        find.text('Supprimer le crédit « Appartement Lyon 3e » ?'),
        findsOneWidget,
      );
      final lead = tester
          .widget<Text>(find.byKey(const Key('mortgageDeleteBody')))
          .data!;
      expect(lead, contains('Synthèse'));
      expect(lead, contains('Vos comptes ne sont pas modifiés.'));
      // A solid destructive button, with focus on « Annuler » so Enter
      // deletes nothing by mistake.
      expect(
        tester
            .widget<AppButton>(find.byKey(const Key('mortgageDeleteConfirm')))
            .variant,
        AppButtonVariant.destructive,
      );
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(
        find.descendant(
          of: find.byKey(const Key('appModalCancel')).last,
          matching: find.byWidget(focused.widget),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('mortgageDeleteConfirm')));
      await tester.pumpAndSettle();

      expect(controller.archivedIds, ['m1']);
    },
  );

  testWidgets(
    'an edited loan asks before Escape drops it, and only once it differs',
    (tester) async {
      _useDesktopSurface(tester);
      final controller = MortgagesApi(FakeApi(), mortgages: [testMortgage()]);
      await tester.pumpWidget(
        _wrap(controller: controller, initial: testMortgage()),
      );
      await tester.pumpAndSettle();
      await _settlePreview(tester);

      await tester.enterText(
        find.byKey(const Key('mortgageFormLabel')),
        'Appartement Lyon 7e',
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('appModalDiscard')), findsOneWidget);

      // « Continuer la saisie » returns to the form as typed.
      await tester.tap(find.byKey(const Key('appModalDiscardContinue')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('appModalDiscard')), findsNothing);
      expect(find.text('Appartement Lyon 7e'), findsOneWidget);

      // Typed back to what it opened with, the form holds nothing to lose.
      await tester.enterText(
        find.byKey(const Key('mortgageFormLabel')),
        testMortgage().label,
      );
      await tester.pump();
      expect(tester.widget<AppModal>(find.byType(AppModal)).dirty, isFalse);
    },
  );

  testWidgets('two quick clicks on « Enregistrer » send one request', (
    tester,
  ) async {
    _useDesktopSurface(tester);
    final controller = MortgagesApi(FakeApi());
    await tester.pumpWidget(_wrap(controller: controller));
    await tester.pumpAndSettle();
    await _fillWorksLoan(tester);
    await _settlePreview(tester);
    final pending = controller.api.hold('POST', '/mortgages');

    await tester.tap(find.byKey(const Key('mortgageFormSubmit')));
    await tester.tap(find.byKey(const Key('mortgageFormSubmit')));
    await tester.pump();

    expect(controller.api.callsTo('POST', '/mortgages'), hasLength(1));
    pending.completeError(StateError('stop'));
    await tester.pumpAndSettle();
  });
}
