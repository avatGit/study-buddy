import 'tutor.dart';

abstract interface class TutorSearchRepository {
  Future<TutorPage> searchTutors({
    required int page,
    required TutorSearchFilters filters,
  });

  Future<List<SubjectOption>> subjects();

  Future<List<UniversityOption>> universities();

  Future<TutorProfile> tutorProfile(String id);
}
