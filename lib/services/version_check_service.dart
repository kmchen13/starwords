import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Résultat d'une vérification de version.
class VersionCheckResult {
  final bool forceUpdate;
  final String? latestVersion;
  final String? currentVersion;

  const VersionCheckResult({
    required this.forceUpdate,
    this.latestVersion,
    this.currentVersion,
  });
}

class VersionCheckService {
  /// Adresse du relay_server, fournie par `settings.relayAddress`.
  final String relayAddress;

  /// Timeout court : le relay est le point de coordination P2P,
  /// on ne bloque pas le démarrage s'il est injoignable.
  final Duration timeout;

  VersionCheckService({
    required this.relayAddress,
    this.timeout = const Duration(seconds: 4),
  });

  // ---------------------------------------------------------------------------
  // API publique
  // ---------------------------------------------------------------------------

  /// Vérifie si une mise à jour mineure est requise.
  ///
  /// Interroge `GET {relayAddress}/admin/lastClientVersion`.
  /// En cas d'échec (relay injoignable, timeout, réponse invalide),
  /// ne bloque pas l'application.
  Future<VersionCheckResult> checkForMinorUpdate() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version;

    final latestVersion = await _fetchLastClientVersion();

    if (latestVersion == null) {
      // Relay injoignable ou réponse invalide → pas de blocage.
      return VersionCheckResult(
        forceUpdate: false,
        currentVersion: currentVersion,
      );
    }

    return VersionCheckResult(
      forceUpdate: isMinorUpdateRequired(currentVersion, latestVersion),
      latestVersion: latestVersion,
      currentVersion: currentVersion,
    );
  }

  // ---------------------------------------------------------------------------
  // Logique de comparaison
  // ---------------------------------------------------------------------------

  /// Force update si `latest` a un couple `major.minor` strictement
  /// supérieur à `current`.
  ///
  /// - `3.8.4` vs `3.9.0` → `true`
  /// - `3.8.4` vs `3.8.7` → `false`
  /// - `3.9.0` vs `3.8.7` → `false`
  static bool isMinorUpdateRequired(String current, String latest) {
    final c = _parseVersion(current);
    final l = _parseVersion(latest);

    if (l.major != c.major) return l.major > c.major;
    return l.minor > c.minor;
  }

  /// Compare deux versions sémantiques complètes (major.minor.patch).
  static int compareVersions(String a, String b) {
    final va = _parseVersion(a);
    final vb = _parseVersion(b);

    if (va.major != vb.major) return va.major.compareTo(vb.major);
    if (va.minor != vb.minor) return va.minor.compareTo(vb.minor);
    return va.patch.compareTo(vb.patch);
  }

  // ---------------------------------------------------------------------------
  // Récupération de la version cible via le relay
  // ---------------------------------------------------------------------------

  /// `GET {relayAddress}/admin/lastClientVersion`
  ///
  /// Réponse attendue (JSON) :
  /// ```json
  /// { "last_client_version": "3.9.0" }
  /// ```
  /// ou en texte brut : `3.9.0`
  Future<String?> _fetchLastClientVersion() async {
    try {
      final uri = Uri.parse(relayAddress).resolve('/lastClientVersion');
      final response = await http.get(uri).timeout(timeout);

      if (response.statusCode != 200) return null;
      if (response.body.isEmpty) return null;

      // Tente JSON d'abord
      try {
        final data = jsonDecode(response.body);
        if (data is Map && data['last_client_version'] is String) {
          return data['last_client_version'] as String;
        }
      } catch (_) {
        // Pas du JSON → on tente du texte brut
      }

      // Texte brut : "3.9.0\n"
      final text = response.body.trim();
      if (RegExp(r'^\d+\.\d+(\.\d+)?$').hasMatch(text)) {
        return text;
      }

      return null;
    } catch (_) {
      // Relay injoignable, timeout, parsing…
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers privés
  // ---------------------------------------------------------------------------

  static _SemVer _parseVersion(String version) {
    final parts =
        version.split('.').map((e) {
          final match = RegExp(r'\d+').firstMatch(e);
          return match != null ? int.parse(match.group(0)!) : 0;
        }).toList();

    return _SemVer(
      major: parts.isNotEmpty ? parts[0] : 0,
      minor: parts.length > 1 ? parts[1] : 0,
      patch: parts.length > 2 ? parts[2] : 0,
    );
  }
}

class _SemVer {
  final int major;
  final int minor;
  final int patch;

  const _SemVer({
    required this.major,
    required this.minor,
    required this.patch,
  });

  @override
  String toString() => '$major.$minor.$patch';
}
