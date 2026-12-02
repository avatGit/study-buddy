import '../../tutor_search/domain/tutor.dart';

enum TutorProfileStatus { draft, active, suspended }

enum TutorStudyLevel { licence, master, doctorat }

String tutorStudyLevelLabel(TutorStudyLevel level) => switch (level) {
  TutorStudyLevel.licence => 'Licence',
  TutorStudyLevel.master => 'Master',
  TutorStudyLevel.doctorat => 'Doctorat',
};

extension TutorStudyLevelWire on TutorStudyLevel {
  String get wireValue => switch (this) {
    TutorStudyLevel.licence => 'LICENCE',
    TutorStudyLevel.master => 'MASTER',
    TutorStudyLevel.doctorat => 'DOCTORAT',
  };

  static TutorStudyLevel? parse(Object? value) => switch (value) {
    'LICENCE' => TutorStudyLevel.licence,
    'MASTER' => TutorStudyLevel.master,
    'DOCTORAT' => TutorStudyLevel.doctorat,
    _ => null,
  };
}

extension TutorProfileStatusWire on TutorProfileStatus {
  String get wireValue => switch (this) {
    TutorProfileStatus.draft => 'DRAFT',
    TutorProfileStatus.active => 'ACTIVE',
    TutorProfileStatus.suspended => 'SUSPENDED',
  };

  static TutorProfileStatus parse(Object? value) => switch (value) {
    'ACTIVE' => TutorProfileStatus.active,
    'SUSPENDED' => TutorProfileStatus.suspended,
    _ => TutorProfileStatus.draft,
  };
}

class OwnedTutorProfile {
  const OwnedTutorProfile({
    required this.id,
    required this.displayName,
    required this.bio,
    required this.subjectIds,
    required this.status,
    this.customSubjects = const [],
    this.studyLevel,
    this.universityId,
  });

  final String id;
  final String displayName;
  final String bio;
  final String? universityId;
  final List<String> subjectIds;
  final List<String> customSubjects;
  final TutorProfileStatus status;
  final TutorStudyLevel? studyLevel;

  List<String> get missingRequirements => [
    if (bio.trim().isEmpty) 'Une biographie',
    if (subjectIds.isEmpty) 'Au moins une matière',
  ];
}

class WeeklyAvailability {
  const WeeklyAvailability({
    required this.id,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    required this.timeZone,
  });
  final String id;
  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final String timeZone;
}

class AvailabilityException {
  const AvailabilityException({
    required this.id,
    required this.date,
    required this.kind,
    required this.timeZone,
    this.startTime,
    this.endTime,
  });
  final String id;
  final String date;
  final String kind;
  final String timeZone;
  final String? startTime;
  final String? endTime;
}

abstract interface class TutorProfileRepository {
  Future<OwnedTutorProfile?> existingProfile();
  Future<OwnedTutorProfile> myProfile({required String displayName});
  Future<List<SubjectOption>> subjects();
  Future<List<WeeklyAvailability>> availabilities();
  Future<List<AvailabilityException>> exceptions();
  Future<OwnedTutorProfile> saveProfile({
    required String displayName,
    required String bio,
    required TutorStudyLevel studyLevel,
    String? universityId,
  });
  Future<OwnedTutorProfile> saveSubjects(
    List<String> subjectIds, {
    List<String> customSubjects = const [],
  });
  Future<WeeklyAvailability> addAvailability({
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    required String timeZone,
  });
  Future<void> deleteAvailability(String id);
  Future<WeeklyAvailability> updateAvailability(
    String id, {
    required String startTime,
    required String endTime,
  });
  Future<AvailabilityException> addException({
    required String date,
    required String kind,
    required String timeZone,
    String? startTime,
    String? endTime,
  });
  Future<void> deleteException(String id);
  Future<AvailabilityException> updateException(
    String id, {
    required String date,
    String? startTime,
    String? endTime,
  });
  Future<OwnedTutorProfile> publish();
  Future<OwnedTutorProfile> unpublish();
}
