import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/core/validation/validators.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';

enum ResendChannel {
  email('EMAIL'),
  mobile('MOBILE');

  const ResendChannel(this.apiValue);

  final String apiValue;
}

abstract class ActivationEvent extends Equatable {
  const ActivationEvent();

  @override
  List<Object?> get props => [];
}

class ActivationEmailSubmitted extends ActivationEvent {
  const ActivationEmailSubmitted(this.tokenOrLink);

  final String tokenOrLink;

  @override
  List<Object?> get props => [tokenOrLink];
}

class ActivationMobileSubmitted extends ActivationEvent {
  const ActivationMobileSubmitted(this.code);

  final String code;

  @override
  List<Object?> get props => [code];
}

class ActivationResendRequested extends ActivationEvent {
  const ActivationResendRequested(this.channel);

  final ResendChannel channel;

  @override
  List<Object?> get props => [channel];
}

class ActivationState extends Equatable {
  const ActivationState({
    this.emailVerified = false,
    this.mobileVerified = false,
    this.busy = false,
    this.info,
    this.error,
  });

  final bool emailVerified;
  final bool mobileVerified;
  final bool busy;
  final String? info;
  final String? error;

  bool get completed => emailVerified && mobileVerified;

  /// `info` and `error` are replaced on every call (null clears them).
  ActivationState copyWith({bool? emailVerified, bool? mobileVerified, bool? busy, String? info, String? error}) =>
      ActivationState(
        emailVerified: emailVerified ?? this.emailVerified,
        mobileVerified: mobileVerified ?? this.mobileVerified,
        busy: busy ?? this.busy,
        info: info,
        error: error,
      );

  @override
  List<Object?> get props => [emailVerified, mobileVerified, busy, info, error];
}

class ActivationBloc extends Bloc<ActivationEvent, ActivationState> {
  ActivationBloc(this._repo, {required this.email}) : super(const ActivationState()) {
    on<ActivationEmailSubmitted>(_onEmail);
    on<ActivationMobileSubmitted>(_onMobile);
    on<ActivationResendRequested>(_onResend);
  }

  final AuthRepository _repo;
  final String email;

  Future<void> _onEmail(ActivationEmailSubmitted event, Emitter<ActivationState> emit) async {
    emit(state.copyWith(busy: true));
    try {
      await _repo.verifyEmail(Validators.extractToken(event.tokenOrLink));
      emit(state.copyWith(busy: false, emailVerified: true, info: 'Email verified.'));
    } on ApiException catch (e) {
      emit(state.copyWith(busy: false, error: e.userMessage));
    } catch (_) {
      emit(state.copyWith(busy: false, error: 'Something went wrong. Please try again.'));
    }
  }

  Future<void> _onMobile(ActivationMobileSubmitted event, Emitter<ActivationState> emit) async {
    emit(state.copyWith(busy: true));
    try {
      await _repo.verifyMobileCode(email: email, code: event.code.trim());
      emit(state.copyWith(busy: false, mobileVerified: true, info: 'Mobile number verified.'));
    } on ApiException catch (e) {
      emit(state.copyWith(busy: false, error: e.userMessage));
    } catch (_) {
      emit(state.copyWith(busy: false, error: 'Something went wrong. Please try again.'));
    }
  }

  Future<void> _onResend(ActivationResendRequested event, Emitter<ActivationState> emit) async {
    emit(state.copyWith(busy: true));
    try {
      await _repo.resendActivation(email: email, channel: event.channel.apiValue);
      final where = event.channel == ResendChannel.email ? 'email' : 'phone';
      emit(state.copyWith(busy: false, info: 'A new message was sent to your $where.'));
    } on ApiException catch (e) {
      emit(state.copyWith(busy: false, error: e.userMessage));
    } catch (_) {
      emit(state.copyWith(busy: false, error: 'Something went wrong. Please try again.'));
    }
  }
}
