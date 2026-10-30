import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/bloc/submission_state.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';

abstract class RegisterEvent extends Equatable {
  const RegisterEvent();

  @override
  List<Object?> get props => [];
}

class RegisterSubmitted extends RegisterEvent {
  const RegisterSubmitted({
    required this.fullName,
    required this.email,
    required this.mobile,
    required this.password,
  });

  final String fullName;
  final String email;
  final String mobile;
  final String password;

  @override
  List<Object?> get props => [fullName, email, mobile, password];
}

class RegisterBloc extends Bloc<RegisterEvent, SubmissionState> {
  RegisterBloc(this._repo) : super(const SubmissionState()) {
    on<RegisterSubmitted>(_onSubmitted);
  }

  final AuthRepository _repo;

  Future<void> _onSubmitted(RegisterSubmitted event, Emitter<SubmissionState> emit) async {
    emit(const SubmissionState(status: FormStatus.submitting));
    try {
      await _repo.register(
        fullName: event.fullName.trim(),
        email: event.email.trim(),
        mobile: event.mobile.trim(),
        password: event.password,
      );
      emit(const SubmissionState(status: FormStatus.success));
    } on ApiException catch (e) {
      emit(SubmissionState.failure(e));
    } catch (_) {
      emit(const SubmissionState.unexpected());
    }
  }
}
