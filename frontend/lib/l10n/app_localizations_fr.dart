// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'Bastide';

  @override
  String get navDashboard => 'Tableau de bord';

  @override
  String get navAccounts => 'Comptes';

  @override
  String get navTransactions => 'Transactions';

  @override
  String get navImports => 'Imports';

  @override
  String get navCategories => 'Catégories';

  @override
  String get navSettings => 'Paramètres';

  @override
  String get navSectionOverview => 'Vue d’ensemble';

  @override
  String get navSectionManage => 'Gestion';

  @override
  String get windowControls => 'Fenêtre';

  @override
  String get windowMinimize => 'Réduire';

  @override
  String get windowMaximize => 'Agrandir';

  @override
  String get windowRestore => 'Restaurer';

  @override
  String get windowClose => 'Fermer';

  @override
  String get sidebarCollapse => 'Replier';

  @override
  String get sidebarCollapseTooltip => 'Replier la barre latérale (Ctrl+B)';

  @override
  String get sidebarExpandTooltip => 'Déplier la barre latérale (Ctrl+B)';

  @override
  String get sidebarPrivacyBadge => 'Données locales';

  @override
  String sidebarReviewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count opérations à vérifier',
      one: '1 opération à vérifier',
    );
    return '$_temp0';
  }

  @override
  String get userMenuLogout => 'Se déconnecter';

  @override
  String get settingsSectionProfile => 'Profil';

  @override
  String get settingsSectionPreferences => 'Préférences';

  @override
  String get settingsSectionInstitutions => 'Établissements';

  @override
  String get institutionsNote =>
      'Bastide ne fournit aucun logo et n’en cherche aucun. Ceux que vous ajoutez restent sur cet ordinateur.';

  @override
  String get institutionsEmptyTitle => 'Aucun établissement';

  @override
  String get institutionsEmptyBody =>
      'Les banques et sociétés de vos comptes, placements et crédits apparaîtront ici.';

  @override
  String get institutionsLoadError =>
      'Vos établissements n’ont pas pu être chargés.';

  @override
  String institutionPlacements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count placements',
      one: '1 placement',
    );
    return '$_temp0';
  }

  @override
  String institutionLoans(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count crédits',
      one: '1 crédit',
    );
    return '$_temp0';
  }

  @override
  String institutionUsageTwo(String first, String second) {
    return '$first et $second';
  }

  @override
  String institutionUsageThree(String first, String second, String third) {
    return '$first, $second et $third';
  }

  @override
  String get institutionEdit => 'Modifier';

  @override
  String institutionEditNamed(String name) {
    return 'Modifier $name';
  }

  @override
  String get institutionEditTitle => 'Modifier l’établissement';

  @override
  String get institutionNameLabel => 'Nom';

  @override
  String get institutionNameRequired => 'Saisissez un nom.';

  @override
  String institutionAppliesTo(String usage) {
    return 'S’applique à $usage.';
  }

  @override
  String get institutionLogoHelper =>
      'Sans logo, Bastide affiche les initiales.';

  @override
  String get institutionSave => 'Enregistrer';

  @override
  String get institutionMerge => 'Réunir';

  @override
  String institutionMergeWithLogo(String target, String source) {
    return '$target existe déjà. $source sera réuni avec cet établissement et prendra son logo.';
  }

  @override
  String institutionMergeNoLogo(String target, String source) {
    return '$target existe déjà. $source sera réuni avec cet établissement.';
  }

  @override
  String get institutionSaveError =>
      'L’établissement n’a pas été enregistré. Rien n’a été modifié et votre saisie est conservée : réessayez.';

  @override
  String get settingsSectionData => 'Données';

  @override
  String get settingsSectionAbout => 'À propos';

  @override
  String get settingsGroupDisplay => 'Affichage';

  @override
  String get settingsGroupMoney => 'Argent';

  @override
  String get settingsFormatsNote =>
      'Dates et montants suivent la langue choisie.';

  @override
  String settingsFormatsDatePair(String long, String short) {
    return '$long · $short';
  }

  @override
  String settingsCurrencyValue(String code, String name, String symbol) {
    return '$code, $name ($symbol)';
  }

  @override
  String get settingsSavingsGoalTitle => 'Objectif de taux d’épargne';

  @override
  String get settingsSavingsGoalNote =>
      'Le repère affiché sur le tableau de bord.';

  @override
  String get settingsIncomeTitle => 'Revenu déclaré';

  @override
  String get settingsIncomeNote =>
      'Sert au taux d’endettement des panneaux Crédits et Simulateur. Sans lui, Bastide prend le revenu médian constaté.';

  @override
  String get settingsIncomePerMonth => 'par mois';

  @override
  String get settingsIncomeInvalid =>
      'Saisissez un montant positif, ou laissez vide.';

  @override
  String get settingsIncomeSaveFailed =>
      'Le revenu n’a pas pu être enregistré. Rien n’a été modifié. Réessayez.';

  @override
  String get settingsGroupSecurity => 'Sécurité';

  @override
  String get settingsGroupSession => 'Session';

  @override
  String get settingsEmailTitle => 'Adresse e-mail';

  @override
  String get settingsEmailNote =>
      'Sert uniquement à vous connecter. Bastide n’envoie aucun message.';

  @override
  String get settingsProfileNameNote =>
      'Vous pouvez vous connecter avec ce nom ou avec votre e-mail.';

  @override
  String get settingsLogoutTitle => 'Se déconnecter';

  @override
  String get settingsLogoutNote =>
      'Vos données restent sur cet ordinateur, protégées par votre mot de passe.';

  @override
  String get settingsAiEngineTitle => 'Moteur';

  @override
  String get settingsAiConnected => 'Connecté';

  @override
  String settingsAiModelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modèles disponibles',
      one: '1 modèle disponible',
      zero: 'aucun modèle disponible',
    );
    return '· $_temp0';
  }

  @override
  String get settingsAiThresholdTitle => 'Seuil de confiance';

  @override
  String settingsBackupRestoreRefused(String reason) {
    return 'Restauration impossible. $reason';
  }

  @override
  String get settingsResetRowTitle => 'Réinitialiser la base de données';

  @override
  String settingsResetRefused(String reason) {
    return 'Réinitialisation impossible. $reason';
  }

  @override
  String settingsAboutVersionLine(String version, String os) {
    return 'Version $version · $os';
  }

  @override
  String settingsAboutOs(String os) {
    String _temp0 = intl.Intl.selectLogic(os, {
      'windows': 'Windows',
      'macos': 'macOS',
      'linux': 'Linux',
      'other': '$os',
    });
    return '$_temp0';
  }

  @override
  String get settingsUpdatesLatest => 'Vous utilisez la dernière version.';

  @override
  String get settingsUpdatesCheckNow => 'Vérifier maintenant';

  @override
  String get settingsAboutPrivacyTitle => 'Confidentialité';

  @override
  String get settingsAboutPrivacyNote => 'Ce que Bastide fait de vos données.';

  @override
  String get settingsAboutDataTitle => 'Emplacement des données';

  @override
  String get settingsAboutDataNote =>
      'Le fichier qui contient tout votre historique.';

  @override
  String get settingsAboutDataOpen => 'Ouvrir le dossier';

  @override
  String get settingsAboutLicenseTitle => 'Licence';

  @override
  String get settingsAboutLicenseNote =>
      'Bastide est un logiciel libre. Son nom et son logo ne sont pas couverts par la licence.';

  @override
  String get settingsAboutLicenseName =>
      'GNU Affero General Public License v3.0';

  @override
  String get settingsAboutSourceCode => 'Code source';

  @override
  String get settingsAboutInstallGuide => 'Guide d’installation';

  @override
  String get settingsAboutCreditsNote =>
      'Les composants tiers fournis avec l’application.';

  @override
  String get settingsAboutCreditsIconsLabel => 'Icônes';

  @override
  String get settingsAboutCreditsFontLabel => 'Police';

  @override
  String get settingsAboutCreditsFont => 'Geist, licence SIL OFL';

  @override
  String get settingsAboutAllLicenses => 'Toutes les licences';

  @override
  String get settingsThemeTitle => 'Thème';

  @override
  String get settingsThemeNote => 'Sombre, clair, ou celui de votre système.';

  @override
  String get settingsThemeSystem => 'Système';

  @override
  String get settingsThemeDark => 'Sombre';

  @override
  String get settingsThemeLight => 'Clair';

  @override
  String get settingsThemeSaveFailed =>
      'Le thème n’a pas pu être enregistré. Rien n’a été modifié. Réessayez.';

  @override
  String get settingsTextSizeTitle => 'Taille du texte';

  @override
  String get settingsTextSizeNote => 'Agrandit tout le texte de l’application.';

  @override
  String get settingsTextSizeLarge => 'Grand';

  @override
  String get settingsTextSizeXLarge => 'Très grand';

  @override
  String get settingsTextSizeSaveFailed =>
      'La taille du texte n’a pas pu être enregistrée. Rien n’a été modifié. Réessayez.';

  @override
  String get settingsLanguageTitle => 'Langue';

  @override
  String get settingsLanguageNote =>
      'S’applique immédiatement à toute l’interface.';

  @override
  String get settingsCurrencyTitle => 'Devise';

  @override
  String get settingsCurrencyNote =>
      'Choisie à l’inscription et appliquée à tous vos comptes. Elle ne peut pas être modifiée dans cette version.';

  @override
  String get settingsFormatsTitle => 'Formats';

  @override
  String get settingsFormatsDates => 'Date';

  @override
  String get settingsFormatsAmounts => 'Montant';

  @override
  String get settingsAboutVersionUnavailable => 'Indisponible';

  @override
  String get settingsAboutCreditsTitle => 'Crédits';

  @override
  String get settingsAboutCreditsIcons => 'Lucide, licence ISC';

  @override
  String get settingsUpdatesTitle => 'Mises à jour';

  @override
  String get settingsUpdatesSubtitle => 'Me prévenir d’une nouvelle version';

  @override
  String get settingsUpdatesToggleLabel => 'Vérifier les mises à jour';

  @override
  String get settingsUpdatesNote =>
      'Une fois par jour au plus, Bastide demande à GitHub le numéro de la dernière version publiée. Rien d’autre n’est envoyé, et rien n’est installé sans vous.';

  @override
  String get settingsUpdatesChecking => 'Vérification…';

  @override
  String settingsUpdatesAvailable(String version) {
    return 'Bastide $version est disponible';
  }

  @override
  String get settingsUpdatesDownload => 'Télécharger';

  @override
  String get settingsUpdatesOffline => 'GitHub n’a pas pu être joint.';

  @override
  String get settingsUpdatesUnavailable =>
      'État des mises à jour indisponible.';

  @override
  String get settingsUpdatesToastLatest => 'Bastide est à jour';

  @override
  String settingsUpdatesToastAvailable(String version) {
    return 'Nouvelle version disponible : Bastide $version';
  }

  @override
  String get settingsUpdatesToastFailed => 'La vérification a échoué';

  @override
  String get settingsUpdatesToastOffline =>
      'GitHub n’a pas pu être joint. Réessayez plus tard.';

  @override
  String get settingsUpdatesToastError =>
      'Bastide n’a pas pu lancer la vérification. Réessayez.';

  @override
  String get settingsAboutPrivacy =>
      'Toutes vos données restent sur cet ordinateur. Bastide ne se connecte à aucune banque et n’envoie rien sur Internet, hormis la vérification des mises à jour si vous l’activez.';

  @override
  String get authPrivacyLine => 'Vos données restent sur cet ordinateur.';

  @override
  String get authLoginSubmitting => 'Connexion…';

  @override
  String get authPasswordShow => 'Afficher le mot de passe';

  @override
  String get authPasswordHide => 'Masquer le mot de passe';

  @override
  String get authEmailLabel => 'Adresse e-mail';

  @override
  String get authPasswordLabel => 'Mot de passe';

  @override
  String authPasswordMinimum(int minimum) {
    return '$minimum caractères minimum.';
  }

  @override
  String authPasswordLengthOk(int count, int minimum) {
    return '$count caractères. Le minimum est de $minimum.';
  }

  @override
  String authPasswordTooShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Encore $count caractères.',
      one: 'Encore 1 caractère.',
    );
    return '$_temp0';
  }

  @override
  String get authConfirmPasswordLabel => 'Confirmer le mot de passe';

  @override
  String get authPasswordMismatch => 'Les mots de passe ne correspondent pas.';

  @override
  String get authDisplayNameLabel => 'Nom d’utilisateur';

  @override
  String get authPreferencesNote =>
      'La langue se change dans les paramètres. La devise est définitive et s’applique à tous vos comptes.';

  @override
  String get authEmailTaken => 'Cet e-mail a déjà un compte. Connectez-vous.';

  @override
  String get authEmailInvalid => 'Saisissez une adresse e-mail valide.';

  @override
  String get authLocaleLabel => 'Langue';

  @override
  String get authLocaleFrench => 'Français';

  @override
  String get authLocaleEnglish => 'English';

  @override
  String get authCurrencyLabel => 'Devise';

  @override
  String authCurrencyOption(String code, String name) {
    return '$code, $name';
  }

  @override
  String authCurrencyName(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'EUR': 'euro',
      'USD': 'dollar américain',
      'GBP': 'livre sterling',
      'CHF': 'franc suisse',
      'CAD': 'dollar canadien',
      'JPY': 'yen',
      'AUD': 'dollar australien',
      'CNY': 'yuan',
      'INR': 'roupie indienne',
      'BRL': 'réal brésilien',
      'MXN': 'peso mexicain',
      'SEK': 'couronne suédoise',
      'NOK': 'couronne norvégienne',
      'DKK': 'couronne danoise',
      'PLN': 'zloty',
      'CZK': 'couronne tchèque',
      'HUF': 'forint',
      'RON': 'leu roumain',
      'ZAR': 'rand',
      'AED': 'dirham des Émirats',
      'SGD': 'dollar de Singapour',
      'HKD': 'dollar de Hong Kong',
      'NZD': 'dollar néo-zélandais',
      'TRY': 'livre turque',
      'ILS': 'shekel',
      'KRW': 'won',
      'THB': 'baht',
      'MAD': 'dirham marocain',
      'XOF': 'franc CFA d’Afrique de l’Ouest',
      'XAF': 'franc CFA d’Afrique centrale',
      'other': '$code',
    });
    return '$_temp0';
  }

  @override
  String get authLoginSubmit => 'Se connecter';

  @override
  String get authRegisterSubmit => 'Créer mon compte';

  @override
  String get authRegisterSubmitting => 'Création…';

  @override
  String get authGoToRegister => 'Créer un compte';

  @override
  String get authGoToLogin => 'Déjà un compte ?';

  @override
  String get authGoToLoginLink => 'Se connecter';

  @override
  String get authPasswordRequired => 'Le mot de passe est requis.';

  @override
  String get authErrorInvalidCredentials =>
      'Identifiant ou mot de passe incorrect.';

  @override
  String get authErrorEmailTaken => 'Un compte existe déjà avec cet e-mail.';

  @override
  String get authErrorValidation => 'Certaines informations sont invalides.';

  @override
  String authErrorPasswordTooShort(int minimum) {
    return 'Le mot de passe doit contenir au moins $minimum caractères.';
  }

  @override
  String get authErrorGeneric => 'Une erreur est survenue. Veuillez réessayer.';

  @override
  String get accountsAddButton => 'Ajouter un compte';

  @override
  String get accountsTotalBalanceLabel => 'Solde total';

  @override
  String get accountsEmptyTitle => 'Ajoutez votre premier compte';

  @override
  String get accountsEmptyBody =>
      'Créez un compte, ou importez un relevé : Bastide crée le compte qu’il décrit.';

  @override
  String get accountsRetry => 'Réessayer';

  @override
  String get accountsGroupByType => 'Par type';

  @override
  String get accountsGroupByInstitution => 'Par établissement';

  @override
  String get accountsGroupChecking => 'Comptes courants';

  @override
  String get accountsGroupSavings => 'Épargne';

  @override
  String get accountsGroupDeferredCards => 'Cartes à débit différé';

  @override
  String get accountsGroupCredits => 'Crédits';

  @override
  String get accountsGroupOther => 'Autres';

  @override
  String get accountsNoInstitution => 'Sans établissement';

  @override
  String accountsGroupShare(double share) {
    final intl.NumberFormat shareNumberFormat =
        intl.NumberFormat.decimalPatternDigits(
          locale: localeName,
          decimalDigits: 1,
        );
    final String shareString = shareNumberFormat.format(share);

    return '$shareString % du total';
  }

  @override
  String accountsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count comptes',
      one: '1 compte',
    );
    return '$_temp0';
  }

  @override
  String accountsSummaryCaption(String accounts, String ago) {
    return '$accounts · soldes recalculés $ago';
  }

  @override
  String accountsAgoMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'il y a $minutes min',
      one: 'il y a 1 min',
      zero: 'à l’instant',
    );
    return '$_temp0';
  }

  @override
  String accountsAgoHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'il y a $hours h',
      one: 'il y a 1 h',
    );
    return '$_temp0';
  }

  @override
  String get accountsColumnAccount => 'Compte';

  @override
  String get accountsColumnInstitution => 'Établissement';

  @override
  String get accountsColumnLastImport => 'Dernier import';

  @override
  String accountsColumnMonthChange(String month) {
    return 'Variation en $month';
  }

  @override
  String get accountsColumnBalance => 'Solde';

  @override
  String get accountsNoImport => '—';

  @override
  String accountsCardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cartes',
      one: '1 carte',
    );
    return '$_temp0';
  }

  @override
  String get accountsGoToImports => 'Aller aux imports';

  @override
  String get accountCurrencyLabel => 'Devise';

  @override
  String accountCurrencyValue(String currency) {
    String _temp0 = intl.Intl.selectLogic(currency, {
      'EUR': 'EUR, euro',
      'USD': 'USD, dollar américain',
      'GBP': 'GBP, livre sterling',
      'CHF': 'CHF, franc suisse',
      'other': '$currency',
    });
    return '$_temp0';
  }

  @override
  String get accountCurrencyHelper => 'La devise est celle de votre profil.';

  @override
  String get accountEdit => 'Modifier';

  @override
  String get accountArchive => 'Archiver';

  @override
  String get accountSettlementRule => 'Règle de prélèvement';

  @override
  String cardSettlementNoAccount(String card) {
    return '$card : choisissez le compte sur lequel la carte est prélevée, pour que ses achats ne comptent qu’une fois.';
  }

  @override
  String get cardSettlementChooseAccount => 'Choisir le compte';

  @override
  String cardSettlementNoRule(String card) {
    return 'Le prélèvement mensuel de $card compte comme une dépense, en plus des achats de la carte : créez sa règle de prélèvement.';
  }

  @override
  String get cardSettlementCreateRule => 'Créer la règle';

  @override
  String cardSettlementUnsettled(
    int count,
    String card,
    String amount,
    DateTime date,
  ) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMd(localeName);
    final String dateString = dateDateFormat.format(date);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count achats de $card ($amount) attendent leur prélèvement depuis le $dateString : la règle de la carte ne reconnaît peut-être plus le libellé de la banque.',
      one:
          'Un achat de $card ($amount) attend son prélèvement depuis le $dateString : la règle de la carte ne reconnaît peut-être plus le libellé de la banque.',
    );
    return '$_temp0';
  }

  @override
  String get cardSettlementCheckRule => 'Vérifier la règle';

  @override
  String get settlementRuleTitle => 'Règle de prélèvement de la carte';

  @override
  String settlementRuleBody(String card) {
    return 'Chaque mois, la banque prélève le total de $card sur le compte qui la règle. Ce prélèvement est un virement, pas une dépense : les achats de la carte sont déjà comptés un par un.';
  }

  @override
  String get settlementRulePatternLabel => 'Le libellé du prélèvement contient';

  @override
  String get settlementRulePatternHelper =>
      'Proposé à partir des libellés qui reviennent chaque mois sur le compte qui paie la carte.';

  @override
  String get settlementRulePatternRequired =>
      'Indiquez le texte qui désigne le prélèvement.';

  @override
  String get settlementRuleFromLabel => 'S’applique à partir du';

  @override
  String get settlementRuleFromHelper =>
      'Les prélèvements plus anciens restent des dépenses : les achats qu’ils ont payés ne sont pas dans l’application. Proposé à partir de l’historique importé de la carte.';

  @override
  String ruleAppliesFrom(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'à partir du $dateString';
  }

  @override
  String get settlementRuleSave => 'Enregistrer la règle';

  @override
  String get settlementRuleLater => 'Plus tard';

  @override
  String settlementRuleSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Règle enregistrée : $count prélèvements classés en virement.',
      one: 'Règle enregistrée : 1 prélèvement classé en virement.',
      zero: 'Règle enregistrée.',
    );
    return '$_temp0';
  }

  @override
  String get settlementRuleLoadFailed =>
      'Impossible de charger la règle de la carte.';

  @override
  String get settlementRuleSaveFailed =>
      'Impossible d’enregistrer la règle. Réessayez.';

  @override
  String get accountArchiveConfirmTitle => 'Archiver ce compte ?';

  @override
  String get accountArchiveConfirmBody =>
      'Vous pourrez toujours consulter son historique, mais il n’apparaîtra plus dans votre liste de comptes.';

  @override
  String get accountFormCreateTitle => 'Nouveau compte';

  @override
  String get accountFormPrefilledNote =>
      'Champs pré-remplis depuis votre relevé.';

  @override
  String get accountFormEditTitle => 'Modifier le compte';

  @override
  String get accountNameLabel => 'Nom';

  @override
  String get accountNameRequired => 'Le nom est requis.';

  @override
  String get accountTypeLabel => 'Type';

  @override
  String get accountTypeChecking => 'Courant';

  @override
  String get accountTypeSavings => 'Épargne';

  @override
  String get accountTypeCredit => 'Crédit';

  @override
  String get accountTypeDeferredCard => 'Carte à débit différé';

  @override
  String get accountTypeCash => 'Espèces';

  @override
  String get accountTypeOther => 'Autre';

  @override
  String get accountCardDebitLabel => 'Débit de la carte';

  @override
  String get accountCardDebitDeferred => 'Débit différé';

  @override
  String get accountCardDebitCredit => 'Crédit';

  @override
  String get accountSettlementLabel => 'Prélevée sur';

  @override
  String get accountSettlementHelper =>
      'Le compte débité chaque mois du total de la carte : ce prélèvement est un virement entre les deux, pas une dépense.';

  @override
  String get accountSettlementPlaceholder => 'Choisir un compte';

  @override
  String get accountSettlementRequired => 'Choisissez le compte prélevé.';

  @override
  String get accountErrorSettlementRequired =>
      'Une carte à débit différé doit indiquer le compte sur lequel elle est prélevée.';

  @override
  String get accountErrorSettlementInvalid =>
      'Ce compte ne peut pas régler la carte.';

  @override
  String get accountCardDebitHelper =>
      'Une carte à débit différé est prélevée en une fois sur votre compte courant chaque mois.';

  @override
  String get accountInstitutionLabel => 'Établissement';

  @override
  String get accountInstitutionRequired => 'L’établissement est requis.';

  @override
  String get accountInstitutionFromStatementNote =>
      'Repris de l’établissement déclaré par votre relevé.';

  @override
  String get accountOpeningBalanceLabel => 'Solde initial';

  @override
  String accountBalanceAsOfLabel(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Solde au $dateString';
  }

  @override
  String get accountBalanceStatementNote =>
      'Ajusté automatiquement d’après le solde déclaré par votre relevé lors du premier import.';

  @override
  String get accountBalanceFromStatementNote =>
      'Repris du solde déclaré par votre relevé.';

  @override
  String get accountOpeningBalanceEditNote =>
      'Corriger cette valeur décale le solde du compte et son historique enregistré du même montant. Aucune transaction n’est modifiée.';

  @override
  String get accountOpeningBalanceRequired => 'Le solde est requis.';

  @override
  String get accountOpeningBalanceInvalid => 'Entrez un montant valide.';

  @override
  String get accountFormSubmitEdit => 'Enregistrer';

  @override
  String get accountErrorNotFound => 'Compte introuvable.';

  @override
  String get accountErrorOfxIdTaken =>
      'Un autre compte utilise déjà cet identifiant bancaire.';

  @override
  String accountErrorSettlesCards(int count, String cards) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Ce compte règle encore les cartes $cards. Reliez-les d’abord à un autre compte.',
      one:
          'Ce compte règle encore la carte $cards. Reliez-la d’abord à un autre compte.',
    );
    return '$_temp0';
  }

  @override
  String get accountErrorValidation => 'Certaines informations sont invalides.';

  @override
  String get accountErrorGeneric =>
      'Une erreur est survenue. Veuillez réessayer.';

  @override
  String get importAccountsUnavailable =>
      'Impossible de charger vos comptes. Réessayez dans un instant.';

  @override
  String get importDropZoneTitle => 'Déposez un relevé OFX ou QFX';

  @override
  String get importDropZoneHint =>
      'Le relevé indique son compte. Rien n’est importé avant votre confirmation.';

  @override
  String importFileSize(String size) {
    return '$size Ko';
  }

  @override
  String get importRemoveFile => 'Retirer';

  @override
  String get importSubmit => 'Importer';

  @override
  String get importSubmitting => 'Import…';

  @override
  String get importAll => 'Importer tout';

  @override
  String importDetectedAccountAmbiguous(String account) {
    return 'Ce relevé vient de $account, mais plusieurs comptes y correspondent. Choisissez la destination.';
  }

  @override
  String importDetectedAccountUnknown(String account) {
    return 'Compte inconnu : $account';
  }

  @override
  String importDetectedAccountArchived(String account) {
    return 'Compte archivé : $account';
  }

  @override
  String get importCreateDetectedAccount => 'Créer ce compte';

  @override
  String get importCardAccountName => 'Carte';

  @override
  String get importChooseAccount => 'Choisissez un compte';

  @override
  String get importUnreadableAccount =>
      'Ce fichier n’indique aucun compte. Choisissez la destination.';

  @override
  String importPeriodRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get importFailedNote => 'Fichier illisible. Rien n’a été modifié.';

  @override
  String importDuplicatesNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count opérations déjà présentes ont été ignorées.',
      one: '1 opération déjà présente a été ignorée.',
    );
    return '$_temp0';
  }

  @override
  String importBalanceMismatchNote(String amount, DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Écart de $amount avec le solde de la banque au $dateString.';
  }

  @override
  String get importStatusSuccess => 'Réussi';

  @override
  String get importStatusPartial => 'Partiel';

  @override
  String get importStatusFailed => 'Échec';

  @override
  String get importHistoryTitle => 'Historique';

  @override
  String get importHistoryEmptyTitle => 'Aucun import';

  @override
  String get importHistoryEmptyBody =>
      'Déposez un relevé ci-dessus : vos opérations apparaîtront ici.';

  @override
  String get importHistoryFileHeader => 'Fichier';

  @override
  String get importHistoryImportedHeader => 'Importé le';

  @override
  String get importHistoryPeriodHeader => 'Période couverte';

  @override
  String get importHistoryNewHeader => 'Nouvelles';

  @override
  String get importHistoryDuplicatesHeader => 'Doublons';

  @override
  String get importRetry => 'Réessayer';

  @override
  String get importErrorAccountNotFound => 'Compte introuvable.';

  @override
  String get importErrorStatementRequired =>
      'Ce fichier contient plusieurs comptes et aucun n’a été désigné.';

  @override
  String get importErrorStatementNotFound =>
      'Ce compte est introuvable dans le fichier.';

  @override
  String get importDuplicateDestination =>
      'Deux relevés vont vers le même compte. Choisissez une destination différente.';

  @override
  String get importErrorGeneric =>
      'Une erreur est survenue. Veuillez réessayer.';

  @override
  String get importBrowse => 'Parcourir';

  @override
  String get importDetectionRecognised => 'Compte reconnu';

  @override
  String get importDetectionAmbiguous => 'Plusieurs comptes correspondent';

  @override
  String get importDetectionNoAccount => 'Aucun compte indiqué';

  @override
  String get importUnsupportedFormat => 'Format non pris en charge.';

  @override
  String importToastSummary(int newCount, int duplicateCount) {
    final intl.NumberFormat newCountNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String newCountString = newCountNumberFormat.format(newCount);
    final intl.NumberFormat duplicateCountNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String duplicateCountString = duplicateCountNumberFormat.format(
      duplicateCount,
    );

    String _temp0 = intl.Intl.pluralLogic(
      newCount,
      locale: localeName,
      other: '$newCountString nouvelles opérations',
      one: '1 nouvelle opération',
      zero: 'Aucune nouvelle opération',
    );
    String _temp1 = intl.Intl.pluralLogic(
      duplicateCount,
      locale: localeName,
      other: '$duplicateCountString doublons ignorés',
      one: '1 doublon ignoré',
      zero: 'aucun doublon',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get importHistoryAccountHeader => 'Compte';

  @override
  String get importHistoryResultHeader => 'Résultat';

  @override
  String get importBalanceMismatchStatus => 'Écart de solde';

  @override
  String get importHistoryNoValue => '—';

  @override
  String get transactionsSearchHint => 'Rechercher';

  @override
  String get searchShortcutHint => 'Ctrl K';

  @override
  String get transactionsRetry => 'Réessayer';

  @override
  String get transactionsEmptyTitle => 'Aucune transaction';

  @override
  String get transactionsEmptyBody =>
      'Importez un relevé pour voir vos opérations ici.';

  @override
  String get transactionsGoToImports => 'Aller aux imports';

  @override
  String get transactionsNeedsReviewLabel => 'À vérifier';

  @override
  String get transactionsFilterAllAccounts => 'Tous les comptes';

  @override
  String get transactionsFilterAllCategories => 'Toutes les catégories';

  @override
  String get transactionsFilterAllDates => 'Depuis le début';

  @override
  String transactionsFilterImport(String fileName) {
    return 'Import : $fileName';
  }

  @override
  String get transactionsFilterImportRemove => 'Retirer le filtre d’import';

  @override
  String transactionsFilterOperation(String name) {
    return 'Opération : $name';
  }

  @override
  String get transactionsFilterOperationRemove =>
      'Retirer le filtre d’opération';

  @override
  String get transactionsDateRangeTitle => 'Période';

  @override
  String get transactionsDateRangeFromLabel => 'Du';

  @override
  String get transactionsDateRangeToLabel => 'Au';

  @override
  String get transactionsDateRangePickFrom => 'Choisir la date de début';

  @override
  String get transactionsDateRangePickTo => 'Choisir la date de fin';

  @override
  String get transactionsDateRangeIncomplete =>
      'Renseignez les deux dates, ou aucune.';

  @override
  String get transactionsDateRangeOrder =>
      'La date de fin précède la date de début.';

  @override
  String get transactionsDateRangeClear => 'Effacer la période';

  @override
  String get transactionsDateRangeApply => 'Appliquer';

  @override
  String transactionsPager(int from, int to, int total) {
    return '$from – $to sur $total';
  }

  @override
  String get transactionsTabAll => 'Toutes';

  @override
  String transactionsPeriodRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String transactionsCountNet(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count opérations · net',
      one: '1 opération · net',
    );
    return '$_temp0';
  }

  @override
  String get transactionsColumnOperation => 'Opération';

  @override
  String get transactionsColumnCategory => 'Catégorie';

  @override
  String get transactionsColumnAmount => 'Montant';

  @override
  String get transactionsPagerPrevious => 'Page précédente';

  @override
  String get transactionsPagerNext => 'Page suivante';

  @override
  String get transactionsNoResult => 'Aucune opération pour ces filtres.';

  @override
  String get transactionsClearFilters => 'Effacer les filtres';

  @override
  String get transactionInspectorEmpty =>
      'Sélectionnez une opération pour voir son détail.';

  @override
  String get transactionInspectorDate => 'Date';

  @override
  String get transactionInspectorAccount => 'Compte';

  @override
  String get transactionInspectorCategory => 'Catégorie';

  @override
  String get transactionInspectorClassifiedBy => 'Classée par';

  @override
  String get transactionInspectorImport => 'Import';

  @override
  String transactionClassifiedByRule(String pattern) {
    return 'règle « $pattern »';
  }

  @override
  String transactionClassifiedByModel(double confidence) {
    final intl.NumberFormat confidenceNumberFormat =
        intl.NumberFormat.percentPattern(localeName);
    final String confidenceString = confidenceNumberFormat.format(confidence);

    return 'IA locale, confiance $confidenceString';
  }

  @override
  String get transactionClassifiedByUser => 'vous';

  @override
  String get transactionClassifiedByNone => 'non classée';

  @override
  String get transactionInspectorLoadError =>
      'Ce détail n’a pas pu être chargé. Rien n’a été modifié.';

  @override
  String get transactionRecurringTitle => 'Paiement récurrent';

  @override
  String transactionRecurringNext(String cadence, String date) {
    return '$cadence · prochain le $date';
  }

  @override
  String get transactionRecurringView => 'Voir la série';

  @override
  String get transactionSameMerchant => 'Même marchand';

  @override
  String get transactionSameMerchantNone => 'Aucune opération antérieure.';

  @override
  String get transactionCreateRule => 'Créer une règle';

  @override
  String get transactionEditRule => 'Modifier la règle';

  @override
  String reviewProgressCount(int done, int total) {
    return '$done sur $total';
  }

  @override
  String get reviewProgressCaption => 'classées';

  @override
  String reviewAiNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'L’IA locale propose une catégorie pour $count opérations.',
      one: 'L’IA locale propose une catégorie pour 1 opération.',
      zero: 'L’IA locale n’a proposé aucune catégorie.',
    );
    return '$_temp0';
  }

  @override
  String get reviewColumnLabel => 'Libellé du relevé';

  @override
  String get reviewColumnDate => 'Date';

  @override
  String get reviewColumnProposal => 'Proposition';

  @override
  String get reviewEmptyTitle => 'Rien à vérifier';

  @override
  String get reviewEmptyBody => 'Toutes vos opérations ont une catégorie.';

  @override
  String get alwaysRuleLead =>
      'Une règle classe ces opérations à chaque import, sans IA.';

  @override
  String alwaysRuleCreatedToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Règle créée · $count opérations recatégorisées',
      one: 'Règle créée · 1 opération recatégorisée',
      zero: 'Règle créée',
    );
    return '$_temp0';
  }

  @override
  String get reviewAlwaysCategorize => 'Toujours catégoriser ainsi';

  @override
  String get categoryPickerSearchHint => 'Changer de catégorie';

  @override
  String get categoryPickerLoadError => 'Impossible de charger les catégories.';

  @override
  String get categoryPickerEmpty => 'Aucune catégorie ne correspond.';

  @override
  String get categoryUncategorized => 'Non catégorisé';

  @override
  String get transactionErrorNotFound => 'Transaction introuvable.';

  @override
  String get transactionErrorCategoryInvalid =>
      'Cette catégorie n’est plus disponible.';

  @override
  String get transactionErrorValidation =>
      'Certaines informations sont invalides.';

  @override
  String get transactionErrorGeneric =>
      'Une erreur est survenue. Veuillez réessayer.';

  @override
  String get categorySystemHousing => 'Logement';

  @override
  String get categorySystemHousingRent => 'Loyer';

  @override
  String get categorySystemHousingMortgage => 'Prêt immobilier';

  @override
  String get categorySystemHousingUtilities => 'Charges';

  @override
  String get categorySystemHousingHomeInsurance => 'Assurance habitation';

  @override
  String get categorySystemHousingCondoFees => 'Charges de copropriété';

  @override
  String get categorySystemHousingMaintenance => 'Travaux et entretien';

  @override
  String get categorySystemHousingHomeServices => 'Services à domicile';

  @override
  String get categorySystemFood => 'Alimentation';

  @override
  String get categorySystemFoodGroceries => 'Courses';

  @override
  String get categorySystemFoodRestaurants => 'Restaurants';

  @override
  String get categorySystemFoodCoffee => 'Café';

  @override
  String get categorySystemFoodTakeaway => 'Livraison et à emporter';

  @override
  String get categorySystemFoodCanteen => 'Cantine';

  @override
  String get categorySystemTransport => 'Transport';

  @override
  String get categorySystemTransportFuel => 'Carburant';

  @override
  String get categorySystemTransportPublicTransit => 'Transports en commun';

  @override
  String get categorySystemTransportParking => 'Stationnement';

  @override
  String get categorySystemTransportCarMaintenance => 'Entretien auto';

  @override
  String get categorySystemTransportCarInsurance => 'Assurance auto';

  @override
  String get categorySystemTransportTolls => 'Péages';

  @override
  String get categorySystemTransportTaxi => 'Taxi et VTC';

  @override
  String get categorySystemTransportRental => 'Location de véhicule';

  @override
  String get categorySystemHealth => 'Santé';

  @override
  String get categorySystemHealthDoctor => 'Médecin';

  @override
  String get categorySystemHealthPharmacy => 'Pharmacie';

  @override
  String get categorySystemHealthInsurance => 'Mutuelle';

  @override
  String get categorySystemHealthDentist => 'Dentiste';

  @override
  String get categorySystemHealthOptician => 'Optique';

  @override
  String get categorySystemLeisure => 'Loisirs';

  @override
  String get categorySystemLeisureOutings => 'Sorties';

  @override
  String get categorySystemLeisureTravel => 'Voyages';

  @override
  String get categorySystemLeisureAccommodation => 'Hébergement';

  @override
  String get categorySystemLeisureSports => 'Sport';

  @override
  String get categorySystemLeisureCulture => 'Culture';

  @override
  String get categorySystemSubscriptions => 'Abonnements';

  @override
  String get categorySystemShopping => 'Achats';

  @override
  String get categorySystemShoppingClothing => 'Vêtements';

  @override
  String get categorySystemShoppingElectronics => 'Électronique';

  @override
  String get categorySystemShoppingHome => 'Maison';

  @override
  String get categorySystemShoppingPersonalCare => 'Beauté et soins';

  @override
  String get categorySystemShoppingGifts => 'Cadeaux';

  @override
  String get categorySystemFinance => 'Finances';

  @override
  String get categorySystemFinanceBankFees => 'Frais bancaires';

  @override
  String get categorySystemFinanceTaxes => 'Impôts';

  @override
  String get categorySystemFinanceSavings => 'Épargne';

  @override
  String get categorySystemFinanceCardSettlement => 'Règlement carte différée';

  @override
  String get categorySystemFinanceInterest => 'Intérêts';

  @override
  String get categorySystemFinanceInvestments => 'Investissements';

  @override
  String get categorySystemFinanceLoans => 'Remboursement de crédit';

  @override
  String get categorySystemIncome => 'Revenus';

  @override
  String get categorySystemIncomeSalary => 'Salaire';

  @override
  String get categorySystemIncomePension => 'Retraite';

  @override
  String get categorySystemIncomeDividends => 'Dividendes';

  @override
  String get categorySystemIncomeRefunds => 'Remboursements';

  @override
  String get categorySystemIncomeBenefits => 'Allocations et aides';

  @override
  String get categorySystemIncomeRental => 'Revenus locatifs';

  @override
  String get categorySystemIncomeSales => 'Ventes';

  @override
  String get categorySystemIncomeOther => 'Autres revenus';

  @override
  String get categorySystemOther => 'Divers';

  @override
  String get categorySystemOtherUncategorized => 'Non catégorisé';

  @override
  String get categorySystemOtherCash => 'Retraits espèces';

  @override
  String get categorySystemOtherDonations => 'Dons';

  @override
  String get categorySystemChildren => 'Enfants';

  @override
  String get categorySystemChildrenChildcare => 'Garde d’enfants';

  @override
  String get categorySystemChildrenSchool => 'Scolarité';

  @override
  String get categorySystemChildrenActivities => 'Activités enfants';

  @override
  String get categorySystemPets => 'Animaux';

  @override
  String get categorySystemPetsFood => 'Alimentation animaux';

  @override
  String get categorySystemPetsVet => 'Vétérinaire';

  @override
  String get dashboardStatIncome => 'Revenus';

  @override
  String get dashboardStatExpense => 'Dépenses';

  @override
  String get dashboardStatNet => 'Net';

  @override
  String get dashboardStatSavingsRate => 'Taux d’épargne';

  @override
  String dashboardStatVsPreviousMonth(DateTime month) {
    final intl.DateFormat monthDateFormat = intl.DateFormat.MMMM(localeName);
    final String monthString = monthDateFormat.format(month);

    return 'vs $monthString';
  }

  @override
  String get dashboardSavingsGoalReached => 'Objectif atteint';

  @override
  String dashboardSavingsGoalPending(String goal) {
    return 'Objectif $goal en cours';
  }

  @override
  String dashboardSavingsDeltaSince(String delta, DateTime month) {
    final intl.DateFormat monthDateFormat = intl.DateFormat.MMMM(localeName);
    final String monthString = monthDateFormat.format(month);

    return '$delta pt depuis $monthString';
  }

  @override
  String dashboardSavingsGoalMark(String goal) {
    return 'objectif $goal';
  }

  @override
  String get dashboardNoValue => '—';

  @override
  String get dashboardCategoryBreakdownTitle => 'Dépenses par catégorie';

  @override
  String get dashboardCategoryOthers => 'Autres';

  @override
  String get dashboardCategoryNoSpending => 'Aucune dépense ce mois.';

  @override
  String get dashboardHabitsTitle => 'Par rapport à vos habitudes';

  @override
  String dashboardHabitsMore(String amount) {
    return '$amount de plus que votre moyenne';
  }

  @override
  String dashboardHabitsLess(String amount) {
    return '$amount de moins que votre moyenne';
  }

  @override
  String get dashboardHabitsSame => 'Égal à votre moyenne';

  @override
  String dashboardHabitsInProgress(String month, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days jours',
      one: '$days jour',
    );
    return '$month n’est pas terminé : ces montants comparent $_temp0 à un mois entier.';
  }

  @override
  String get dashboardHabitsCategory => 'Catégorie';

  @override
  String dashboardHabitsAverageOver(int months) {
    return 'moyenne sur $months mois';
  }

  @override
  String get dashboardHabitsGap => 'Écart';

  @override
  String get dashboardHabitsNoHistory =>
      'Aucune dépense sur les mois précédents';

  @override
  String get dashboardHabitsError =>
      'La comparaison avec vos habitudes n’a pas pu être chargée. Rien n’a été modifié.';

  @override
  String get dashboardSavingsTrendTitle => 'Épargne mensuelle';

  @override
  String dashboardSavingsTrendAverage(int months) {
    return 'en moyenne sur $months mois';
  }

  @override
  String get dashboardEmptyTitle => 'Aucune donnée pour ce mois';

  @override
  String get dashboardEmptyBody =>
      'Importez un relevé OFX ou QFX pour voir vos revenus, vos dépenses et votre taux d’épargne.';

  @override
  String get dashboardGoToImports => 'Aller aux imports';

  @override
  String get dashboardRetry => 'Réessayer';

  @override
  String get dashboardErrorInvalidMonth => 'Le mois demandé n’est pas valide.';

  @override
  String get dashboardErrorGeneric =>
      'Le tableau de bord n’a pas pu être chargé. Rien n’a été modifié.';

  @override
  String get dashboardChooseMonth => 'Choisir un mois';

  @override
  String get dashboardPreviousMonth => 'Mois précédent';

  @override
  String get dashboardNextMonth => 'Mois suivant';

  @override
  String get dashboardPreviousYear => 'Année précédente';

  @override
  String get dashboardNextYear => 'Année suivante';

  @override
  String get categoriesAddButton => 'Nouvelle catégorie';

  @override
  String get categoriesEmptyTitle => 'Aucune catégorie';

  @override
  String get categoriesRetry => 'Réessayer';

  @override
  String get categoriesPanelTitle => 'Catégories et règles';

  @override
  String get categoriesTreeTitle => 'Catégories';

  @override
  String get categoriesAllRules => 'Toutes les règles';

  @override
  String get categoriesSystemNote =>
      'Les catégories fournies avec Bastide ne peuvent pas être supprimées.';

  @override
  String get categorySystemLockedTooltip =>
      'Catégorie du système : elle ne peut pas être modifiée ni supprimée.';

  @override
  String get categoryActionsTooltip => 'Actions';

  @override
  String get categoryEdit => 'Modifier';

  @override
  String get categoryDelete => 'Supprimer';

  @override
  String get categoryAddSubcategory => 'Sous-catégorie';

  @override
  String categoryRuleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count règles',
      one: '1 règle',
      zero: 'aucune règle',
    );
    return '$_temp0';
  }

  @override
  String categoryDeleteConfirmTitle(String name) {
    return 'Supprimer la catégorie « $name » ?';
  }

  @override
  String get categoryDeleteConfirmLead =>
      'Ses sous-catégories et ses règles seront supprimées aussi. Les transactions concernées redeviendront non catégorisées.';

  @override
  String categoryDeleteConfirmLeadMove(String name) {
    return 'Ses sous-catégories seront supprimées aussi. Ses transactions, ses règles et ses paiements récurrents passeront dans « $name ».';
  }

  @override
  String get categoryDeleteReplacementLabel =>
      'Reclasser les transactions dans';

  @override
  String get categoryDeleteReplacementNone => 'Aucune (à vérifier)';

  @override
  String get categoryFormCreateTitle => 'Nouvelle catégorie';

  @override
  String get categoryFormEditTitle => 'Modifier la catégorie';

  @override
  String get categoryFormNameLabel => 'Nom';

  @override
  String get categoryFormNameHint => 'Épargne projet';

  @override
  String get categoryFormNameRequired => 'Donnez un nom à cette catégorie.';

  @override
  String get categoryFormKindLabel => 'Type';

  @override
  String get categoryFormKindHelper =>
      'Une dépense sort de vos comptes, un revenu y entre, un transfert circule entre eux.';

  @override
  String get categoryFormParentLabel => 'Catégorie parente';

  @override
  String get categoryFormParentNone => 'Aucune (catégorie principale)';

  @override
  String get categoryFormIconLabel => 'Icône';

  @override
  String get categoryFormColorLabel => 'Couleur';

  @override
  String get categoryFormColorHelper =>
      'La couleur suit la catégorie partout : graphiques, légendes et étiquettes.';

  @override
  String categoryColorName(String slot) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'cat1': 'Bleu',
      'cat2': 'Orange',
      'cat3': 'Vert',
      'cat4': 'Ambre',
      'cat5': 'Rose',
      'cat6': 'Violet',
      'cat7': 'Prune',
      'cat8': 'Cyan',
      'cat9': 'Olive',
      'cat10': 'Brun',
      'other': 'Gris',
    });
    return '$_temp0';
  }

  @override
  String get categoryFormSave => 'Enregistrer';

  @override
  String get categoryKindExpense => 'Dépense';

  @override
  String get categoryKindIncome => 'Revenu';

  @override
  String get categoryKindTransfer => 'Transfert';

  @override
  String get categoryIconHousing => 'Logement';

  @override
  String get categoryIconFood => 'Alimentation';

  @override
  String get categoryIconTransport => 'Transport';

  @override
  String get categoryIconLeisure => 'Loisirs';

  @override
  String get categoryIconSubscriptions => 'Abonnements';

  @override
  String get categoryIconHealth => 'Santé';

  @override
  String get categoryIconIncome => 'Revenus';

  @override
  String get categoryIconSavings => 'Épargne';

  @override
  String get categoryIconOther => 'Autre';

  @override
  String get categoryIconKey => 'Clé';

  @override
  String get categoryIconEnergy => 'Énergie';

  @override
  String get categoryIconRepairs => 'Travaux';

  @override
  String get categoryIconFurniture => 'Ameublement';

  @override
  String get categoryIconGroceries => 'Courses';

  @override
  String get categoryIconRestaurant => 'Restaurant';

  @override
  String get categoryIconCoffee => 'Café';

  @override
  String get categoryIconPublicTransport => 'Transports en commun';

  @override
  String get categoryIconFuel => 'Carburant';

  @override
  String get categoryIconTravel => 'Voyages';

  @override
  String get categoryIconOutings => 'Sorties';

  @override
  String get categoryIconGames => 'Jeux';

  @override
  String get categoryIconReading => 'Lecture';

  @override
  String get categoryIconSport => 'Sport';

  @override
  String get categoryIconPhone => 'Téléphone';

  @override
  String get categoryIconInternet => 'Internet';

  @override
  String get categoryIconPharmacy => 'Pharmacie';

  @override
  String get categoryIconCard => 'Carte bancaire';

  @override
  String get categoryIconBank => 'Banque';

  @override
  String get categoryIconInvestments => 'Placements';

  @override
  String get categoryIconBills => 'Factures';

  @override
  String get categoryIconSalary => 'Salaire';

  @override
  String get categoryIconGifts => 'Cadeaux';

  @override
  String get categoryIconClothing => 'Vêtements';

  @override
  String get categoryIconShopping => 'Achats';

  @override
  String get categoryIconEducation => 'Éducation';

  @override
  String get categoryIconChildren => 'Enfants';

  @override
  String get categoryIconPets => 'Animaux';

  @override
  String get categoryIconDonations => 'Dons';

  @override
  String get categoryErrorNotEditable =>
      'Cette catégorie appartient au système : elle ne peut pas être modifiée ni supprimée.';

  @override
  String get categoryErrorValidation =>
      'Ces informations ne sont pas valides. Vérifiez le nom et le type.';

  @override
  String get categoryErrorReplacementInvalid =>
      'Cette catégorie ne peut pas recevoir les transactions. Choisissez-en une autre.';

  @override
  String get categoryErrorGeneric =>
      'Une erreur est survenue. Veuillez réessayer.';

  @override
  String get rulesAddButton => 'Nouvelle règle';

  @override
  String get rulesPriorityNote =>
      'Appliquées dans cet ordre. Une catégorie choisie à la main n’est jamais remplacée.';

  @override
  String get rulesApplyButton => 'Exécuter les règles';

  @override
  String get rulesApplyRunning => 'Exécution…';

  @override
  String rulesApplyToastTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count opérations recatégorisées',
      one: '$count opération recatégorisée',
      zero: 'Aucune opération recatégorisée',
    );
    return '$_temp0';
  }

  @override
  String get rulesApplyToastBody =>
      'Vos catégories choisies à la main n’ont pas été modifiées.';

  @override
  String get rulesApplyFailed => 'L’exécution des règles a échoué';

  @override
  String get rulesReorderFailed => 'L’ordre n’a pas pu être enregistré';

  @override
  String get rulesToggleFailed => 'La règle n’a pas pu être modifiée';

  @override
  String get rulesFilterClear => 'Afficher toutes les règles';

  @override
  String get rulesFilterEmpty => 'Aucune règle pour cette catégorie.';

  @override
  String get rulesRetry => 'Réessayer';

  @override
  String get rulesPaneTitle => 'Règles';

  @override
  String get rulesColumnOrder => 'Ordre';

  @override
  String get rulesColumnField => 'Champ';

  @override
  String get rulesColumnCondition => 'Condition';

  @override
  String get rulesColumnPattern => 'Motif';

  @override
  String get rulesColumnCategory => 'Catégorie';

  @override
  String get rulesColumnMatches => 'Correspondances';

  @override
  String get rulesColumnActive => 'Active';

  @override
  String get rulesEmptyTitle => 'Aucune règle';

  @override
  String get rulesEmptyBody =>
      'Une règle reconnaît un libellé, « CARREFOUR » par exemple, et attribue sa catégorie à chaque opération correspondante, aujourd’hui et aux prochains imports.';

  @override
  String get ruleToggleSemantics => 'Activer la règle';

  @override
  String get ruleTargetMissing => 'Catégorie introuvable';

  @override
  String get ruleFieldDescription => 'Description';

  @override
  String get ruleFieldMerchant => 'Commerçant';

  @override
  String get ruleFieldAmount => 'Montant';

  @override
  String get ruleConditionContains => 'contient';

  @override
  String get ruleConditionEquals => 'égal à';

  @override
  String get ruleConditionRegex => 'regex';

  @override
  String get ruleConditionRange => 'plage';

  @override
  String get ruleFormCreateTitle => 'Nouvelle règle';

  @override
  String get ruleFormEditTitle => 'Modifier la règle';

  @override
  String get ruleFormFieldLabel => 'Champ';

  @override
  String get ruleFormConditionLabel => 'Condition';

  @override
  String get ruleFormPriorityLabel => 'Priorité';

  @override
  String get ruleFormPriorityInvalid => 'Indiquez une priorité d’au moins 1.';

  @override
  String get ruleFormPatternLabel => 'Motif';

  @override
  String get ruleFormPatternRequired =>
      'Indiquez ce que la règle doit reconnaître.';

  @override
  String get rulePatternHelperText =>
      'Recherche insensible à la casse dans le champ choisi.';

  @override
  String get rulePatternHelperRegex =>
      'Expression régulière, sensible à la casse. Testée en direct ci-dessous.';

  @override
  String get rulePatternHelperRange =>
      'Plage de montants en centimes, « min:max ». Laissez un côté vide pour une borne ouverte ; les dépenses sont négatives.';

  @override
  String get rulePatternHintText => 'CARREFOUR';

  @override
  String get rulePatternHintRegex => '^CB .*CARREFOUR';

  @override
  String get rulePatternHintRange => '-10000:-5000';

  @override
  String get ruleFormCategoryLabel => 'Catégorie cible';

  @override
  String get ruleFormCategoryNone => 'Choisir une catégorie';

  @override
  String get ruleFormCategoryRequired =>
      'Choisissez la catégorie que cette règle attribue.';

  @override
  String get ruleFormEnabledLabel => 'Active';

  @override
  String get ruleFormLogoLabel => 'Logo';

  @override
  String get ruleFormLogoHelper =>
      'Affiché à la place du monogramme sur les transactions et les abonnements que cette règle reconnaît.';

  @override
  String get ruleFormLogoChoose => 'Choisir une image';

  @override
  String get ruleFormLogoReplace => 'Remplacer…';

  @override
  String get ruleFormLogoRemove => 'Retirer';

  @override
  String get ruleFormLogoSaveFirst =>
      'Enregistrez la règle pour lui ajouter un logo.';

  @override
  String get modalCancel => 'Annuler';

  @override
  String get modalClose => 'Fermer';

  @override
  String get modalRetry => 'Réessayer';

  @override
  String get modalDiscardTitle => 'Abandonner les modifications ?';

  @override
  String modalDiscardLead(String form) {
    return 'Ce que vous avez saisi dans « $form » sera perdu.';
  }

  @override
  String get modalDiscardContinue => 'Continuer la saisie';

  @override
  String get modalDiscardConfirm => 'Abandonner';

  @override
  String get modalCropWindow => 'Cadrage';

  @override
  String get modalCropZoom => 'Zoom';

  @override
  String modalCropZoomValue(String value) {
    return '$value ×';
  }

  @override
  String get logoZoomOpen => 'Afficher le logo en grand';

  @override
  String get logoZoomLabel => 'Logo agrandi';

  @override
  String get ruleLogoInvalid =>
      'Ce fichier n’est pas une image PNG, JPEG ou WebP.';

  @override
  String get ruleLogoError => 'Le logo n’a pas pu être enregistré. Réessayez.';

  @override
  String get ruleLogoCropTitle => 'Recadrer le logo';

  @override
  String get ruleLogoCropLead => 'Faites glisser l’image pour cadrer le logo.';

  @override
  String get ruleLogoCropSave => 'Utiliser ce logo';

  @override
  String ruleLogoTooLarge(int megabytes) {
    return 'Cette image est trop lourde : choisissez un fichier de moins de $megabytes Mo.';
  }

  @override
  String get ruleFormLogoFromUrl => 'Depuis une adresse…';

  @override
  String get ruleLogoUrlTitle => 'Logo depuis une adresse';

  @override
  String get ruleLogoUrlLead =>
      'Collez l’adresse d’une image. Bastide la télécharge depuis cet ordinateur, puis vous la recadrez.';

  @override
  String get ruleLogoUrlLabel => 'Adresse de l’image';

  @override
  String get ruleLogoUrlHint => 'https://…';

  @override
  String get ruleLogoUrlFetch => 'Télécharger';

  @override
  String get ruleLogoUrlInvalidAddress =>
      'Saisissez une adresse qui commence par http:// ou https://.';

  @override
  String get ruleLogoUrlUnreachable =>
      'L’image n’a pas pu être téléchargée. Vérifiez l’adresse et votre connexion.';

  @override
  String ruleLogoUrlTooLarge(int megabytes) {
    return 'Cette image dépasse $megabytes Mo.';
  }

  @override
  String get ruleLogoUrlNotAPicture => 'Cette adresse ne mène pas à une image.';

  @override
  String get ruleFormSave => 'Enregistrer';

  @override
  String get ruleFormDelete => 'Supprimer';

  @override
  String ruleDeleteConfirmTitle(String pattern) {
    return 'Supprimer la règle « $pattern » ?';
  }

  @override
  String get ruleDeleteConfirmLead =>
      'Les opérations qu’elle a déjà classées gardent leur catégorie.';

  @override
  String get rulePreviewLoading =>
      'Recherche des transactions correspondantes…';

  @override
  String rulePreviewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Correspond à $count opérations existantes.',
      one: 'Correspond à $count opération existante.',
      zero: 'Ne correspond à aucune opération existante.',
    );
    return '$_temp0';
  }

  @override
  String rulePreviewCountWithSample(int count, String sample, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Correspond à $count opérations existantes, dont « $sample » du $date.',
      one: 'Correspond à $count opération existante : « $sample » du $date.',
    );
    return '$_temp0';
  }

  @override
  String get ruleErrorPatternInvalid =>
      'Ce motif n’est pas une expression régulière valide.';

  @override
  String get ruleErrorNotFound => 'Cette règle n’existe plus.';

  @override
  String get ruleErrorCategoryNotFound => 'La catégorie visée n’existe plus.';

  @override
  String get ruleErrorValidation =>
      'Ces informations ne sont pas valides. Vérifiez le motif et la priorité.';

  @override
  String get ruleErrorGeneric => 'Une erreur est survenue. Veuillez réessayer.';

  @override
  String get rulePackImportFile => 'Importer un pack de règles';

  @override
  String rulePackImportBuiltin(String name) {
    return 'Importer « $name »';
  }

  @override
  String get rulePackExportAction => 'Exporter mes règles';

  @override
  String get rulePackRefusedTitle => 'Ce fichier n’a pas été accepté';

  @override
  String get rulePackRefusedMalformed =>
      'Ce fichier n’est pas un pack de règles Bastide. Attendu : un fichier JSON avec un nom, une version de format et une liste de règles.';

  @override
  String rulePackRefusedVersion(int version) {
    return 'Ce pack utilise une version de format que cette version de Bastide ne lit pas. Elle lit la version $version. Un pack partiellement compris perdrait silencieusement des règles, il est donc refusé en entier.';
  }

  @override
  String get rulePackRefusedRegex =>
      'Rien n’a été importé. Ce pack contient une règle « regex », que Bastide n’accepte pas d’un fichier partagé : écrite par quelqu’un d’autre, elle pourrait ralentir fortement l’application. Les conditions « contient », « égal à » et « plage » sont acceptées.';

  @override
  String rulePackWouldMatch(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Ce pack catégoriserait $count de vos transactions non catégorisées.',
      one:
          'Ce pack catégoriserait $count de vos transactions non catégorisées.',
      zero:
          'Ce pack ne catégoriserait aucune de vos transactions non catégorisées.',
    );
    return '$_temp0';
  }

  @override
  String get rulePackRuleCount => 'Règles dans le pack';

  @override
  String get rulePackNewCount => 'Nouvelles règles';

  @override
  String get rulePackDuplicateCount => 'Doublons ignorés';

  @override
  String get rulePackUnresolvedCount => 'Catégories introuvables';

  @override
  String rulePackUnresolvedDetail(String keys) {
    return 'Ces règles seront ignorées : $keys';
  }

  @override
  String get rulePackSamplesLabel => 'Exemples de transactions concernées';

  @override
  String get rulePackApplyNowLabel =>
      'Appliquer les règles à mes transactions existantes après l’import';

  @override
  String get rulePackImportConfirm => 'Importer';

  @override
  String rulePackImportedTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count règles importées',
      one: '$count règle importée',
      zero: 'Aucune règle importée',
    );
    return '$_temp0';
  }

  @override
  String rulePackImportedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transactions recatégorisées.',
      one: '$count transaction recatégorisée.',
      zero: 'Aucune transaction n’a changé de catégorie.',
    );
    return '$_temp0';
  }

  @override
  String get rulePackFileType => 'Pack de règles Bastide';

  @override
  String get rulePackImportFailed => 'L’import a échoué';

  @override
  String get rulePackExportTitle => 'Exporter mes règles';

  @override
  String get rulePackExportPrivacyNotice =>
      'Relisez avant d’enregistrer. Un motif peut contenir des informations personnelles, comme le nom de votre propriétaire : « VIR LOYER DUPONT ».';

  @override
  String rulePackExportContents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Contenu du fichier : $count règles',
      one: 'Contenu du fichier : $count règle',
      zero: 'Contenu du fichier : aucune règle',
    );
    return '$_temp0';
  }

  @override
  String rulePackOmittedLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count règles non exportables',
      one: '$count règle non exportable',
    );
    return '$_temp0';
  }

  @override
  String rulePackOmittedRegex(String pattern) {
    return '« $pattern » : les règles regex ne peuvent pas figurer dans un pack.';
  }

  @override
  String rulePackOmittedUserCategory(String pattern) {
    return '« $pattern » : vise une catégorie personnalisée, qui n’a pas d’identifiant partageable.';
  }

  @override
  String get rulePackExportSave => 'Enregistrer';

  @override
  String get rulePackExportedTitle => 'Pack enregistré';

  @override
  String get rulePackExportFailed => 'L’export a échoué';

  @override
  String rulePackStartWith(String name, int count) {
    return 'Commencer avec « $name » ($count règles)';
  }

  @override
  String get rulePackStartWithHelper =>
      'Vous verrez ce que le pack ferait avant de l’importer.';

  @override
  String get rulePackRulesLabel => 'Règles du pack';

  @override
  String get rulePackLogoCount => 'Logos à ajouter';

  @override
  String rulePackLogoDownload(int count) {
    return 'Télécharger les logos ($count)';
  }

  @override
  String get rulePackLogoDownloadHelper =>
      'Ces logos viennent de Wikimedia Commons et ne sont téléchargés que si vous cochez la case.';

  @override
  String rulePackLogoFailuresTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count logos n’ont pas pu être ajoutés',
      one: 'Un logo n’a pas pu être ajouté',
    );
    return '$_temp0';
  }

  @override
  String get rulePackLogoFailuresNotice =>
      'Les règles ont bien été importées : seuls ces logos n’ont pas été ajoutés.';

  @override
  String rulePackLogoFailureInvalidImage(String pattern) {
    return '« $pattern » : le fichier n’est pas une image PNG, JPEG ou WebP.';
  }

  @override
  String rulePackLogoFailureTooLarge(String pattern) {
    return '« $pattern » : l’image dépasse la taille autorisée.';
  }

  @override
  String rulePackLogoFailureDownloadFailed(String pattern) {
    return '« $pattern » : le téléchargement a échoué.';
  }

  @override
  String get rulePackExportIncludeLogos => 'Inclure les logos';

  @override
  String rulePackExportLogoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count logos inclus.',
      one: '$count logo inclus.',
      zero: 'Aucune règle n’a de logo à inclure.',
    );
    return '$_temp0';
  }

  @override
  String get rulePackExportLogosTooLarge =>
      'Les logos n’ont pas été inclus : le pack serait trop volumineux pour être importé. Toutes les règles sont exportées, sans leurs logos.';

  @override
  String rulePackExportLogoElided(int kilobytes) {
    return '‹ image de $kilobytes Ko ›';
  }

  @override
  String get reviewAiInvitation =>
      'Activez l’IA locale pour classer les opérations que vos règles n’ont pas reconnues.';

  @override
  String get reviewAiInvitationLink => 'Paramètres';

  @override
  String reviewConfidence(double confidence) {
    final intl.NumberFormat confidenceNumberFormat =
        intl.NumberFormat.percentPattern(localeName);
    final String confidenceString = confidenceNumberFormat.format(confidence);

    return 'confiance $confidenceString';
  }

  @override
  String get reviewConfirm => 'Confirmer';

  @override
  String get reviewCorrect => 'Corriger';

  @override
  String get reviewNoProposal => 'Aucune proposition';

  @override
  String get reviewChooseCategory => 'Choisir une catégorie';

  @override
  String get alwaysRuleCategoryLabel => 'Catégorie cible';

  @override
  String get alwaysRuleApplyExisting => 'Appliquer aux opérations existantes';

  @override
  String get alwaysRuleSubmit => 'Créer la règle';

  @override
  String get alwaysRuleSuggestionFailed =>
      'Impossible de pré-remplir la règle. Renseignez le motif vous-même.';

  @override
  String get reviewQueueRunAction => 'Catégoriser avec l’IA';

  @override
  String runBannerRunning(int processed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Catégorisation en cours : $processed sur $total opérations',
      one: 'Catégorisation en cours : $processed sur $total opération',
    );
    return '$_temp0';
  }

  @override
  String runBannerRunningDetail(int assigned, int deferred) {
    String _temp0 = intl.Intl.pluralLogic(
      assigned,
      locale: localeName,
      other: '$assigned classées · $deferred à vérifier',
      one: '$assigned classée · $deferred à vérifier',
    );
    return '$_temp0';
  }

  @override
  String get runBannerCancel => 'Annuler';

  @override
  String runBannerPartial(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Catégorisation terminée. $count opérations n’ont pas pu être analysées.',
      one:
          'Catégorisation terminée. $count opération n’a pas pu être analysée.',
    );
    return '$_temp0';
  }

  @override
  String get runBannerPartialAction => 'Voir';

  @override
  String get runBannerFailed => 'La catégorisation n’a pas pu s’exécuter.';

  @override
  String get runBannerDismiss => 'Fermer';

  @override
  String get runStartFailed =>
      'Impossible de lancer la catégorisation pour le moment.';

  @override
  String get settingsAiTitle => 'IA locale';

  @override
  String get settingsAiToggleLabel => 'Catégorisation par IA';

  @override
  String get settingsAiPrivacy =>
      'Les libellés de vos opérations sont envoyés à un modèle qui s’exécute sur cet ordinateur. Rien ne quitte votre machine.';

  @override
  String get settingsAiBaseUrlLabel => 'Adresse du moteur';

  @override
  String get settingsAiBaseUrlHelp =>
      'Adresse locale uniquement : 127.0.0.1 ou localhost.';

  @override
  String get settingsAiBaseUrlRejected =>
      'Adresse refusée : le moteur doit s’exécuter sur cet ordinateur (127.0.0.1 ou localhost). Une adresse distante enverrait les descriptions de vos transactions hors de votre machine.';

  @override
  String get settingsAiModelLabel => 'Modèle';

  @override
  String get settingsAiModelUnavailable =>
      'Moteur injoignable : aucun modèle à proposer.';

  @override
  String get settingsAiModelChoose => 'Choisir un modèle';

  @override
  String get settingsAiThresholdHelp =>
      'En dessous, l’opération vous est proposée pour vérification au lieu d’être classée.';

  @override
  String get settingsAiStatusUnreachable =>
      'Aucun moteur détecté à cette adresse.';

  @override
  String get settingsAiLearnMore => 'En savoir plus';

  @override
  String get settingsAiTest => 'Tester';

  @override
  String get settingsAiTesting => 'Test en cours…';

  @override
  String get settingsAiLoadFailed =>
      'Impossible de charger vos paramètres pour le moment.';

  @override
  String get settingsAiRetry => 'Réessayer';

  @override
  String get settingsBackupTitle => 'Sauvegarde';

  @override
  String get settingsBackupExportLabel => 'Exporter toutes les données';

  @override
  String get settingsBackupExportCaption =>
      'Un fichier .bastide, non chiffré, avec tout votre historique. Conservez-le en lieu sûr.';

  @override
  String get settingsBackupExportPreparing => 'Préparation de l’archive…';

  @override
  String get settingsBackupExport => 'Exporter';

  @override
  String settingsBackupLast(String when) {
    return 'Dernière sauvegarde le $when';
  }

  @override
  String get settingsBackupNone => 'Aucune sauvegarde.';

  @override
  String settingsBackupDateTime(String date, String time) {
    return '$date à $time';
  }

  @override
  String get settingsBackupRestoreTitle => 'Restaurer une sauvegarde';

  @override
  String get settingsBackupRestoreSubtitle =>
      'Remplace toutes les données actuelles, après confirmation.';

  @override
  String get settingsBackupRestoreButton => 'Importer un fichier';

  @override
  String get settingsBackupErrorTooNew =>
      'Ce fichier provient d’une version plus récente de Bastide. Mettez l’application à jour pour le restaurer.';

  @override
  String get settingsBackupErrorInvalid =>
      'Ce fichier n’est pas une sauvegarde Bastide valide, ou il est endommagé.';

  @override
  String get settingsBackupErrorCurrency =>
      'Cette sauvegarde utilise une autre devise que votre compte.';

  @override
  String get settingsBackupErrorRunActive =>
      'Une catégorisation ou un import de pack de règles est en cours. Attendez la fin, puis réessayez.';

  @override
  String get settingsBackupErrorConflict =>
      'Cette sauvegarde appartient à un autre compte présent sur cet ordinateur.';

  @override
  String get settingsBackupErrorUnknown =>
      'La restauration a échoué. Vos données n’ont pas été modifiées.';

  @override
  String settingsBackupExported(
    int transactionCount,
    String transactions,
    int accountCount,
    String accounts,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      transactionCount,
      locale: localeName,
      other: '$transactions opérations',
      one: '$transactions opération',
    );
    String _temp1 = intl.Intl.pluralLogic(
      accountCount,
      locale: localeName,
      other: '$accounts comptes',
      one: '$accounts compte',
    );
    return 'Sauvegarde enregistrée · $_temp0, $_temp1.';
  }

  @override
  String get settingsBackupFileType => 'Sauvegarde Bastide';

  @override
  String get settingsBackupExportFailed => 'L’export a échoué. Réessayez.';

  @override
  String get settingsBackupConfirmTitle => 'Restaurer cette sauvegarde ?';

  @override
  String settingsBackupConfirmLead(String date) {
    return 'Les données exportées le $date remplacent toutes vos données actuelles.';
  }

  @override
  String get settingsBackupConfirmBackupColumn => 'Sauvegarde';

  @override
  String get settingsBackupConfirmCurrentColumn => 'Actuel';

  @override
  String get settingsBackupConfirmLastImport => 'Dernier import';

  @override
  String settingsBackupConfirmOlder(String date) {
    return 'Cette sauvegarde est antérieure à votre dernier import du $date.';
  }

  @override
  String get settingsBackupConfirmCurrentError =>
      'Impossible de lire vos données actuelles.';

  @override
  String get settingsBackupExportFirst => 'Exporter d’abord';

  @override
  String get settingsBackupSaved => 'Sauvegarde enregistrée';

  @override
  String get settingsBackupConfirmVersion => 'Version de l’application';

  @override
  String get settingsBackupConfirmAccounts => 'Comptes';

  @override
  String get settingsBackupConfirmTransactions => 'Transactions';

  @override
  String get settingsBackupConfirmCategories => 'Catégories';

  @override
  String get settingsBackupConfirmRules => 'Règles';

  @override
  String get settingsBackupConfirmSubscriptions => 'Abonnements';

  @override
  String get settingsBackupConfirmGoals => 'Objectifs';

  @override
  String get settingsBackupConfirmMortgages => 'Crédits';

  @override
  String get settingsBackupConfirmProperties => 'Biens';

  @override
  String get settingsBackupConfirmSimulations => 'Simulations';

  @override
  String get settingsBackupReplace => 'Remplacer mes données';

  @override
  String get settingsBackupRestored => 'Sauvegarde restaurée';

  @override
  String get navSubscriptions => 'Abonnements';

  @override
  String get subscriptionsDetect => 'Détecter';

  @override
  String subscriptionsDetectResult(int created) {
    String _temp0 = intl.Intl.pluralLogic(
      created,
      locale: localeName,
      other: '$created nouveaux paiements récurrents détectés',
      one: '1 nouveau paiement récurrent détecté',
      zero: 'Aucun nouveau paiement récurrent détecté',
    );
    return '$_temp0';
  }

  @override
  String subscriptionsDetectResultDetail(int updated) {
    String _temp0 = intl.Intl.pluralLogic(
      updated,
      locale: localeName,
      other: '$updated séries existantes mises à jour',
      one: '1 série existante mise à jour',
      zero: 'Aucune série existante mise à jour',
    );
    return '$_temp0';
  }

  @override
  String get subscriptionsDetectFailed => 'La détection n’a pas pu s’exécuter.';

  @override
  String get subscriptionsBurdenLabel => 'Charge mensuelle';

  @override
  String get subscriptionsBurdenCaption =>
      'Trimestriels et annuels ramenés au mois';

  @override
  String get subscriptionsActiveLabel => 'Actifs';

  @override
  String subscriptionsCadenceWeeklyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hebdomadaires',
      one: '1 hebdomadaire',
    );
    return '$_temp0';
  }

  @override
  String subscriptionsCadenceMonthlyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mensuels',
      one: '1 mensuel',
    );
    return '$_temp0';
  }

  @override
  String subscriptionsCadenceQuarterlyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count trimestriels',
      one: '1 trimestriel',
    );
    return '$_temp0';
  }

  @override
  String subscriptionsCadenceYearlyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count annuels',
      one: '1 annuel',
    );
    return '$_temp0';
  }

  @override
  String subscriptionsCadenceIrregularCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count irréguliers',
      one: '1 irrégulier',
    );
    return '$_temp0';
  }

  @override
  String get subscriptionsNextLabel => 'Prochain prélèvement';

  @override
  String subscriptionsNextValue(String label, String when) {
    return '$label, $when';
  }

  @override
  String subscriptionsNextCaption(String amount, String date) {
    return '$amount · $date';
  }

  @override
  String get subscriptionsNextToday => 'aujourd’hui';

  @override
  String get subscriptionsNextTomorrow => 'demain';

  @override
  String subscriptionsNextInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'dans $days jours',
      one: 'dans 1 jour',
    );
    return '$_temp0';
  }

  @override
  String get subscriptionsWatchLabel => 'À regarder';

  @override
  String subscriptionsWatchIncreases(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hausses',
      one: '1 hausse',
    );
    return '$_temp0';
  }

  @override
  String subscriptionsWatchMissed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count prélèvements manquants',
      one: '1 prélèvement manquant',
    );
    return '$_temp0';
  }

  @override
  String get subscriptionsColumnName => 'Abonnement';

  @override
  String get subscriptionsColumnCategory => 'Catégorie';

  @override
  String get subscriptionsColumnCadence => 'Cadence';

  @override
  String get subscriptionsColumnAmount => 'Montant';

  @override
  String get subscriptionsColumnNext => 'Prochain';

  @override
  String get subscriptionsColumnStatus => 'État';

  @override
  String get subscriptionsValueNone => '—';

  @override
  String get cadenceWeekly => 'Hebdomadaire';

  @override
  String get cadenceMonthly => 'Mensuel';

  @override
  String get cadenceQuarterly => 'Trimestriel';

  @override
  String get cadenceYearly => 'Annuel';

  @override
  String get cadenceIrregular => 'Irrégulier';

  @override
  String subscriptionSignalIncrease(String from, String to) {
    return 'Hausse : $from → $to';
  }

  @override
  String subscriptionSignalMissed(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Prélèvement manquant depuis $days jours',
      one: 'Prélèvement manquant depuis 1 jour',
    );
    return '$_temp0';
  }

  @override
  String subscriptionSignalCancelled(String date) {
    return 'Résilié, dernier prélèvement le $date';
  }

  @override
  String subscriptionNextExpected(String date) {
    return 'attendu le $date';
  }

  @override
  String get subscriptionActionsTooltip => 'Actions du paiement';

  @override
  String get subscriptionActionConfirm => 'Confirmer';

  @override
  String get subscriptionActionDismiss => 'Ignorer';

  @override
  String get subscriptionActionCancel => 'Marquer comme résilié';

  @override
  String get subscriptionActionEdit => 'Modifier';

  @override
  String get subscriptionActionArchive => 'Archiver';

  @override
  String get subscriptionActionUnarchive => 'Désarchiver';

  @override
  String get subscriptionArchiveFailed =>
      'L’archivage de ce paiement n’a pas pu être modifié.';

  @override
  String subscriptionsShowArchived(int count) {
    return 'Afficher les paiements archivés ($count)';
  }

  @override
  String subscriptionsHideArchived(int count) {
    return 'Masquer les paiements archivés ($count)';
  }

  @override
  String get subscriptionsArchivedSection => 'Archivés';

  @override
  String get subscriptionErrorInvalidTransition =>
      'Ce changement de statut n’est pas possible pour ce paiement.';

  @override
  String get subscriptionErrorExists =>
      'Ce compte suit déjà un paiement récurrent sous ce nom.';

  @override
  String get subscriptionErrorNotFound =>
      'Ce paiement récurrent n’existe plus.';

  @override
  String get subscriptionErrorAccountNotFound => 'Ce compte n’existe plus.';

  @override
  String get subscriptionErrorCategoryInvalid =>
      'Cette catégorie n’est plus disponible.';

  @override
  String get subscriptionErrorValidation =>
      'Vérifiez les informations saisies.';

  @override
  String get subscriptionErrorGeneric => 'Une erreur est survenue. Réessayez.';

  @override
  String get subscriptionErrorMergeInvalid =>
      'Ces deux abonnements ne peuvent pas être fusionnés.';

  @override
  String subscriptionsMergeSuggestion(String source, String target) {
    return '« $source » et « $target » semblent être le même abonnement, renommé par la banque.';
  }

  @override
  String get subscriptionsMergeAction => 'Fusionner';

  @override
  String get subscriptionsMergeKeepApart => 'Ce sont deux abonnements';

  @override
  String get subscriptionsMergeDone => 'Abonnements fusionnés';

  @override
  String subscriptionsMergeDoneDetail(String target) {
    return 'Les prochains prélèvements des deux libellés iront dans « $target ».';
  }

  @override
  String subscriptionsMergeSuggestionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count suggestions de fusion',
      one: '1 suggestion de fusion',
    );
    return '$_temp0';
  }

  @override
  String get subscriptionsMergeSuggestionsHide => 'Masquer les suggestions';

  @override
  String get subscriptionsMergeSuggestionsShow => 'Afficher les suggestions';

  @override
  String get subscriptionsLoadFailed =>
      'Les abonnements n’ont pas pu être chargés. Rien n’a été modifié.';

  @override
  String get subscriptionsRetry => 'Réessayer';

  @override
  String get subscriptionsEmptyTitle => 'Aucun paiement récurrent détecté';

  @override
  String get subscriptionsEmptyBody =>
      'Bastide repère un paiement récurrent lorsqu’un prélèvement s’est répété trois fois. Importer davantage d’historique accélère la détection.';

  @override
  String subscriptionDetailDetectedSince(String account, String month) {
    return '$account · détecté depuis $month';
  }

  @override
  String subscriptionDetailTrackedSince(String account, String month) {
    return '$account · suivi depuis $month';
  }

  @override
  String get subscriptionDetailCadence => 'Cadence';

  @override
  String get subscriptionDetailExpectedAmount => 'Montant attendu';

  @override
  String get subscriptionDetailNextCharge => 'Prochain prélèvement';

  @override
  String subscriptionDetailIncrease(
    String from,
    String to,
    String date,
    String annual,
  ) {
    return 'Hausse : $from → $to le $date, soit $annual par an.';
  }

  @override
  String get subscriptionDetailHistoryTitle => 'Historique des prélèvements';

  @override
  String subscriptionDetailHistorySubtitle(String account) {
    return '$account';
  }

  @override
  String subscriptionDetailChange(String from, String to) {
    return '$from → $to';
  }

  @override
  String get subscriptionDetailOperationsTitle => 'Opérations';

  @override
  String get subscriptionDetailFootnote =>
      'La série est déduite de ces prélèvements. Vérifiez-les avant de confirmer un changement.';

  @override
  String get subscriptionDetailLoadFailed =>
      'Ce paiement récurrent n’a pas pu être chargé. Rien n’a été modifié.';

  @override
  String get subscriptionDetailChooseCategory =>
      'Non catégorisé, choisir une catégorie';

  @override
  String get subscriptionFormEditTitle => 'Modifier le paiement récurrent';

  @override
  String get subscriptionFormNameLabel => 'Nom';

  @override
  String get subscriptionFormNameRequired => 'Donnez un nom à ce paiement.';

  @override
  String get subscriptionFormAccountLabel => 'Compte';

  @override
  String get subscriptionFormAmountLabel => 'Montant';

  @override
  String get subscriptionFormAmountInvalid =>
      'Saisissez un montant supérieur à zéro.';

  @override
  String get subscriptionFormCadenceLabel => 'Cadence';

  @override
  String get subscriptionFormPinned => 'Fixé par vous';

  @override
  String get subscriptionFormUseDetected => 'Revenir à la valeur détectée';

  @override
  String get subscriptionFormCategoryLabel => 'Catégorie';

  @override
  String get subscriptionFormCategoryNone => 'Aucune';

  @override
  String get subscriptionFormSave => 'Enregistrer';

  @override
  String get navGoals => 'Objectifs';

  @override
  String get goalsAdd => 'Nouvel objectif';

  @override
  String goalsSummaryReserved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count objectifs',
      one: '1 objectif',
    );
    return 'Réservé sur $_temp0';
  }

  @override
  String get goalsSummarySavings => 'Épargne disponible';

  @override
  String get goalsNoValue => '—';

  @override
  String get goalsColumnGoal => 'Objectif';

  @override
  String get goalsColumnDeadline => 'Échéance';

  @override
  String get goalsColumnProgress => 'Avancement';

  @override
  String get goalsColumnReserved => 'Réservé';

  @override
  String goalsTargetSuffix(String target) {
    return '/ $target';
  }

  @override
  String get goalNoDeadline => 'Sans échéance';

  @override
  String goalReachedIn(String month) {
    return 'Atteint en $month';
  }

  @override
  String goalsArchivedLink(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count objectifs archivés',
      one: '1 objectif archivé',
    );
    return '$_temp0';
  }

  @override
  String get goalsNote =>
      'Un objectif réserve une somme sur le papier. Vos comptes ne sont pas modifiés. Les images restent sur cet ordinateur.';

  @override
  String goalOfTarget(String target) {
    return 'sur $target';
  }

  @override
  String goalDeadlineRemaining(String deadline, String remaining) {
    return '$deadline · reste $remaining';
  }

  @override
  String get goalArchive => 'Archiver';

  @override
  String get goalUnarchive => 'Désarchiver';

  @override
  String get goalEdit => 'Modifier';

  @override
  String get goalDelete => 'Supprimer';

  @override
  String get goalAllocationsTitle => 'Allocations';

  @override
  String get goalAllocate => 'Allouer';

  @override
  String get goalAllocationsEmpty => 'Aucune allocation.';

  @override
  String get goalAllocationsFailed =>
      'Impossible de charger les allocations. Rien n’a été modifié.';

  @override
  String get goalAllocationDelete => 'Supprimer l’allocation';

  @override
  String goalAllocationDeleteTitle(String date) {
    return 'Supprimer l’allocation du $date ?';
  }

  @override
  String goalAllocationDeleteDate(int day, String month, String year) {
    String _temp0 = intl.Intl.pluralLogic(
      day,
      locale: localeName,
      other: '$day',
      one: '1er',
    );
    return '$_temp0 $month $year';
  }

  @override
  String goalAllocationDeleteLeadDown(String goal, String amount) {
    return 'Le montant mis de côté pour « $goal » baisse de $amount. Vos comptes ne sont pas modifiés.';
  }

  @override
  String goalAllocationDeleteLeadUp(String goal, String amount) {
    return 'Le montant mis de côté pour « $goal » remonte de $amount. Vos comptes ne sont pas modifiés.';
  }

  @override
  String get goalAllocationDeleteSubmit => 'Supprimer';

  @override
  String get goalImageChange => 'Changer';

  @override
  String get goalImageReplace => 'Choisir une autre image';

  @override
  String get goalImageRemove => 'Retirer l’image';

  @override
  String get goalImageAdd => 'Ajouter une image';

  @override
  String get goalImageCropTitle => 'Recadrer l’image';

  @override
  String get goalImageCropLead =>
      'Faites glisser l’image pour cadrer la bannière.';

  @override
  String get goalImageCropSave => 'Utiliser cette image';

  @override
  String goalImageTooLarge(int megabytes) {
    return 'Cette image est trop lourde : choisissez un fichier de moins de $megabytes Mo.';
  }

  @override
  String get goalImageInvalid =>
      'Ce fichier n’est pas une image PNG, JPEG ou WebP.';

  @override
  String get goalImageError =>
      'L’image n’a pas pu être enregistrée. Réessayez.';

  @override
  String goalImageAlt(String name) {
    return 'Image de l’objectif $name';
  }

  @override
  String get goalFormImageLabel => 'Image (facultative)';

  @override
  String get goalFormImagePick => 'Choisir une image';

  @override
  String get goalFormImageRemove => 'Retirer';

  @override
  String goalsOverAllocated(String delta) {
    return 'Vous avez réservé $delta de plus que le total de vos comptes d’épargne.';
  }

  @override
  String get goalsDismissBanner => 'Masquer cet avertissement';

  @override
  String get goalsEmptyTitle => 'Aucun objectif';

  @override
  String get goalsEmptyBody =>
      'Un objectif réserve une somme sur le papier. Vos comptes ne sont pas modifiés.';

  @override
  String get goalsLoadFailed =>
      'Impossible de charger vos objectifs. Rien n’a été modifié.';

  @override
  String get goalsRetry => 'Réessayer';

  @override
  String get goalFormCreateTitle => 'Nouvel objectif';

  @override
  String get goalFormEditTitle => 'Modifier l’objectif';

  @override
  String get goalFormNameLabel => 'Nom';

  @override
  String get goalFormNameRequired => 'Donnez un nom à cet objectif.';

  @override
  String get goalFormTargetLabel => 'Montant cible';

  @override
  String get goalFormTargetInvalid => 'Saisissez un montant supérieur à zéro.';

  @override
  String get goalFormDateLabel => 'Échéance (facultative)';

  @override
  String get goalFormDateHint => 'MM/AAAA';

  @override
  String get goalFormDatePick => 'Choisir un mois';

  @override
  String get goalFormDateInvalid => 'Saisissez un mois au format MM/AAAA.';

  @override
  String get goalFormCancel => 'Annuler';

  @override
  String get goalFormSave => 'Enregistrer';

  @override
  String goalDeleteTitle(String name) {
    return 'Supprimer l’objectif « $name » ?';
  }

  @override
  String get goalDeleteLead =>
      'Ses allocations et son image seront supprimées. Pour garder son historique, archivez-le plutôt. Vos comptes ne sont pas modifiés.';

  @override
  String get goalDeleteSubmit => 'Supprimer';

  @override
  String get allocationModalTitle => 'Nouvelle allocation';

  @override
  String get allocationAmountLabel => 'Montant';

  @override
  String get allocationAmountHelp => 'Un montant négatif retire de l’objectif.';

  @override
  String get allocationAmountInvalid =>
      'Saisissez un montant différent de zéro.';

  @override
  String get allocationDateLabel => 'Date';

  @override
  String get allocationNoteLabel => 'Note (facultative)';

  @override
  String get allocationNoteHint => 'Ex. Virement mensuel';

  @override
  String get allocationSubmit => 'Ajouter';

  @override
  String get goalErrorNotFound => 'Cet objectif n’existe plus.';

  @override
  String get goalErrorAllocationNotFound => 'Cette allocation n’existe plus.';

  @override
  String get goalErrorAllocationOverdrawn =>
      'Cette opération ferait passer l’objectif sous zéro : il ne peut pas contenir moins que rien.';

  @override
  String get goalErrorValidation => 'Vérifiez les informations saisies.';

  @override
  String get goalErrorGeneric => 'Une erreur est survenue. Réessayez.';

  @override
  String get dashboardGoalsTitle => 'Objectifs';

  @override
  String get dashboardGoalsViewAll => 'Tous les objectifs';

  @override
  String dashboardGoalsTarget(String target) {
    return '/ $target';
  }

  @override
  String dashboardUpcomingTitle(String date) {
    return 'À venir d’ici le $date';
  }

  @override
  String dashboardUpcomingPriceRise(String date, String amount) {
    return '$date · hausse de $amount';
  }

  @override
  String dashboardUpcomingExpected(String date) {
    return 'Attendu le $date';
  }

  @override
  String get dashboardUpcomingViewAll => 'Tous les abonnements';

  @override
  String get allocationDatePick => 'Choisir une date';

  @override
  String get settingsResetTitle => 'Réinitialisation';

  @override
  String get settingsResetSubtitle =>
      'Supprime opérations, comptes, règles, catégories personnalisées, objectifs, abonnements, crédits, biens, placements et simulations de ce profil. Les sauvegardes exportées ne sont pas touchées.';

  @override
  String get settingsResetButton => 'Réinitialiser…';

  @override
  String get settingsResetConfirmTitle => 'Réinitialiser la base de données ?';

  @override
  String settingsResetConfirmLead(String name) {
    return 'Tout le contenu du profil $name sera supprimé définitivement :';
  }

  @override
  String get settingsResetConfirmCategories => 'Catégories personnalisées';

  @override
  String get settingsResetConfirmNote =>
      'Les catégories fournies, vos préférences et le réglage IA sont conservés.';

  @override
  String get settingsResetConfirmCountsError =>
      'Impossible de lire ce que contient ce profil.';

  @override
  String get settingsResetConfirmWord => 'supprimer';

  @override
  String settingsResetConfirmLabel(String word) {
    return 'Saisissez « $word » pour confirmer';
  }

  @override
  String get settingsResetConfirmHelper =>
      'Majuscules ou minuscules, peu importe.';

  @override
  String get settingsResetConfirmSubmit => 'Tout supprimer';

  @override
  String get settingsResetDone => 'Base de données réinitialisée.';

  @override
  String get settingsResetErrorUnknown =>
      'La réinitialisation a échoué. Vos données n’ont pas été modifiées.';

  @override
  String get navSectionWealth => 'Patrimoine';

  @override
  String get navMortgages => 'Crédits';

  @override
  String get navPlacements => 'Placements';

  @override
  String get navSimulator => 'Simulateur';

  @override
  String get navNetworth => 'Synthèse';

  @override
  String get placementsEmptyTitle => 'Aucun placement';

  @override
  String get placementsEmptyMessage =>
      'Suivez un PEA, une assurance vie ou un autre placement à partir des valeurs de vos relevés.';

  @override
  String get mortgagesAdd => 'Nouveau crédit';

  @override
  String get mortgagesLoadFailed => 'Impossible de charger vos crédits.';

  @override
  String get mortgagesRetry => 'Réessayer';

  @override
  String get mortgagesEmptyTitle => 'Aucun crédit enregistré';

  @override
  String get mortgagesEmptyBody =>
      'Ajoutez un emprunt pour suivre son coût, son échéancier et votre taux d’endettement.';

  @override
  String get mortgagesChargeLabel => 'Charge mensuelle';

  @override
  String mortgagesChargeCaption(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count échéances le $date',
      one: '1 échéance le $date',
    );
    return '$_temp0, assurance comprise';
  }

  @override
  String get mortgagesChargeCaptionNoNext => 'Assurance comprise';

  @override
  String get mortgagesOutstandingLabel => 'Capital restant dû';

  @override
  String mortgagesOutstandingCaption(String principal, String percent) {
    return 'sur $principal · $percent remboursés';
  }

  @override
  String get mortgagesRatioLabel => 'Taux d’endettement';

  @override
  String mortgagesRatioReference(String percent) {
    return 'repère HCSF $percent';
  }

  @override
  String get mortgagesRatioOverLimit => 'Au-dessus du repère';

  @override
  String mortgagesRatioCaptionDeclared(String charge, String income) {
    return '$charge sur un revenu déclaré de $income.';
  }

  @override
  String mortgagesRatioCaptionLedger(String charge, String income) {
    return '$charge sur un revenu médian constaté de $income (12 mois). Un revenu déclaré remplace cette lecture.';
  }

  @override
  String get mortgagesRatioUnknown =>
      'Aucun revenu connu. Sans revenu, il n’y a pas de taux à calculer.';

  @override
  String get mortgagesRatioDeclareLink => 'Déclarer un revenu';

  @override
  String get mortgagesRatioCaveat =>
      'Lecture indicative, qui n’engage aucun prêteur.';

  @override
  String get mortgageKindMortgage => 'Crédit immobilier';

  @override
  String get mortgageKindWorks => 'Prêt travaux';

  @override
  String get mortgageKindConsumer => 'Crédit à la consommation';

  @override
  String get mortgageKindAuto => 'Crédit auto';

  @override
  String get mortgageRepaymentConstant => 'Échéance constante';

  @override
  String get mortgageRepaymentInterestOnly => 'In fine';

  @override
  String get mortgageRateLabel => 'Taux nominal';

  @override
  String get mortgageNextLabel => 'Prochaine échéance';

  @override
  String get mortgagesChartTitle =>
      'Capital restant dû jusqu’au dernier remboursement';

  @override
  String mortgagesChartToday(String month, String amount) {
    return '$month · $amount';
  }

  @override
  String mortgagesChartLoanEnd(String kind) {
    return 'fin du $kind';
  }

  @override
  String get mortgageDetailLoadFailed => 'Impossible de charger ce crédit.';

  @override
  String get mortgageDetailInstalmentLabel => 'Échéance totale';

  @override
  String mortgageDetailInstalmentCaption(String payment, String insurance) {
    return '$payment + $insurance d’assurance';
  }

  @override
  String get mortgageDetailInstalmentNoInsurance => 'sans assurance';

  @override
  String mortgageDetailOutstandingCaption(String percent, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count échéances',
      one: '1 échéance',
    );
    return '$percent remboursé · $_temp0';
  }

  @override
  String get mortgageDetailEdit => 'Modifier';

  @override
  String get mortgageCostRateCaption => 'fixe sur toute la durée';

  @override
  String get mortgageCostTaegLabel => 'TAEG indicatif';

  @override
  String get mortgageCostTaegCaption => 'taux, assurance et frais';

  @override
  String get mortgageCostInterestLabel => 'Intérêts totaux';

  @override
  String mortgageCostInterestCaption(String amount) {
    return 'dont $amount encore à verser';
  }

  @override
  String get mortgageCostTotalLabel => 'Coût total du crédit';

  @override
  String mortgageCostTotalCaption(String insurance, String fees) {
    return 'intérêts + assurance $insurance + frais $fees';
  }

  @override
  String get mortgageFormCreateTitle => 'Nouveau crédit';

  @override
  String get mortgageFormEditTitle => 'Modifier le crédit';

  @override
  String get mortgageFormLabel => 'Libellé';

  @override
  String get mortgageFormLabelRequired => 'Donnez un nom à ce crédit.';

  @override
  String get mortgageFormLender => 'Prêteur';

  @override
  String get mortgageFormLenderRequired => 'Indiquez le prêteur.';

  @override
  String get mortgageFormKind => 'Type';

  @override
  String get mortgageFormRepayment => 'Remboursement';

  @override
  String get mortgageFormPrincipal => 'Capital emprunté';

  @override
  String get mortgageFormAmountInvalid =>
      'Saisissez un montant supérieur à zéro.';

  @override
  String get mortgageFormRate => 'Taux nominal';

  @override
  String get mortgageFormRateInvalid => 'Saisissez un taux, par exemple 3,45.';

  @override
  String get mortgageFormFirstPayment => '1re échéance';

  @override
  String get dateFieldInvalid => 'Saisissez une date valide.';

  @override
  String get dateFieldFuture => 'Saisissez une date passée ou celle du jour.';

  @override
  String get mortgageFormCalendar => 'Choisir une date';

  @override
  String get mortgageFormInsurance => 'Assurance par mois';

  @override
  String get mortgageFormAmountOptionalInvalid =>
      'Saisissez un montant valide ou laissez vide.';

  @override
  String get mortgageFormFees => 'Frais de dossier';

  @override
  String get mortgageFormProperty => 'Bien financé (facultatif)';

  @override
  String get mortgageFormPropertyNone => 'Aucun';

  @override
  String get mortgageFormInstalmentEmpty =>
      'Renseignez le capital et le taux pour voir l’échéance.';

  @override
  String get mortgageFormInterestOnly =>
      'La mensualité d’un prêt in fine s’affiche une fois le crédit enregistré.';

  @override
  String get mortgageFormChartEmpty =>
      'Renseignez le capital et le taux : la répartition par année s’affiche ici.';

  @override
  String get mortgageFormChartInterestOnly =>
      'La répartition par année d’un prêt in fine se lit dans son tableau d’amortissement, une fois le crédit enregistré.';

  @override
  String get mortgageFormCancel => 'Annuler';

  @override
  String get mortgageFormSave => 'Enregistrer';

  @override
  String get mortgageFormDelete => 'Supprimer';

  @override
  String mortgageDeleteTitle(String label) {
    return 'Supprimer le crédit « $label » ?';
  }

  @override
  String get mortgageDeleteBody =>
      'Il ne sera plus déduit de votre patrimoine dans la Synthèse, et son tableau d’amortissement disparaît. Vos comptes ne sont pas modifiés.';

  @override
  String get mortgageDeleteConfirm => 'Supprimer';

  @override
  String get mortgageErrorNonAmortizing =>
      'Ce crédit ne se rembourse pas : l’échéance ne couvre pas les intérêts du premier mois. Modifiez le taux, le capital ou la durée.';

  @override
  String get mortgageErrorFeesExceed =>
      'Les frais de dossier doivent rester inférieurs au capital emprunté.';

  @override
  String get mortgageErrorPropertyInvalid => 'Ce bien n’existe plus.';

  @override
  String get mortgageErrorNotFound => 'Ce crédit n’existe plus.';

  @override
  String get mortgageErrorValidation => 'Certaines valeurs sont invalides.';

  @override
  String get mortgageErrorGeneric => 'Une erreur est survenue. Réessayez.';

  @override
  String get mortgageScheduleTitle => 'Tableau d’amortissement';

  @override
  String mortgageScheduleSubtitle(int position, int total, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count échéances',
      one: '1 échéance',
    );
    return 'Année $position sur $total · $_temp0 · l’assurance est comptée à part';
  }

  @override
  String mortgageScheduleSubtitleLoading(int position, int total) {
    return 'Année $position sur $total';
  }

  @override
  String get mortgageScheduleDue => 'Échéance';

  @override
  String get mortgageScheduleInterest => 'Intérêts';

  @override
  String get mortgageSchedulePrincipal => 'Capital';

  @override
  String get mortgageScheduleInsurance => 'Assurance';

  @override
  String get mortgageScheduleTotalPaid => 'Total versé';

  @override
  String get mortgageScheduleOutstanding => 'Capital restant dû';

  @override
  String mortgageScheduleFootTotal(String year) {
    return 'Total $year';
  }

  @override
  String mortgageScheduleFootOutstanding(String date, String amount) {
    return 'au $date : $amount';
  }

  @override
  String get mortgageScheduleLoadFailed =>
      'Impossible de charger le tableau d’amortissement.';

  @override
  String get mortgagesTableLoan => 'Crédit';

  @override
  String get mortgagesTableLender => 'Prêteur';

  @override
  String get mortgagesTableRate => 'Taux';

  @override
  String get mortgagesTableInsurance => 'Assurance';

  @override
  String get mortgagesTableRepaid => 'Remboursé';

  @override
  String get mortgagesTableEnd => 'Fin';

  @override
  String get mortgagesTableInstalment => 'Échéance';

  @override
  String mortgagesTableLenderTerm(String lender, int months) {
    return '$lender · $months mois';
  }

  @override
  String mortgagesTableRepaidCaption(String percent, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count échéances restantes',
      one: '1 échéance restante',
      zero: 'aucune échéance restante',
    );
    return '$percent · $_temp0';
  }

  @override
  String mortgageDetailFacts(
    String kind,
    String lender,
    String principal,
    int months,
  ) {
    return '$kind · $lender · $principal sur $months mois';
  }

  @override
  String mortgageDetailFirstPayment(String date) {
    return '1re échéance le $date';
  }

  @override
  String mortgageDetailFirstPaymentFees(String date, String fees) {
    return '1re échéance le $date · frais de dossier $fees';
  }

  @override
  String get mortgageScheduleYearSelect => 'Année';

  @override
  String get simulatorLoadFailed => 'Impossible de charger le simulateur.';

  @override
  String get simulatorRetry => 'Réessayer';

  @override
  String get simulatorNoValue => '—';

  @override
  String get simulatorFormTitle => 'Nouveau crédit';

  @override
  String get simulatorPrice => 'Prix du bien';

  @override
  String get simulatorDownPayment => 'Apport';

  @override
  String get simulatorFees => 'Frais';

  @override
  String get simulatorPrincipal => 'Montant emprunté';

  @override
  String get simulatorPrincipalDerivedHelper =>
      'calculé : prix − apport + frais';

  @override
  String get simulatorRate => 'Taux nominal';

  @override
  String get simulatorRateInvalid => 'Saisissez un taux, par exemple 3,25.';

  @override
  String get simulatorInsurance => 'Assurance par mois';

  @override
  String get simulatorTerm => 'Durée';

  @override
  String simulatorTermValue(int months, num years) {
    final intl.NumberFormat yearsNumberFormat = intl.NumberFormat.compact(
      locale: localeName,
    );
    final String yearsString = yearsNumberFormat.format(years);

    String _temp0 = intl.Intl.pluralLogic(
      years,
      locale: localeName,
      other: '$yearsString ans',
      one: '1 an',
    );
    return '$_temp0 · $months mois';
  }

  @override
  String simulatorYears(num years) {
    final intl.NumberFormat yearsNumberFormat = intl.NumberFormat.compact(
      locale: localeName,
    );
    final String yearsString = yearsNumberFormat.format(years);

    String _temp0 = intl.Intl.pluralLogic(
      years,
      locale: localeName,
      other: '$yearsString ans',
      one: '1 an',
    );
    return '$_temp0';
  }

  @override
  String simulatorMonths(int months) {
    return '$months mois';
  }

  @override
  String get simulatorIncludeExisting => 'Inclure mes crédits actuels';

  @override
  String simulatorIncludeExistingAdds(String amount) {
    return 'Ajoute $amount par mois à la lecture';
  }

  @override
  String get simulatorIncludeExistingNone => 'Aucun crédit en cours à ajouter';

  @override
  String get simulatorInstalmentLabel => 'Échéance mensuelle';

  @override
  String simulatorInstalmentCaption(
    String payment,
    String insurance,
    int count,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count échéances',
      one: '1 échéance',
    );
    return '$payment de mensualité + $insurance d’assurance · $_temp0';
  }

  @override
  String get simulatorInstalmentEmpty =>
      'Renseignez un prix et un taux pour voir l’échéance.';

  @override
  String get simulatorCostLabel => 'Coût total';

  @override
  String simulatorCostCaption(String interest, String insurance, String fees) {
    return 'intérêts $interest · assurance $insurance · frais $fees';
  }

  @override
  String get simulatorTaegLabel => 'TAEG indicatif';

  @override
  String get simulatorTaegCaption => 'taux, assurance et frais';

  @override
  String get simulatorHcsfTitle => 'Lecture HCSF';

  @override
  String get simulatorHcsfOver => 'Au-dessus du repère';

  @override
  String get simulatorHcsfCaveat =>
      'Lecture indicative, qui n’engage aucun prêteur.';

  @override
  String simulatorReference(String value) {
    return 'repère $value';
  }

  @override
  String get simulatorRatioLabel => 'Taux d’endettement';

  @override
  String simulatorRatioCaption(
    String instalment,
    String source,
    String income,
  ) {
    String _temp0 = intl.Intl.selectLogic(source, {
      'declared': 'déclaré',
      'other': 'médian constaté',
    });
    return '$instalment sur un revenu $_temp0 de $income';
  }

  @override
  String simulatorRatioCaptionWithExisting(
    String total,
    String instalment,
    String existing,
    String source,
    String income,
  ) {
    String _temp0 = intl.Intl.selectLogic(source, {
      'declared': 'déclaré',
      'other': 'médian constaté',
    });
    return '$total ($instalment + crédits actuels $existing) sur un revenu $_temp0 de $income';
  }

  @override
  String get simulatorRatioEmpty =>
      'Renseignez un prix et un taux pour lire le taux d’endettement.';

  @override
  String get simulatorRatioUnknown =>
      'Aucun revenu connu. Sans revenu, ni taux ni capacité ne peuvent être lus.';

  @override
  String get simulatorDeclareIncome => 'Déclarer un revenu';

  @override
  String get simulatorTermAtReference => 'Au repère, pas au-delà';

  @override
  String get simulatorTermUnderReference => 'Sous le repère';

  @override
  String get simulatorTermOverReference => 'Au-delà du repère';

  @override
  String get simulatorCapacityLabel => 'Capacité d’emprunt au repère';

  @override
  String simulatorCapacityCaption(String available, String limit) {
    return '$available d’échéance disponibles sous $limit, à ces conditions';
  }

  @override
  String simulatorCapacityCaptionExisting(String available, String limit) {
    return 'Vos crédits actuels laissent $available d’échéance sous $limit. C’est ce qui limite la capacité, pas le bien visé.';
  }

  @override
  String get simulatorCapacityEmpty =>
      'Renseignez un prix et un taux pour lire la capacité d’emprunt.';

  @override
  String get simulatorChartTitle => 'Projection annuelle';

  @override
  String get simulatorChartCapital => 'Capital';

  @override
  String get simulatorChartInterest => 'Intérêts';

  @override
  String simulatorChartTooltipCapital(String amount) {
    return 'Capital : $amount';
  }

  @override
  String simulatorChartTooltipInterest(String amount) {
    return 'Intérêts : $amount';
  }

  @override
  String get simulatorChartEmpty =>
      'Renseignez un prix et un taux : la répartition par année s’affiche ici.';

  @override
  String get simulatorComputeFailed =>
      'Le calcul n’a pas abouti. Réessayez dans un instant.';

  @override
  String get simulatorErrorNonAmortizing =>
      'À ce taux, l’échéance ne rembourse pas le capital : baissez le taux ou allongez la durée.';

  @override
  String get simulatorErrorFeesExceed =>
      'Les frais doivent rester inférieurs au montant emprunté.';

  @override
  String get simulatorErrorValidation =>
      'Certaines valeurs ne sont pas acceptées.';

  @override
  String get simulatorErrorGeneric => 'Une erreur est survenue. Réessayez.';

  @override
  String get simulatorCancel => 'Annuler';

  @override
  String get simulatorSaveScenario => 'Enregistrer le scénario';

  @override
  String get simulatorSaveName => 'Nom';

  @override
  String simulatorSaveNamePrefill(String price) {
    return ', $price';
  }

  @override
  String get simulatorSaveNameRequired => 'Donnez un nom au scénario.';

  @override
  String get simulatorSaveSubmit => 'Enregistrer';

  @override
  String simulatorPriceThousands(String amount) {
    return '$amount k€';
  }

  @override
  String get simulatorErrorLimitReached =>
      'Vous avez atteint le nombre maximal de scénarios enregistrés. Supprimez-en un pour en ajouter un autre.';

  @override
  String get simulatorErrorNotFound => 'Ce scénario n’existe plus.';

  @override
  String get simulatorScenariosTitle => 'Scénarios enregistrés';

  @override
  String simulatorCompareButton(int count, int max) {
    return 'Comparer ($count/$max)';
  }

  @override
  String simulatorCompareCapNamed(String name) {
    return 'Trois scénarios au plus. Décochez-en un pour ajouter $name.';
  }

  @override
  String get simulatorCompareCap =>
      'Trois scénarios au plus. Décochez-en un pour en ajouter un autre.';

  @override
  String get simulatorLiveName => 'Simulation en cours';

  @override
  String get simulatorLiveMarker => 'en cours';

  @override
  String simulatorScenarioSub(String rate, String term) {
    return '$rate · $term';
  }

  @override
  String simulatorScenarioSubLive(String rate, String term) {
    return 'en cours · $rate · $term';
  }

  @override
  String get simulatorScenarioActions => 'Actions du scénario';

  @override
  String get simulatorScenarioOpen => 'Ouvrir';

  @override
  String get simulatorScenarioRename => 'Renommer';

  @override
  String get simulatorRenameTitle => 'Renommer le scénario';

  @override
  String get simulatorScenarioDelete => 'Supprimer';

  @override
  String simulatorScenarioSelect(String name) {
    return 'Sélectionner $name pour la comparaison';
  }

  @override
  String get simulatorScenariosEmpty => 'Aucun scénario enregistré.';

  @override
  String simulatorCompareTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Comparaison de $count scénarios',
      one: 'Comparaison d’un scénario',
    );
    return '$_temp0';
  }

  @override
  String get simulatorCompareClose => 'Fermer la comparaison';

  @override
  String get simulatorCompareFailed => 'Impossible de calculer la comparaison.';

  @override
  String get simulatorCompareTotalInterest => 'Intérêts totaux';

  @override
  String get simulatorCompareTotalInsurance => 'Assurance totale';

  @override
  String get simulatorCompareCostShare => 'Coût / prix';

  @override
  String get simulatorCompareTaeg => 'TAEG indicatif';

  @override
  String get simulatorCompareWithExisting => 'Avec crédits actuels';

  @override
  String simulatorCompareFoot(String source, String income, String limit) {
    String _temp0 = intl.Intl.selectLogic(source, {
      'declared': 'déclaré',
      'other': 'médian constaté',
    });
    return 'Taux d’endettement sur un revenu $_temp0 de $income · repère HCSF $limit. Lecture indicative, qui n’engage aucun prêteur.';
  }

  @override
  String simulatorCompareFootUnknown(String limit) {
    return 'Aucun revenu connu, donc aucun taux d’endettement · repère HCSF $limit. Lecture indicative, qui n’engage aucun prêteur.';
  }

  @override
  String get propertyKindPrimaryResidence => 'Résidence principale';

  @override
  String get propertyKindRental => 'Locatif';

  @override
  String get propertyKindSecondary => 'Résidence secondaire';

  @override
  String get propertyKindOther => 'Autre bien';

  @override
  String get propertyFormCreateTitle => 'Nouveau bien';

  @override
  String get propertyFormEditTitle => 'Modifier le bien';

  @override
  String get propertyFormLabel => 'Libellé';

  @override
  String get propertyFormLabelRequired => 'Donnez un nom à ce bien.';

  @override
  String get propertyFormAddress => 'Adresse (facultative)';

  @override
  String get propertyFormKind => 'Nature';

  @override
  String get propertyFormValue => 'Valeur déclarée';

  @override
  String get propertyFormValuedOn => 'Date d’estimation';

  @override
  String get propertyFormOwnership => 'Quote-part détenue';

  @override
  String propertyFormOwnershipShare(String amount) {
    return 'part : $amount';
  }

  @override
  String get propertyFormOwnershipInvalid =>
      'Indiquez une quote-part entre 0,01 et 100 %.';

  @override
  String get propertyFormAcquisitionPrice => 'Prix d’acquisition';

  @override
  String get propertyFormAcquiredOn => 'Date d’acquisition';

  @override
  String get propertyFormAmountInvalid =>
      'Saisissez un montant supérieur à zéro.';

  @override
  String get propertyFormAmountOptionalInvalid =>
      'Montant illisible. Laissez vide s’il est inconnu.';

  @override
  String get propertyFormCalendar => 'Choisir une date';

  @override
  String get propertyFormSave => 'Enregistrer';

  @override
  String get propertyRevalueTitle => 'Nouvelle estimation';

  @override
  String propertyRevalueSubtitle(String label, String value, String date) {
    return '$label : $value estimés le $date. La nouvelle estimation remplace celle-ci.';
  }

  @override
  String get propertyErrorValuationInFuture =>
      'Une date d’estimation ne peut pas être dans le futur.';

  @override
  String get propertyErrorNotFound => 'Ce bien n’existe plus.';

  @override
  String get propertyErrorValidation =>
      'Certaines valeurs ont été refusées. Vérifiez le formulaire.';

  @override
  String get propertyErrorGeneric =>
      'Impossible d’enregistrer le bien. Réessayez.';

  @override
  String get propertyMenuTooltip => 'Actions';

  @override
  String get propertyMenuEdit => 'Modifier';

  @override
  String get propertyMenuRevalue => 'Nouvelle estimation';

  @override
  String get propertyMenuArchive => 'Archiver';

  @override
  String get propertyMenuUnarchive => 'Désarchiver';

  @override
  String get propertiesDismiss => 'Fermer';

  @override
  String get networthAddProperty => 'Nouveau bien';

  @override
  String get networthNetWorthLabel => 'Patrimoine net';

  @override
  String get networthEquationMinus => '−';

  @override
  String get networthEquationEquals => '=';

  @override
  String networthAssetsPartAccounts(String amount) {
    return 'Comptes $amount';
  }

  @override
  String networthAssetsPartProperties(String amount) {
    return 'Biens $amount';
  }

  @override
  String networthCompositionPartNote(String label, String held, String full) {
    return 'Un bien compte pour la part détenue : $label, $held sur $full.';
  }

  @override
  String get networthNotesTitle => 'À savoir';

  @override
  String get networthNoPropertyNote =>
      'Aucun bien déclaré : l’actif ne compte que vos comptes et vos placements.';

  @override
  String get propertiesTitle => 'Biens';

  @override
  String get propertiesColumnProperty => 'Bien';

  @override
  String get propertiesColumnKind => 'Nature';

  @override
  String get propertiesColumnShare => 'Quote-part';

  @override
  String get propertiesColumnHeldValue => 'Valeur détenue';

  @override
  String propertiesArchivedLink(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count biens archivés',
      one: '1 bien archivé',
    );
    return '$_temp0';
  }

  @override
  String networthDeltaCaption(DateTime month) {
    final intl.DateFormat monthDateFormat = intl.DateFormat.MMMM(localeName);
    final String monthString = monthDateFormat.format(month);

    return 'vs $monthString';
  }

  @override
  String get networthAssetsLabel => 'Actif';

  @override
  String get networthLiabilitiesLabel => 'Passif';

  @override
  String networthLiabilitiesCaption(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count crédits, capital restant dû',
      one: '1 crédit, capital restant dû',
      zero: 'Aucun crédit',
    );
    return '$_temp0';
  }

  @override
  String get networthCompositionTitle => 'Composition de l’actif';

  @override
  String get networthCompositionChecking => 'Comptes courants';

  @override
  String get networthCompositionSavings => 'Épargne';

  @override
  String get networthCompositionCredit => 'Comptes de crédit';

  @override
  String get networthCompositionDeferredCard => 'Cartes à débit différé';

  @override
  String get networthCompositionCash => 'Espèces';

  @override
  String get networthCompositionOtherAccounts => 'Autres comptes';

  @override
  String networthCompositionHeldShare(String label) {
    return '$label, part détenue';
  }

  @override
  String get networthExclusionGoalsBody =>
      'Les objectifs réservent de l’argent déjà présent sur un compte. Ils ne sont pas comptés une seconde fois.';

  @override
  String get networthExclusionSubscriptionsBody =>
      'Un abonnement est une dépense à venir, pas une dette due aujourd’hui.';

  @override
  String get networthEmptyTitle => 'Aucun compte, bien ou crédit';

  @override
  String get networthEmptyBody =>
      'Importez un compte ou déclarez un bien. La synthèse additionne vos avoirs et soustrait vos crédits.';

  @override
  String get networthEmptyImport => 'Aller aux imports';

  @override
  String get networthLoadFailed => 'Impossible de charger la synthèse.';

  @override
  String get networthRetry => 'Réessayer';

  @override
  String get networthSeriesTitle => 'Patrimoine net';

  @override
  String networthSeriesRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String get networthSeriesEmpty =>
      'Aucun historique : la série commence au premier mois clos d’un compte importé, ou au premier montant que vous déclarez.';

  @override
  String networthSeriesCaveat(String date) {
    return 'Les biens sont maintenus à leur valeur déclarée (estimation la plus ancienne : $date) et ne comptent qu’à partir de leur date d’acquisition, les crédits qu’à partir de leur déblocage. Les mois sans donnée sont absents.';
  }

  @override
  String get networthRangeYear => '12 mois';

  @override
  String get networthRangeThreeYears => '3 ans';

  @override
  String get networthRangeAll => 'Tout';

  @override
  String get networthLegendLedger => 'Comptes importés';

  @override
  String get networthLegendDeclared => 'Montants déclarés';

  @override
  String get networthDeclaredOpen => 'Historique déclaré';

  @override
  String get networthDeclaredTitle => 'Historique déclaré';

  @override
  String get networthDeclaredSubtitle =>
      'Le total de tous vos comptes à la fin d’un mois, pour la période avant vos imports. Un mois couvert par vos imports garde le chiffre importé.';

  @override
  String get networthDeclaredMonth => 'Mois';

  @override
  String get networthDeclaredMonthHint => 'MM/AAAA';

  @override
  String get networthDeclaredMonthPick => 'Choisir un mois';

  @override
  String get networthDeclaredMonthInvalid =>
      'Saisissez un mois au format MM/AAAA.';

  @override
  String get networthDeclaredMonthNotClosed =>
      'Seul un mois terminé peut être déclaré.';

  @override
  String get networthDeclaredAmount => 'Total des comptes';

  @override
  String get networthDeclaredAmountInvalid => 'Saisissez un montant.';

  @override
  String get networthDeclaredSave => 'Enregistrer';

  @override
  String get networthDeclaredEmpty => 'Aucun montant déclaré.';

  @override
  String get networthDeclaredSuperseded => 'Couvert par vos imports';

  @override
  String get networthDeclaredEdit => 'Modifier';

  @override
  String get networthDeclaredDelete => 'Supprimer';

  @override
  String get networthDeclaredLoadFailed =>
      'Impossible de charger l’historique déclaré.';

  @override
  String get networthDeclaredErrorNotFound => 'Ce montant n’existe plus.';

  @override
  String get networthDeclaredErrorGeneric =>
      'L’enregistrement a échoué. Réessayez.';

  @override
  String get authForgotPasswordLink => 'Mot de passe oublié';

  @override
  String get authRecoveryCodeLabel => 'Code de récupération';

  @override
  String get authNewPasswordLabel => 'Nouveau mot de passe';

  @override
  String get authResetSubmit => 'Réinitialiser le mot de passe';

  @override
  String get authResetSubmitting => 'Réinitialisation…';

  @override
  String get authResetNote =>
      'Le code vous a été remis à la création du compte. Sans lui, le mot de passe ne peut pas être réinitialisé : vos données ne quittent jamais cet ordinateur.';

  @override
  String get authBackToLogin => 'Retour à la connexion';

  @override
  String get authErrorInvalidRecoveryCode =>
      'Identifiant ou code de récupération incorrect. Vérifiez le code et réessayez.';

  @override
  String get authRecoveryCodeCopy => 'Copier';

  @override
  String get authRecoveryCodeCopied => 'Copié';

  @override
  String get authRecoveryCodeKeep =>
      'Notez ce code et gardez-le en lieu sûr : il ne sera plus affiché.';

  @override
  String get authRecoveryCodeAcknowledge => 'J’ai noté ce code';

  @override
  String get settingsRecoveryTitle => 'Code de récupération';

  @override
  String get settingsRecoverySubtitle =>
      'Permet de réinitialiser votre mot de passe si vous l’oubliez. En générer un nouveau invalide l’ancien.';

  @override
  String get settingsRecoveryButton => 'Générer un nouveau code';

  @override
  String get settingsRecoveryModalTitle => 'Nouveau code de récupération';

  @override
  String get settingsRecoveryModalLead =>
      'Confirmez votre mot de passe pour générer un nouveau code. L’ancien cessera de fonctionner.';

  @override
  String get settingsRecoveryModalGenerated =>
      'Notez ce code et gardez-le en lieu sûr : il ne sera plus affiché.';

  @override
  String get settingsRecoveryModalGenerate => 'Générer';

  @override
  String get settingsRecoveryModalSaveFile => 'Enregistrer dans un fichier';

  @override
  String get settingsRecoveryModalSaved => 'Enregistré';

  @override
  String get settingsRecoveryModalSaveFailed =>
      'Le fichier n’a pas pu être enregistré. Réessayez.';

  @override
  String get settingsRecoveryFileType => 'Fichier texte';

  @override
  String get settingsRecoveryFileName => 'code-de-recuperation-bastide.txt';

  @override
  String get settingsRecoveryModalDone => 'Terminé';

  @override
  String get settingsRecoveryWrongPassword => 'Mot de passe incorrect.';

  @override
  String get settingsPasswordTitle => 'Mot de passe';

  @override
  String settingsPasswordSubtitle(int minimum) {
    return 'Au moins $minimum caractères. Il protège l’accès à vos données sur cet ordinateur.';
  }

  @override
  String get settingsPasswordButton => 'Changer le mot de passe';

  @override
  String get settingsPasswordModalTitle => 'Changer le mot de passe';

  @override
  String get settingsPasswordModalLead =>
      'Votre code de récupération reste valable.';

  @override
  String get settingsPasswordCurrentLabel => 'Mot de passe actuel';

  @override
  String get settingsPasswordModalSave => 'Changer le mot de passe';

  @override
  String get settingsPasswordWrongPassword => 'Mot de passe incorrect.';

  @override
  String get settingsPasswordChanged => 'Mot de passe modifié.';

  @override
  String get authIdentifierLabel => 'E-mail ou nom d’utilisateur';

  @override
  String get authIdentifierRequired =>
      'L’e-mail ou le nom d’utilisateur est requis.';

  @override
  String get authDisplayNameHelper =>
      'Sert aussi à vous connecter. 3 à 32 caractères : lettres, chiffres, espaces, « . », « _ » ou « - ».';

  @override
  String get authDisplayNameInvalid =>
      '3 à 32 caractères : lettres sans accent, chiffres, espaces, « . », « _ » ou « - ».';

  @override
  String get authDisplayNameTaken => 'Ce nom d’utilisateur est déjà pris.';

  @override
  String get settingsProfileNameTitle => 'Nom d’utilisateur';

  @override
  String get settingsProfileNameButton => 'Modifier';

  @override
  String get settingsAvatarTitle => 'Avatar';

  @override
  String get settingsAvatarSubtitle =>
      'Un monogramme, une pastille de couleur ou une photo. La photo reste sur cet ordinateur.';

  @override
  String get settingsAvatarMonogram => 'Monogramme';

  @override
  String settingsAvatarPreset(String slot) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'cat1': 'Pastille bleue',
      'cat2': 'Pastille orange',
      'cat3': 'Pastille verte',
      'cat4': 'Pastille ambre',
      'cat5': 'Pastille rose',
      'cat6': 'Pastille violette',
      'other': 'Pastille',
    });
    return '$_temp0';
  }

  @override
  String get settingsAvatarError =>
      'L’avatar n’a pas pu être enregistré. Réessayez.';

  @override
  String get settingsAvatarChoosePicture => 'Choisir une photo';

  @override
  String get settingsAvatarRemovePicture => 'Retirer la photo';

  @override
  String settingsAvatarPictureTooLarge(int megabytes) {
    return 'Cette image est trop lourde : choisissez un fichier de moins de $megabytes Mo.';
  }

  @override
  String get settingsAvatarPictureInvalid =>
      'Ce fichier n’est pas une image PNG, JPEG ou WebP.';

  @override
  String get settingsAvatarPictureError =>
      'La photo n’a pas pu être enregistrée. Réessayez.';

  @override
  String get settingsAvatarCropTitle => 'Recadrer la photo';

  @override
  String get settingsAvatarCropLead =>
      'Faites glisser l’image pour cadrer votre avatar.';

  @override
  String get settingsAvatarCropCancel => 'Annuler';

  @override
  String get settingsAvatarCropSave => 'Utiliser cette photo';

  @override
  String get settingsProfileNameModalTitle => 'Changer de nom d’utilisateur';

  @override
  String get settingsProfileNameModalLead =>
      'Le nouveau nom remplace l’ancien pour vous connecter.';

  @override
  String get settingsProfileNameModalSave => 'Enregistrer';

  @override
  String get settingsEmailButton => 'Modifier';

  @override
  String get settingsEmailModalTitle => 'Changer d’adresse e-mail';

  @override
  String get settingsEmailModalLead =>
      'La nouvelle adresse remplace l’ancienne pour vous connecter.';

  @override
  String get settingsEmailNewLabel => 'Nouvelle adresse e-mail';

  @override
  String get settingsEmailModalSave => 'Enregistrer';

  @override
  String get settingsEmailTaken => 'Cette adresse e-mail est déjà utilisée.';

  @override
  String get startupPrivacy => 'Vos données restent sur cet ordinateur.';

  @override
  String get startupEngineStarting => 'Démarrage du moteur local…';

  @override
  String get startupRetry => 'Réessayer';

  @override
  String get startupRelaunch => 'Relancer';

  @override
  String get startupOpenLogs => 'Ouvrir le dossier des journaux';

  @override
  String get startupDidNotStartTitle => 'Bastide n’a pas pu démarrer';

  @override
  String get startupDidNotStartMessage =>
      'Le moteur local de l’application ne s’est pas lancé. Réessayez ; si cela se reproduit, les journaux indiquent pourquoi.';

  @override
  String get startupNotFoundMessage =>
      'Des fichiers de l’application manquent. Réinstallez Bastide : vos données sont conservées à part et ne seront pas touchées.';

  @override
  String get startupUnreachableMessage =>
      'Aucun moteur local ne répond. Lancez-le, puis réessayez.';

  @override
  String get startupCrashedTitle => 'Bastide s’est arrêté de façon inattendue';

  @override
  String get startupCrashedMessage =>
      'Le moteur local s’est interrompu. Vos données sont enregistrées au fil de l’eau ; réessayez pour le relancer.';

  @override
  String get startupSchemaTooNewTitle =>
      'Ces données viennent d’une version plus récente';

  @override
  String get startupSchemaTooNewMessage =>
      'Vos données ont été enregistrées par une version plus récente de Bastide. Réinstallez cette version pour les ouvrir ; rien n’a été modifié.';

  @override
  String get startupVersionMismatchTitle => 'Versions incompatibles';

  @override
  String startupVersionMismatchMessage(String app, String backend) {
    return 'L’application ($app) et son moteur local ($backend) ne viennent pas de la même version. Réinstallez Bastide pour les remettre d’accord ; vos données ne sont pas touchées.';
  }

  @override
  String startupVersionMismatchDebugMessage(String app, String backend) {
    return 'Le moteur local ($backend) ne correspond pas à l’application ($app) : il est sans doute resté d’une session précédente. Relancez-le, ou continuez quand même.';
  }

  @override
  String get startupContinueAnyway => 'Continuer quand même';

  @override
  String settingsAiOllamaFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modèles installés',
      one: '1 modèle installé',
      zero: 'aucun modèle installé',
    );
    return 'Ollama détecté sur cet ordinateur · $_temp0';
  }

  @override
  String get settingsAiOllamaUse => 'Utiliser Ollama';

  @override
  String get accountDetailCycleLabel => 'Encours du cycle';

  @override
  String accountDetailBalanceOn(String date) {
    return 'Solde au $date';
  }

  @override
  String accountDetailMonthInflow(String month) {
    return 'Entrées en $month';
  }

  @override
  String accountDetailMonthOutflow(String month) {
    return 'Sorties en $month';
  }

  @override
  String get accountDetailNet => 'Net';

  @override
  String get accountDetailPreviousCycle => 'Cycle précédent';

  @override
  String get accountDetailDebitDateLabel => 'Prélevé le';

  @override
  String accountDetailIdentity(String institution, String type) {
    return '$institution · $type';
  }

  @override
  String get accountDetailMetaSeparator => ' · ';

  @override
  String accountDetailHistorySince(String date) {
    return 'Historique depuis le $date';
  }

  @override
  String get accountDetailNoHistory => 'Aucune opération';

  @override
  String accountDetailLastImport(String date) {
    return 'dernier import le $date';
  }

  @override
  String accountDetailMaskedNumber(String digits) {
    return '•••• $digits';
  }

  @override
  String transactionRowCardLabel(String card, String digits) {
    return '$card · •••• $digits';
  }

  @override
  String get accountDetailBalanceChartTitle => 'Solde en fin de mois';

  @override
  String get accountDetailCyclesChartTitle => 'Dépenses par cycle';

  @override
  String get accountDetailRangeSixMonths => '6 mois';

  @override
  String get accountDetailRangeTwelveMonths => '12 mois';

  @override
  String get accountDetailRangeAll => 'Tout';

  @override
  String get accountDetailChartEmpty =>
      'Le graphique apparaîtra après le deuxième mois d’historique.';

  @override
  String get accountDetailImportCta => 'Importer un relevé';

  @override
  String accountDetailTooltipDelta(String amount) {
    return '$amount vs mois précédent';
  }

  @override
  String get accountDetailTooltipFirstMonth => 'Premier mois suivi';

  @override
  String accountDetailCycleSettledOn(String date) {
    return 'Réglé le $date';
  }

  @override
  String get accountDetailCycleOpen => 'En cours';

  @override
  String accountDetailRisingStreak(int count) {
    return 'Votre solde progresse depuis $count mois.';
  }

  @override
  String accountDetailCycleAverage(int count) {
    return 'Moyenne sur $count cycles';
  }

  @override
  String get accountDetailNoStats => '—';

  @override
  String get accountDetailLinkedTitle => 'Cartes rattachées';

  @override
  String get accountDetailDeferredDebit => 'Débit différé';

  @override
  String accountDetailDebitOn(String date) {
    return 'Prélevé le $date';
  }

  @override
  String get accountDetailNoDebitScheduled => 'Prélèvement non planifié';

  @override
  String get accountDetailRuleMissing => 'Règle de règlement à configurer';

  @override
  String accountDetailOpenAccount(String name) {
    return 'Ouvrir $name';
  }

  @override
  String get accountDetailSettleTitle => 'Compte de règlement';

  @override
  String get accountDetailNoPayingAccount => 'Aucun compte de règlement';

  @override
  String accountDetailRuleSummary(String pattern, String date) {
    return 'Libellé : $pattern · appliquée depuis le $date';
  }

  @override
  String accountDetailRuleSummaryUndated(String pattern) {
    return 'Libellé : $pattern';
  }

  @override
  String get accountDetailEditRule => 'Modifier la règle';

  @override
  String get accountDetailSetUpRule => 'Configurer la règle';

  @override
  String get accountDetailLinkCard => 'Lier une carte';

  @override
  String get linkCardTitle => 'Lier une carte';

  @override
  String linkCardBody(String account) {
    return 'Choisissez la carte à débit différé dont le relevé mensuel est prélevé sur $account.';
  }

  @override
  String get linkCardLabel => 'Carte';

  @override
  String get linkCardPlaceholder => 'Choisir une carte';

  @override
  String get linkCardCancel => 'Annuler';

  @override
  String get linkCardConfirm => 'Lier';

  @override
  String get linkCardFailed => 'Impossible de lier la carte. Réessayez.';

  @override
  String linkCardLinked(String card) {
    return '$card est liée à ce compte';
  }

  @override
  String get accountDetailRecentTitle => 'Opérations';

  @override
  String get accountDetailColumnOperation => 'Opération';

  @override
  String get accountDetailColumnCategory => 'Catégorie';

  @override
  String get accountDetailColumnDate => 'Date';

  @override
  String get accountDetailColumnAmount => 'Montant';

  @override
  String get accountDetailSeeAll => 'Ouvrir dans Transactions';

  @override
  String get accountDetailNoTransactions => 'Aucune opération';

  @override
  String get markRecurringAction => 'Marquer comme récurrent';

  @override
  String get recurringSeriesGoneTitle => 'Ce paiement récurrent n’existe plus';

  @override
  String get recurringSeriesGoneMessage =>
      'Il a été supprimé entre-temps : l’opération n’est plus marquée comme récurrente.';

  @override
  String get markRecurringTitle => 'Marquer comme récurrent';

  @override
  String get markRecurringIntro =>
      'Voici les opérations que Bastide regrouperait. Décochez celles qui n’en font pas partie.';

  @override
  String get markRecurringConfidenceHigh => 'Confiance élevée';

  @override
  String get markRecurringConfidenceMedium => 'Confiance moyenne';

  @override
  String get markRecurringConfidenceLow => 'Confiance faible';

  @override
  String markRecurringReasonOccurrences(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count opérations trouvées',
      one: '1 opération trouvée',
    );
    return '$_temp0';
  }

  @override
  String get markRecurringReasonCadenceWeekly => 'Rythme hebdomadaire reconnu';

  @override
  String get markRecurringReasonCadenceMonthly => 'Rythme mensuel reconnu';

  @override
  String get markRecurringReasonCadenceQuarterly =>
      'Rythme trimestriel reconnu';

  @override
  String get markRecurringReasonCadenceYearly => 'Rythme annuel reconnu';

  @override
  String get markRecurringReasonAmountStable => 'Montant stable';

  @override
  String get markRecurringReasonAmountChanged =>
      'Le montant a changé récemment';

  @override
  String get markRecurringReasonAmountOutsideTolerance =>
      'Un montant s’écarte des autres';

  @override
  String get markRecurringReasonGapOutsideTolerance =>
      'Un intervalle s’écarte du rythme';

  @override
  String get markRecurringReasonTooFewOccurrences =>
      'Moins de trois prélèvements';

  @override
  String get markRecurringReasonNoRhythm => 'Aucun rythme régulier';

  @override
  String get markRecurringCadenceLabel => 'Rythme proposé';

  @override
  String get markRecurringAmountLabel => 'Montant attendu';

  @override
  String markRecurringTickedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count opérations cochées',
      one: '1 opération cochée',
      zero: 'Aucune opération cochée',
    );
    return '$_temp0';
  }

  @override
  String markRecurringTickedRange(int count, String from, String to) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count opérations cochées',
      one: '1 opération cochée',
    );
    return '$_temp0 · du $from au $to';
  }

  @override
  String get markRecurringNoneTicked =>
      'Cochez au moins une opération pour enregistrer la série.';

  @override
  String get markRecurringSave => 'Enregistrer la série';

  @override
  String get markRecurringLoadError =>
      'Impossible de préparer l’aperçu. Rien n’a été modifié.';

  @override
  String get subscriptionErrorPreviewInflow =>
      'Seule une dépense peut être marquée comme récurrente.';

  @override
  String get subscriptionErrorTransactionsInvalid =>
      'Certaines opérations ne peuvent pas être rattachées à cette série.';

  @override
  String get subscriptionErrorTransactionLinked =>
      'Certaines opérations appartiennent déjà à une série.';

  @override
  String markRecurringExistingIntro(String label) {
    return 'Cette dépense correspond à « $label », déjà suivi dans vos abonnements. Cochez les opérations à y ajouter.';
  }

  @override
  String markRecurringViewSeries(String label) {
    return 'Voir la série « $label »';
  }

  @override
  String get markRecurringAddToSeries => 'Ajouter à cette série';

  @override
  String get markRecurringPickSeries => 'Ajouter à une série existante…';

  @override
  String get seriesPickerIntro =>
      'Choisissez la série dont fait partie cette opération. Bastide retiendra son libellé pour les prochaines.';

  @override
  String get seriesPickerSearchHint => 'Rechercher une série';

  @override
  String get seriesPickerEmpty => 'Vous ne suivez aucune série.';

  @override
  String seriesPickerNoMatch(String query) {
    return 'Aucune série ne correspond à « $query ».';
  }

  @override
  String get seriesPickerLoadError => 'Impossible de charger vos séries.';

  @override
  String get seriesPickerBack => 'Retour à l’aperçu';

  @override
  String seriesPickerRowDetail(String account, String cadence, String amount) {
    return '$account · $cadence · $amount';
  }

  @override
  String get seriesPickerConfirm => 'Confirmer';

  @override
  String seriesPickerAdded(String label) {
    return 'Opération ajoutée à « $label »';
  }

  @override
  String get seriesPickerAddFailed => 'L’opération n’a pas pu être ajoutée';

  @override
  String get chargePickerAction => 'Ajouter une opération';

  @override
  String chargePickerTitle(String label) {
    return 'Ajouter à « $label »';
  }

  @override
  String get chargePickerIntro =>
      'Les opérations qui ne font partie d’aucune série, les plus proches en premier.';

  @override
  String get chargePickerSearchHint => 'Rechercher un libellé';

  @override
  String get chargePickerEmpty =>
      'Aucune opération à ajouter : toutes vos dépenses font déjà partie d’une série.';

  @override
  String chargePickerNoMatch(String query) {
    return 'Aucune opération ne correspond à « $query ».';
  }

  @override
  String get chargePickerLoadError => 'Impossible de charger les opérations.';

  @override
  String get chargePickerLoadMore => 'Afficher plus';

  @override
  String chargePickerSave(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ajouter $count opérations',
      one: 'Ajouter 1 opération',
      zero: 'Ajouter',
    );
    return '$_temp0';
  }

  @override
  String rulePackLogoProgress(int done, int total) {
    return 'Téléchargement des logos… $done / $total';
  }

  @override
  String get rulePackLogoProgressNotice =>
      'Les règles sont importées : il ne reste que leurs logos.';

  @override
  String get rulePackImportRunFailed =>
      'L’import n’a pas pu aller jusqu’au bout. Vérifiez vos règles avant de réessayer.';

  @override
  String get ruleErrorPackNotFound => 'Ce pack de règles est introuvable.';

  @override
  String get ruleErrorPackImportInProgress =>
      'Un autre import de règles est déjà en cours. Attendez qu’il se termine.';

  @override
  String get ruleErrorPackImportRunNotFound =>
      'Le suivi de cet import a été perdu. Vérifiez vos règles.';

  @override
  String get placementsAdd => 'Nouveau placement';

  @override
  String get placementsSummaryValue => 'Valeur déclarée';

  @override
  String placementsSummaryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count placements',
      one: '1 placement',
    );
    return '$_temp0';
  }

  @override
  String placementsSummaryCaption(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count placements',
      one: '1 placement',
    );
    return '$_temp0 · dernière valeur saisie le $date';
  }

  @override
  String get placementsSummaryNetPayments => 'Versements nets';

  @override
  String get placementsSummaryNetPaymentsCaption => 'versé − retiré';

  @override
  String get placementsSummaryGain => 'Plus-value latente';

  @override
  String get placementsSummaryGainShare => 'des versements';

  @override
  String get placementsColumnPlacement => 'Placement';

  @override
  String get placementsColumnInstitution => 'Établissement';

  @override
  String get placementsColumnEnvelope => 'Enveloppe';

  @override
  String get placementsColumnOpened => 'Ouvert en';

  @override
  String get placementsColumnNetPayments => 'Versements nets';

  @override
  String get placementsColumnValue => 'Valeur déclarée';

  @override
  String get placementsColumnGain => 'Plus-value';

  @override
  String get placementsColumnValuedOn => 'Valeur au';

  @override
  String placementsStaleBanner(String name) {
    return '$name : la valeur date de plus de quatre mois.';
  }

  @override
  String get placementsStaleAction => 'Mettre à jour la valeur';

  @override
  String placementsStaleMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count autres',
      one: '1 autre',
    );
    return 'et $_temp0';
  }

  @override
  String get placementsNote =>
      'Bastide ne se connecte à aucun courtier et ne télécharge aucun cours. La valeur est celle que vous recopiez depuis votre relevé. La plus-value est calculée, jamais enregistrée.';

  @override
  String get placementsNoValue => '—';

  @override
  String get placementsDismissBanner => 'Fermer';

  @override
  String get placementsLoadFailed =>
      'Les placements n’ont pas pu être chargés. Rien n’a été modifié.';

  @override
  String get placementsRetry => 'Réessayer';

  @override
  String placementOpenedOn(String institution, String date) {
    return '$institution · ouvert le $date';
  }

  @override
  String placementClosedOn(String institution, String date) {
    return '$institution · clôturé le $date';
  }

  @override
  String get placementMenuTooltip => 'Actions du placement';

  @override
  String get placementMenuEdit => 'Modifier';

  @override
  String get placementMenuClose => 'Clôturer';

  @override
  String get placementMenuReopen => 'Rouvrir';

  @override
  String get placementMenuDelete => 'Supprimer';

  @override
  String placementValueAt(String date) {
    return 'au $date';
  }

  @override
  String get placementEnterValue => 'Saisir la valeur';

  @override
  String get placementAddMovement => 'Versement ou retrait';

  @override
  String get placementLegendValue => 'Valeur déclarée';

  @override
  String get placementLegendNetPayments => 'Versements nets';

  @override
  String get placementNoValueNote =>
      'Saisissez une valeur pour voir la plus-value.';

  @override
  String placementChartValue(String amount) {
    return 'Valeur $amount';
  }

  @override
  String placementChartNetPayments(String amount) {
    return 'Versements nets $amount';
  }

  @override
  String placementChartLabel(String name) {
    return 'Valeur déclarée et versements nets de $name';
  }

  @override
  String get placementCeilingLabel => 'Plafond de versement';

  @override
  String placementCeilingOf(String ceiling) {
    return 'sur $ceiling';
  }

  @override
  String get placementCeilingReached => 'Plafond de versement atteint.';

  @override
  String get placementAgeLabel => 'Ancienneté';

  @override
  String placementAgeYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ans',
      one: '1 an',
    );
    return '$_temp0';
  }

  @override
  String placementAgeMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mois',
      one: '1 mois',
    );
    return '$_temp0';
  }

  @override
  String placementAgeBoth(String years, String months) {
    return '$years $months';
  }

  @override
  String placementMilestoneMark(int years, String month) {
    return 'repère $years ans · $month';
  }

  @override
  String get placementMilestonePea =>
      'Avant 5 ans, un retrait clôt en principe le plan. Lecture indicative, qui ne vaut pas conseil fiscal.';

  @override
  String get placementMilestoneLifeInsurance =>
      'Après 8 ans, la fiscalité des retraits s’allège. Lecture indicative, qui ne vaut pas conseil fiscal.';

  @override
  String get placementMovementsTitle => 'Mouvements';

  @override
  String placementMovementsLinked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rapprochés avec vos transactions',
      one: '1 rapproché avec vos transactions',
    );
    return '$_temp0';
  }

  @override
  String get placementMovementsEmpty => 'Aucun mouvement.';

  @override
  String get placementMovementsFailed => 'L’historique n’a pas pu être chargé.';

  @override
  String get placementEntryPayment => 'Versement';

  @override
  String get placementEntryWithdrawal => 'Retrait';

  @override
  String get placementEntryValuation => 'Valeur saisie';

  @override
  String placementEntryWithNote(String label, String note) {
    return '$label · $note';
  }

  @override
  String get placementEnvelopePea => 'PEA';

  @override
  String get placementEnvelopePeaPme => 'PEA-PME';

  @override
  String get placementEnvelopeLifeInsurance => 'Assurance vie';

  @override
  String get placementEnvelopePer => 'PER';

  @override
  String get placementEnvelopePee => 'PEE';

  @override
  String get placementEnvelopeSecuritiesAccount => 'Compte-titres';

  @override
  String get placementEnvelopeOther => 'Autre';

  @override
  String get placementFormCreateTitle => 'Nouveau placement';

  @override
  String get placementFormEditTitle => 'Modifier le placement';

  @override
  String get placementFormName => 'Nom';

  @override
  String get placementFormNameRequired => 'Saisissez un nom.';

  @override
  String get placementFormEnvelope => 'Enveloppe';

  @override
  String get placementFormInstitution => 'Établissement';

  @override
  String get placementFormInstitutionRequired => 'Saisissez l’établissement.';

  @override
  String get placementFormOpenedOn => 'Date d’ouverture';

  @override
  String get placementFormCurrentValue => 'Valeur actuelle (facultative)';

  @override
  String get placementFormInitialPayments =>
      'Versements déjà effectués (facultatif)';

  @override
  String get placementFormInitialPaymentsHelp =>
      'Comptés comme un versement à l’ouverture.';

  @override
  String get placementFormAmountInvalid => 'Saisissez un montant positif.';

  @override
  String get placementFormDatePick => 'Choisir une date';

  @override
  String get placementFormSave => 'Enregistrer';

  @override
  String get placementFormDelete => 'Supprimer';

  @override
  String get placementValuationEditTitle => 'Modifier la valeur';

  @override
  String get placementValuationValue => 'Valeur';

  @override
  String get placementValuationHelp =>
      'Recopiez la valeur totale indiquée sur votre relevé.';

  @override
  String get placementValuationValueInvalid => 'Saisissez une valeur.';

  @override
  String get placementFieldDate => 'Date';

  @override
  String get placementFieldNote => 'Note (facultative)';

  @override
  String get placementValuationNoteHint => 'Ex. Relevé trimestriel';

  @override
  String get placementMovementNoteHint => 'Ex. Versement mensuel';

  @override
  String get placementMovementEditTitle => 'Modifier le mouvement';

  @override
  String get placementMovementAmount => 'Montant';

  @override
  String get placementMovementAmountHelp =>
      'Un montant négatif est un retrait.';

  @override
  String get placementMovementAmountInvalid =>
      'Saisissez un montant différent de zéro.';

  @override
  String get placementMovementLink => 'Transaction liée (facultative)';

  @override
  String get placementMovementLinkHelp =>
      'Les virements récents du même montant.';

  @override
  String get placementMovementLinkNone => 'Aucune';

  @override
  String placementMovementLinkDetail(String date, String amount) {
    return '$date · $amount';
  }

  @override
  String get placementCloseTitle => 'Clôturer ce placement ?';

  @override
  String get placementCloseLead =>
      'Il quitte la synthèse à la date de clôture et reste dans la liste, grisé. Son historique est conservé.';

  @override
  String get placementCloseDate => 'Date de clôture';

  @override
  String get placementCloseAmount => 'Montant final reçu';

  @override
  String get placementCloseAmountInvalid =>
      'Saisissez un montant, zéro si rien n’a été reçu.';

  @override
  String get placementCloseSubmit => 'Clôturer';

  @override
  String placementDeleteTitle(String name) {
    return 'Supprimer le placement « $name » ?';
  }

  @override
  String get placementDeleteLead =>
      'Ses valeurs saisies et ses versements seront supprimés. Vos comptes ne sont pas modifiés.';

  @override
  String get placementDeleteSubmit => 'Supprimer';

  @override
  String get placementErrorNotFound =>
      'Ce placement n’existe plus. Rien n’a été modifié.';

  @override
  String get placementErrorMovementNotFound =>
      'Ce mouvement n’existe plus. Rien n’a été modifié.';

  @override
  String get placementErrorValuationNotFound =>
      'Cette valeur n’existe plus. Rien n’a été modifié.';

  @override
  String get placementErrorDateInFuture =>
      'La date est dans le futur. Rien n’a été modifié.';

  @override
  String get placementErrorDateBeforeOpening =>
      'La date précède l’ouverture du placement. Rien n’a été modifié.';

  @override
  String get placementErrorDateAfterClosing =>
      'La date suit la clôture du placement. Rien n’a été modifié.';

  @override
  String get placementErrorAlreadyClosed =>
      'Ce placement est déjà clôturé. Rien n’a été modifié.';

  @override
  String get placementErrorNotClosed =>
      'Ce placement n’est pas clôturé. Rien n’a été modifié.';

  @override
  String get placementErrorValuationExists =>
      'Une valeur est déjà saisie à cette date. Modifiez-la depuis les mouvements.';

  @override
  String get placementErrorLinkNotFound =>
      'Cette transaction n’existe plus. Rien n’a été modifié.';

  @override
  String get placementErrorAlreadyLinked =>
      'Cette transaction est déjà liée à un autre mouvement. Rien n’a été modifié.';

  @override
  String get placementErrorValidation =>
      'Un champ n’est pas valide. Rien n’a été modifié.';

  @override
  String get placementErrorGeneric =>
      'L’opération a échoué. Rien n’a été modifié. Réessayez.';

  @override
  String networthAssetsPartInvestments(String amount) {
    return 'Placements $amount';
  }

  @override
  String get networthCompositionInvestments => 'Placements';

  @override
  String get networthNoteInvestments =>
      'Les placements comptent pour leur dernière valeur saisie. Entre deux saisies, la courbe reste plate.';
}
