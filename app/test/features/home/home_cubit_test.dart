import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/features/home/presentation/home_cubit.dart';
import 'package:studybuddy_app/features/tutor_profile/data/mock_tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_search/domain/tutor.dart';
import 'package:studybuddy_app/features/tutor_search/domain/tutor_search_repository.dart';

void main() {
  test(
    'keeps each requested home block loading until its response arrives',
    () async {
      final repository = _PendingHomeSearchRepository();
      final cubit = _home(repository);

      final loadingSubjects = cubit.loadSubjects();
      expect(cubit.state.subjects.loading, isTrue);
      repository.subjectsCompleter.complete(const []);
      await loadingSubjects;
      expect(cubit.state.subjects.loaded, isTrue);

      await cubit.close();
    },
  );

  test('loads home resources independently', () async {
    final repository = _HomeSearchRepository(failSubjects: true);
    final cubit = _home(repository);

    await cubit.load();

    expect(cubit.state.subjects.failure, isNotNull);
    expect(cubit.state.subjects.data, isNull);
    expect(repository.tutorSearchCalls, 0);
    expect(cubit.state.ownedProfile.loaded, isTrue);

    repository.failSubjects = false;
    await cubit.loadSubjects();
    expect(cubit.state.subjects.data, hasLength(1));
    await cubit.close();
  });

  test('home leaves tutor results to the dedicated search screen', () async {
    final repository = _HomeSearchRepository();
    final cubit = _home(repository);

    await cubit.load();

    expect(cubit.state.subjects.data, hasLength(1));
    expect(repository.tutorSearchCalls, 0);
    await cubit.close();
  });

  test('loads university label only when account has an affiliation', () async {
    final repository = _HomeSearchRepository();
    final cubit = _home(repository, universityId: 'university-1');
    await cubit.loadUniversity();
    expect(repository.universityCalls, 1);
    expect(cubit.state.universities.data?.single.name, 'Université de test');
    await cubit.close();
  });
}

class _PendingHomeSearchRepository extends _HomeSearchRepository {
  final subjectsCompleter = Completer<List<SubjectOption>>();

  @override
  Future<List<SubjectOption>> subjects() => subjectsCompleter.future;
}

HomeCubit _home(_HomeSearchRepository repository, {String? universityId}) =>
    HomeCubit(
      searchRepository: repository,
      profileRepository: MockTutorProfileRepository(),
      universityId: universityId,
    );

class _HomeSearchRepository implements TutorSearchRepository {
  _HomeSearchRepository({this.failSubjects = false});

  bool failSubjects;
  int universityCalls = 0;
  int tutorSearchCalls = 0;

  @override
  Future<List<SubjectOption>> subjects() async {
    if (failSubjects) {
      throw const AppFailure(kind: FailureKind.network, message: 'Hors ligne');
    }
    return const [SubjectOption(id: 'subject-1', name: 'Mathématiques')];
  }

  @override
  Future<TutorPage> searchTutors({
    required int page,
    required TutorSearchFilters filters,
  }) async {
    tutorSearchCalls++;
    return const TutorPage(items: [_tutor], page: 1, limit: 20, total: 1);
  }

  @override
  Future<List<UniversityOption>> universities() async {
    universityCalls++;
    return const [
      UniversityOption(id: 'university-1', name: 'Université de test'),
    ];
  }

  @override
  Future<TutorProfile> tutorProfile(String id) async => const TutorProfile(
    id: 'tutor-1',
    displayName: 'Samira',
    bio: 'Mathématiques',
    subjects: [TutorSubject(id: 'subject-1', name: 'Mathématiques')],
    availabilities: [],
  );
}

const _tutor = TutorCard(
  id: 'tutor-1',
  displayName: 'Samira',
  bio: 'Mathématiques',
  subjects: [TutorSubject(id: 'subject-1', name: 'Mathématiques')],
  averageRating: 4.8,
  reviewCount: 3,
);
