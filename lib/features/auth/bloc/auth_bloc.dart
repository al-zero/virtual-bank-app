import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState extends Equatable {
  const AuthState._(this.status, [this.user]);

  const AuthState.unknown() : this._(AuthStatus.unknown);

  const AuthState.authenticated(UserProfile user) : this._(AuthStatus.authenticated, user);

  const AuthState.unauthenticated() : this._(AuthStatus.unauthenticated);

  final AuthStatus status;
  final UserProfile? user;

  @override
  List<Object?> get props => [status, user];
}

abstract class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => [];
}

/// App launch: try to restore the saved session.
class AuthStarted extends AuthEvent {
  const AuthStarted();
}

/// A login just succeeded: load the profile and enter the app.
class AuthSessionStarted extends AuthEvent {
  const AuthSessionStarted();
}

/// The profile changed on the server (e.g. a PIN was set): reload it without leaving the app.
class AuthProfileRefreshRequested extends AuthEvent {
  const AuthProfileRefreshRequested();
}

class AuthLogoutRequested extends AuthEvent {
  const AuthLogoutRequested();
}

class AuthSessionExpired extends AuthEvent {
  const AuthSessionExpired();
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc(this._repo) : super(const AuthState.unknown()) {
    on<AuthStarted>(_onStarted);
    on<AuthSessionStarted>(_onSessionStarted);
    on<AuthProfileRefreshRequested>(_onProfileRefresh);
    on<AuthLogoutRequested>(_onLogout);
    on<AuthSessionExpired>((event, emit) => emit(const AuthState.unauthenticated()));
    _expiredSub = _repo.sessionExpired.listen((_) => add(const AuthSessionExpired()));
  }

  final AuthRepository _repo;
  late final StreamSubscription<void> _expiredSub;

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    try {
      if (!await _repo.hasStoredSession() || !await _repo.restoreSession()) {
        emit(const AuthState.unauthenticated());
        return;
      }
      emit(AuthState.authenticated(await _repo.fetchProfile()));
    } on ApiException {
      // Server unreachable or session rejected: show the login screen. Tokens are kept
      // unless the server rejected them, so the next launch can try again.
      emit(const AuthState.unauthenticated());
    }
  }

  Future<void> _onSessionStarted(AuthSessionStarted event, Emitter<AuthState> emit) async {
    try {
      emit(AuthState.authenticated(await _repo.fetchProfile()));
    } on ApiException {
      emit(const AuthState.unauthenticated());
    }
  }

  Future<void> _onProfileRefresh(AuthProfileRefreshRequested event, Emitter<AuthState> emit) async {
    if (state.status != AuthStatus.authenticated) return;
    try {
      emit(AuthState.authenticated(await _repo.fetchProfile()));
    } on ApiException {
      // Keep the current profile; a lost session is reported through sessionExpired.
    }
  }

  Future<void> _onLogout(AuthLogoutRequested event, Emitter<AuthState> emit) async {
    await _repo.logout();
    emit(const AuthState.unauthenticated());
  }

  @override
  Future<void> close() {
    _expiredSub.cancel();
    return super.close();
  }
}
