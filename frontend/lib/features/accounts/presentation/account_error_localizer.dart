import '../../../core/api/api_client.dart';
import '../../../l10n/app_localizations.dart';

/// Maps the backend's stable error `code` (see `AccountNotFoundError` and
/// `core/errors.py`) to a localized message. New codes need a matching ARB
/// key — see the i18n-l10n skill.
String localizeAccountError(AppLocalizations l10n, Object? error) {
  if (error is ApiFailure) {
    switch (error.code) {
      case 'ACCOUNT_NOT_FOUND':
        return l10n.accountErrorNotFound;
      case 'ACCOUNT_OFX_ID_TAKEN':
        return l10n.accountErrorOfxIdTaken;
      case 'ACCOUNT_SETTLEMENT_ACCOUNT_REQUIRED':
        return l10n.accountErrorSettlementRequired;
      case 'ACCOUNT_SETTLEMENT_ACCOUNT_INVALID':
        return l10n.accountErrorSettlementInvalid;
      case 'ACCOUNT_SETTLES_CARDS':
        final cards = [
          for (final card in error.details?['cards'] as List? ?? const [])
            (card as Map)['name'] as String,
        ];
        return l10n.accountErrorSettlesCards(cards.length, cards.join(', '));
      case 'VALIDATION_ERROR':
        return l10n.accountErrorValidation;
    }
  }
  return l10n.accountErrorGeneric;
}
