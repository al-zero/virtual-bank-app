import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';

enum HomeStatus { loading, loaded, failure }

class HomeState extends Equatable {
  const HomeState({
    this.status = HomeStatus.loading,
    this.profile,
    this.accounts = const [],
    this.selected,
    this.recent = const [],
    this.recentError,
    this.error,
  });

  final HomeStatus status;
  final UserProfile? profile;

  /// Oldest first, so the registration account comes first.
  final List<Account> accounts;

  /// Account number shown on the balance card.
  final String? selected;

  /// Newest first, for [selected].
  final List<BankTransaction> recent;

  /// Set when the dashboard loaded but the activity list did not.
  final String? recentError;
  final String? error;

  Account? get account {
    for (final a in accounts) {
      if (a.accountNumber == selected) return a;
    }
    return accounts.firstOrNull;
  }

  /// Currencies the user does not hold yet, offered by "Open account".
  List<String> get openableCurrencies => [
    for (final c in supportedCurrencies)
      if (!accounts.any((a) => a.currency == c)) c,
  ];

  HomeState copyWith({
    String? selected,
    List<Account>? accounts,
    List<BankTransaction>? recent,
    String? Function()? recentError,
  }) => HomeState(
    status: status,
    profile: profile,
    accounts: accounts ?? this.accounts,
    selected: selected ?? this.selected,
    recent: recent ?? this.recent,
    recentError: recentError == null ? this.recentError : recentError(),
    error: error,
  );

  @override
  List<Object?> get props => [status, profile, accounts, selected, recent, recentError, error];
}

class HomeCubit extends Cubit<HomeState> {
  HomeCubit(this._auth, this._bank) : super(const HomeState());

  final AuthRepository _auth;
  final BankRepository _bank;

  /// Enough rows for the activity list and this month's in/out totals.
  static const recentPageSize = 50;

  /// Full load. A refresh keeps the dashboard on screen and keeps the selected account.
  Future<void> load() async {
    final keep = state.selected;
    if (state.status != HomeStatus.loaded) emit(const HomeState());
    try {
      final results = await Future.wait([_auth.fetchProfile(), _bank.accounts()]);
      final profile = results[0] as UserProfile;
      final accounts = results[1] as List<Account>;
      final selected = accounts.any((a) => a.accountNumber == keep) ? keep : accounts.firstOrNull?.accountNumber;
      final (recent, recentError) = await _recent(selected);
      emit(
        HomeState(
          status: HomeStatus.loaded,
          profile: profile,
          accounts: accounts,
          selected: selected,
          recent: recent,
          recentError: recentError,
        ),
      );
    } on ApiException catch (e) {
      emit(HomeState(status: HomeStatus.failure, error: e.userMessage));
    } catch (_) {
      emit(const HomeState(status: HomeStatus.failure, error: 'Something went wrong. Please try again.'));
    }
  }

  Future<void> select(String accountNumber) async {
    if (accountNumber == state.selected) return;
    emit(state.copyWith(selected: accountNumber, recent: const [], recentError: () => null));
    final (recent, recentError) = await _recent(accountNumber);
    // Ignore a slow response for an account the user has already switched away from.
    if (isClosed || state.selected != accountNumber) return;
    emit(state.copyWith(recent: recent, recentError: () => recentError));
  }

  /// Opens an account in [currency] and selects it. Returns error text, or null on success.
  Future<String?> openAccount(String currency) async {
    try {
      final account = await _bank.openAccount(currency);
      emit(state.copyWith(accounts: [...state.accounts, account]));
      await select(account.accountNumber);
      return null;
    } catch (e) {
      return bankErrorText(e);
    }
  }

  Future<(List<BankTransaction>, String?)> _recent(String? accountNumber) async {
    if (accountNumber == null) return (const <BankTransaction>[], null);
    try {
      final page = await _bank.transactions(accountNumber, size: recentPageSize);
      return (page.items, null);
    } catch (e) {
      return (const <BankTransaction>[], bankErrorText(e));
    }
  }
}
