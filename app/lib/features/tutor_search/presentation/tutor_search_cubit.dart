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
    this.universities = const [],
    this.filters = const TutorSearchFilters(),
    this.page = 1,
    this.total = 0,
    this.searchQuery = '',
    this.failure,
  });

  final bool loading;
  final bool loadingMore;
  final List<TutorCard> tutors;
  final List<SubjectOption> subjects;
  final List<UniversityOption> universities;
  final TutorSearchFilters filters;
  final int page;
  final int total;
  final String searchQuery;
  final AppFailure? failure;

  bool get hasMore => tutors.length < total;
  List<TutorCard> get visibleTutors {
    final query = _normalizeSearchText(searchQuery);
    if (query.isEmpty) return tutors;
    return tutors
        .where(
          (tutor) => _normalizeSearchText(
            '${tutor.displayName} ${tutor.subjects.map((subject) => subject.name).join(' ')}',
          ).contains(query),
        )
        .toList(growable: false);
  }

  TutorSearchState copyWith({
    bool? loading,
    bool? loadingMore,
    List<TutorCard>? tutors,
    List<SubjectOption>? subjects,
    List<UniversityOption>? universities,
    TutorSearchFilters? filters,
    int? page,
    int? total,
    String? searchQuery,
    AppFailure? failure,
    bool clearFailure = false,
  }) => TutorSearchState(
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    tutors: tutors ?? this.tutors,
    subjects: subjects ?? this.subjects,
    universities: universities ?? this.universities,
    filters: filters ?? this.filters,
    page: page ?? this.page,
    total: total ?? this.total,
    searchQuery: searchQuery ?? this.searchQuery,
    failure: clearFailure ? null : failure ?? this.failure,
  );
}

class TutorSearchCubit extends Cubit<TutorSearchState> {
  static const maxSearchPages = 5;

  TutorSearchCubit(this._repository) : super(const TutorSearchState());

  final TutorSearchRepository _repository;
  bool _subjectsLoaded = false;
  bool _universitiesLoaded = false;

  Future<void> load({String? initialSubjectId}) async {
    final filters = initialSubjectId == null
        ? state.filters
        : state.filters.copyWith(subjectId: initialSubjectId);
    emit(state.copyWith(loading: true, filters: filters, clearFailure: true));
    try {
      final subjects = _subjectsLoaded
          ? state.subjects
          : await _repository.subjects();
      final universities = _universitiesLoaded
          ? state.universities
          : await _repository.universities();
      _subjectsLoaded = true;
      _universitiesLoaded = true;
      final result = await _repository.searchTutors(page: 1, filters: filters);
      emit(
        state.copyWith(
          loading: false,
          subjects: subjects,
          universities: universities,
          tutors: result.items,
          page: result.page,
          total: result.total,
        ),
      );
      await _loadSearchPagesUntilMatch();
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

  Future<void> updateSearchQuery(String query) async {
    emit(state.copyWith(searchQuery: query, clearFailure: true));
    await _loadSearchPagesUntilMatch();
  }

  Future<void> loadMore() async {
    if (state.loading ||
        state.loadingMore ||
        !state.hasMore ||
        (state.searchQuery.trim().isNotEmpty && state.page >= maxSearchPages)) {
      return;
    }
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

  Future<void> _loadSearchPagesUntilMatch() async {
    while (!isClosed &&
        state.searchQuery.trim().isNotEmpty &&
        state.visibleTutors.isEmpty &&
        state.hasMore &&
        state.page < maxSearchPages &&
        !state.loadingMore &&
        state.failure == null) {
      await loadMore();
    }
  }
}

String _normalizeSearchText(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[àáâãäå]'), 'a')
    .replaceAll(RegExp('[ç]'), 'c')
    .replaceAll(RegExp('[èéêë]'), 'e')
    .replaceAll(RegExp('[ìíîï]'), 'i')
    .replaceAll(RegExp('[ñ]'), 'n')
    .replaceAll(RegExp('[òóôõö]'), 'o')
    .replaceAll(RegExp('[ùúûü]'), 'u')
    .replaceAll(RegExp('[ýÿ]'), 'y')
    .replaceAll('œ', 'oe')
    .replaceAll('æ', 'ae');

class TutorProfileState {
  const TutorProfileState({
    this.loading = false,
    this.profile,
    this.universities = const [],
    this.failure,
  });

  final bool loading;
  final TutorProfile? profile;
  final List<UniversityOption> universities;
  final AppFailure? failure;
}

class TutorProfileCubit extends Cubit<TutorProfileState> {
  TutorProfileCubit(this._repository) : super(const TutorProfileState());

  final TutorSearchRepository _repository;

  Future<void> load(String id) async {
    emit(const TutorProfileState(loading: true));
    try {
      final results = await Future.wait([
        _repository.tutorProfile(id),
        _repository.universities(),
      ]);
      emit(
        TutorProfileState(
          profile: results[0] as TutorProfile,
          universities: results[1] as List<UniversityOption>,
        ),
      );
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
