import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/features/tutor_profile/data/mock_tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/domain/tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/presentation/tutor_profile_cubit.dart';

void main() {
  test('loads empty draft, catalogue and availability state', () async {
    final cubit = TutorProfileCubit(MockTutorProfileRepository());
    await cubit.load(displayName: 'Nikie');
    expect(cubit.state.profile?.status, TutorProfileStatus.draft);
    expect(cubit.state.profile?.displayName, 'Nikie');
    expect(cubit.state.subjects, isNotEmpty);
    expect(cubit.state.slots, isEmpty);
    await cubit.close();
  });

  test('requires bio, subject and weekly availability to publish', () async {
    final cubit = TutorProfileCubit(MockTutorProfileRepository());
    await cubit.load(displayName: 'Nikie');
    await cubit.publish();
    expect(cubit.state.failure?.kind, FailureKind.validation);
    await cubit.saveProfile(
      displayName: 'Nikie',
      bio: 'Aide en maths',
      studyLevel: TutorStudyLevel.master,
    );
    expect(cubit.state.profile?.studyLevel, TutorStudyLevel.master);
    await cubit.saveSubjects(['math']);
    await cubit.addAvailability(
      dayOfWeek: 1,
      startTime: '09:00',
      endTime: '11:00',
      timeZone: 'Africa/Ouagadougou',
    );
    await cubit.addException(
      date: '2027-02-01',
      kind: 'BLOCK_DAY',
      timeZone: 'Africa/Ouagadougou',
    );
    await cubit.updateException('exception-1', date: '2027-02-02');
    expect(cubit.state.exceptions.single.date, '2027-02-02');
    await cubit.publish();
    expect(cubit.state.profile?.status, TutorProfileStatus.active);
    await cubit.updateAvailability(
      'slot-1',
      startTime: '10:00',
      endTime: '12:00',
    );
    expect(cubit.state.profile?.status, TutorProfileStatus.draft);
    expect(cubit.state.slots.single.startTime, '10:00');
    await cubit.close();
  });

  test('suspended profile has no owner publication transition', () async {
    final cubit = TutorProfileCubit(
      MockTutorProfileRepository(status: TutorProfileStatus.suspended),
    );
    await cubit.load(displayName: 'Nikie');
    await cubit.publish();
    expect(cubit.state.profile?.status, TutorProfileStatus.suspended);
    expect(cubit.state.failure?.kind, FailureKind.conflict);
    await cubit.close();
  });

  test('invalid profile fields are mapped to their form fields', () async {
    final cubit = TutorProfileCubit(MockTutorProfileRepository());
    await cubit.load(displayName: 'Nikie');
    await cubit.saveProfile(
      displayName: '',
      bio: 'x' * 5001,
      studyLevel: TutorStudyLevel.licence,
    );
    expect(
      cubit.state.failure?.fieldErrors.keys,
      containsAll(['displayName', 'bio']),
    );
    await cubit.close();
  });
}
