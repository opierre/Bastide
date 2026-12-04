import 'package:flutter/foundation.dart';

import '../../../core/l10n/loan_display.dart';
import '../../../core/widgets/date_field.dart';
import '../../../core/widgets/money_field.dart';
import '../domain/mortgage.dart';

/// An optional amount: empty is zero, anything else must read as one.
int? parseOptionalMoney(String text, String locale) =>
    text.trim().isEmpty ? 0 : parseMoneyMinor(text, locale);

/// The loan form's input as typed, read in [locale]: what the reading pane
/// and the save are built from.
@immutable
class LoanInputs {
  const LoanInputs({
    required this.locale,
    required this.label,
    required this.lender,
    required this.kind,
    required this.repaymentType,
    required this.principal,
    required this.rate,
    required this.insurance,
    required this.fees,
    required this.firstPayment,
    required this.termMonths,
    this.propertyId,
  });

  final String locale;
  final String label;
  final String lender;
  final MortgageKind kind;
  final RepaymentType repaymentType;
  final String principal;
  final String rate;
  final String insurance;
  final String fees;
  final String firstPayment;
  final int termMonths;
  final String? propertyId;

  int? get principalMinor => parseMoneyMinor(principal, locale);
  int? get annualRateBps => parseRateBps(rate);
  int? get insuranceMonthlyMinor => parseOptionalMoney(insurance, locale);
  int? get upfrontFeesMinor => parseOptionalMoney(fees, locale);
  DateTime? get firstPaymentDate => parseDateInput(firstPayment, locale);

  /// The terms the simulator can run, or `null` while they are incomplete.
  /// An in-fine loan is never one of them: `/simulations/compute` only knows
  /// constant payments.
  ({
    int principalMinor,
    int annualRateBps,
    int insuranceMonthlyMinor,
    int termMonths,
    int upfrontFeesMinor,
  })?
  get previewTerms {
    final principal = principalMinor;
    final rate = annualRateBps;
    final insurance = insuranceMonthlyMinor;
    final fees = upfrontFeesMinor;
    if (repaymentType == RepaymentType.interestOnly ||
        principal == null ||
        principal <= 0 ||
        rate == null ||
        termMonths <= 0 ||
        insurance == null ||
        fees == null) {
      return null;
    }
    return (
      principalMinor: principal,
      annualRateBps: rate,
      insuranceMonthlyMinor: insurance,
      termMonths: termMonths,
      upfrontFeesMinor: fees,
    );
  }

  /// The loan to save, or `null` when a field does not read.
  LoanDraft? toDraft() {
    final principal = principalMinor;
    final rate = annualRateBps;
    final insurance = insuranceMonthlyMinor;
    final fees = upfrontFeesMinor;
    final date = firstPaymentDate;
    if (principal == null ||
        rate == null ||
        insurance == null ||
        fees == null ||
        date == null) {
      return null;
    }
    return LoanDraft(
      label: label.trim(),
      lender: lender.trim(),
      kind: kind,
      repaymentType: repaymentType,
      principalMinor: principal,
      annualRateBps: rate,
      insuranceMonthlyMinor: insurance,
      termMonths: termMonths,
      firstPaymentDate: date,
      upfrontFeesMinor: fees,
      propertyId: propertyId,
    );
  }
}
