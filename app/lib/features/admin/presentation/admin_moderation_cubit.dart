import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/admin_models.dart';
import '../domain/admin_repository.dart';

class AdminModerationState {
  const AdminModerationState({
    this.tutors = const [],
    this.tutorPage = 1,
    this.tutorLimit = 20,
    this.tutorTotal = 0,
    this.isTutorsLoading = false,
    this.tutorsFailure,
    this.reviewTutorId,
    this.reviews = const [],
    this.reviewPage = 1,
    this.reviewLimit = 20,
    this.reviewTotal = 0,
    this.isReviewsLoading = false,
    this.reviewsFailure,
    this.isActing = false,
    this.actionFailure,
    this.actionSuccess,
  });

  final List<AdminTutor> tutors;
  final int tutorPage;
  final int tutorLimit;
  final int tutorTotal;
  final bool isTutorsLoading;
  final AppFailure? tutorsFailure;
  final String? reviewTutorId;
  final List<AdminReview> reviews;
  final int reviewPage;
  final int reviewLimit;
  final int reviewTotal;
  final bool isReviewsLoading;
  final AppFailure? reviewsFailure;
  final bool isActing;
  final AppFailure? actionFailure;
  final String? actionSuccess;

  bool get hasPreviousTutorPage => tutorPage > 1;
  bool get hasNextTutorPage => tutorPage * tutorLimit < tutorTotal;
  bool get hasPreviousReviewPage => reviewPage > 1;
  bool get hasNextReviewPage => reviewPage * reviewLimit < reviewTotal;

  AdminModerationState copyWith({
    List<AdminTutor>? tutors,
    int? tutorPage,
    int? tutorLimit,
    int? tutorTotal,
    bool? isTutorsLoading,
    AppFailure? tutorsFailure,
    bool clearTutorsFailure = false,
    String? reviewTutorId,
    bool clearReviewTutorId = false,
    List<AdminReview>? reviews,
    int? reviewPage,
    int? reviewLimit,
    int? reviewTotal,
    bool? isReviewsLoading,
    AppFailure? reviewsFailure,
    bool clearReviewsFailure = false,
    bool? isActing,
    AppFailure? actionFailure,
    bool clearActionFailure = false,
    String? actionSuccess,
    bool clearActionSuccess = false,
  }) => AdminModerationState(
    tutors: tutors ?? this.tutors,
    tutorPage: tutorPage ?? this.tutorPage,
    tutorLimit: tutorLimit ?? this.tutorLimit,
    tutorTotal: tutorTotal ?? this.tutorTotal,
    isTutorsLoading: isTutorsLoading ?? this.isTutorsLoading,
    tutorsFailure: clearTutorsFailure
        ? null
        : tutorsFailure ?? this.tutorsFailure,
    reviewTutorId: clearReviewTutorId
        ? null
        : reviewTutorId ?? this.reviewTutorId,
    reviews: reviews ?? this.reviews,
    reviewPage: reviewPage ?? this.reviewPage,
    reviewLimit: reviewLimit ?? this.reviewLimit,
    reviewTotal: reviewTotal ?? this.reviewTotal,
    isReviewsLoading: isReviewsLoading ?? this.isReviewsLoading,
    reviewsFailure: clearReviewsFailure
        ? null
        : reviewsFailure ?? this.reviewsFailure,
    isActing: isActing ?? this.isActing,
    actionFailure: clearActionFailure
        ? null
        : actionFailure ?? this.actionFailure,
    actionSuccess: clearActionSuccess
        ? null
        : actionSuccess ?? this.actionSuccess,
  );
}

class AdminModerationCubit extends Cubit<AdminModerationState> {
  AdminModerationCubit(this._repository) : super(const AdminModerationState());

  final AdminRepository _repository;

  Future<void> loadTutors({int page = 1}) async {
    emit(
      state.copyWith(
        isTutorsLoading: true,
        tutorPage: page,
        clearTutorsFailure: true,
      ),
    );
    try {
      final result = await _repository.tutors(page: page);
      emit(
        state.copyWith(
          tutors: result.items,
          tutorPage: result.page,
          tutorLimit: result.limit,
          tutorTotal: result.total,
          isTutorsLoading: false,
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(isTutorsLoading: false, tutorsFailure: _failure(error)),
      );
    }
  }

  Future<void> loadReviews(String tutorId, {int page = 1}) async {
    emit(
      state.copyWith(
        reviewTutorId: tutorId,
        reviews: const [],
        isReviewsLoading: true,
        reviewPage: page,
        clearReviewsFailure: true,
        clearActionFailure: true,
      ),
    );
    try {
      final result = await _repository.tutorReviews(
        tutorId: tutorId,
        page: page,
      );
      if (state.reviewTutorId != tutorId) return;
      emit(
        state.copyWith(
          reviews: result.items,
          reviewPage: result.page,
          reviewLimit: result.limit,
          reviewTotal: result.total,
          isReviewsLoading: false,
        ),
      );
    } catch (error) {
      if (state.reviewTutorId != tutorId) return;
      emit(
        state.copyWith(
          isReviewsLoading: false,
          reviewsFailure: _failure(error),
        ),
      );
    }
  }

  Future<void> suspendTutor(String id, String reason) async {
    await _act(
      () => _repository.suspendTutor(id: id, reason: reason),
      refresh: () => loadTutors(page: state.tutorPage),
    );
  }

  Future<void> restoreTutor(String id) async {
    await _act(
      () => _repository.restoreTutor(id),
      refresh: () => loadTutors(page: state.tutorPage),
    );
  }

  Future<void> hideReview(String id, String reason) async {
    final tutorId = state.reviewTutorId;
    await _act(
      () => _repository.hideReview(id: id, reason: reason),
      refresh: tutorId == null
          ? null
          : () => loadReviews(tutorId, page: state.reviewPage),
    );
  }

  Future<void> restoreReview(String id) async {
    final tutorId = state.reviewTutorId;
    await _act(
      () => _repository.restoreReview(id),
      refresh: tutorId == null
          ? null
          : () => loadReviews(tutorId, page: state.reviewPage),
    );
  }

  Future<void> _act(
    Future<AdminModerationResult> Function() action, {
    Future<void> Function()? refresh,
  }) async {
    if (state.isActing) return;
    emit(
      state.copyWith(
        isActing: true,
        clearActionFailure: true,
        clearActionSuccess: true,
      ),
    );
    try {
      final result = await action();
      emit(
        state.copyWith(
          isActing: false,
          actionSuccess: '${result.summary} Reference: ${result.id}',
        ),
      );
      await refresh?.call();
    } catch (error) {
      emit(state.copyWith(isActing: false, actionFailure: _failure(error)));
    }
  }

  AppFailure _failure(Object error) => error is AppFailure
      ? error
      : const AppFailure(
          kind: FailureKind.unknown,
          message: 'Could not complete the administrator action.',
        );
}
