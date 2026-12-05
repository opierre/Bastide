import 'package:flutter/material.dart';

import '../../../core/widgets/app_shell.dart';
import '../../../l10n/app_localizations.dart';

/// The categories panel's title: « Catégories et règles », where the sidebar
/// names the section « Catégories » (`docs/design/08`).
class CategoriesTitle extends StatelessWidget {
  const CategoriesTitle({super.key});

  @override
  Widget build(BuildContext context) =>
      TitleBarTitle(title: AppLocalizations.of(context)!.categoriesPanelTitle);
}
