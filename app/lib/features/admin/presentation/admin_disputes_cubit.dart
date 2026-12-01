import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/admin_models.dart';
import '../domain/admin_repository.dart';

class AdminDisputesState {
  const AdminDisputesState({
    this.items = const [],
    this.page = 1,
    this.limit = 20,
    this.total = 0,
    this.status = 'OPEN',
    this.isLoading = false,
    this.listFailure,
    this.selectedId,
    this.detail,
    this.isDetailLoading = false,
    this.detailFailure,
    this.isResolving = false,
    this.actionFailure,
    this.actionSuccess,
  });

  final List<AdminDispute> items;
  final int page;
  final int limit;
  final int total;
  final String? status;
  final bool isLoading;
  final AppFailure? listFailure;
  final String? selectedId;
  final AdminDisputeDetail? detail;
  final bool isDetailLoading;
  final AppFailure? detailFailure;
  final bool isResolving;
  final AppFailure? actionFailure;
  final String? actionSuccess;

  bool get hasPreviousPage => page > 1;
  bool get hasNextPage => page * limit < total;

  AdminDisputesState copyWith({
    List<AdminDispute>? items,
    int? page,
    int? limit,
    int? total,
    String? status,
    bool clearStatus = false,
    bool? isLoading,
    AppFailure? listFailure,
    bool clearListFailure = false,
    String? selectedId,
    bool clearSelected = false,
    AdminDisputeDetail? detail,
    bool clearDetail = false,
    bool? isDetailLoading,
    AppFailure? detailFailure,
    bool clearDetailFailure = false,
    bool? isResolving,
    AppFailure? actionFailure,
    bool clearActionFailure = false,
    String? actionSuccess,
    bool clearActionSuccess = false,
  }) => AdminDisputesState(
    items: items ?? this.items,
    page: page ?? this.page,
    limit: limit ?? this.limit,
    total: total ?? this.total,
    status: clearStatus ? null : status ?? this.status,
    isLoading: isLoading ?? this.isLoading,
    listFailure: clearListFailure ? null : listFailure ?? this.listFailure,
    selectedId: clearSelected ? null : selectedId ?? this.selectedId,
    detail: clearDetail ? null : detail ?? this.detail,
    isDetailLoading: isDetailLoading ?? this.isDetailLoading,
    detailFailure: clearDetailFailure
        ? null
        : detailFailure ?? this.detailFailure,
    isResolving: isResolving ?? this.isResolving,
    actionFailure: clearActionFailure
        ? null
        : actionFailure ?? this.actionFailure,
    actionSuccess: clearActionSuccess
        ? null
        : actionSuccess ?? this.actionSuccess,
  );
}

class AdminDisputesCubit extends Cubit<AdminDisputesState> {
  AdminDisputesCubit(this._repository) : super(const AdminDisputesState());

  final AdminRepository _repository;

  Future<void> load({
    int page = 1,
    String? status,
    bool clearStatus = false,
  }) async {
    final filter = clearStatus ? null : status ?? state.status;
    emit(
      state.copyWith(
        isLoading: true,
        page: page,
        status: filter,
        clearStatus: clearStatus,
        clearListFailure: true,
        clearActionSuccess: true,
      ),
    );
    try {
      final result = await _repository.disputes(page: page, status: filter);
      emit(
        state.copyWith(
          items: result.items,
          page: result.page,
          limit: result.limit,
          total: result.total,
          isLoading: false,
          clearListFailure: true,
        ),
      );
    } catch (error) {
      emit(state.copyWith(isLoading: false, listFailure: _failure(error)));
    }
  }

  Future<void> select(String id) async {
    emit(
      state.copyWith(
        selectedId: id,
        clearDetail: true,
        isDetailLoading: true,
        clearDetailFailure: true,
        clearActionFailure: true,
        clearActionSuccess: true,
      ),
    );
    try {
      final detail = await _repository.dispute(id);
      if (state.selectedId != id) return;
      emit(state.copyWith(detail: detail, isDetailLoading: false));
    } catch (error) {
      if (state.selectedId != id) return;
      emit(
        state.copyWith(isDetailLoading: false, detailFailure: _failure(error)),
      );
    }
  }

  Future<void> resolve({
    required String disputeId,
    required String outcome,
    required String rationale,
  }) async {
    if (state.isResolving) return;
    emit(
      state.copyWith(
        isResolving: true,
        clearActionFailure: true,
        clearActionSuccess: true,
      ),
    );
    try {
      await _repository.resolveDispute(
        id: disputeId,
        outcome: outcome,
        rationale: rationale,
      );
      await load(page: state.page, status: state.status);
      await select(disputeId);
      emit(
        state.copyWith(
          isResolving: false,
          actionSuccess: 'Dispute resolved successfully.',
        ),
      );
    } catch (error) {
      emit(state.copyWith(isResolving: false, actionFailure: _failure(error)));
    }
  }

  AppFailure _failure(Object error) => error is AppFailure
      ? error
      : const AppFailure(
          kind: FailureKind.unknown,
          message: 'Could not load the requested administrator data.',
        );
}
