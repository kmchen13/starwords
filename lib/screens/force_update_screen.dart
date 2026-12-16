import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Écran affiché lorsqu'une mise à jour mineure est requise.
///
/// - Bloque le retour arrière (`PopScope(canPop: false)`).
/// - Propose un bouton pour ouvrir la fiche Play Store de l'application.
/// - Affiche les versions installée et disponible pour faciliter le diagnostic.
class ForceUpdateScreen extends StatelessWidget {
  /// Version actuellement installée sur l'appareil (ex: "3.8.4").
  final String currentVersion;

  /// Version cible annoncée par le relay (ex: "3.9.0").
  final String latestVersion;

  /// Package name de l'application sur le Play Store.
  final String packageName;

  const ForceUpdateScreen({
    super.key,
    required this.currentVersion,
    required this.latestVersion,
    this.packageName = 'com.starwords',
  });

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _openStore() async {
    final uri = Uri.parse(
      'https://play.google.com/store/apps/details?id=$packageName',
    );

    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      // Fallback : certains environnements (web) ne supportent pas
      // externalApplication. On tente le mode par défaut.
      await launchUrl(uri);
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: false, // Empêche le retour arrière
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.system_update,
                    size: 80,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Mise à jour requise',
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Une nouvelle version majeure est disponible. '
                    'Veuillez mettre à jour l\'application pour continuer.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Version installée : $currentVersion',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Version disponible : $latestVersion',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    onPressed: _openStore,
                    icon: const Icon(Icons.download),
                    label: const Text('Mettre à jour'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
