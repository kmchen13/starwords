// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:hive/hive.dart';
import 'package:starwords/services/app_log.dart';
import 'package:starwords/constants.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _boxName = 'app_state';
  static const String _badgeKey = 'badgeCount';

  static Box? _box;
  static int badgeCount = 0;

  static Future<void> init() async {
    // 1. Ouvrir la box d'état applicatif
    if (!Hive.isBoxOpen(_boxName)) {
      _box = await Hive.openBox(_boxName);
    } else {
      _box = Hive.box(_boxName);
    }

    // 2. Restaurer le compteur persisté
    badgeCount = (_box!.get(_badgeKey) as int?) ?? 0;

    // 3. Init plugin notifications
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(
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

    // 4. Resynchroniser le badge système avec le compteur restauré
    await _updateBadge(badgeCount);
  }

  static Future<void> _updateBadge(int count) async {
    try {
      await AppBadgePlus.updateBadge(count);
    } catch (e) {
      if (debug)
        AppLog().log(
          'DEBUG',
          "⚠️ updateBadge non supporté sur cette plateforme: $e",
        );
    }
  }

  static Future<void> _persistBadge(int count) async {
    try {
      await _box?.put(_badgeKey, count);
    } catch (e) {
      if (debug) AppLog().log('DEBUG', "⚠️ persistance badge échouée: $e");
    }
  }

  static Future<void> showGameMessage(String message) async {
    badgeCount++;
    await _persistBadge(badgeCount);
    await _updateBadge(badgeCount);

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'scrabble_game',
        'Scrabble',
        channelDescription: 'Coups reçus',
        importance: Importance.high,
        priority: Priority.high,
        number: badgeCount,
        icon: '@mipmap/ic_launcher',
      ),
      iOS: DarwinNotificationDetails(badgeNumber: badgeCount),
      linux: LinuxNotificationDetails(),
    );

    try {
      await _plugin.show(badgeCount, 'Scrabble', message, details);
    } catch (e, st) {
      if (debug) AppLog().log('DEBUG', "⚠️ showGameMessage échoué: $e\n$st");
    }
  }

  static Future<void> clearBadge() async {
    badgeCount = 0;
    await _persistBadge(0);
    await _updateBadge(0);
    try {
      await _plugin.cancelAll();
    } catch (e, st) {
      if (debug)
        AppLog().log('DEBUG', "⚠️ clearBadge cancelAll échoué: $e\n$st");
    }
  }
}
