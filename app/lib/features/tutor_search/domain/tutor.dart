class TutorSubject {
  const TutorSubject({required this.id, required this.name, this.code});

  final String id;
  final String name;
  final String? code;
}

class TutorCard {
  const TutorCard({
    required this.id,
    required this.displayName,
    required this.bio,
    required this.subjects,
    this.averageRating,
    this.reviewCount,
    this.universityId,
    this.studyLevel,
    this.customSubjects = const [],
    this.isOwnProfile = false,
    this.avatarUrl,
  });

  final String id;
  final String displayName;
  final String bio;
  final String? universityId;
  final String? studyLevel;
  final List<String> customSubjects;
  final bool isOwnProfile;
  final String? avatarUrl;
  final List<TutorSubject> subjects;
  final double? averageRating;
  final int? reviewCount;
}

class TutorAvailability {
  const TutorAvailability({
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

class TutorProfile extends TutorCard {
  const TutorProfile({
    required super.id,
    required super.displayName,
    required super.bio,
    required super.subjects,
    super.averageRating,
    super.reviewCount,
    required this.availabilities,
    super.universityId,
    super.studyLevel,
    super.customSubjects,
    super.isOwnProfile,
    super.avatarUrl,
  });

  final List<TutorAvailability> availabilities;
}

class TutorSearchFilters {
  const TutorSearchFilters({this.subjectId, this.minRating, this.dayOfWeek});

  final String? subjectId;
  final double? minRating;
  final int? dayOfWeek;

  bool get hasActiveFilters =>
      subjectId != null || minRating != null || dayOfWeek != null;

  TutorSearchFilters copyWith({
    Object? subjectId = _unset,
    Object? minRating = _unset,
    Object? dayOfWeek = _unset,
  }) => TutorSearchFilters(
    subjectId: identical(subjectId, _unset)
        ? this.subjectId
        : subjectId as String?,
    minRating: identical(minRating, _unset)
        ? this.minRating
        : minRating as double?,
    dayOfWeek: identical(dayOfWeek, _unset)
        ? this.dayOfWeek
        : dayOfWeek as int?,
  );

  static const _unset = Object();
}

class TutorPage {
  const TutorPage({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
  });

  final List<TutorCard> items;
  final int page;
  final int limit;
  final int total;
}

class SubjectOption {
  const SubjectOption({required this.id, required this.name, this.code});

  final String id;
  final String name;
  final String? code;
}

class UniversityOption {
  const UniversityOption({required this.id, required this.name});

  final String id;
  final String name;
}
