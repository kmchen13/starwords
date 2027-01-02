// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:starwords/constants.dart';

class AppLog {
  static final AppLog _instance = AppLog._internal();
  factory AppLog() => _instance;
  AppLog._internal();

  static const int maxLines = 1000;

  final List<String> _buffer = [];
  File? _file;
  bool _initialized = false;

  /// À appeler une seule fois au démarrage (dans main(), après
  /// WidgetsFlutterBinding.ensureInitialized()).
  Future<void> init() async {
    if (_initialized) return;
    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/scrabble.log');

    if (await _file!.exists()) {
      final existing = await _file!.readAsLines();
      if (existing.length > maxLines) {
        _buffer.addAll(existing.sublist(existing.length - maxLines));
      } else {
        _buffer.addAll(existing);
      }
    }
    _initialized = true;
  }

  void log(String tag, String message) {
    final line = '${DateTime.now().toIso8601String()} | $tag | $message';

    if (debug) print('[$tag] $message');
    _buffer.add(line);
    if (_buffer.length > maxLines) {
      _buffer.removeAt(0);
    }

    // Réécrit le fichier entier → garantit la taille max.
    // Si init() n'a pas été appelé, _file est null et rien n'est écrit :
    // le buffer reste la source de vérité.
    _file?.writeAsStringSync(_buffer.join('\n') + '\n', mode: FileMode.write);
  }

  /// Nombre de lignes de log actuellement disponibles (mémoire).
  int get length => _buffer.length;

  /// True si au moins une ligne de log est disponible.
  bool get hasLogs => _buffer.isNotEmpty;

  /// Retourne le fichier de log, en le créant/écrivant depuis le buffer
  /// s'il n'existe pas encore sur disque. Retourne null uniquement si
  /// init() n'a jamais été appelé.
  Future<File?> getFile() async {
    final file = _file;
    if (file == null) return null;

    if (!await file.exists() && _buffer.isNotEmpty) {
      await file.writeAsString(_buffer.join('\n') + '\n', mode: FileMode.write);
    }
    return file;
  }

  List<String> get buffer => List.unmodifiable(_buffer);

  Future<void> clear() async {
    _buffer.clear();
    await _file?.writeAsString('');
  }
}
