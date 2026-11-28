import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors/app_failure.dart';
import '../domain/tutor.dart';
import '../domain/tutor_search_repository.dart';

class TutorSearchState {
  const TutorSearchState({
    this.loading = false,
    this.loadingMore = false,
    this.tutors = const [],
    this.subjects = const [],
    this.filters = const TutorSearchFilters(),
    this.page = 1,
    this.total = 0,
    this.failure,
  });

  final bool loading;
  final bool loadingMore;
  final List<TutorCard> tutors;
  final List<SubjectOption> subjects;
  final TutorSearchFilters filters;
  final int page;
  final int total;
  final AppFailure? failure;

  bool get hasMore => tutors.length < total;

  TutorSearchState copyWith({
    bool? loading,
    bool? loadingMore,
    List<TutorCard>? tutors,
    List<SubjectOption>? subjects,
    TutorSearchFilters? filters,
    int? page,
    int? total,
    AppFailure? failure,
    bool clearFailure = false,
  }) => TutorSearchState(
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    tutors: tutors ?? this.tutors,
    subjects: subjects ?? this.subjects,
    filters: filters ?? this.filters,
    page: page ?? this.page,
    total: total ?? this.total,
    failure: clearFailure ? null : failure ?? this.failure,
  );
}

class TutorSearchCubit extends Cubit<TutorSearchState> {
  TutorSearchCubit(this._repository) : super(const TutorSearchState());

  final TutorSearchRepository _repository;
  bool _subjectsLoaded = false;

  Future<void> load() async {
    emit(state.copyWith(loading: true, clearFailure: true));
    try {
      final subjects = _subjectsLoaded
          ? state.subjects
          : await _repository.subjects();
      _subjectsLoaded = true;
      final result = await _repository.searchTutors(
        page: 1,
        filters: state.filters,
      );
      emit(
        state.copyWith(
          loading: false,
          subjects: subjects,
          tutors: result.items,
          page: result.page,
          total: result.total,
        ),
      );
    } on AppFailure catch (failure) {
      emit(state.copyWith(loading: false, failure: failure));
    } catch (_) {
      emit(
        state.copyWith(
          loading: false,
          failure: const AppFailure(
            kind: FailureKind.unknown,
            message: 'Impossible de charger les tuteurs pour le moment.',
          ),
        ),
      );
    }
  }

  Future<void> updateFilters(TutorSearchFilters filters) async {
    emit(state.copyWith(filters: filters));
    await load();
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    emit(state.copyWith(loadingMore: true, clearFailure: true));
    try {
      final result = await _repository.searchTutors(
        page: state.page + 1,
        filters: state.filters,
      );
      emit(
        state.copyWith(
          loadingMore: false,
          tutors: [...state.tutors, ...result.items],
          page: result.page,
          total: result.total,
        ),
      );
    } on AppFailure catch (failure) {
      emit(state.copyWith(loadingMore: false, failure: failure));
    } catch (_) {
      emit(
        state.copyWith(
          loadingMore: false,
          failure: const AppFailure(
            kind: FailureKind.unknown,
            message: 'Impossible de charger la page suivante.',
          ),
        ),
      );
    }
  }
}

class TutorProfileState {
  const TutorProfileState({this.loading = false, this.profile, this.failure});

  final bool loading;
  final TutorProfile? profile;
  final AppFailure? failure;
}

class TutorProfileCubit extends Cubit<TutorProfileState> {
  TutorProfileCubit(this._repository) : super(const TutorProfileState());

  final TutorSearchRepository _repository;

  Future<void> load(String id) async {
    emit(const TutorProfileState(loading: true));
    try {
      final profile = await _repository.tutorProfile(id);
      emit(TutorProfileState(profile: profile));
    } on AppFailure catch (failure) {
      emit(TutorProfileState(failure: failure));
    } catch (_) {
      emit(
        const TutorProfileState(
          failure: AppFailure(
            kind: FailureKind.unknown,
            message: 'Impossible de charger ce profil pour le moment.',
          ),
        ),
      );
    }
  }
}
