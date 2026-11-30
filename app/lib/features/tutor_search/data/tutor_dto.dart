import '../domain/tutor.dart';

class TutorDto {
  const TutorDto(this.json);

  final Map json;

  TutorCard toCard() => TutorCard(
    id: _string(json, 'id'),
    displayName: _string(json, 'displayName'),
    bio: _string(json, 'bio'),
    universityId: json['universityId'] as String?,
    studyLevel: json['studyLevel'] as String?,
    customSubjects: (json['customSubjects'] as List? ?? const [])
        .whereType<String>()
        .toList(growable: false),
    isOwnProfile: json['isOwnProfile'] == true,
    avatarUrl: json['avatarUrl'] as String?,
    subjects: _subjects(json['subjects']),
    averageRating: _nullableNumber(json['averageRating']),
    reviewCount: _nullableInteger(json['reviewCount']),
  );

  TutorProfile toProfile() {
    final card = toCard();
    final rawAvailability = json['availabilities'];
    if (rawAvailability is! List) {
      throw const FormatException('Missing tutor availability list');
    }
    return TutorProfile(
      id: card.id,
      displayName: card.displayName,
      bio: card.bio,
      universityId: card.universityId,
      studyLevel: card.studyLevel,
      avatarUrl: card.avatarUrl,
      subjects: card.subjects,
      averageRating: _nullableNumber(json['averageRating']),
      reviewCount: _nullableInteger(json['reviewCount']),
      availabilities: rawAvailability
          .whereType<Map>()
          .map((item) {
            return TutorAvailability(
              id: _string(item, 'id'),
              dayOfWeek: _integer(item['dayOfWeek']),
              startTime: _string(item, 'startTime'),
              endTime: _string(item, 'endTime'),
              timeZone: _string(item, 'timeZone'),
            );
          })
          .toList(growable: false),
    );
  }

  static List<TutorSubject> _subjects(Object? value) {
    if (value is! List) throw const FormatException('Missing tutor subjects');
    return value
        .whereType<Map>()
        .map((item) {
          return TutorSubject(
            id: _string(item, 'id'),
            name: _string(item, 'name'),
            code: item['code'] as String?,
          );
        })
        .toList(growable: false);
  }

  static String _string(Map value, String key) {
    final field = value[key];
    if (field is! String) throw FormatException('Missing $key');
    return field;
  }

  static double? _nullableNumber(Object? value) =>
      value is num ? value.toDouble() : null;
  static int? _nullableInteger(Object? value) =>
      value is num ? value.toInt() : null;
  static int _integer(Object? value) {
    if (value is num) return value.toInt();
    throw const FormatException('Invalid integer field');
  }
}

class SubjectDto {
  const SubjectDto(this.json);
  final Map json;

  SubjectOption toEntity() => SubjectOption(
    id: TutorDto._string(json, 'id'),
    name: TutorDto._string(json, 'name'),
    code: json['code'] as String?,
  );
}
