// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
// services/settings_service.dart

import 'package:starwords/services/app_log.dart';
import 'package:starwords/constants.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import 'package:starwords/models/user_settings.dart';
import 'package:starwords/services/utility.dart';

UserSettings settings = UserSettings.defaultSettings();

const String initialUserName = String.fromEnvironment(
  'USER_NAME',
  defaultValue: '',
);

buildSettingsKey() {
  return initialUserName.isNotEmpty
      ? '${initialUserName}_settings'
      : 'user_settings';
}

Future<void> loadSettings() async {
  final prefs = await SharedPreferences.getInstance();
  final key = buildSettingsKey();
  final jsonString = prefs.getString(key);

  if (jsonString != null) {
    settings = UserSettings.fromJson(json.decode(jsonString));
  } else {
    if (debug)
      AppLog().log(
        'DEBUG',
        "Aucun réglage trouvé pour la clé $key, utilisation des valeurs par défaut.",
      );
    settings = UserSettings.defaultSettings(); // valeurs par défaut
  }
}

Future<void> saveSettings() async {
  // if (debug) {
  //   print("Sauvegarde des réglages : ${settings.toJson()}");
  // }
  final prefs = await SharedPreferences.getInstance();
  final key = buildSettingsKey();

  await prefs.setString(key, json.encode(settings.toJson()));
}

String getDefaultTitle() {
  return "$appName -v$version  ${displayName(settings.localUserName)}";
}
