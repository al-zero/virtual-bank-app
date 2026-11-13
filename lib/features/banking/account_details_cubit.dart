import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/features/banking/data/bank_errors.dart';
import 'package:virtual_bank_app/features/banking/data/bank_models.dart';
import 'package:virtual_bank_app/features/banking/data/bank_repository.dart';

enum DetailsStatus { loading, loaded, failure }

class AccountDetailsState extends Equatable {
  const AccountDetailsState({
    this.status = DetailsStatus.loading,
    this.details,
    this.items = const [],
    this.page = 0,
    this.hasMore = false,
    this.loadingMore = false,
    this.moreError,
    this.error,
  });

  final DetailsStatus status;
  final AccountDetails? details;

  /// Newest first, all pages loaded so far.
  final List<BankTransaction> items;
  final int page;
  final bool hasMore;
  final bool loadingMore;
  final String? moreError;
  final String? error;

  @override
  List<Object?> get props => [status, details, items, page, hasMore, loadingMore, moreError, error];
}

class AccountDetailsCubit extends Cubit<AccountDetailsState> {
  AccountDetailsCubit(this._bank, this.accountNumber) : super(const AccountDetailsState());

  final BankRepository _bank;
  final String accountNumber;

  static const pageSize = 20;

  Future<void> load() async {
    if (state.status != DetailsStatus.loaded) emit(const AccountDetailsState());
    try {
      final (details, first) = await (
        _bank.account(accountNumber),
        _bank.transactions(accountNumber, size: pageSize),
      ).wait;
      emit(
        AccountDetailsState(
          status: DetailsStatus.loaded,
          details: details,
          items: first.items,
          page: 0,
          hasMore: first.hasMore,
        ),
      );
    } catch (e) {
      // Both calls run at once; report the first failure.
      final cause = e is ParallelWaitError<dynamic, (AsyncError?, AsyncError?)>
          ? (e.errors.$1?.error ?? e.errors.$2?.error ?? e)
          : e;
      emit(AccountDetailsState(status: DetailsStatus.failure, error: bankErrorText(cause)));
    }
  }

  Future<void> loadMore() async {
    if (!state.hasMore || state.loadingMore) return;
    final s = state;
    emit(_copy(s, loadingMore: true));
    try {
      final next = await _bank.transactions(accountNumber, page: s.page + 1, size: pageSize);
      emit(
        AccountDetailsState(
          status: DetailsStatus.loaded,
          details: s.details,
          items: [...s.items, ...next.items],
          page: next.page,
          hasMore: next.hasMore,
        ),
      );
    } catch (e) {
      emit(_copy(s, loadingMore: false, moreError: bankErrorText(e)));
    }
  }

  static AccountDetailsState _copy(AccountDetailsState s, {required bool loadingMore, String? moreError}) =>
      AccountDetailsState(
        status: s.status,
        details: s.details,
        items: s.items,
        page: s.page,
        hasMore: s.hasMore,
        loadingMore: loadingMore,
        moreError: moreError,
      );
}
