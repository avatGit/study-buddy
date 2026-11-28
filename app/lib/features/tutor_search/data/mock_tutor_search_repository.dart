import '../domain/tutor.dart';
import '../domain/tutor_search_repository.dart';

class MockTutorSearchRepository implements TutorSearchRepository {
  static const _math = SubjectOption(
    id: '670000000000000000000002',
    name: 'Mathématiques',
    code: 'MATH',
  );
  static const _physicsOption = SubjectOption(
    id: '670000000000000000000003',
    name: 'Physique',
    code: 'PHYS',
  );
  static const _physics = TutorSubject(
    id: '670000000000000000000003',
    name: 'Physique',
    code: 'PHYS',
  );
  static const _algebra = TutorSubject(
    id: '670000000000000000000002',
    name: 'Algèbre linéaire',
    code: 'MATH',
  );
  static const _calculus = TutorSubject(
    id: '670000000000000000000004',
    name: 'Calcul différentiel',
    code: 'CALC',
  );
  static const _algorithms = TutorSubject(
    id: '670000000000000000000005',
    name: 'Algorithmique',
    code: 'COMP',
  );

  static const _tutors = [
    TutorCard(
      id: '670000000000000000000021',
      displayName: 'Maya Lin',
      bio:
          'Diplômée en mathématiques appliquées, elle aide à comprendre les concepts et à préparer les examens.',
      universityId: '670000000000000000000001',
      subjects: [_algebra, _calculus],
      averageRating: 4.9,
      reviewCount: 24,
    ),
    TutorCard(
      id: '670000000000000000000022',
      displayName: 'Marcus Vance',
      bio:
          'Étudiant en informatique, il accompagne les apprenants en algorithmique et en mathématiques.',
      subjects: [_algebra, _algorithms],
      averageRating: 4.7,
      reviewCount: 15,
    ),
    TutorCard(
      id: '670000000000000000000023',
      displayName: 'Samira Diallo',
      bio: 'Tutorat de physique adapté à ton rythme et à tes objectifs.',
      subjects: [_physics],
      averageRating: 0,
      reviewCount: 0,
    ),
  ];

  @override
  Future<TutorPage> searchTutors({
    required int page,
    required TutorSearchFilters filters,
  }) async {
    final items = _tutors
        .where((tutor) {
          if (filters.subjectId != null &&
              !tutor.subjects.any(
                (subject) => subject.id == filters.subjectId,
              )) {
            return false;
          }
          if (filters.minRating != null &&
              (tutor.averageRating ?? 0) < filters.minRating!) {
            return false;
          }
          if (filters.dayOfWeek != null &&
              tutorProfileFor(tutor.id).availabilities.every(
                (availability) => availability.dayOfWeek != filters.dayOfWeek,
              )) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
    const limit = 20;
    final start = (page - 1) * limit;
    final end = (start + limit).clamp(0, items.length);
    return TutorPage(
      items: items.skip(start).take(end - start).toList(growable: false),
      page: page,
      limit: limit,
      total: items.length,
    );
  }

  @override
  Future<List<SubjectOption>> subjects() async => const [_math, _physicsOption];

  @override
  Future<List<UniversityOption>> universities() async => const [
    UniversityOption(
      id: '670000000000000000000001',
      name: 'Université de démonstration',
    ),
  ];

  @override
  Future<TutorProfile> tutorProfile(String id) async =>
      tutorProfileFor(_tutors.firstWhere((tutor) => tutor.id == id).id);

  static TutorProfile tutorProfileFor(String id) {
    final tutor = _tutors.firstWhere((item) => item.id == id);
    return TutorProfile(
      id: tutor.id,
      displayName: tutor.displayName,
      bio: tutor.bio,
      universityId: tutor.universityId,
      subjects: tutor.subjects,
      averageRating: tutor.averageRating,
      reviewCount: tutor.reviewCount,
      availabilities: switch (id) {
        '670000000000000000000021' => const [
          TutorAvailability(
            id: '670000000000000000000031',
            dayOfWeek: 4,
            startTime: '14:00',
            endTime: '17:00',
            timeZone: 'Africa/Ouagadougou',
          ),
          TutorAvailability(
            id: '670000000000000000000032',
            dayOfWeek: 5,
            startTime: '10:00',
            endTime: '13:00',
            timeZone: 'Africa/Ouagadougou',
          ),
        ],
        '670000000000000000000022' => const [
          TutorAvailability(
            id: '670000000000000000000033',
            dayOfWeek: 4,
            startTime: '18:00',
            endTime: '20:00',
            timeZone: 'Africa/Ouagadougou',
          ),
        ],
        _ => const <TutorAvailability>[],
      },
    );
  }
}
