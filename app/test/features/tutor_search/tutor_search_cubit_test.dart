import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/features/tutor_search/domain/tutor.dart';
import 'package:studybuddy_app/features/tutor_search/domain/tutor_search_repository.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_search_cubit.dart';

void main() {
  group('TutorSearchCubit', () {
    test('loads subjects and first tutor page', () async {
      final repository = _FakeTutorRepository();
      final cubit = TutorSearchCubit(repository);

      await cubit.load();

      expect(cubit.state.loading, isFalse);
      expect(cubit.state.subjects, hasLength(1));
      expect(cubit.state.tutors, hasLength(1));
      expect(repository.searchCalls.single.page, 1);
      await cubit.close();
    });

    test('loads an initial subject filter from home navigation', () async {
      final repository = _FakeTutorRepository();
      final cubit = TutorSearchCubit(repository);

      await cubit.load(initialSubjectId: 'subject-1');

      expect(cubit.state.filters.subjectId, 'subject-1');
      expect(repository.searchCalls.single.filters.subjectId, 'subject-1');
      await cubit.close();
    });

    test(
      'applies supported filters and replaces the current results',
      () async {
        final repository = _FakeTutorRepository();
        final cubit = TutorSearchCubit(repository);
        await cubit.load();

        await cubit.updateFilters(
          const TutorSearchFilters(
            subjectId: 'subject-1',
            minRating: 4.5,
            dayOfWeek: 4,
          ),
        );

        expect(repository.searchCalls.last.filters.subjectId, 'subject-1');
        expect(repository.searchCalls.last.filters.minRating, 4.5);
        expect(repository.searchCalls.last.filters.dayOfWeek, 4);
        expect(cubit.state.page, 1);
        expect(cubit.state.failure, isNull);
        await cubit.close();
      },
    );

    test('loads another page and retains existing tutors', () async {
      final repository = _FakeTutorRepository(twoPages: true);
      final cubit = TutorSearchCubit(repository);
      await cubit.load();
      await cubit.loadMore();

      expect(cubit.state.tutors.map((tutor) => tutor.id), [
        'tutor-1',
        'tutor-2',
      ]);
      expect(cubit.state.hasMore, isFalse);
      await cubit.close();
    });

    test(
      'matches tutor names and subjects without case or accent sensitivity',
      () async {
        final repository = _FakeTutorRepository();
        final cubit = TutorSearchCubit(repository);
        await cubit.load();

        await cubit.updateSearchQuery('ALGeBRE');

        expect(cubit.state.visibleTutors.single.displayName, 'Maya Lin');
        await cubit.close();
      },
    );

    test(
      'loads the next page when the local query has no current match',
      () async {
        final repository = _FakeTutorRepository(twoPages: true);
        final cubit = TutorSearchCubit(repository);
        await cubit.load();

        await cubit.updateSearchQuery('marcus');

        expect(repository.searchCalls.map((call) => call.page), [1, 2]);
        expect(cubit.state.visibleTutors.single.displayName, 'Marcus Vance');
        await cubit.close();
      },
    );

    test('bounds local text search to five API pages', () async {
      final repository = _FakeTutorRepository(manyPages: true);
      final cubit = TutorSearchCubit(repository);
      await cubit.load();

      await cubit.updateSearchQuery('aucun résultat');

      expect(repository.searchCalls.map((call) => call.page), [1, 2, 3, 4, 5]);
      expect(cubit.state.visibleTutors, isEmpty);
      expect(cubit.state.hasMore, isTrue);
      await cubit.close();
    });

    test('exposes repository failures for retry UI', () async {
      final repository = _FakeTutorRepository(failSearch: true);
      final cubit = TutorSearchCubit(repository);

      await cubit.load();

      expect(cubit.state.failure?.kind, FailureKind.network);
      expect(cubit.state.tutors, isEmpty);
      await cubit.close();
    });
  });

  test('TutorProfileCubit loads public availability details', () async {
    final cubit = TutorProfileCubit(_FakeTutorRepository());
    await cubit.load('tutor-1');

    expect(cubit.state.profile?.availabilities.single.dayOfWeek, 4);
    expect(cubit.state.failure, isNull);
    await cubit.close();
  });
}

class _SearchCall {
  const _SearchCall(this.page, this.filters);
  final int page;
  final TutorSearchFilters filters;
}

class _FakeTutorRepository implements TutorSearchRepository {
  _FakeTutorRepository({
    this.twoPages = false,
    this.manyPages = false,
    this.failSearch = false,
  });

  final bool twoPages;
  final bool manyPages;
  final bool failSearch;
  final searchCalls = <_SearchCall>[];

  static const firstTutor = TutorCard(
    id: 'tutor-1',
    displayName: 'Maya Lin',
    bio: 'Mathématiques',
    subjects: [TutorSubject(id: 'subject-1', name: 'Algèbre')],
    averageRating: 4.9,
    reviewCount: 24,
  );
  static const secondTutor = TutorCard(
    id: 'tutor-2',
    displayName: 'Marcus Vance',
    bio: 'Informatique',
    subjects: [TutorSubject(id: 'subject-1', name: 'Algèbre')],
    averageRating: 4.7,
    reviewCount: 15,
  );

  @override
  Future<TutorPage> searchTutors({
    required int page,
    required TutorSearchFilters filters,
  }) async {
    searchCalls.add(_SearchCall(page, filters));
    if (failSearch) {
      throw const AppFailure(
        kind: FailureKind.network,
        message: 'Connexion impossible.',
      );
    }
    if (twoPages) {
      return TutorPage(
        items: [if (page == 1) firstTutor else secondTutor],
        page: page,
        limit: 1,
        total: 2,
      );
    }
    if (manyPages) {
      return TutorPage(
        items: const [firstTutor],
        page: page,
        limit: 20,
        total: 200,
      );
    }
    return TutorPage(
      items: const [firstTutor],
      page: page,
      limit: 20,
      total: 1,
    );
  }

  @override
  Future<List<SubjectOption>> subjects() async => const [
    SubjectOption(id: 'subject-1', name: 'Algèbre'),
  ];

  @override
  Future<List<UniversityOption>> universities() async => const [
    UniversityOption(id: 'university-1', name: 'Université de test'),
  ];

  @override
  Future<TutorProfile> tutorProfile(String id) async => const TutorProfile(
    id: 'tutor-1',
    displayName: 'Maya Lin',
    bio: 'Mathématiques',
    subjects: [TutorSubject(id: 'subject-1', name: 'Algèbre')],
    availabilities: [
      TutorAvailability(
        id: 'slot-1',
        dayOfWeek: 4,
        startTime: '14:00',
        endTime: '17:00',
        timeZone: 'Africa/Ouagadougou',
      ),
    ],
  );
}
