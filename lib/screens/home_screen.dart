// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'package:starwords/services/app_log.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:starwords/services/game_storage.dart';
import 'package:starwords/services/settings_service.dart';
import 'package:starwords/screens/report_bug.dart';
import 'package:starwords/services/game_initializer.dart';
import 'package:starwords/services/game_callback_manager.dart'; // 🔥 NOUVEAU
import 'package:starwords/models/game_state.dart';
import 'package:starwords/services/utility.dart';
import 'package:starwords/network/scrabble_net.dart';
import '../constants.dart';
import 'game_screen.dart';
import 'param_screen.dart';

final RouteObserver<PageRoute> routeObserver = RouteObserver<PageRoute>();

class HomeScreen extends StatefulWidget {
  final ScrabbleNet net;

  const HomeScreen({super.key, required this.net});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with RouteAware, WidgetsBindingObserver {
  late final ScrabbleNet _net = widget.net;

  String _title = getDefaultTitle();
  bool _loading = true;
  late ModalRoute? _route;
  List<String> _savedGames = [];
  List<Map<String, dynamic>> _freePlayers = [];
  bool _loadingFreePlayers = false;
  bool _pollingTransferredToGame = false;
  // ✅ Variables pour gérer le matching
  bool _navigated = false;
  GameState? _bufferedGameState;
  String _searchStatus = "";
  bool _isWaiting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    if (_route is PageRoute) {
      routeObserver.subscribe(this, _route as PageRoute);
    }
  }

  // 📦 Chargement initial complet
  Future<void> _initializeData() async {
    // 1. Initialisation du storage (indispensable)
    await gameStorage.init();

    // 2. Vérification de l'utilisateur local
    if (settings.localUserName.trim().isEmpty) {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ParamScreen(net: _net)),
      );
      return;
    }

    // Variables pour stocker les résultats
    List<String> savedIds = [];
    List<Map<String, dynamic>> freePlayers = [];

    // 3. Chargement des parties sauvegardées (indépendant)
    try {
      savedIds = await gameStorage.listSavedGames();
    } catch (e) {
      if (debug)
        AppLog().log('DEBUG', '[HomeScreen] Erreur chargement sauvegardes: $e');
      // savedIds reste vide, on continue
    }

    // 4. Chargement des joueurs libres (avec gestion réseau)
    try {
      freePlayers = await _net.getFreePlayers();

      // Filtrer le joueur local
      freePlayers =
          freePlayers
              .where((p) => p['user_name'] != settings.localUserName)
              .toList();

      // Si tout s'est bien passé, on démarre le polling
      if (mounted) {
        _net.startPolling(settings.localUserName);
      }
    } on NetworkException catch (e) {
      // Le réseau ne répond pas → afficher un message utilisateur
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message), // "Le réseau ne répond pas"
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
      // freePlayers reste vide, on continue sans polling
    } catch (e) {
      // Autre erreur inattendue (ex: décodage JSON)
      if (debug)
        AppLog().log(
          'DEBUG',
          '[HomeScreen] Erreur inattendue getFreePlayers: $e',
        );
      // freePlayers reste vide, on continue
    }

    // 5. Mise à jour de l'UI une fois les deux chargements terminés
    if (mounted) {
      setState(() {
        _savedGames = savedIds;
        _freePlayers = freePlayers;
        _loading = false;
      });
    }
  }

  // 🔄 Rafraîchissement des données
  Future<void> _refreshData() async {
    await _refreshFreePlayers();
    await _refreshSavedGames();
  }

  Future<void> _refreshSavedGames() async {
    try {
      final ids = await gameStorage.listSavedGames();
      if (mounted) {
        setState(() => _savedGames = ids);
      }
    } catch (e) {
      if (debug)
        AppLog().log(
          'DEBUG',
          '[HomeScreen] Erreur refresh parties sauvegardées: $e',
        );
    }
  }

  Future<void> _refreshFreePlayers() async {
    if (_loadingFreePlayers) return;

    setState(() => _loadingFreePlayers = true);
    try {
      final players = await _net.getFreePlayers();

      // Ensemble des noms à exclure : localUserName + joueurs des parties sauvegardées
      final excluded = <String>{settings.localUserName, ..._savedGames};

      final filtered =
          players.where((p) => !excluded.contains(p['user_name'])).toList();

      if (mounted) {
        setState(() => _freePlayers = filtered);
      }
    } catch (e) {
      if (debug)
        AppLog().log('DEBUG', '[HomeScreen] Erreur refresh joueurs libres: $e');
    } finally {
      if (mounted) {
        setState(() => _loadingFreePlayers = false);
      }
    }
  }

  @override
  void dispose() {
    if (debug) {
      if (debug)
        AppLog().log(
          'DEBUG',
          "${logHeader('homeScreen.dispose')} ${identityHashCode(this)}",
        );
    }
    if (!_pollingTransferredToGame) {
      _net.stopPolling();
    }

    WidgetsBinding.instance.removeObserver(this);
    if (_route is PageRoute) {
      routeObserver.unsubscribe(this);
    }

    GameCallbackManager().clearCallbacks(owner: 'home');

    // Nettoyer les callbacks directs
    _net.onStatusUpdate = null;
    _net.onMatched = null;

    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (debug)
        AppLog().log('DEBUG', '[HomeScreen] App resumed, refreshing data...');
      if (!_loading) {
        _refreshData();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    if (debug) {
      if (debug)
        AppLog().log(
          'DEBUG',
          "${logHeader('homeScreen.initState')} ${identityHashCode(this)}",
        );
    }
    WidgetsBinding.instance.addObserver(this);

    _navigated = false;
    _bufferedGameState = null;

    // ✅ Écouter les mises à jour de statut (direct, pas dans le manager)
    _net.onStatusUpdate = (msg) {
      if (mounted) {
        if (debug) AppLog().log('DEBUG', '[HomeScreen] Status: $msg');
        setState(() {
          _searchStatus = msg;
        });
      }
    };

    _net.onWaiting = () {
      if (mounted) setState(() => _isWaiting = true);
    };

    // ✅ Écouter le match avec un partenaire (direct)
    _net.onMatched = _handleMatched;

    // ✅ 🔥 Enregistrer tous les callbacks via le GameCallbackManager
    GameCallbackManager().setCallbacks(
      owner: 'home',
      onGameState: (GameState gameState) {
        if (debug) {
          if (debug)
            AppLog().log(
              'DEBUG',
              '$logHeader(HomeScreen.onGameStateReceived) GameState reçu de ${gameState.partnerFrom(settings.localUserName)}',
            );
        }
        if (!mounted) return;

        // 🔥 Rafraîchir simplement la liste des parties sauvegardées
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _refreshSavedGames();
        });
      },
      onGameOver: (GameState gameState) async {
        if (debug) {
          if (debug)
            AppLog().log(
              'DEBUG',
              '$logHeader(HomeScreen.onGameOverReceived) GameOver reçu de ${gameState.partnerFrom(settings.localUserName)}',
            );
        }
        if (!mounted) return;

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "Partie terminée ! ${displayName(gameState.partnerFrom(settings.localUserName))} a terminé la partie.",
              ),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 4),
            ),
          );

          final partner = gameState.partnerFrom(settings.localUserName);
          gameStorage.delete(partner).then((_) {
            if (mounted) {
              setState(() {
                _savedGames.remove(partner);
              });
            }
          });
        });
      },

      onGameQuit: (String partner) {
        if (debug) {
          if (debug)
            AppLog().log(
              'DEBUG',
              '$logHeader(HomeScreen.onGameQuitReceived) GameQuit reçu de $partner',
            );
        }

        if (!mounted) return;

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("${displayName(partner)} a abandonné la partie"),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ),
          );

          gameStorage.delete(partner).then((_) {
            if (mounted) {
              setState(() {
                _savedGames.remove(partner);
              });
            }
          });
        });
      },

      onError: (String message) {
        if (debug)
          AppLog().log('DEBUG', '[HomeScreen] Erreur réseau: $message');
        if (!mounted) return;
        // Optionnel : afficher un snackbar
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Erreur: $message")));
      },
    );

    // ⚡ Chargement initial
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _initializeData();
    });
  }

  // ✅ Gestion du match
  void _handleMatched({
    required String leftName,
    required String rightName,
    required int leftStartTime,
    required int rightStartTime,
    required String leftIP,
    required int leftPort,
    required String rightIP,
    required int rightPort,
  }) {
    final localName = settings.localUserName;

    if (debug)
      AppLog().log(
        'DEBUG',
        "DEBUG onMatched triggered: local=$localName, left=$leftName, right=$rightName, _navigated=$_navigated",
      );

    if (_navigated)
      return; //erreur: on peut avoir navigué vers gameScreen et recevoir un match pour une autre partie
    _navigated = true;

    // ✅ Cacher le SnackBar de recherche
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      setState(() => _isWaiting = false);

      if (localName == leftName) {
        final gameState = GameInitializer.createGame(
          isLeft: true,
          leftName: leftName,
          leftIP: leftIP,
          leftPort: leftPort,
          rightName: rightName,
          rightIP: rightIP,
          rightPort: rightPort,
        );
        _navigateToGameScreen(gameState);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "Partie engagée avec ${displayName(leftName)}, à lui de jouer",
            ),
            backgroundColor: Colors.orange.shade700,
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.all(10),
            action: SnackBarAction(
              label: "OK",
              textColor: Colors.white,
              onPressed: () {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                _refreshData();
              },
            ),
          ),
        );
      }
    });
  }

  void _cancelSearch() {
    _net.disconnect();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _isWaiting = false;
      _searchStatus = "Recherche annulée";
    });
  }

  void _navigateToGameScreen(GameState gameState) {
    _pollingTransferredToGame = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder:
              (_) => GameScreen(
                net: _net,
                gameState: gameState,
                onGameStateUpdated: (gs) => _net.sendGameState(gs),
              ),
        ),
      );
    });
  }

  // ✅ Démarrer la recherche d'un adversaire
  void _startSearching(String? targetPlayer) {
    _navigated = false;
    _bufferedGameState = null;

    final startTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final expectedName = targetPlayer ?? '';

    _net.connect(
      localName: settings.localUserName,
      expectedName: expectedName,
      startTime: startTime,
    );

    // ✅ Afficher un SnackBar persistant
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                targetPlayer != null
                    ? "Recherche de ${displayName(targetPlayer)}"
                    : "Recherche d'un partenaire...",
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 5),
        backgroundColor: Colors.blue.shade800,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(10),
        action: SnackBarAction(
          label: "Annuler",
          textColor: Colors.white,
          onPressed: _cancelSearch,
        ),
      ),
    );
  }

  Map<String, dynamic> _convertMap(Map<dynamic, dynamic> input) {
    return input.map((key, value) {
      final String stringKey = key.toString();
      if (value is Map) {
        return MapEntry(stringKey, _convertMap(value));
      } else if (value is List) {
        return MapEntry(
          stringKey,
          value.map((e) => e is Map ? _convertMap(e) : e).toList(),
        );
      } else {
        return MapEntry(stringKey, value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    String myName = settings.localUserName;

    return Scaffold(
      backgroundColor: const Color(0xFF1A2A3A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A2A3A),
        title: Text("$_title"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadingFreePlayers ? null : _refreshData,
            tooltip: 'Rafraîchir',
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!kIsWeb) ...[
              // ✅ Bouton "Recherche aléatoire
              ElevatedButton(
                onPressed: () {
                  if (_isWaiting) {
                    _cancelSearch();
                  } else {
                    _startSearching(null);
                  }
                },
                child: Text(
                  _isWaiting
                      ? "Refuser d'autres partenaires"
                      : "Rechercher un partenaire",
                ),
              ),
              // ✅ Liste des joueurs libres (troncature du nom + défilement)
              if (_freePlayers.isNotEmpty) ...[
                const Divider(height: 20),
                const Text(
                  "Joueurs libres :",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (_loadingFreePlayers)
                  const CircularProgressIndicator()
                else
                  // Conteneur limité en hauteur avec défilement
                  SizedBox(
                    height:
                        300, // Ajustez cette valeur selon vos besoins (~10 lignes)
                    child: SingleChildScrollView(
                      child: Column(
                        children:
                            _freePlayers.map((player) {
                              // ✅ Troncature du nom d'utilisateur
                              final userName = player['user_name'] ?? '';

                              return Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton(
                                      onPressed: () {
                                        _startSearching(
                                          userName,
                                        ); // On utilise le nom complet pour l'action
                                      },
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            displayName(userName),
                                          ), // ✅ Affichage tronqué
                                          if (player['message'] != null &&
                                              player['message'] != '')
                                            Text(
                                              player['message'],
                                              style: const TextStyle(
                                                fontSize: 10,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.info_outline),
                                    onPressed: () {
                                      showDialog(
                                        context: context,
                                        builder:
                                            (_) => AlertDialog(
                                              title: Text(
                                                displayName(userName),
                                              ), // Ou userName selon préférence
                                              content: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Text("Message:"),
                                                  Text(
                                                    player['message'] ??
                                                        'Aucun message',
                                                  ),
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    "En attente depuis: ${DateTime.fromMillisecondsSinceEpoch(player['date']).toLocal()}",
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed:
                                                      () => Navigator.pop(
                                                        context,
                                                      ),
                                                  child: const Text("OK"),
                                                ),
                                              ],
                                            ),
                                      );
                                    },
                                  ),
                                ],
                              );
                            }).toList(),
                      ),
                    ),
                  ),
                const Divider(height: 20),
              ],

              // ✅ Liste des parties sauvegardées
              if (_savedGames.isNotEmpty) ...[
                const Text("Reprendre une partie :"),
                const SizedBox(height: 8),

                for (final ids in _savedGames)
                  Builder(
                    builder: (context) {
                      final bool newGame = ids.endsWith('*');
                      final String partner =
                          newGame ? ids.substring(0, ids.length - 1) : ids;

                      return Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () async {
                                    final saved = await gameStorage.load(
                                      partner,
                                    );
                                    if (saved == null) return;

                                    _navigateToGameScreen(saved);

                                    WidgetsBinding.instance.addPostFrameCallback((
                                      _,
                                    ) {
                                      if (saved.isMyTurn(myName)) {
                                        _net.onGameStateReceived?.call(
                                          //simule la réception d'un game pour l'afficher
                                          saved,
                                        );
                                      } else {
                                        _net.startPolling(myName);
                                      }
                                    });
                                  },
                                  child: Text(
                                    "Partie avec ${displayName(partner)}",
                                    style: TextStyle(
                                      color: newGame ? Colors.green : null,
                                      fontWeight:
                                          newGame
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ),

                              IconButton(
                                icon: const Icon(
                                  Icons.delete,
                                  color: Colors.red,
                                ),
                                onPressed: () async {
                                  await gameStorage.delete(partner);
                                  _net.sendGameQuit(myName, partner);

                                  setState(() {
                                    _savedGames.remove(ids);
                                  });
                                },
                              ),

                              IconButton(
                                icon: const Icon(
                                  Icons.refresh,
                                  color: Colors.blue,
                                ),
                                onPressed: () async {
                                  final saved = await gameStorage.load(partner);

                                  if (saved != null) {
                                    if (debug) {
                                      if (debug)
                                        AppLog().log(
                                          'DEBUG',
                                          '$logHeader(HomeScreen.sendGameState) saved.leftLetters=${saved.leftLetters.length}, saved.rightLetters=${saved.rightLetters.length}',
                                        );
                                    }
                                    if (saved.leftLetters.length == 0 ||
                                        saved.rightLetters.length == 0) {
                                      _net.sendGameOver(saved);
                                    } else
                                      _net.sendGameState(saved);

                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          "Partie renvoyée au partenaire !",
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                      );
                    },
                  ),
              ],

              const SizedBox(height: 10),

              // ✅ Boutons Paramètres, Quitter, Logs
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ParamScreen(net: _net)),
                  );
                },
                child: const Text("Paramètres"),
              ),
              ElevatedButton(
                onPressed: () async {
                  await _net.disconnect();
                  SystemNavigator.pop();
                },
                child: const Text("Quitter"),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.bug_report),
                label: const Text("Signaler un bug"),
                onPressed: () => reportBug(context),
              ),
            ] else
              const Text("P2P non disponible sur navigateur"),
          ],
        ),
      ),
    );
  }
}
