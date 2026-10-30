import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/bloc/login_bloc.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository repo;
  final fixedNow = DateTime.utc(2026, 1, 1, 12);

  setUp(() => repo = MockAuthRepository());

  blocTest<LoginBloc, LoginState>(
    'emits submitting then success on valid credentials',
    build: () {
      when(
        () => repo.login(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {});
      return LoginBloc(repo, now: () => fixedNow);
    },
    act: (b) => b.add(const LoginSubmitted(email: ' a@b.co ', password: 'pw')),
    expect: () => [const LoginState.submitting(), const LoginState.success()],
    verify: (_) => verify(() => repo.login(email: 'a@b.co', password: 'pw')).called(1),
  );

  blocTest<LoginBloc, LoginState>(
    'sets lockedUntil from retryAfterSeconds on 423',
    build: () {
      when(
        () => repo.login(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(
        const ApiException(
          code: 'ACCOUNT_LOCKED',
          message: 'Locked',
          statusCode: 423,
          details: {'retryAfterSeconds': 900},
        ),
      );
      return LoginBloc(repo, now: () => fixedNow);
    },
    act: (b) => b.add(const LoginSubmitted(email: 'a@b.co', password: 'bad')),
    expect: () => [
      const LoginState.submitting(),
      LoginState.failure(
        code: 'ACCOUNT_LOCKED',
        message: 'Locked',
        lockedUntil: fixedNow.add(const Duration(seconds: 900)),
      ),
    ],
  );

  blocTest<LoginBloc, LoginState>(
    'reports bad credentials without a lock time',
    build: () {
      when(
        () => repo.login(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(const ApiException(code: 'INVALID_CREDENTIALS', message: 'Wrong email or password', statusCode: 401));
      return LoginBloc(repo, now: () => fixedNow);
    },
    act: (b) => b.add(const LoginSubmitted(email: 'a@b.co', password: 'bad')),
    expect: () => [
      const LoginState.submitting(),
      const LoginState.failure(code: 'INVALID_CREDENTIALS', message: 'Wrong email or password'),
    ],
  );
}
