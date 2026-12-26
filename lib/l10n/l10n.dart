import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart' show AppLocalizations;

const supportedAppLocales = [Locale('fr', 'FR'), Locale('en', 'GB')];

const appLocalizationsDelegates = [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

Locale? appLocale(AppLanguage preference) => switch (preference) {
  AppLanguage.system => null,
  AppLanguage.fr => const Locale('fr', 'FR'),
  AppLanguage.en => const Locale('en', 'GB'),
};

Locale resolveAppLocale(List<Locale>? preferred, Iterable<Locale> supported) {
  if (preferred != null) {
    for (final candidate in preferred) {
      for (final locale in supported) {
        if (locale.languageCode == candidate.languageCode) {
          return locale;
        }
      }
    }
  }
  return const Locale('fr', 'FR');
}

extension AppLocalizationContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
