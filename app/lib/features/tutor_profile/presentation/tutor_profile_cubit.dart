import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors/app_failure.dart';
import '../../tutor_search/domain/tutor.dart';
import '../domain/tutor_profile_repository.dart';
import '../domain/tutor_profile_validator.dart';

class TutorEditorState {
  const TutorEditorState({
    this.loading = false,
    this.saving = false,
    this.profile,
    this.subjects = const [],
    this.slots = const [],
    this.exceptions = const [],
    this.failure,
    this.success,
  });
  final bool loading;
  final bool saving;
  final OwnedTutorProfile? profile;
  final List<SubjectOption> subjects;
  final List<WeeklyAvailability> slots;
  final List<AvailabilityException> exceptions;
  final AppFailure? failure;
  final String? success;
  TutorEditorState copy({
    bool? loading,
    bool? saving,
    OwnedTutorProfile? profile,
    List<SubjectOption>? subjects,
    List<WeeklyAvailability>? slots,
    List<AvailabilityException>? exceptions,
    AppFailure? failure,
    String? success,
  }) => TutorEditorState(
    loading: loading ?? this.loading,
    saving: saving ?? this.saving,
    profile: profile ?? this.profile,
    subjects: subjects ?? this.subjects,
    slots: slots ?? this.slots,
    exceptions: exceptions ?? this.exceptions,
    failure: failure,
    success: success,
  );
}

class TutorProfileCubit extends Cubit<TutorEditorState> {
  TutorProfileCubit(this._repository) : super(const TutorEditorState());
  final TutorProfileRepository _repository;

  Future<void> load({required String displayName}) async {
    emit(state.copy(loading: true, failure: null));
    try {
      final values = await Future.wait<Object>([
        _repository.myProfile(displayName: displayName),
        _repository.subjects(),
        _repository.availabilities(),
        _repository.exceptions(),
      ]);
      emit(
        TutorEditorState(
          profile: values[0] as OwnedTutorProfile,
          subjects: values[1] as List<SubjectOption>,
          slots: values[2] as List<WeeklyAvailability>,
          exceptions: values[3] as List<AvailabilityException>,
        ),
      );
    } catch (error) {
      emit(state.copy(loading: false, failure: _failure(error)));
    }
  }

  Future<void> saveProfile({
    required String displayName,
    required String bio,
    required TutorStudyLevel studyLevel,
    String? universityId,
  }) {
    final errors = <String, String>{
      'displayName': ?TutorProfileValidator.displayName(displayName),
      'bio': ?TutorProfileValidator.bio(bio),
    };
    if (errors.isNotEmpty) {
      emit(
        state.copy(
          failure: AppFailure(
            kind: FailureKind.validation,
            message: 'Vérifie les champs indiqués.',
            fieldErrors: errors,
          ),
        ),
      );
      return Future.value();
    }
    return _run(() async {
      await _hideBeforeEditing();
      final profile = await _repository.saveProfile(
        displayName: displayName,
        bio: bio,
        studyLevel: studyLevel,
        universityId: universityId,
      );
      emit(state.copy(profile: profile, success: 'Profil enregistré.'));
    });
  }

  Future<void> saveSubjects(
    List<String> ids, {
    List<String> customSubjects = const [],
  }) => _run(() async {
    await _hideBeforeEditing();
    final profile = await _repository.saveSubjects(
      ids,
      customSubjects: customSubjects,
    );
    emit(state.copy(profile: profile, success: 'Matières enregistrées.'));
  });
  Future<void> addAvailability({
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    required String timeZone,
  }) {
    final error = TutorProfileValidator.interval(startTime, endTime);
    if (error != null) {
      emit(
        state.copy(
          failure: AppFailure(
            kind: FailureKind.validation,
            message: error,
            fieldErrors: {'endTime': error},
          ),
        ),
      );
      return Future.value();
    }
    return _run(() async {
      await _hideBeforeEditing();
      final item = await _repository.addAvailability(
        dayOfWeek: dayOfWeek,
        startTime: startTime,
        endTime: endTime,
        timeZone: timeZone,
      );
      emit(
        state.copy(
          slots: [...state.slots, item],
          success: 'Disponibilité ajoutée.',
        ),
      );
    });
  }

  Future<void> deleteAvailability(String id) => _run(() async {
    await _hideBeforeEditing();
    await _repository.deleteAvailability(id);
    emit(
      state.copy(
        slots: state.slots.where((item) => item.id != id).toList(),
        success: 'Disponibilité supprimée.',
      ),
    );
  });
  Future<void> updateAvailability(
    String id, {
    required String startTime,
    required String endTime,
  }) => _run(() async {
    await _hideBeforeEditing();
    final validation = TutorProfileValidator.interval(startTime, endTime);
    if (validation != null) throw FormatException(validation);
    final updated = await _repository.updateAvailability(
      id,
      startTime: startTime,
      endTime: endTime,
    );
    emit(
      state.copy(
        slots: state.slots
            .map((item) => item.id == id ? updated : item)
            .toList(),
        success: 'Disponibilité modifiée.',
      ),
    );
  });
  Future<void> addException({
    required String date,
    required String kind,
    required String timeZone,
    String? startTime,
    String? endTime,
  }) => _run(() async {
    final item = await _repository.addException(
      date: date,
      kind: kind,
      timeZone: timeZone,
      startTime: startTime,
      endTime: endTime,
    );
    emit(
      state.copy(
        exceptions: [...state.exceptions, item],
        success: 'Exception enregistrée.',
      ),
    );
  });
  Future<void> deleteException(String id) => _run(() async {
    await _repository.deleteException(id);
    emit(
      state.copy(
        exceptions: state.exceptions.where((item) => item.id != id).toList(),
        success: 'Exception supprimée.',
      ),
    );
  });
  Future<void> updateException(
    String id, {
    required String date,
    String? startTime,
    String? endTime,
  }) => _run(() async {
    final updated = await _repository.updateException(
      id,
      date: date,
      startTime: startTime,
      endTime: endTime,
    );
    emit(
      state.copy(
        exceptions: state.exceptions
            .map((item) => item.id == id ? updated : item)
            .toList(),
        success: 'Exception modifiée.',
      ),
    );
  });
  Future<void> publish() => _run(
    () async => emit(
      state.copy(
        profile: await _repository.publish(),
        success: 'Ton profil est publié.',
      ),
    ),
  );
  Future<void> unpublish() => _run(
    () async => emit(
      state.copy(
        profile: await _repository.unpublish(),
        success: 'Ton profil est masqué.',
      ),
    ),
  );

  Future<void> _hideBeforeEditing() async {
    if (state.profile?.status != TutorProfileStatus.active) return;
    final draft = await _repository.unpublish();
    emit(state.copy(profile: draft));
  }

  Future<void> _run(Future<void> Function() action) async {
    emit(state.copy(saving: true, failure: null, success: null));
    try {
      await action();
      if (!isClosed) emit(state.copy(saving: false));
    } catch (error) {
      if (!isClosed) emit(state.copy(saving: false, failure: _failure(error)));
    }
  }

  static AppFailure _failure(Object error) => error is AppFailure
      ? error
      : AppFailure(
          kind: error is StateError
              ? FailureKind.conflict
              : FailureKind.validation,
          message: error
              .toString()
              .replaceFirst('FormatException: ', '')
              .replaceFirst('Bad state: ', ''),
        );
}
