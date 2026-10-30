import 'package:dio/dio.dart';

/// Error returned by the API ({code, message, details}) or raised for network problems.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.details = const {},
  });

  final String code;
  final String message;
  final int? statusCode;
  final Map<String, dynamic> details;

  int? get retryAfterSeconds {
    final v = details['retryAfterSeconds'];
    return v is num ? v.toInt() : null;
  }

  bool get isNetworkError => code == 'NETWORK_ERROR';

  /// Text that is safe to show to the user.
  String get userMessage {
    if (code == 'VALIDATION_FAILED' && details.isNotEmpty) {
      return details.entries.map((e) => '${e.key}: ${e.value}').join('\n');
    }
    return message;
  }

  factory ApiException.fromDio(DioException e) {
    final res = e.response;
    final data = res?.data;
    if (data is Map) {
      final details = data['details'];
      return ApiException(
        code: (data['code'] ?? 'UNKNOWN').toString(),
        message: (data['message'] ?? 'Something went wrong').toString(),
        statusCode: res?.statusCode,
        details: details is Map ? Map<String, dynamic>.from(details) : const {},
      );
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return const ApiException(
        code: 'NETWORK_ERROR',
        message: 'Cannot reach the server. Check your connection and that the API is running.',
      );
    }
    return ApiException(
      code: 'UNKNOWN',
      message: 'Something went wrong. Please try again.',
      statusCode: res?.statusCode,
    );
  }

  @override
  String toString() => 'ApiException($code, $statusCode): $message';
}
