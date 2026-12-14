// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'package:logger/logger.dart';
import 'app_log.dart';

// Instance globale de logger
var logger = Logger(
  printer: PrettyPrinter(
    methodCount: 1, // nombre de méthodes affichées dans la stacktrace
    errorMethodCount: 8,
    lineLength: 80,
    colors: true,
    printEmojis: true,
    printTime: true,
  ),
);

void logProjectStack([String msg = ""]) {
  final trace = StackTrace.current
      .toString()
      .split('\n')
      .where(
        (line) => line.contains('scrabble_P2P/'),
      ) // filtre les frames de ton projet
      .join('\n');

  if (msg.isNotEmpty) {
    AppLog().log('STACK', msg);
  }

  AppLog().log('STACK', trace);
}
