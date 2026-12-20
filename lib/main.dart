// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:scrabble_P2P/services/settings_service.dart';
import 'package:scrabble_P2P/services/app_log.dart';
import 'package:scrabble_P2P/services/audio.dart';
import 'package:scrabble_P2P/services/game_storage.dart';
import 'package:scrabble_P2P/models/game_state.dart';
import 'package:scrabble_P2P/screens/home_screen.dart';
import 'package:scrabble_P2P/screens/param_screen.dart';
import 'package:scrabble_P2P/services/app_lifecycle.dart';
import 'package:scrabble_P2P/network/scrabble_net.dart';
import 'package:scrabble_P2P/services/version_check_service.dart';
import 'package:scrabble_P2P/screens/force_update_screen.dart';

final RouteObserver<PageRoute> routeObserver = RouteObserver<PageRoute>();
final appLifecycle = AppLifecycle();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLog().init();
  await loadSettings();
  await Hive.initFlutter();
  // Enregistrement des adapters générés
  Hive.registerAdapter(GameStateAdapter());
  // Ouverture de la box via ton wrapper
  await gameStorage.init();
  final audioService = AudioService();
  await audioService.initAudioPlayer();
  // Intercepter la fermeture de l'app
  ProcessSignal.sigint.watch().listen((_) async {
    await gameStorage.close();
    exit(0);
  });
  final appLifecycle = AppLifecycle();
  appLifecycle.start();
  final ScrabbleNet net = ScrabbleNet();

  runApp(ScrabbleApp(net: net));
}

class ScrabbleApp extends StatelessWidget {
  ScrabbleApp({Key? key, required this.net}) : super(key: key);

  final ScrabbleNet net;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorObservers: [routeObserver],
      home: FutureBuilder(
        future: Future.value(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done) {
            // Rediriger vers ParamScreen si le user est vide
            if (settings.localUserName.isEmpty ||
                settings.relayAddress.substring(0, 8) == 'https//:') {
              return ParamScreen(net: net);
            }

            // Sinon, vérifier la version avant d'aller à HomeScreen
            return FutureBuilder<VersionCheckResult>(
              future:
                  VersionCheckService(
                    relayAddress: settings.relayAddress,
                  ).checkForMinorUpdate(),
              builder: (context, versionSnapshot) {
                // Vérification en cours → splash/loading
                if (versionSnapshot.connectionState != ConnectionState.done) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }

                // Échec de la vérification (relay injoignable, etc.) → pas de blocage
                final result = versionSnapshot.data;
                if (result == null || !result.forceUpdate) {
                  return HomeScreen(net: net);
                }

                // Mise à jour mineure requise → écran bloquant
                return ForceUpdateScreen(
                  currentVersion: result.currentVersion ?? '?',
                  latestVersion: result.latestVersion ?? '?',
                );
              },
            );
          }
          // Affiche un écran de chargement pendant que les paramètres sont chargés
          return Scaffold(body: Center(child: CircularProgressIndicator()));
        },
      ),
      debugShowCheckedModeBanner: false,

      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        canvasColor: Colors.black,
        colorScheme: const ColorScheme.dark(
          background: Colors.black,
          surface: Colors.black,
          primary: Colors.white,
          onBackground: Colors.white,
          onSurface: Colors.white,
        ),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: Colors.white),
          bodyLarge: TextStyle(color: Colors.white),
          titleMedium: TextStyle(color: Colors.white),
        ),
      ),
    );
  }
}
