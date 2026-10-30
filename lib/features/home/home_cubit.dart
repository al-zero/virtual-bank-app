import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:virtual_bank_app/core/api/api_exception.dart';
import 'package:virtual_bank_app/features/auth/data/auth_repository.dart';
import 'package:virtual_bank_app/features/auth/data/models.dart';

enum HomeStatus { loading, loaded, failure }

class HomeState extends Equatable {
  const HomeState({this.status = HomeStatus.loading, this.profile, this.account, this.error});

  final HomeStatus status;
  final UserProfile? profile;
  final AccountInfo? account;
  final String? error;

  @override
  List<Object?> get props => [status, profile, account, error];
}

class HomeCubit extends Cubit<HomeState> {
  HomeCubit(this._repo) : super(const HomeState());

  final AuthRepository _repo;

  Future<void> load() async {
    emit(const HomeState());
    try {
      final profile = await _repo.fetchProfile();
      final account = await _repo.fetchAccount();
      emit(HomeState(status: HomeStatus.loaded, profile: profile, account: account));
    } on ApiException catch (e) {
      emit(HomeState(status: HomeStatus.failure, error: e.userMessage));
    } catch (_) {
      emit(const HomeState(status: HomeStatus.failure, error: 'Something went wrong. Please try again.'));
    }
  }
}
