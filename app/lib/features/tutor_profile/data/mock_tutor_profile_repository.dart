import '../../tutor_search/domain/tutor.dart';
import '../domain/tutor_profile_repository.dart';

class MockTutorProfileRepository implements TutorProfileRepository {
  MockTutorProfileRepository({
    TutorProfileStatus status = TutorProfileStatus.draft,
    bool hasProfile = true,
  }) : _profile = OwnedTutorProfile(
         id: 'mock-owner-profile',
         displayName: 'Nikie',
         bio: '',
         subjectIds: const [],
         status: status,
       ),
       _hasProfile = hasProfile;
  OwnedTutorProfile _profile;
  bool _hasProfile;
  final List<String> _subjectIds = [];
  final List<WeeklyAvailability> _slots = [];
  final List<AvailabilityException> _exceptions = [];
  static const _catalogue = [
    SubjectOption(id: 'math', name: 'Mathématiques', code: 'MATH'),
    SubjectOption(id: 'physics', name: 'Physique', code: 'PHYS'),
    SubjectOption(id: 'computer-science', name: 'Informatique', code: 'INFO'),
  ];
  @override
  Future<OwnedTutorProfile?> existingProfile() async =>
      _hasProfile ? _profile : null;

  @override
  Future<OwnedTutorProfile> myProfile({required String displayName}) async {
    _hasProfile = true;
    if (_profile.displayName.isEmpty) {
      _profile = _profile.copy(displayName: displayName);
    }
    return _profile;
  }

  @override
  Future<List<SubjectOption>> subjects() async => _catalogue;
  @override
  Future<List<WeeklyAvailability>> availabilities() async =>
      List.unmodifiable(_slots);
  @override
  Future<List<AvailabilityException>> exceptions() async =>
      List.unmodifiable(_exceptions);
  @override
  Future<OwnedTutorProfile> saveProfile({
    required String displayName,
    required String bio,
    required TutorStudyLevel studyLevel,
    String? universityId,
  }) async {
    _hasProfile = true;
    _profile = _profile.copy(
      displayName: displayName.trim(),
      bio: bio.trim(),
      studyLevel: studyLevel,
      universityId: universityId,
    );
    return _profile;
  }

  @override
  Future<OwnedTutorProfile> saveSubjects(
    List<String> subjectIds, {
    List<String> customSubjects = const [],
  }) async {
    final cleanedCustom = customSubjects
        .map((name) => name.trim().replaceAll(RegExp(r'\s+'), ' '))
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
    if (subjectIds.toSet().length != subjectIds.length ||
        subjectIds.length + cleanedCustom.length > 5 ||
        cleanedCustom.map((name) => name.toLowerCase()).toSet().length !=
            cleanedCustom.length ||
        subjectIds.any(
          (id) => !_catalogue.any((subject) => subject.id == id),
        )) {
      throw const FormatException('Choisis des matières actives du catalogue.');
    }
    _subjectIds
      ..clear()
      ..addAll(subjectIds);
    _hasProfile = true;
    _profile = _profile.copy(
      subjectIds: List.unmodifiable(_subjectIds),
      customSubjects: cleanedCustom,
    );
    return _profile;
  }

  @override
  Future<WeeklyAvailability> addAvailability({
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    required String timeZone,
  }) async {
    if (!_validTime(startTime) ||
        !_validTime(endTime) ||
        startTime.compareTo(endTime) >= 0) {
      throw const FormatException(
        'L’heure de fin doit être après l’heure de début.',
      );
    }
    if (_slots.any(
      (slot) =>
          slot.dayOfWeek == dayOfWeek &&
          startTime.compareTo(slot.endTime) < 0 &&
          slot.startTime.compareTo(endTime) < 0,
    )) {
      throw StateError('Cette disponibilité chevauche un autre créneau.');
    }
    final item = WeeklyAvailability(
      id: 'slot-${_slots.length + 1}',
      dayOfWeek: dayOfWeek,
      startTime: startTime,
      endTime: endTime,
      timeZone: timeZone,
    );
    _slots.add(item);
    return item;
  }

  @override
  Future<void> deleteAvailability(String id) async =>
      _slots.removeWhere((item) => item.id == id);

  @override
  Future<WeeklyAvailability> updateAvailability(
    String id, {
    required String startTime,
    required String endTime,
  }) async {
    if (!_validTime(startTime) ||
        !_validTime(endTime) ||
        startTime.compareTo(endTime) >= 0) {
      throw const FormatException(
        'L’heure de fin doit être après l’heure de début.',
      );
    }
    final index = _slots.indexWhere((item) => item.id == id);
    if (index < 0) throw StateError('Créneau indisponible.');
    final previous = _slots[index];
    if (_slots.any(
      (slot) =>
          slot.id != id &&
          slot.dayOfWeek == previous.dayOfWeek &&
          startTime.compareTo(slot.endTime) < 0 &&
          slot.startTime.compareTo(endTime) < 0,
    )) {
      throw StateError('Cette disponibilité chevauche un autre créneau.');
    }
    final updated = WeeklyAvailability(
      id: id,
      dayOfWeek: previous.dayOfWeek,
      startTime: startTime,
      endTime: endTime,
      timeZone: previous.timeZone,
    );
    _slots[index] = updated;
    return updated;
  }

  @override
  Future<AvailabilityException> addException({
    required String date,
    required String kind,
    required String timeZone,
    String? startTime,
    String? endTime,
  }) async {
    _validateExceptionDate(date);
    if (kind != 'BLOCK_DAY' && kind != 'BLOCK_TIME') {
      throw const FormatException('Choisis un type d’exception valide.');
    }
    if (kind == 'BLOCK_TIME' &&
        (startTime == null ||
            endTime == null ||
            startTime.compareTo(endTime) >= 0)) {
      throw const FormatException('Vérifie les horaires de l’exception.');
    }
    final item = AvailabilityException(
      id: 'exception-${_exceptions.length + 1}',
      date: date,
      kind: kind,
      timeZone: timeZone,
      startTime: startTime,
      endTime: endTime,
    );
    _exceptions.add(item);
    return item;
  }

  @override
  Future<void> deleteException(String id) async =>
      _exceptions.removeWhere((item) => item.id == id);

  @override
  Future<AvailabilityException> updateException(
    String id, {
    required String date,
    String? startTime,
    String? endTime,
  }) async {
    _validateExceptionDate(date);
    final index = _exceptions.indexWhere((item) => item.id == id);
    if (index < 0) throw StateError('Exception indisponible.');
    final previous = _exceptions[index];
    if (previous.kind == 'BLOCK_TIME' &&
        (startTime == null ||
            endTime == null ||
            !_validTime(startTime) ||
            !_validTime(endTime) ||
            startTime.compareTo(endTime) >= 0)) {
      throw const FormatException('Vérifie les horaires de l’exception.');
    }
    final updated = AvailabilityException(
      id: id,
      date: date,
      kind: previous.kind,
      timeZone: previous.timeZone,
      startTime: startTime,
      endTime: endTime,
    );
    _exceptions[index] = updated;
    return updated;
  }

  @override
  Future<OwnedTutorProfile> publish() async {
    if (_profile.status != TutorProfileStatus.draft) {
      throw StateError('Seul un brouillon peut être publié.');
    }
    if (_profile.bio.trim().isEmpty ||
        _profile.subjectIds.isEmpty ||
        _slots.isEmpty) {
      throw const FormatException(
        'Ajoute une biographie, une matière et une disponibilité pour publier.',
      );
    }
    _profile = _profile.copy(status: TutorProfileStatus.active);
    return _profile;
  }

  @override
  Future<OwnedTutorProfile> unpublish() async {
    if (_profile.status != TutorProfileStatus.active) {
      throw StateError('Seul un profil publié peut être masqué.');
    }
    _profile = _profile.copy(status: TutorProfileStatus.draft);
    return _profile;
  }

  static bool _validTime(String value) =>
      RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(value);

  static void _validateExceptionDate(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null || parsed.toIso8601String().substring(0, 10) != value) {
      throw const FormatException(
        'Saisis une date valide au format AAAA-MM-JJ.',
      );
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (value.compareTo(today) < 0) {
      throw const FormatException('La date doit être aujourd’hui ou future.');
    }
  }
}

extension on OwnedTutorProfile {
  OwnedTutorProfile copy({
    String? displayName,
    String? bio,
    String? universityId,
    List<String>? subjectIds,
    List<String>? customSubjects,
    TutorProfileStatus? status,
    TutorStudyLevel? studyLevel,
  }) => OwnedTutorProfile(
    id: id,
    displayName: displayName ?? this.displayName,
    bio: bio ?? this.bio,
    universityId: universityId ?? this.universityId,
    subjectIds: subjectIds ?? this.subjectIds,
    customSubjects: customSubjects ?? this.customSubjects,
    status: status ?? this.status,
    studyLevel: studyLevel ?? this.studyLevel,
  );
}
