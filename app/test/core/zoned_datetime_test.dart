import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/core/time/zoned_datetime.dart';

void main() {
  test('minimum session start adds the five-minute testing lead time', () {
    final now = DateTime.utc(2026, 11, 30, 12, 0, 30);

    expect(
      minimumSessionStart(now: now),
      DateTime.utc(2026, 11, 30, 12, 5, 30),
    );
  });

  test('minimum date and time use the selected session timezone', () {
    final now = DateTime.utc(2026, 11, 30, 23, 57);
    final minimum = minimumSessionStart(now: now);

    expect(
      sessionDateInZone(minimum, 'Africa/Ouagadougou'),
      DateTime(2026, 12, 1),
    );
    expect(
      sessionTimeInZone(minimum, 'Africa/Ouagadougou'),
      const TimeOfDay(hour: 0, minute: 2),
    );
  });

  test('minimum session time rounds up to a selectable minute', () {
    final minimum = DateTime.utc(2026, 11, 30, 12, 5, 1);

    expect(
      sessionTimeInZone(minimum, 'UTC'),
      const TimeOfDay(hour: 12, minute: 6),
    );
  });
}
