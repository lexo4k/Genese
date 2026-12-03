import 'package:flutter/widgets.dart';
import 'package:telaviva/l10n/gen/app_localizations.dart';

export 'package:telaviva/l10n/gen/app_localizations.dart';

extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
