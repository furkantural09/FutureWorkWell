import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const int _idBreakReminder = 1001;
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings);

    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    tz.initializeTimeZones();
    _initialized = true;
  }

  static NotificationDetails _breakDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        'break',
        'Mola',
        channelDescription: 'Hatırlatmalar ve otomatik molalar',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
      ),
    );
  }

  static bool _isQuiet(DateTime dt, int startHour, int endHour) {
    if (startHour == endHour) return false;
    if (startHour < endHour) {
      return dt.hour >= startHour && dt.hour < endHour;
    }
    return dt.hour >= startHour || dt.hour < endHour;
  }

  static DateTime _nextAllowed(DateTime target, int startHour, int endHour) {
    if (!_isQuiet(target, startHour, endHour)) return target;
    if (startHour < endHour) {
      var candidate = DateTime(target.year, target.month, target.day, endHour);
      if (candidate.isBefore(target)) candidate = candidate.add(const Duration(days: 1));
      return candidate;
    } else {
      if (target.hour >= startHour) {
        return DateTime(target.year, target.month, target.day + 1, endHour);
      } else {
        return DateTime(target.year, target.month, target.day, endHour);
      }
    }
  }

  static Future<void> showAutoBreakNotification() async {
    await _plugin.show(
      0,
      'Mola Zamanı',
      '45 dakikadır çalışıyorsun. Egzersiz yap!',
      _breakDetails(),
    );
  }

  static Future<void> scheduleBreakReminder({
    required int intervalMinutes,
    bool respectQuietHours = true,
    int quietStartHour = 22,
    int quietEndHour = 7,
  }) async {
    final now = DateTime.now();
    var target = now.add(Duration(minutes: intervalMinutes));
    if (respectQuietHours) {
      target = _nextAllowed(target, quietStartHour, quietEndHour);
    }

    await cancelBreakReminder();
    await _plugin.zonedSchedule(
      _idBreakReminder,
      'Mola Zamanı',
      'Kısa bir egzersiz yap.',
      tz.TZDateTime.from(target, tz.local),
      _breakDetails(),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dateAndTime,
    );
  }

  static Future<void> cancelBreakReminder() async {
    await _plugin.cancel(_idBreakReminder);
  }
}
