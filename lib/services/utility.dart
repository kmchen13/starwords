// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
// SDK Flutter
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // PlatformException, MissingPluginException
import 'package:flutter/foundation.dart'; // debugPrint
import 'package:flutter_email_sender/flutter_email_sender.dart'; // FlutterEmailSender, Email
import 'package:share_plus/share_plus.dart'; // Share, XFile
import 'dart:io';

// Fichiers internes du projet (chemins à ajuster)
import 'app_log.dart'; // AppLog

String getTimestamp() {
  final now = DateTime.now();
  final h = now.hour.toString().padLeft(2, '0');
  final m = now.minute.toString().padLeft(2, '0');
  final s = now.second.toString().padLeft(2, '0');
  final ms = now.millisecond.toString().padLeft(3, '0');
  return '[$h:$m:$s.$ms]';
}

String logHeader(String caller) {
  return "[$caller]${getTimestamp()}";
}

void wait(msTime) async {
  await Future.delayed(Duration(milliseconds: msTime), () {});
}

String displayName(String name) {
  final int hyphenIndex = name.indexOf('-');
  if (hyphenIndex != -1) {
    return name.substring(0, hyphenIndex);
  }
  return name;
}

/// Affiche un SnackBar qui reste visible jusqu'à ce que l'utilisateur
/// appuie sur « OK ».
void showSnackBarOk(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(
        days: 1,
      ), // ou SnackBarDuration.indefinite si SDK OK
      action: SnackBarAction(
        label: 'Copier',
        onPressed: () {
          Clipboard.setData(ClipboardData(text: message));
          messenger.hideCurrentSnackBar();
        },
      ),
      // Un seul SnackBarAction possible dans SnackBar.action.
      // Pour deux boutons, voir Option B.
    ),
  );
}
