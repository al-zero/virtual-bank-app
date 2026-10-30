import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/bloc/submission_state.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';

abstract class ForgotPasswordEvent extends Equatable {
  const ForgotPasswordEvent();

  @override
  List<Object?> get props => [];
}

class ForgotPasswordSubmitted extends ForgotPasswordEvent {
  const ForgotPasswordSubmitted(this.email);

  final String email;

  @override
  List<Object?> get props => [email];
}

class ForgotPasswordBloc extends Bloc<ForgotPasswordEvent, SubmissionState> {
  ForgotPasswordBloc(this._repo) : super(const SubmissionState()) {
    on<ForgotPasswordSubmitted>(_onSubmitted);
  }

  final AuthRepository _repo;

  Future<void> _onSubmitted(ForgotPasswordSubmitted event, Emitter<SubmissionState> emit) async {
    emit(const SubmissionState(status: FormStatus.submitting));
    try {
      await _repo.forgotPassword(event.email.trim());
      emit(const SubmissionState(status: FormStatus.success));
    } on ApiException catch (e) {
      emit(SubmissionState.failure(e));
    } catch (_) {
      emit(const SubmissionState.unexpected());
    }
  }
}
