import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/features/tutor_profile/domain/tutor_profile_validator.dart';

void main() {
  test('profile name and biography follow API length rules', () {
    expect(TutorProfileValidator.displayName('  '), isNotNull);
    expect(TutorProfileValidator.displayName('N' * 120), isNull);
    expect(TutorProfileValidator.displayName('N' * 121), isNotNull);
    expect(TutorProfileValidator.bio(''), isNull);
    expect(TutorProfileValidator.bio('x' * 5000), isNull);
    expect(TutorProfileValidator.bio('x' * 5001), isNotNull);
  });

  test('weekly interval uses local HH:mm and end after start', () {
    expect(TutorProfileValidator.interval('09:00', '11:00'), isNull);
    expect(TutorProfileValidator.interval('11:00', '09:00'), isNotNull);
    expect(TutorProfileValidator.interval('9:00', '11:00'), isNotNull);
  });
}
