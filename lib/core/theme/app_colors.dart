import 'package:flutter/material.dart';

/// Single place for brand colours. Material 3 derives the rest of each palette from [seed].
abstract final class AppColors {
  static const seed = Color(0xFF0F4C81);

  static const successLight = Color(0xFF1B7F52);
  static const successDark = Color(0xFF52C98B);
  static const warningLight = Color(0xFFA86400);
  static const warningDark = Color(0xFFF2B84B);
}

/// Colours the Material scheme does not have (success, warning), available as
/// `AppSemanticColors.of(context).success`.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({required this.success, required this.warning});

  final Color success;
  final Color warning;

  static const light = AppSemanticColors(success: AppColors.successLight, warning: AppColors.warningLight);
  static const dark = AppSemanticColors(success: AppColors.successDark, warning: AppColors.warningDark);

  static AppSemanticColors of(BuildContext context) =>
      Theme.of(context).extension<AppSemanticColors>() ?? light;

  @override
  AppSemanticColors copyWith({Color? success, Color? warning}) =>
      AppSemanticColors(success: success ?? this.success, warning: warning ?? this.warning);

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}
