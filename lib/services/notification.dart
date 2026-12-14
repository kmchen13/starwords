// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:app_badge_plus/app_badge_plus.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static int badgeCount = 0;

  static Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');

    final settings = InitializationSettings(
      android: android,
      linux: LinuxInitializationSettings(defaultActionName: 'open'),
      iOS: DarwinInitializationSettings(),
    );

    await _plugin.initialize(settings);

    final androidPlugin =
        _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
    await androidPlugin?.deleteNotificationChannel('scrabble_game');
    await androidPlugin?.requestNotificationsPermission();
  }

  static Future<void> showGameMessage(String message) async {
    badgeCount++;

    try {
      await AppBadgePlus.updateBadge(badgeCount);
    } catch (e) {
      // Sur Linux, cette méthode n'existe pas, on ignore
      print("⚠️ updateBadge non supporté sur cette plateforme: $e");
      return;
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'scrabble_game',
        'Scrabble',
        channelDescription: 'Coups reçus',
        importance: Importance.high,
        priority: Priority.high,
        number: badgeCount,
      ),

      iOS: DarwinNotificationDetails(badgeNumber: badgeCount),

      linux: LinuxNotificationDetails(),
    );

    await _plugin.show(badgeCount, 'Scrabble', message, details);
  }

  static Future<void> clearBadge() async {
    badgeCount = 0;

    await AppBadgePlus.updateBadge(0);

    await _plugin.cancelAll();
  }
}
