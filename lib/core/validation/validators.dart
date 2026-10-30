/// Client-side checks that mirror the API rules, so users get quick feedback.
abstract final class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _mobile = RegExp(r'^\+[1-9]\d{7,14}$');

  static String? notEmpty(String? v, String label) =>
      (v == null || v.trim().isEmpty) ? '$label is required' : null;

  static String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Email is required';
    if (!_email.hasMatch(s)) return 'Enter a valid email address';
    return null;
  }

  static String? mobile(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Mobile number is required';
    if (!_mobile.hasMatch(s)) return 'Use international format, e.g. +263771234567';
    return null;
  }

  static String? loginPassword(String? v) =>
      (v == null || v.isEmpty) ? 'Password is required' : null;

  static String? newPassword(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return 'Password is required';
    if (s.length < 8) return 'Use at least 8 characters';
    if (s.length > 72) return 'Use at most 72 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) {
      return 'Include a letter and a digit';
    }
    return null;
  }

  static String? confirmPassword(String? v, String original) =>
      v == original ? null : 'Passwords do not match';

  static String? sixDigitCode(String? v) =>
      RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '') ? null : 'Enter the 6-digit code';

  /// Accepts either a bare token or the whole link from the email / SMS and returns the token.
  static String extractToken(String input) {
    final s = input.trim();
    if (s.contains('token=')) {
      final uri = Uri.tryParse(s);
      final token = uri?.queryParameters['token'];
      if (token != null && token.isNotEmpty) return token;
    }
    return s;
  }
}
