import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'db.dart';
import 'models.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse r) {
  DartPluginRegistrant.ensureInitialized();
  NotificationService.handleResponse(r, background: true);
}

/// نظام أرقام الإشعارات (لكل مهمة 1000 رقم):
/// 1..7   = التذكير المتكرر (يومي/أسبوعي)
/// 10..69 = مواعيد منفردة
/// 90     = تذكير مؤجل
/// 100 + (رقم اليوم بالأسبوع * 10) + (1..3) = إشعارات المتابعة
class NotificationService {
  static bool _ready = false;
  static bool _busy = false;
  static bool _again = false;
  static Timer? _debounce;
  static NotificationResponse? _launchResponse;
  static final Map<String, DateTime> _handled = {};

  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'tasks_v1',
      'تنبيهات المهام',
      channelDescription: 'تذكيرات المهام اليومية مع أزرار الإجابة',
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction('done', 'نعم', cancelNotification: true),
        AndroidNotificationAction('missed', 'لا',
            showsUserInterface: true, cancelNotification: true),
        AndroidNotificationAction('postpone', 'تأجيل',
            showsUserInterface: true, cancelNotification: true),
      ],
    ),
  );

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Riyadh'));
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (r) => handleResponse(r, background: false),
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    final canExact = await android?.canScheduleExactNotifications();
    if (canExact == false) {
      await android?.requestExactAlarmsPermission();
    }

    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _launchResponse = launch!.notificationResponse;
    }

    _ready = true;
    await rescheduleAll();
  }

  static Future<void> handleLaunch() async {
    final r = _launchResponse;
    _launchResponse = null;
    if (r != null) await handleResponse(r, background: false);
  }

  // ---------- الاستجابة لأزرار الإشعار ----------

  static String _occurrenceDate(Task t) {
    final n = DateTime.now();
    final due = DateTime(n.year, n.month, n.day, t.hour, t.minute);
    final d = n.isBefore(due)
        ? DateTime(n.year, n.month, n.day - 1)
        : DateTime(n.year, n.month, n.day);
    return dateKey(d);
  }

  static Future<void> _cancelFollowups(int taskId, String date) async {
    final wd = parseDateKey(date).weekday;
    for (var k = 1; k <= 3; k++) {
      await _plugin.cancel(taskId * 1000 + 100 + wd * 10 + k);
    }
  }

  static Future<void> handleResponse(NotificationResponse r,
      {required bool background}) async {
    try {
      final payload = r.payload;
      final actionId = r.actionId;
      if (payload == null || actionId == null || actionId.isEmpty) return;

      final key = '${r.id}-$actionId-$payload';
      final now = DateTime.now();
      final last = _handled[key];
      if (last != null && now.difference(last).inSeconds < 5) return;
      _handled[key] = now;

      final parts = payload.split('|');
      final taskId = int.tryParse(parts[0]);
      if (taskId == null) return;

      final tasks = await AppDb.instance.allTasks();
      Task? task;
      for (final t in tasks) {
        if (t.id == taskId) task = t;
      }
      if (task == null) return;

      final date = (parts.length > 1 && parts[1].isNotEmpty)
          ? parts[1]
          : _occurrenceDate(task);

      // أي رد يوقف إشعارات المتابعة المعلّقة لهذا اليوم
      await _cancelFollowups(taskId, date);

      if (actionId == 'done') {
        await AppDb.instance.saveResponse(taskId, date, 'done');
        await _plugin.cancel(taskId * 1000 + 90);
        if (!background) dataVersion.value++;
      } else if (actionId == 'missed') {
        if (!background) await _askReason(task, date);
      } else if (actionId == 'postpone') {
        if (!background) await _askPostpone(task, date);
      }
    } catch (e) {
      debugPrint('handleResponse error: $e');
    }
  }

  static Future<BuildContext?> _waitContext() async {
    for (var i = 0; i < 30; i++) {
      final c = navigatorKey.currentContext;
      if (c != null) return c;
      await Future.delayed(const Duration(milliseconds: 100));
    }
    return null;
  }

  static Future<void> _askReason(Task t, String date) async {
    final ctx = await _waitContext();
    if (ctx == null || !ctx.mounted) return;
    final reason = await showDialog<String>(
      context: ctx,
      builder: (c) => SimpleDialog(
        title: Text('${t.name}: وش السبب؟'),
        children: [
          for (final r in missReasons)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, r), child: Text(r)),
        ],
      ),
    );
    if (reason == null) return;
    await AppDb.instance.saveResponse(t.id!, date, 'missed', reason: reason);
    dataVersion.value++;
  }

  static Future<void> _askPostpone(Task t, String date) async {
    final ctx = await _waitContext();
    if (ctx == null || !ctx.mounted) return;
    final soon = TimeOfDay.fromDateTime(DateTime.now().add(const Duration(minutes: 30)));
    final picked = await showTimePicker(
      context: ctx,
      initialTime: soon,
      helpText: 'الوقت الجديد',
    );
    if (picked == null) return;
    await AppDb.instance.saveResponse(
      t.id!,
      date,
      'postponed',
      postponedTo: '${two(picked.hour)}:${two(picked.minute)}',
    );
    dataVersion.value++;
  }

  // ---------- الجدولة ----------

  static void requestReschedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      rescheduleAll();
    });
  }

  static Future<void> rescheduleAll() async {
    if (!_ready) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await _doReschedule();
      } while (_again);
    } catch (e) {
      debugPrint('reschedule error: $e');
    } finally {
      _busy = false;
    }
  }

  static Future<AndroidScheduleMode> _mode() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final exact = (await android?.canScheduleExactNotifications()) ?? true;
    return exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  static Future<void> _doReschedule() async {
    final pending = await _plugin.pendingNotificationRequests();
    for (final p in pending) {
      await _plugin.cancel(p.id);
    }

    final tasks = await AppDb.instance.allTasks();
    final now = tz.TZDateTime.now(tz.local);
    final todayKey = dateKey(DateTime(now.year, now.month, now.day));
    final responses = await AppDb.instance.responsesForDate(todayKey);
    final mode = await _mode();

    for (final t in tasks) {
      if (!t.enabled || t.id == null) continue;
      await _scheduleTask(t, now, responses[t.id], mode);
    }
  }

  static tz.TZDateTime? _firstDate(
    Task t,
    tz.TZDateTime now,
    bool skipToday,
    bool Function(DateTime) ok,
  ) {
    for (var i = 0; i < 400; i++) {
      final d = DateTime(now.year, now.month, now.day + i);
      if (d.isBefore(t.startDate)) continue;
      if (!ok(d)) continue;
      final when = tz.TZDateTime(tz.local, d.year, d.month, d.day, t.hour, t.minute);
      if (!when.isAfter(now)) continue;
      if (i == 0 && skipToday) continue;
      return when;
    }
    return null;
  }

  static Future<void> _scheduleTask(
    Task t,
    tz.TZDateTime now,
    TaskResponse? resp,
    AndroidScheduleMode mode,
  ) async {
    final base = t.id! * 1000;
    final answeredToday = resp != null;
    final todayKey = dateKey(DateTime(now.year, now.month, now.day));

    // تذكير مؤجل لليوم
    if (resp != null && resp.status == 'postponed' && resp.postponedTo != null) {
      final hm = resp.postponedTo!.split(':');
      final when = tz.TZDateTime(
        tz.local, now.year, now.month, now.day, int.parse(hm[0]), int.parse(hm[1]));
      if (when.isAfter(now)) {
        await _schedule(base + 90, t, when, mode,
            payload: '${t.id}|$todayKey', title: 'تذكير مؤجل: ${t.name}');
      }
    }

    // إشعارات المتابعة (اليوم + يومين قادمين)
    if (t.followupCount > 0) {
      for (var i = 0; i < 3; i++) {
        final d = DateTime(now.year, now.month, now.day + i);
        if (!t.occursOn(d)) continue;
        if (i == 0 && resp != null) continue;
        final due = tz.TZDateTime(tz.local, d.year, d.month, d.day, t.hour, t.minute);
        for (var k = 1; k <= t.followupCount; k++) {
          final w = due.add(Duration(minutes: k * t.followupInterval));
          if (!w.isAfter(now)) continue;
          await _schedule(
            base + 100 + d.weekday * 10 + k,
            t,
            w,
            mode,
            payload: '${t.id}|${dateKey(d)}',
            title: 'متابعة: ${t.name}',
            body: 'لم تردّ بعد: ${t.followUpQuestion}',
          );
        }
      }
    }

    final repeating =
        t.endDate == null && (t.repeatType == 'daily' || t.repeatType == 'weekly');

    if (repeating) {
      if (t.repeatType == 'daily') {
        final w = _firstDate(t, now, answeredToday, (_) => true);
        if (w != null) {
          await _schedule(base + 1, t, w, mode, match: DateTimeComponents.time);
        }
      } else {
        for (final wd in t.repeatDays) {
          final w = _firstDate(t, now, answeredToday, (d) => d.weekday == wd);
          if (w != null) {
            await _schedule(base + wd, t, w, mode,
                match: DateTimeComponents.dayOfWeekAndTime);
          }
        }
      }
      return;
    }

    // مرة واحدة / شهري / لها تاريخ نهاية: نجدول كل موعد قادم لوحده
    var slot = 10;
    for (var i = 0; i < 400 && slot < 70; i++) {
      final d = DateTime(now.year, now.month, now.day + i);
      if (!t.occursOn(d)) continue;
      if (i == 0 && answeredToday) continue;
      final when = tz.TZDateTime(tz.local, d.year, d.month, d.day, t.hour, t.minute);
      if (!when.isAfter(now)) continue;
      await _schedule(base + slot, t, when, mode, payload: '${t.id}|${dateKey(d)}');
      slot++;
    }
  }

  static Future<void> _schedule(
    int id,
    Task t,
    tz.TZDateTime when,
    AndroidScheduleMode mode, {
    String? payload,
    DateTimeComponents? match,
    String? title,
    String? body,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id,
        title ?? t.name,
        body ?? t.followUpQuestion,
        when,
        _details,
        androidScheduleMode: mode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: match,
        payload: payload ?? '${t.id}|',
      );
    } catch (e) {
      debugPrint('schedule error (${t.name}): $e');
    }
  }

  static Future<void> scheduleTest() async {
    final mode = await _mode();
    final when = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 10));
    await _plugin.zonedSchedule(
      2000000000,
      'اختبار يومياتي',
      'إذا وصلك هذا الإشعار فالتنبيهات تشتغل',
      when,
      _details,
      androidScheduleMode: mode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'test',
    );
  }
}
