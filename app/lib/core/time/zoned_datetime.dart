import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

bool _timeZonesInitialized = false;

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
