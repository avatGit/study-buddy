import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors/app_failure.dart';
import '../../tutor_profile/domain/tutor_profile_repository.dart';
import '../../tutor_search/domain/tutor.dart';
import '../../tutor_search/domain/tutor_search_repository.dart';

class HomeResource<T> {
  const HomeResource({
    this.loading = false,
    this.loaded = false,
    this.data,
    this.failure,
  });

  final bool loading;
  final bool loaded;
  final T? data;
  final AppFailure? failure;

  factory HomeResource.pending({T? data}) =>
      HomeResource<T>(loading: true, data: data);

  factory HomeResource.success(T data) =>
      HomeResource<T>(loaded: true, data: data);

  factory HomeResource.error(AppFailure failure, {T? data}) =>
      HomeResource<T>(loaded: true, data: data, failure: failure);
}

class HomeState {
  const HomeState({
    this.subjects = const HomeResource<List<SubjectOption>>(loading: true),
    this.tutors = const HomeResource<List<TutorCard>>(loading: true),
    this.universities = const HomeResource<List<UniversityOption>>(
      loading: true,
    ),
    this.ownedProfile = const HomeResource<OwnedTutorProfile?>(loading: true),
  });

  final HomeResource<List<SubjectOption>> subjects;
  final HomeResource<List<TutorCard>> tutors;
  final HomeResource<List<UniversityOption>> universities;
  final HomeResource<OwnedTutorProfile?> ownedProfile;

  HomeState copyWith({
    HomeResource<List<SubjectOption>>? subjects,
    HomeResource<List<TutorCard>>? tutors,
    HomeResource<List<UniversityOption>>? universities,
    HomeResource<OwnedTutorProfile?>? ownedProfile,
  }) => HomeState(
    subjects: subjects ?? this.subjects,
    tutors: tutors ?? this.tutors,
    universities: universities ?? this.universities,
    ownedProfile: ownedProfile ?? this.ownedProfile,
  );
}

class HomeCubit extends Cubit<HomeState> {
  HomeCubit({
    required TutorSearchRepository searchRepository,
    required TutorProfileRepository profileRepository,
    required this.universityId,
  }) : _searchRepository = searchRepository,
       _profileRepository = profileRepository,
       super(const HomeState());

  final TutorSearchRepository _searchRepository;
  final TutorProfileRepository _profileRepository;
  final String? universityId;

  Future<void> load() async {
    await loadSubjects();
    await loadTutors();
    await loadUniversity();
    await loadOwnedProfile();
  }

  Future<void> loadSubjects() async {
    emit(
      state.copyWith(subjects: HomeResource.pending(data: state.subjects.data)),
    );
    try {
      emit(
        state.copyWith(
          subjects: HomeResource.success(await _searchRepository.subjects()),
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          subjects: HomeResource.error(
            _failure(error, 'Impossible de charger les matières.'),
            data: state.subjects.data,
          ),
        ),
      );
    }
  }

  Future<void> loadTutors() async {
    emit(state.copyWith(tutors: HomeResource.pending(data: state.tutors.data)));
    try {
      final page = await _searchRepository.searchTutors(
        page: 1,
        filters: const TutorSearchFilters(),
      );
      emit(state.copyWith(tutors: HomeResource.success(page.items)));
    } catch (error) {
      emit(
        state.copyWith(
          tutors: HomeResource.error(
            _failure(error, 'Impossible de charger les tuteurs.'),
            data: state.tutors.data,
          ),
        ),
      );
    }
  }

  Future<void> loadUniversity() async {
    if (universityId == null) {
      emit(state.copyWith(universities: HomeResource.success(const [])));
      return;
    }
    emit(
      state.copyWith(
        universities: HomeResource.pending(data: state.universities.data),
      ),
    );
    try {
      emit(
        state.copyWith(
          universities: HomeResource.success(
            await _searchRepository.universities(),
          ),
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          universities: HomeResource.error(
            _failure(error, 'Impossible de charger ton université.'),
            data: state.universities.data,
          ),
        ),
      );
    }
  }

  Future<void> loadOwnedProfile() async {
    emit(
      state.copyWith(
        ownedProfile: HomeResource.pending(data: state.ownedProfile.data),
      ),
    );
    try {
      emit(
        state.copyWith(
          ownedProfile: HomeResource.success(
            await _profileRepository.existingProfile(),
          ),
        ),
      );
    } catch (error) {
      emit(
        state.copyWith(
          ownedProfile: HomeResource.error(
            _failure(error, 'Impossible de vérifier ton profil tuteur.'),
            data: state.ownedProfile.data,
          ),
        ),
      );
    }
  }

  static AppFailure _failure(Object error, String fallback) =>
      error is AppFailure
      ? error
      : AppFailure(kind: FailureKind.unknown, message: fallback);
}
