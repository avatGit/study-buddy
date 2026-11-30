import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

bool _timeZonesInitialized = false;

const sessionSchedulingLeadTime = Duration(minutes: 5);

DateTime minimumSessionStart({DateTime? now}) =>
    (now ?? DateTime.now()).add(sessionSchedulingLeadTime);

DateTime sessionDateInZone(DateTime instant, String zoneName) {
  final local = dateTimeInZone(instant, zoneName);
  return DateTime(local.year, local.month, local.day);
}

TimeOfDay sessionTimeInZone(DateTime instant, String zoneName) {
  final local = dateTimeInZone(instant, zoneName);
  final roundUp =
      local.second > 0 || local.millisecond > 0 || local.microsecond > 0;
  final rounded = DateTime(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute + (roundUp ? 1 : 0),
  );
  return TimeOfDay(hour: rounded.hour, minute: rounded.minute);
}

DateTime utcDateTimeForZone(DateTime date, TimeOfDay time, String zoneName) {
  if (!_timeZonesInitialized) {
    timezone_data.initializeTimeZones();
    _timeZonesInitialized = true;
  }
  final zone = timezone.getLocation(zoneName);
  return timezone.TZDateTime(
    zone,
    date.year,
    date.month,
    date.day,
    time.hour,
    time.minute,
  ).toUtc();
}

DateTime dateTimeInZone(DateTime instant, String zoneName) {
  if (!_timeZonesInitialized) {
    timezone_data.initializeTimeZones();
    _timeZonesInitialized = true;
  }
  return timezone.TZDateTime.from(instant, timezone.getLocation(zoneName));
}
