// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'package:flutter/material.dart';
import 'package:starwords/endgame_dialog.dart';
import 'package:starwords/models/game_state.dart';
import 'package:starwords/models/dragged_letter.dart';
import 'package:starwords/services/game_initializer.dart';
import 'package:starwords/services/game_storage.dart';
import 'package:starwords/services/settings_service.dart';
import 'package:starwords/services/utility.dart';
import 'package:starwords/network/scrabble_net.dart';
import 'package:starwords/screens/home_screen.dart';

/// Service gérant la fin de partie et le lancement d’une revanche.
class GameEndService {
  static void showEndGamePopup({
    required BuildContext context,
    required GameState finalState,
    required ScrabbleNet net,
    required void Function(GameState newState) onRematchStarted,
    required VoidCallback onPollingTransferred,
    required VoidCallback onRematchWaiting,
  }) {
    final me = settings.localUserName;
    final partner = finalState.partnerFrom(me);

    showEndGameDialog(
      context: context,
      gameState: finalState,

      /// 🔄 REVANCHE
      onRematch: () {
        final bool leftWon = finalState.leftScore > finalState.rightScore;

        final String newLeft =
            leftWon ? finalState.rightName : finalState.leftName;

        final String newRight =
            leftWon ? finalState.leftName : finalState.rightName;

        final bool iStart = settings.localUserName == newLeft;

        if (!iStart) {
          // ✅ Je suis le nouveau joueur droit.
          // J'attends le 1er coup du joueur gauche.
          onPollingTransferred();
          onRematchWaiting();
          net.startPolling(me);
          // ✅ Dialog informatif
          showDialog(
            context: context,
            barrierDismissible: false,
            builder:
                (context) => AlertDialog(
                  title: const Text("Revanche engagée"),
                  content: Text("À ${displayName(newLeft)} de jouer."),
                  actions: [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        // ✅ Naviguer vers HomeScreen
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => HomeScreen(net: net),
                          ),
                        );
                      },
                      child: const Text("Retour accueil"),
                    ),
                  ],
                ),
          );
          return;
        }

        // Je suis le nouveau joueur gauche :
        // je crée la nouvelle partie et je joue.

        final newGameState = GameInitializer.createGame(
          isLeft: true,
          leftName: newLeft,
          leftIP: '',
          leftPort: 0,
          rightName: newRight,
          rightIP: '',
          rightPort: 0,
        );

        onRematchStarted(newGameState);
      },

      /// 🏠 RETOUR À L’ACCUEIL
      onQuitToHome: () async {
        // ⭐️ notifier le partenaire
        await net.sendGameQuit(me, partner);

        // 🧹 nettoyage local
        await gameStorage.delete(partner);

        // 🏠 navigation
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => HomeScreen(net: net)),
          (_) => false,
        );
      },
    );
  }

  /// ⚡️ Retranche les points des lettres restantes à chaque joueur
  static GameState finalizeEndGameScore(GameState state) {
    int leftRemainingPoints = state.leftLetters.fold(
      0,
      (sum, letter) => sum + letterPoints[letter]!,
    );
    int rightRemainingPoints = state.rightLetters.fold(
      0,
      (sum, letter) => sum + letterPoints[letter]!,
    );

    // Soustraire ces points des scores
    int newLeftScore = state.leftScore - leftRemainingPoints;
    int newRightScore = state.rightScore - rightRemainingPoints;

    // Retourner un nouvel état avec les scores modifiés
    return state.copyWith(leftScore: newLeftScore, rightScore: newRightScore);
  }
}
