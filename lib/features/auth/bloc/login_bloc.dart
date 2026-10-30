import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/bloc/submission_state.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';

abstract class LoginEvent extends Equatable {
  const LoginEvent();

  @override
  List<Object?> get props => [];
}

class LoginSubmitted extends LoginEvent {
  const LoginSubmitted({required this.email, required this.password});

  final String email;
  final String password;

  @override
  List<Object?> get props => [email, password];
}

class LoginState extends Equatable {
  const LoginState._({required this.status, this.errorCode, this.errorMessage, this.lockedUntil});

  const LoginState.initial() : this._(status: FormStatus.initial);

  const LoginState.submitting() : this._(status: FormStatus.submitting);

  const LoginState.success() : this._(status: FormStatus.success);

  const LoginState.failure({required String code, required String message, DateTime? lockedUntil})
    : this._(status: FormStatus.failure, errorCode: code, errorMessage: message, lockedUntil: lockedUntil);

  final FormStatus status;
  final String? errorCode;
  final String? errorMessage;

  /// Set when the API answered 423: the moment the lock ends.
  final DateTime? lockedUntil;

  @override
  List<Object?> get props => [status, errorCode, errorMessage, lockedUntil];
}

class LoginBloc extends Bloc<LoginEvent, LoginState> {
  LoginBloc(this._repo, {DateTime Function()? now}) : _now = now ?? DateTime.now, super(const LoginState.initial()) {
    on<LoginSubmitted>(_onSubmitted);
  }

  final AuthRepository _repo;
  final DateTime Function() _now;

  Future<void> _onSubmitted(LoginSubmitted event, Emitter<LoginState> emit) async {
    emit(const LoginState.submitting());
    try {
      await _repo.login(email: event.email.trim(), password: event.password);
      emit(const LoginState.success());
    } on ApiException catch (e) {
      final retry = e.statusCode == 423 ? e.retryAfterSeconds : null;
      emit(
        LoginState.failure(
          code: e.code,
          message: e.userMessage,
          lockedUntil: retry == null ? null : _now().add(Duration(seconds: retry)),
        ),
      );
    } catch (_) {
      emit(const LoginState.failure(code: 'UNKNOWN', message: 'Something went wrong. Please try again.'));
    }
  }
}
