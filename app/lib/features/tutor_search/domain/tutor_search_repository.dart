import 'tutor.dart';

abstract interface class TutorSearchRepository {
  Future<TutorPage> searchTutors({
    required int page,
    required TutorSearchFilters filters,
  });

  Future<List<SubjectOption>> subjects();

  Future<TutorProfile> tutorProfile(String id);
}
