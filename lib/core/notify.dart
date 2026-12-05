// Phone notifications: workout reminders, meet countdown and "rest over".
// Android only; on other platforms every call does nothing.
//
// Reminders are rebuilt from the data whenever it changes (see [Notifications.sync]),
// so moving a workout, finishing it or changing the meet date updates them.
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../l10n/l10n.dart';
import 'calc.dart';
import 'models.dart';
import 'store.dart';

/// One notification to schedule. [id] ranges: 1 = rest, 100+ = meet, 1000+ = workouts.
typedef PlannedReminder = ({int id, DateTime when, String title, String body});

const _restId = 1;
const _firstScheduledId = 100;

/// Workout and meet reminders for the next two weeks, from the lifter's data.
/// Pure: no plugin calls, so it can be tested.
List<PlannedReminder> planReminders(AppStore store, DateTime now, String lang) {
  final n = store.notify;
  final out = <PlannedReminder>[];
  String t(String en, [Map<String, Object?> args = const {}]) => trNow(lang, en, args);
  DateTime at(String iso) {
    final d = parseIso(iso);
    return DateTime(d.year, d.month, d.day, n.minuteOfDay ~/ 60, n.minuteOfDay % 60);
  }

  final today = isoDate(now);

  if (n.workouts) {
    final p = store.active;
    if (p != null) {
      // One reminder per training day, naming its competition lifts.
      final byDay = <String, List<Workout>>{};
      for (final w in p.workouts) {
        if (w.completed || w.date.isEmpty) continue;
        final days = daysBetween(today, w.date);
        if (days < 0 || days > 13) continue;
        byDay.putIfAbsent(w.date, () => []).add(w);
      }
      final dates = byDay.keys.toList()..sort();
      var id = 1000;
      for (final d in dates) {
        final when = at(d);
        if (!when.isAfter(now)) continue;
        final list = byDay[d]!;
        final lifts = [
          for (final l in kLifts)
            if (list.any((w) => w.exercises.any((e) => e.lift == l))) t(kLiftNames[l]!)
        ];
        final title = lifts.isEmpty
            ? t('Training day today')
            : t('{lifts} day today', {'lifts': lifts.join(lang == 'ar' ? ' و' : ' & ')});
        final exercises = list.fold<int>(0, (a, w) => a + w.exercises.length);
        final body = '${list.map((w) => t(w.title)).join(' · ')} · ${t('{n} exercises', {'n': exercises})}';
        out.add((id: id++, when: when, title: title, body: body));
      }
    }
  }

  if (n.meet) {
    final m = store.currentMeet;
    if (m != null && m.date.isNotEmpty && daysBetween(today, m.date) >= 0) {
      // 24-hour weigh-ins are the day before the meet; 2-hour ones are on meet day.
      final weighIn = m.weighIn == '24h' ? addDays(m.date, -1) : m.date;
      final items = <(String, String, String)>[
        (addDays(m.date, -7), t('{name} in 7 days', {'name': m.name}), t('Check your attempts and your weigh-in plan.')),
        (addDays(weighIn, -3), t('Weigh-in in 3 days'), t('{name} · stay on your weight plan.', {'name': m.name})),
        (
          addDays(m.date, -1),
          t('{name} is tomorrow', {'name': m.name}),
          m.weighIn == '24h' ? t('Weigh-in is today. Pack your bag and check the checklist.') : t('Pack your bag and check the checklist.'),
        ),
        (m.date, t('Meet day. Good luck.'), m.name),
      ];
      var id = 100;
      for (final (date, title, body) in items) {
        final when = at(date);
        if (when.isAfter(now)) out.add((id: id, when: when, title: title, body: body));
        id++;
      }
    }
  }
  return out;
}

class Notifications {
  Notifications._();
  static final instance = Notifications._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String _lastSignature = '';

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static const _reminders = AndroidNotificationDetails(
    'reminders',
    'Training reminders',
    channelDescription: 'Workout days and meet countdown',
    color: Color(0xFFC8102E),
  );

  static const _rest = AndroidNotificationDetails(
    'rest',
    'Rest timer',
    channelDescription: 'Tells you when rest between sets is over',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.alarm,
    color: Color(0xFFC8102E),
  );

  Future<void> init() async {
    if (!supported || _ready) return;
    try {
      await _plugin.initialize(
        // The status bar needs a one-colour silhouette; the launcher's monochrome layer is one.
        settings: const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_launcher_monochrome')),
      );
      _ready = true;
    } catch (e) {
      debugPrint('notifications: init failed: $e');
    }
  }

  /// Asks Android for permission to show notifications (Android 13+). True when allowed.
  Future<bool> requestPermission() async {
    await init();
    if (!_ready) return false;
    final ok = await _android?.requestNotificationsPermission();
    return ok ?? (await _android?.areNotificationsEnabled() ?? false);
  }

  Future<bool> enabled() async {
    await init();
    if (!_ready) return false;
    return await _android?.areNotificationsEnabled() ?? false;
  }

  /// Whether "rest over" can arrive on the second (exact alarms). Without it
  /// Android may deliver it up to a minute or two late.
  Future<bool> canExact() async {
    await init();
    if (!_ready) return false;
    return await _android?.canScheduleExactNotifications() ?? false;
  }

  Future<void> requestExact() async {
    await init();
    if (_ready) await _android?.requestExactAlarmsPermission();
  }

  /// Rebuilds workout and meet reminders. Cheap to call often: it does nothing
  /// when the plan hasn't changed since the last call.
  Future<void> sync(AppStore store, {bool force = false}) async {
    if (!supported || store.readOnly || !store.loaded) return;
    final now = DateTime.now();
    final plan = planReminders(store, now, dateLang);
    final sig = '${isoDate(now)}|${plan.map((r) => '${r.id}@${r.when}:${r.title}:${r.body}').join('|')}';
    if (!force && sig == _lastSignature) return;
    _lastSignature = sig;
    await init();
    if (!_ready) return;
    try {
      for (final r in await _plugin.pendingNotificationRequests()) {
        if (r.id >= _firstScheduledId) await _plugin.cancel(id: r.id);
      }
      for (final r in plan) {
        await _plugin.zonedSchedule(
          id: r.id,
          scheduledDate: tz.TZDateTime.from(r.when, tz.UTC),
          notificationDetails: const NotificationDetails(android: _reminders),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: r.title,
          body: r.body,
        );
      }
    } catch (e) {
      debugPrint('notifications: sync failed: $e');
      _lastSignature = '';
    }
  }

  /// Shows "Rest over" at [end], even if the app is in the background.
  Future<void> scheduleRest(AppStore store, DateTime end, {String? title, String? body}) async {
    if (!supported || !store.notify.rest || store.readOnly) return;
    await init();
    if (!_ready || !end.isAfter(DateTime.now())) return;
    try {
      await _plugin.zonedSchedule(
        id: _restId,
        scheduledDate: tz.TZDateTime.from(end, tz.UTC),
        notificationDetails: const NotificationDetails(android: _rest),
        androidScheduleMode:
            await canExact() ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        title: title ?? trNow(dateLang, 'Rest over'),
        body: body ?? trNow(dateLang, 'Time for your next set.'),
      );
    } catch (e) {
      debugPrint('notifications: rest failed: $e');
    }
  }

  Future<void> cancelRest() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: _restId);
    } catch (_) {}
  }

  /// Shows a test notification right away.
  Future<void> test() async {
    await init();
    if (!_ready) return;
    await _plugin.show(
      id: 2,
      title: trNow(dateLang, 'Reminders are on'),
      body: trNow(dateLang, 'This is how training reminders will look.'),
      notificationDetails: const NotificationDetails(android: _reminders),
    );
  }
}
