import 'package:dev_path/Widgets/app_snackbar.dart';
import 'package:dev_path/services/notification_helper.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:timezone/timezone.dart' as tz;

class NotificationController extends GetxController with WidgetsBindingObserver {
  final GetStorage _box = GetStorage();

  static const String _notificationsKey = 'notifications_enabled';
  static const String _soundKey = 'sound_enabled';
  static const String _reminderHourKey = 'reminder_hour';
  static const String _reminderMinuteKey = 'reminder_minute';

  final RxBool isNotificationsEnabled = true.obs;
  final RxBool isSoundEnabled = true.obs;
  final RxInt reminderHour = 20.obs; // Default: 8:00 PM (20:00)
  final RxInt reminderMinute = 0.obs;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);

    // Load persisted preferences
    isNotificationsEnabled.value = _box.read<bool>(_notificationsKey) ?? true;
    isSoundEnabled.value = _box.read<bool>(_soundKey) ?? true;
    reminderHour.value = _box.read<int>(_reminderHourKey) ?? 20;
    reminderMinute.value = _box.read<int>(_reminderMinuteKey) ?? 0;

    _syncScheduleSilently();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isNotificationsEnabled.value) {
      // User may have returned from Android system settings granting permissions
      _syncScheduleSilently();
    }
  }

  String get formattedReminderTime {
    final h = reminderHour.value;
    final m = reminderMinute.value.toString().padLeft(2, '0');
    final period = h >= 12 ? 'PM' : 'AM';
    final displayHour = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$displayHour:$m $period';
  }

  Future<void> toggleNotifications(bool enabled) async {
    isNotificationsEnabled.value = enabled;
    await _box.write(_notificationsKey, enabled);

    if (enabled) {
      final granted = await NotificationHelper.requestPermission();
      if (!granted) {
        AppSnackBar.show(
          title: 'Permission Required',
          message: 'Please allow notification permission to receive daily reminders.',
          type: SnackBarType.warning,
        );
      }
      await checkAndPromptExactAlarm();
      await _reschedule(showMessage: true);
    } else {
      await NotificationHelper.cancelDailyReminder();
      AppSnackBar.show(
        title: 'Reminders Disabled',
        message: 'Daily reminders have been turned off.',
        type: SnackBarType.info,
      );
    }
  }

  Future<void> toggleSound(bool enabled) async {
    isSoundEnabled.value = enabled;
    await _box.write(_soundKey, enabled);

    if (isNotificationsEnabled.value) {
      await _reschedule(showMessage: false);
    }
  }

  Future<void> setReminderTime(TimeOfDay time) async {
    reminderHour.value = time.hour;
    reminderMinute.value = time.minute;

    await _box.write(_reminderHourKey, time.hour);
    await _box.write(_reminderMinuteKey, time.minute);

    if (isNotificationsEnabled.value) {
      final permGranted = await NotificationHelper.isPermissionGranted();
      if (!permGranted) {
        await NotificationHelper.requestPermission();
      }
      await checkAndPromptExactAlarm();
      await _reschedule(showMessage: true);
    }
  }

  /// Prompts user to allow Alarms & Reminders permission if Android restricted it
  Future<bool> checkAndPromptExactAlarm() async {
    final canExact = await NotificationHelper.canScheduleExactAlarms();
    if (!canExact) {
      final shouldOpen = await Get.dialog<bool>(
        AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.alarm_on_rounded, color: Color(0xFF2563EB)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Exact Reminders',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: const Text(
            'To deliver daily learning reminders on time, Android requires "Alarms & reminders" permission. Please enable it in Settings.',
            style: TextStyle(fontSize: 13.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text('Later'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Get.back(result: true),
              child: const Text('Open Settings'),
            ),
          ],
        ),
      );

      if (shouldOpen == true) {
        await NotificationHelper.openExactAlarmSettings();
        return false;
      }
    }
    return canExact;
  }

  Future<bool> _reschedule({bool showMessage = false}) async {
    await NotificationHelper.cancelDailyReminder();
    final success = await NotificationHelper.scheduleDailyReminder(
      hour: reminderHour.value,
      minute: reminderMinute.value,
      playSound: isSoundEnabled.value,
    );
    await logDiagnostics();

    if (showMessage && success) {
      final nextTime = NotificationHelper.nextInstanceOfTime(
        reminderHour.value,
        reminderMinute.value,
      );
      final diff = nextTime.difference(tz.TZDateTime.now(tz.local));
      String eta;
      if (diff.inSeconds < 60) {
        eta = 'in ${diff.inSeconds}s';
      } else if (diff.inMinutes < 60) {
        eta = 'in ${diff.inMinutes}m';
      } else {
        final hours = diff.inHours;
        final mins = diff.inMinutes % 60;
        eta = mins > 0 ? 'in ${hours}h ${mins}m' : 'in ${hours}h';
      }

      final canExact = await NotificationHelper.canScheduleExactAlarms();
      AppSnackBar.show(
        title: 'Reminder Set',
        message: canExact
            ? 'Daily reminder set for $formattedReminderTime ($eta).'
            : 'Reminder set for $formattedReminderTime ($eta). Enable Alarms & Reminders for exact timing.',
        type: canExact ? SnackBarType.success : SnackBarType.warning,
      );
    }

    return success;
  }

  void _syncScheduleSilently() {
    if (isNotificationsEnabled.value) {
      _reschedule(showMessage: false);
    } else {
      NotificationHelper.cancelDailyReminder();
    }
  }

  Future<void> sendTestNotification() async {
    final granted = await NotificationHelper.isPermissionGranted();
    if (!granted) {
      await NotificationHelper.requestPermission();
    }
    await NotificationHelper.showInstantTestNotification();
    AppSnackBar.show(
      title: 'Test Notification Sent! 🔔',
      message: 'Check your top notification bar / banner on screen.',
      type: SnackBarType.info,
    );
  }

  /// Prints diagnostic details for verification
  Future<void> logDiagnostics() async {
    final granted = await NotificationHelper.isPermissionGranted();
    final canExact = await NotificationHelper.canScheduleExactAlarms();
    final pending = await NotificationHelper.getPendingNotifications();
    final nextTime = NotificationHelper.nextInstanceOfTime(
      reminderHour.value,
      reminderMinute.value,
    );

    debugPrint('══════════════════════════════════════════════════════════');
    debugPrint('[Notification Diagnostics]');
    debugPrint('  • Device Timezone: ${tz.local.name}');
    debugPrint('  • Current Local Time: ${DateTime.now()}');
    debugPrint('  • Selected Reminder: $formattedReminderTime (${reminderHour.value}:${reminderMinute.value.toString().padLeft(2, '0')})');
    debugPrint('  • Next Scheduled Run: $nextTime');
    debugPrint('  • Notification Permission: $granted');
    debugPrint('  • Exact Alarm Permission: $canExact');
    debugPrint('  • Sound Enabled: ${isSoundEnabled.value}');
    debugPrint('  • Active / Pending Reminders: ${pending.map((p) => 'ID:${p.id} (${p.title})').toList()}');
    debugPrint('══════════════════════════════════════════════════════════');
  }
}
