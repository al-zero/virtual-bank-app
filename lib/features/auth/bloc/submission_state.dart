import 'package:equatable/equatable.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';

enum FormStatus { initial, submitting, success, failure }

/// Shared state for simple "submit a form" screens (register, forgot and reset password).
class SubmissionState extends Equatable {
  const SubmissionState({this.status = FormStatus.initial, this.errorCode, this.errorMessage});

  factory SubmissionState.failure(ApiException e) =>
      SubmissionState(status: FormStatus.failure, errorCode: e.code, errorMessage: e.userMessage);

  const SubmissionState.unexpected()
      : this(
          status: FormStatus.failure,
          errorCode: 'UNKNOWN',
          errorMessage: 'Something went wrong. Please try again.',
        );

  final FormStatus status;
  final String? errorCode;
  final String? errorMessage;

  bool get isSubmitting => status == FormStatus.submitting;

  @override
  List<Object?> get props => [status, errorCode, errorMessage];
}
