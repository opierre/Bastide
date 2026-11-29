import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/mortgages/domain/mortgage.dart';
import 'package:bastide/features/mortgages/domain/schedule_row.dart';

import 'fake_api.dart';
import 'mortgages_fixtures.dart';

String? _day(DateTime? date) => date?.toIso8601String().substring(0, 10);

String _month(DateTime month) =>
    '${month.year.toString().padLeft(4, '0')}-'
    '${month.month.toString().padLeft(2, '0')}';

/// A [Mortgage] as `/mortgages` sends it.
Map<String, dynamic> mortgageJson(Mortgage mortgage) => {
  'id': mortgage.id,
  'label': mortgage.label,
  'lender': mortgage.lender,
  'property_id': mortgage.propertyId,
  'kind': mortgage.kind.wireValue,
  'repayment_type': mortgage.repaymentType.wireValue,
  'principal_minor': mortgage.principalMinor,
  'annual_rate_bps': mortgage.annualRateBps,
  'insurance_monthly_minor': mortgage.insuranceMonthlyMinor,
  'term_months': mortgage.termMonths,
  'first_payment_date': _day(mortgage.firstPaymentDate),
  'upfront_fees_minor': mortgage.upfrontFeesMinor,
  'status': mortgage.status.wireValue,
  'currency': mortgage.currency,
  'monthly_payment_minor': mortgage.monthlyPaymentMinor,
  'total_instalment_minor': mortgage.totalInstalmentMinor,
  'outstanding_principal_minor': mortgage.outstandingPrincipalMinor,
  'paid_principal_pct': mortgage.paidPrincipalBps,
  'remaining_months': mortgage.remainingMonths,
  'next_payment_on': _day(mortgage.nextPaymentOn),
};

/// A [MortgageDetail] as `GET /mortgages/{id}` sends it.
Map<String, dynamic> mortgageDetailJson(MortgageDetail detail) => {
  ...mortgageJson(detail.mortgage),
  'total_interest_minor': detail.totalInterestMinor,
  'total_insurance_minor': detail.totalInsuranceMinor,
  'total_cost_minor': detail.totalCostMinor,
  'taeg_bps': detail.taegBps,
  'last_payment_on': _day(detail.lastPaymentOn),
};

/// A [MortgageSummary] as `GET /mortgages/summary` sends it.
Map<String, dynamic> mortgageSummaryJson(MortgageSummary summary) => {
  'monthly_charge_minor': summary.monthlyChargeMinor,
  'total_outstanding_minor': summary.totalOutstandingMinor,
  'total_principal_minor': summary.totalPrincipalMinor,
  'repaid_principal_minor': summary.repaidPrincipalMinor,
  'repaid_pct_bps': summary.repaidBps,
  'next_payment_on': _day(summary.nextPaymentOn),
  'next_payment_count': summary.nextPaymentCount,
  'debt_ratio_bps': summary.debtRatioBps,
  'monthly_income_minor': summary.monthlyIncomeMinor,
  'income_source': summary.incomeSource.wireValue,
  'hcsf_limit_bps': summary.hcsfLimitBps,
  'over_limit': summary.overLimit,
  'active_count': summary.activeCount,
  'by_lender': [
    for (final lender in summary.byLender)
      {
        'lender': lender.lender,
        'monthly_charge_minor': lender.monthlyChargeMinor,
      },
  ],
  'outstanding_series': [
    for (final point in summary.outstandingSeries)
      {
        'month': _month(point.month),
        'outstanding_minor': point.outstandingMinor,
      },
  ],
  'loan_ends': [
    for (final end in summary.loanEnds)
      {
        'mortgage_id': end.mortgageId,
        'label': end.label,
        'month': _month(end.month),
      },
  ],
  'currency': summary.currency,
};

/// A loan's schedule for one year, as the two `/schedule` reads send it:
/// the month rows with their totals, and the year row.
Map<String, dynamic> scheduleJson(ScheduleYear year, String granularity) =>
    granularity == 'year'
    ? {
        'rows': [
          {
            'instalment_minor': year.instalmentMinor,
            'outstanding_after_minor': year.outstandingAtYearEndMinor,
          },
        ],
        'totals': {
          'interest_minor': year.interestMinor,
          'principal_minor': year.principalMinor,
          'insurance_minor': year.insuranceMinor,
        },
        'currency': year.currency,
      }
    : {
        'rows': [
          for (final row in year.rows)
            {
              'ordinal': row.ordinal,
              'due_on': _day(row.dueOn),
              'instalment_minor': row.instalmentMinor,
              'interest_minor': row.interestMinor,
              'principal_minor': row.principalMinor,
              'insurance_minor': row.insuranceMinor,
              'outstanding_after_minor': row.outstandingAfterMinor,
            },
        ],
        'totals': {
          'interest_minor': year.interestMinor,
          'principal_minor': year.principalMinor,
          'insurance_minor': year.insuranceMinor,
        },
        'currency': year.currency,
      };

/// What `POST /simulations/compute` answers for a loan of [monthlyMinor] a month.
Map<String, dynamic> computedJson(int monthlyMinor) => {
  'monthly_payment_minor': monthlyMinor,
  'total_instalment_minor': monthlyMinor,
  'total_interest_minor': 194280,
  'total_insurance_minor': 0,
  'total_cost_minor': 194280,
  'taeg_bps': 501,
  'currency': 'EUR',
  'yearly': [
    {'year': 2025, 'principal_minor': 250000, 'interest_minor': 60000},
    {'year': 2026, 'principal_minor': 270000, 'interest_minor': 50000},
  ],
};

/// The `/mortgages` endpoints over in-memory loans, each with its detail and
/// a fixed year of schedule; the properties a loan can name; and the compute
/// the form's reading pane follows.
class MortgagesApi {
  MortgagesApi(
    this.api, {
    List<Mortgage> mortgages = const [],
    MortgageSummary? summary,
    List<LoanProperty> properties = const [],
    ScheduleYear? schedule,
    bool failLoad = false,
    this.monthlyMinor = 28238,
    int interestStillDueMinor = 9240674,
  }) : mortgages = [for (final m in mortgages) mortgageJson(m)] {
    final known = {for (final m in mortgages) m.id: m};
    api.on('GET', '/mortgages', (_) {
      if (failLoad) {
        throw const ApiFailure(code: 'INTERNAL_ERROR', message: 'offline');
      }
      return this.mortgages;
    });
    api.on(
      'GET',
      '/mortgages/:id',
      (call) => {
        ...mortgageDetailJson(
          testDetail(mortgage: known[call.params['id']] ?? testMortgage()),
        ),
        ..._find(call.params['id']!) ?? const {},
      },
    );
    // After `/mortgages/:id`: a later route wins, and `summary` is no id.
    api.reply(
      'GET',
      '/mortgages/summary',
      mortgageSummaryJson(summary ?? testMortgageSummary()),
    );
    api.on('POST', '/mortgages', (call) {
      final created = {
        ...mortgageDetailJson(testDetail()),
        ...call.json,
        'id': 'loan-${this.mortgages.length + 1}',
      };
      this.mortgages.add(created);
      return created;
    });
    api.on('PATCH', '/mortgages/:id', (call) {
      final loan = _find(call.params['id']!)!..addAll(call.json);
      return {...mortgageDetailJson(testDetail()), ...loan};
    });
    api.on('DELETE', '/mortgages/:id', (call) {
      this.mortgages.remove(_find(call.params['id']!));
      return null;
    });
    api.on('GET', '/mortgages/:id/schedule', (call) {
      final query = call.query ?? const <String, String>{};
      // Without an end, the read is the interest still due from tomorrow on.
      if (query['to'] == null) {
        return {
          'rows': <Object>[],
          'totals': {
            'interest_minor': interestStillDueMinor,
            'principal_minor': 0,
            'insurance_minor': 0,
          },
          'currency': 'EUR',
        };
      }
      final year = int.parse(query['from']!.substring(0, 4));
      return scheduleJson(
        schedule ?? testScheduleYear(year: year),
        query['granularity'] ?? 'month',
      );
    });
    api.reply('GET', '/properties', [
      for (final property in properties)
        {
          'id': property.id,
          'label': property.label,
          'address': property.address,
        },
    ]);
    api.on('POST', '/simulations/compute', (_) => computedJson(monthlyMinor));
  }

  final FakeApi api;
  final List<Map<String, dynamic>> mortgages;

  /// The instalment the compute answers; a test changes it mid-way.
  late int monthlyMinor;

  Map<String, dynamic>? _find(String id) {
    for (final loan in mortgages) {
      if (loan['id'] == id) return loan;
    }
    return null;
  }

  List<Map<String, dynamic>> get created => [
    for (final call in api.callsTo('POST', '/mortgages')) call.json,
  ];

  List<String> get archivedIds => [
    for (final call in api.callsTo('DELETE', '/mortgages/:id'))
      call.params['id']!,
  ];
}
