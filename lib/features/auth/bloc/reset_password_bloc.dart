import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/validation/validators.dart';
import 'package:virtual_bank_app/features/auth/bloc/submission_state.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';

abstract class ResetPasswordEvent extends Equatable {
  const ResetPasswordEvent();

  @override
  List<Object?> get props => [];
}

class ResetPasswordSubmitted extends ResetPasswordEvent {
  const ResetPasswordSubmitted({required this.tokenOrLink, required this.newPassword});

  final String tokenOrLink;
  final String newPassword;

  @override
  List<Object?> get props => [tokenOrLink, newPassword];
}

class ResetPasswordBloc extends Bloc<ResetPasswordEvent, SubmissionState> {
  ResetPasswordBloc(this._repo) : super(const SubmissionState()) {
    on<ResetPasswordSubmitted>(_onSubmitted);
  }

  final AuthRepository _repo;

  Future<void> _onSubmitted(ResetPasswordSubmitted event, Emitter<SubmissionState> emit) async {
    emit(const SubmissionState(status: FormStatus.submitting));
    try {
      await _repo.resetPassword(
        token: Validators.extractToken(event.tokenOrLink),
        newPassword: event.newPassword,
      );
      emit(const SubmissionState(status: FormStatus.success));
    } on ApiException catch (e) {
      emit(SubmissionState.failure(e));
    } catch (_) {
      emit(const SubmissionState.unexpected());
    }
  }
}
