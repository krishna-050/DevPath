import 'dart:math';
import 'package:dev_path/controller/progress_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationHelper {
  static final FlutterLocalNotificationsPlugin notifications =
      FlutterLocalNotificationsPlugin();

  static const String channelId = 'learning_path_reminders_v2';
  static const String channelName = 'Daily Learning Reminders';
  static const String channelDescription =
      'Daily alerts and motivation to keep your learning streak alive';

  static const int reminderNotificationId = 100;
  static bool _timezoneInitialized = false;

  /// Initializes timezone data and sets tz.local to the device's actual timezone.
  /// Includes robust offset matching fallback if specific location identifier is unknown.
  static Future<void> initializeTimezone() async {
    if (_timezoneInitialized) return;
    tz.initializeTimeZones();
    try {
      final timezoneInfo = await FlutterTimezone.getLocalTimezone();
      final String currentTimeZone = timezoneInfo.identifier;
      try {
        tz.setLocalLocation(tz.getLocation(currentTimeZone));
      } catch (_) {
        // Fallback: match by offset if exact name is an unmapped alias
        final localOffset = DateTime.now().timeZoneOffset;
        final matchedLocation = tz.timeZoneDatabase.locations.values.firstWhere(
          (l) => l.currentTimeZone.offset == localOffset,
          orElse: () => tz.getLocation('Asia/Kolkata'),
        );
        tz.setLocalLocation(matchedLocation);
      }
      _timezoneInitialized = true;
      debugPrint(
        '[NotificationHelper] Device timezone successfully initialized: $currentTimeZone (tz.local: ${tz.local.name})',
      );
    } catch (e) {
      debugPrint('[NotificationHelper] Failed to get device timezone: $e. Falling back to local offset.');
      try {
        final localOffset = DateTime.now().timeZoneOffset;
        final matchedLocation = tz.timeZoneDatabase.locations.values.firstWhere(
          (l) => l.currentTimeZone.offset == localOffset,
          orElse: () => tz.getLocation('Asia/Kolkata'),
        );
        tz.setLocalLocation(matchedLocation);
        _timezoneInitialized = true;
      } catch (_) {}
    }
  }

  /// Initializes plugin, notification channel, and timezone.
  static Future<void> initialize() async {
    await initializeTimezone();

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await notifications.initialize(settings: initializationSettings);

    // Create the persistent Notification Channel on Android
    await createNotificationChannel(playSound: true);
  }

  /// Explicitly creates the Android notification channel with Importance.max
  /// so Android presents heads-up alerts with sound and vibration.
  static Future<void> createNotificationChannel({bool playSound = true}) async {
    final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
        notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidPlugin != null) {
      try {
        // Remove legacy channels if present
        await androidPlugin.deleteNotificationChannel(channelId: 'learning_path_reminders');
        await androidPlugin.deleteNotificationChannel(channelId: 'learning_path_channel');
      } catch (_) {}

      final AndroidNotificationChannel channel = AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDescription,
        importance: Importance.max,
        playSound: playSound,
        enableVibration: true,
        showBadge: true,
      );
      await androidPlugin.createNotificationChannel(channel);
      debugPrint('[NotificationHelper] Android notification channel "$channelId" created (playSound: $playSound).');
    }
  }

  /// Checks if POST_NOTIFICATIONS permission is granted (Android 13+ / iOS).
  static Future<bool> isPermissionGranted() async {
    final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
        notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidPlugin != null) {
      final bool? granted = await androidPlugin.areNotificationsEnabled();
      return granted ?? false;
    }

    return true;
  }

  /// Requests notification permission on Android 13+ and iOS.
  static Future<bool> requestPermission() async {
    final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
        notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidPlugin != null) {
      final bool? granted =
          await androidPlugin.requestNotificationsPermission();
      debugPrint('[NotificationHelper] Android requestNotificationsPermission result: $granted');
      return granted ?? false;
    }

    final IOSFlutterLocalNotificationsPlugin? iosPlugin =
        notifications.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();

    if (iosPlugin != null) {
      final bool? granted = await iosPlugin.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    return true;
  }

  /// Checks if exact alarm scheduling is allowed on Android 12+ (API 31+).
  static Future<bool> canScheduleExactAlarms() async {
    final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
        notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidPlugin != null) {
      try {
        final bool? canExact = await androidPlugin.canScheduleExactNotifications();
        return canExact ?? true;
      } catch (e) {
        debugPrint('[NotificationHelper] canScheduleExactNotifications check exception: $e');
        return true;
      }
    }
    return true;
  }

  /// Opens the system "Alarms & Reminders" settings screen on Android 12+ (API 31+).
  static Future<void> openExactAlarmSettings() async {
    final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
        notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidPlugin != null) {
      try {
        await androidPlugin.requestExactAlarmsPermission();
      } catch (e) {
        debugPrint('[NotificationHelper] requestExactAlarmsPermission error: $e');
      }
    }
  }

  /// Generates dynamic rotating notification content based on actual user progress
  /// Generates dynamic rotating notification content based on actual user progress,
  /// streak status, learning completion today, and day of the week.
  static Map<String, String> getDynamicNotificationContent() {
    final now = DateTime.now();
    final isWeekend = now.weekday == DateTime.saturday || now.weekday == DateTime.sunday;

    int streak = 0;
    bool learnedToday = false;
    String? lastRoadmap;
    if (Get.isRegistered<ProgressController>()) {
      try {
        final progressController = Get.find<ProgressController>();
        streak = progressController.getCurrentStreak();
        learnedToday = progressController.hasLearnedToday();
        lastRoadmap = progressController.getLastRoadmap();
      } catch (_) {}
    }

    final List<Map<String, String>> candidateTemplates = [];

    // Case 1: Active streak is at risk (Streak > 0 AND user has NOT completed a topic today)
    // Priority: Protect the streak before midnight!
    if (streak > 0 && !learnedToday) {
      candidateTemplates.addAll([
        {
          'title': 'Keep Your $streak-Day Streak Alive! 🔥',
          'body': 'Your learning streak is at risk! Complete one topic today to keep it alive.',
        },
        {
          'title': 'Consistency is Key! 🔥',
          'body': "Don't let your $streak-day streak break today. Even 10 minutes count!",
        },
        {
          'title': 'Streak in Danger! 🔥',
          'body': 'You worked hard for your $streak-day streak. Complete today\'s topic before midnight!',
        },
      ]);
    } else {
      // Case 2 & 3: User already learned today OR has no active streak yet.
      // Rotate through celebration, roadmap progress, tech motivation, and weekend reviews.

      // A. Streak Celebration (if user already completed today's topic with an active streak)
      if (streak > 0 && learnedToday) {
        candidateTemplates.addAll([
          {
            'title': '$streak-Day Streak Locked In! 🔥',
            'body': 'Great job learning today! Keep this awesome momentum going.',
          },
          {
            'title': 'Unstoppable Momentum! 🚀',
            'body': 'Today\'s goal is crushed! Feel free to review or take a well-earned break.',
          },
        ]);
      }

      // B. Weekend Review (on weekends)
      if (isWeekend) {
        candidateTemplates.addAll([
          {
            'title': 'Weekend Progress Review 🏆',
            'body': "It's the weekend! Check how many topics you've mastered this week.",
          },
          {
            'title': 'Weekly Milestones Matter 🌟',
            'body': 'Your weekly progress matters. Take a moment to review your achievements!',
          },
        ]);
      }

      // C. Roadmap Progress (if user has opened a roadmap)
      if (lastRoadmap != null && lastRoadmap.isNotEmpty) {
        candidateTemplates.addAll([
          {
            'title': 'Next Step Waiting in $lastRoadmap 🚀',
            'body': 'Your next learning step is ready! Keep moving forward on your developer journey.',
          },
          {
            'title': 'One Step Closer Every Day! 🚀',
            'body': 'Open your $lastRoadmap roadmap and level up your skills today.',
          },
        ]);
      }

      // D. Motivation & Tech Quotes
      candidateTemplates.addAll([
        {
          'title': 'Code Your Future 💡',
          'body': 'The best way to learn programming is by writing code. What will you learn today?',
        },
        {
          'title': '15 Minutes a Day 💡',
          'body': '15 minutes of coding today is better than zero. Let\'s get started!',
        },
        {
          'title': 'Consistency Matters 🚀',
          'body': 'Small daily progress adds up to big results over time. Open your roadmap today!',
        },
        {
          'title': 'Daily Tech Wisdom 💡',
          'body': 'Every expert was once a beginner. Keep learning and building every day!',
        },
      ]);
    }

    // Anti-repeat rotation using persistent index
    try {
      final box = GetStorage();
      final int lastIndex = box.read<int>('last_notification_template_idx') ?? -1;
      int nextIndex = 0;
      if (candidateTemplates.length > 1) {
        // Pick an index different from last time
        int attempts = 0;
        do {
          nextIndex = Random().nextInt(candidateTemplates.length);
          attempts++;
        } while (nextIndex == lastIndex && attempts < 10);
      }
      box.write('last_notification_template_idx', nextIndex);
      return candidateTemplates[nextIndex];
    } catch (_) {
      return candidateTemplates[Random().nextInt(candidateTemplates.length)];
    }
  }

  /// Calculates the next TZDateTime for the given hour and minute in local timezone.
  static tz.TZDateTime nextInstanceOfTime(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
      0,
    );

    // If the target time is already before now, schedule for tomorrow
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    return scheduledDate;
  }

  /// Schedules daily notification at [hour]:[minute] in local timezone.
  static Future<bool> scheduleDailyReminder({
    required int hour,
    required int minute,
    bool playSound = true,
  }) async {
    try {
      await initializeTimezone();
      await createNotificationChannel(playSound: playSound);

      final content = getDynamicNotificationContent();

      final AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        playSound: playSound,
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
      );

      final DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: playSound,
      );

      final NotificationDetails details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      final scheduledTime = nextInstanceOfTime(hour, minute);

      // Use alarmClock or exactAllowWhileIdle to wake up device reliably across OEMs
      final bool canExact = await canScheduleExactAlarms();
      final AndroidScheduleMode scheduleMode = canExact
          ? AndroidScheduleMode.alarmClock
          : AndroidScheduleMode.inexactAllowWhileIdle;

      debugPrint(
        '[NotificationHelper] Scheduling reminder ID $reminderNotificationId '
        'mode=$scheduleMode, canExact=$canExact, playSound=$playSound at $scheduledTime',
      );

      await notifications.zonedSchedule(
        id: reminderNotificationId,
        title: content['title'] ?? 'Keep Your Streak Alive! 🔥',
        body: content['body'] ?? 'Time to learn! Complete your next roadmap step today.',
        scheduledDate: scheduledTime,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
        matchDateTimeComponents: DateTimeComponents.time,
      );

      // Verify pending notification in system queue
      final pending = await notifications.pendingNotificationRequests();
      final hasPending = pending.any((req) => req.id == reminderNotificationId);

      debugPrint(
        '[NotificationHelper] ✓ Successfully scheduled daily reminder for $hour:${minute.toString().padLeft(2, '0')} ($scheduledTime). '
        'Verified in pending queue: $hasPending (Total pending: ${pending.length})',
      );

      return true;
    } catch (e, stack) {
      debugPrint('[NotificationHelper] ✗ Failed to schedule daily reminder: $e');
      debugPrint('$stack');
      return false;
    }
  }

  /// Sends an instant test notification immediately to verify channel & alert permissions
  static Future<void> showInstantTestNotification() async {
    try {
      await initializeTimezone();
      await createNotificationChannel(playSound: true);

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
      );

      const NotificationDetails details = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );

      await notifications.show(
        id: 999,
        title: 'Test Reminder Working! 🔔',
        body: 'Daily learning notifications are active and working on your device.',
        notificationDetails: details,
      );
      debugPrint('[NotificationHelper] Instant test notification triggered.');
    } catch (e) {
      debugPrint('[NotificationHelper] Error triggering instant test notification: $e');
    }
  }

  /// Returns list of pending scheduled notification requests.
  static Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    return await notifications.pendingNotificationRequests();
  }

  /// Cancels the daily reminder schedule.
  static Future<void> cancelDailyReminder() async {
    await notifications.cancel(id: reminderNotificationId);
    debugPrint('[NotificationHelper] Cancelled reminder notification id=$reminderNotificationId');
  }

  /// Cancels all notifications.
  static Future<void> cancelAll() async {
    await notifications.cancelAll();
    debugPrint('[NotificationHelper] Cancelled all notifications.');
  }
}
