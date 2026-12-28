import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/household.dart';
import '../models/reminder_plan.dart';

/// Schedules the household's reminders as local notifications, so no paid
/// server is needed. Each person chooses whether their phone shows them. They are refreshed whenever the app sees the household change.
class ReminderService {
  ReminderService._();
  static final instance = ReminderService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;
  Future<void> _queue = Future.value();

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      // Permission is asked for only when reminders are switched on.
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('reminders.enabled') ?? false;
  }

  Future<void> setEnabled(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('reminders.enabled', on);
  }

  /// Returns false if the user refuses notifications.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await _init();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(alert: true, sound: true) ?? false;
    }
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// Replaces all pending reminders with ones for [uid] in [household].
  Future<void> sync(Household household, String uid) => _enqueue(() async {
    await _plugin.cancelAll();
    final enabled = await isEnabled();
    final me = household.memberForUid(uid);
    if (!enabled || me == null) return;

    final plan = planReminders(household, me.id, DateTime.now());
    for (var i = 0; i < plan.length; i++) {
      await _plugin.zonedSchedule(
        id: i,
        title: plan[i].title,
        body: plan[i].body,
        // An absolute instant, so UTC is enough here.
        scheduledDate: tz.TZDateTime.from(plan[i].when, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('chores', 'Chore reminders'),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  });

  Future<void> cancelAll() => _enqueue(_plugin.cancelAll);

  /// Runs jobs one at a time so two refreshes never interleave. A failure is
  /// reported but must not break the app or later refreshes.
  Future<void> _enqueue(Future<void> Function() job) {
    if (!supported) return Future.value();
    return _queue = _queue.then((_) async {
      try {
        await _init();
        await job();
      } catch (e, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(exception: e, stack: stack),
        );
      }
    });
  }
}
