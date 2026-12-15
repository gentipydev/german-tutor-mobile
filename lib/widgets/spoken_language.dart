import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// German text for screen readers, so it's read with a German voice.
AttributedString german(String text) => _inLocale(text, const Locale('de'));

/// English text for screen readers (a hint under German words).
AttributedString english(String text) => _inLocale(text, const Locale('en'));

/// Text in [locale] for screen readers: a language's name in itself.
AttributedString spoken(String text, Locale locale) => _inLocale(text, locale);

AttributedString _inLocale(String text, Locale locale) => AttributedString(
  text,
  attributes: [
    LocaleStringAttribute(
      range: TextRange(start: 0, end: text.length),
      locale: locale,
    ),
  ],
);
