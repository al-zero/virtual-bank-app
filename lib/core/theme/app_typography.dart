import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Single place for fonts. Change the family here and every screen follows.
///
/// google_fonts downloads the font on first use and caches it. To ship the font inside
/// the app instead (works offline from the first launch), download Inter, add the files to
/// assets/fonts, declare them in pubspec.yaml and replace the body of [textTheme] with
/// `base.apply(fontFamily: 'Inter')`.
abstract final class AppTypography {
  static TextTheme textTheme(TextTheme base) {
    final themed = GoogleFonts.interTextTheme(base);
    return themed.copyWith(
      headlineMedium: themed.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: themed.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: themed.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: themed.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}
