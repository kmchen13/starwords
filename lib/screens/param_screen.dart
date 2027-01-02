// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'package:starwords/services/app_log.dart';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:starwords/constants.dart';
import 'package:starwords/models/user_settings.dart';
import 'package:starwords/services/settings_service.dart';
import 'package:starwords/services/utility.dart';
import 'package:starwords/screens/home_screen.dart';
import 'package:starwords/services/game_storage.dart';
import 'package:starwords/services/dictionary.dart';
import 'package:starwords/network/scrabble_net.dart';

class ParamScreen extends StatefulWidget {
  final ScrabbleNet? net;
  const ParamScreen({super.key, this.net});

  @override
  State<ParamScreen> createState() => _ParamScreenState();
}

class _ParamScreenState extends State<ParamScreen> {
  ScrabbleNet? get _net => widget.net;
  static const String settingsKey = 'usersettings';

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _localIPController = TextEditingController();
  final TextEditingController _localPortController = TextEditingController();
  final TextEditingController _udpPortController = TextEditingController();
  final TextEditingController _relayAddressController = TextEditingController();
  final TextEditingController _relayPortController = TextEditingController();
  final TextEditingController _nameLimitController = TextEditingController();
  int _nameDisplayLimit = 5; // valeur par défaut

  bool _soundEnabled = true;
  String? _communicationMode;
  DateTime? _startTime;
  bool _canChangeName = true;

  @override
  void initState() {
    super.initState();
    _initializeControllers();
  }

  /// Déconnecte l'utilisateur courant du relay server.
  /// Échoue silencieusement : on ne bloque pas la sauvegarde des settings
  /// si le relay est injoignable ou si aucune connexion n'est active.
  Future<void> _disconnectOldUser() async {
    final net = _net;
    if (net == null) return;

    try {
      await net.disconnect();
    } catch (e) {
      if (debug) {
        if (debug)
          AppLog().log('DEBUG', 'Erreur lors de la déconnexion du relay : $e');
      }
    }
  }

  Future<void> _initializeControllers() async {
    // Charge les settings globaux

    // Vérifie si le pseudo peut être modifié (aucune partie en cours, ou pseudo non défini)
    final canChangeName =
        await gameStorage.isEmpty || settings.localUserName.isEmpty;
    // Si l'adresse du relay est vide, l'initialiser à la valeur par défaut
    if (settings.relayAddress.isEmpty) {
      settings.relayAddress = defaultRelayServer;
    }

    setState(() {
      _canChangeName = canChangeName;
      _nameController.text = displayName(settings.localUserName);
      _localIPController.text = settings.localIP;
      _localPortController.text = settings.localPort.toString();
      _udpPortController.text = settings.udpPort.toString();
      _relayAddressController.text = settings.relayAddress;
      _relayPortController.text = settings.relayPort.toString();
      _communicationMode =
          ['local', 'web'].contains(settings.communicationMode)
              ? settings.communicationMode
              : 'local';
      _soundEnabled = settings.soundEnabled;
      _startTime = settings.startTime;
      _nameDisplayLimit = settings.nameDisplayLimit;
      _nameLimitController.text = _nameDisplayLimit.toString();
    });
  }

  /// Retourne un identifiant unique pour l'appareil.
  /// En cas d'échec, retourne l'IP globale sans les points.
  /// Ne retourne jamais 'unknown' ni null.
  Future<String> _getDeviceId() async {
    // 1. Tentative par plateforme
    try {
      final deviceInfo = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final id = (await deviceInfo.androidInfo).id;
        if (id.isNotEmpty) return id;
      } else if (Platform.isIOS) {
        final id = (await deviceInfo.iosInfo).identifierForVendor;
        if (id != null && id.isNotEmpty) return id;
      } else if (Platform.isLinux) {
        final id = (await deviceInfo.linuxInfo).machineId;
        if (id != null && id.isNotEmpty) return id;
      } else if (Platform.isMacOS) {
        final id = (await deviceInfo.macOsInfo).systemGUID;
        if (id != null && id.isNotEmpty) return id;
      } else if (Platform.isWindows) {
        final id = (await deviceInfo.windowsInfo).deviceId;
        if (id.isNotEmpty) return id;
      }
    } catch (_) {
      // On ignore et on passe au fallback
    }

    // 2. Fallback : IP globale sans les points
    return await _getFallbackIdFromGlobalIP();
  }

  /// Récupère l'IP globale (WAN) et retire les points.
  /// En dernier recours absolu, retourne une chaîne basée sur un timestamp.
  Future<String> _getFallbackIdFromGlobalIP() async {
    try {
      final client = http.Client();
      final response = await client
          .get(Uri.parse('https://api.ipify.org?format=text'))
          .timeout(const Duration(seconds: 5));
      client.close();

      final ip = response.body.trim();
      if (ip.isNotEmpty) {
        return ip.replaceAll('.', '');
      }
    } catch (_) {
      // Échec réseau : on tombe sur le dernier recours
    }

    // 3. Dernier recours absolu (aucune dépendance externe)
    return DateTime.now().millisecondsSinceEpoch.toString();
  }

  Future<void> _saveSettings() async {
    final enteredName = _nameController.text.trim();

    if (enteredName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Veuillez entrer un pseudo avant de commencer"),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    // Construction du pseudo complet
    String fullUserName = settings.localUserName;
    if (_canChangeName) {
      final currentDisplayName = displayName(settings.localUserName);
      if (enteredName != currentDisplayName) {
        // 🔌 Déconnexion de l'ancien pseudo du relay
        await _disconnectOldUser();

        // Nouveau pseudo complet
        final deviceId = await _getDeviceId();
        fullUserName = '$enteredName-$deviceId';
      }
    }
    // Si _canChangeName est false, on garde l'ancien pseudo complet

    // Déterminer l'IP en fonction du mode de communication
    String localIP;
    if (_communicationMode == 'web') {
      // Récupérer l'IP globale sur le réseau WAN
      try {
        final client = http.Client();
        final ipResponse = await client
            .get(Uri.parse('https://api.ipify.org?format=text'))
            .timeout(const Duration(seconds: 5)); // timeout sur la requête
        localIP = ipResponse.body.trim();
        client.close();
      } catch (e) {
        // Fallback sur l'IP actuelle si la récupération échoue
        localIP =
            _localIPController.text.isNotEmpty
                ? _localIPController.text
                : '0.0.0.0';
      }
    } else {
      // Mode local : utiliser l'adresse IP locale
      localIP =
          _localIPController.text.isNotEmpty
              ? _localIPController.text
              : '127.0.0.1';
    }

    settings = UserSettings(
      localUserName: fullUserName,
      language: settings.language,
      communicationMode: _communicationMode ?? 'local',
      soundEnabled: _soundEnabled,
      localIP: localIP,
      localPort: int.tryParse(_localPortController.text) ?? 4567,
      udpPort: int.tryParse(_udpPortController.text) ?? 4560,
      expectedUserName: '',
      relayAddress:
          _relayAddressController.text.isEmpty
              ? defaultRelayServer
              : _relayAddressController.text,
      relayPort:
          _relayPortController.text.isEmpty
              ? 0
              : int.tryParse(_relayPortController.text) ?? 0,
      nameDisplayLimit: int.tryParse(_nameLimitController.text) ?? 5,
    );

    await saveSettings();
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => HomeScreen(net: _net!)),
    );
  }

  Future<void> clearSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(settingsKey);
    await _initializeControllers();
  }

  Future<void> _fetchDictionaryFromRelay(String language) async {
    // Exemple pour le relay server HTTP
    final uri = Uri.parse('${settings.relayAddress}/dictionary?lang=$language');

    final response = await http.get(uri);
    if (response.statusCode == 200) {
      // Le serveur renvoie le dictionnaire en texte brut

      // Remplace le dictionnaire existant dans l'app
      final langEnum = ScrabbleLanguageX.fromString(settings.language);

      dictionaryService.replaceFromText(response.body, langEnum);
      dictionaryService.setLanguage(langEnum);
      if (debug) {
        if (debug)
          AppLog().log(
            'DEBUG',
            'Dictionnaire $language chargé avec ${dictionaryService.size} mots.',
          );
      }
    } else {
      throw Exception(
        'Impossible de récupérer le dictionnaire du relay server',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_communicationMode == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: const Text("Paramètres")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListView(
          children: [
            const SizedBox(height: 16),
            _buildTextField(
              "Nom du joueur :",
              _nameController,
              enabled: _canChangeName,
              hintText:
                  _canChangeName
                      ? "Veuillez entrer votre pseudo"
                      : "Pseudo verrouillé (parties en cours)",
            ),
            if (!_canChangeName) ...[
              const SizedBox(height: 8),
              const Text(
                "Le pseudo ne peut pas être modifié tant que des parties sont enregistrées.",
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
            const SizedBox(height: 20),
            _buildLanguageSelector(),

            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(flex: 1, child: Text("Mode de communication :")),
                Expanded(
                  flex: 2,
                  child: DropdownButton<String>(
                    value: _communicationMode,
                    isExpanded: true,
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        setState(() {
                          _communicationMode = newValue;
                        });
                      }
                    },
                    items:
                        ['local', 'web']
                            .map(
                              (value) => DropdownMenuItem<String>(
                                value: value,
                                child: Text(
                                  value == 'local'
                                      ? 'Local (Wi-Fi)'
                                      : 'En ligne (Web)',
                                ),
                              ),
                            )
                            .toList(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildTextField(
              "Adresse IP locale :",
              _localIPController,
              enabled: false,
            ),
            const SizedBox(height: 20),
            _buildTextField(
              "Port local :",
              _localPortController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 20),
            _buildTextField(
              "Port UDP local :",
              _udpPortController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 20),
            _buildTextField("Adresse du relai (*):", _relayAddressController),
            const SizedBox(height: 20),
            _buildTextField(
              "Port du relai (*):",
              _relayPortController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(flex: 1, child: Text("Sons activés :")),
                Expanded(
                  flex: 2,
                  child: Switch(
                    value: _soundEnabled,
                    onChanged: (value) {
                      setState(() {
                        _soundEnabled = value;
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildTextField(
              "Nombre de lettres affichées :",
              _nameLimitController,
              keyboardType: TextInputType.number,
              hintText: "Nombre de lettres à afficher dans le score",
            ),

            const SizedBox(height: 20),
            if (_startTime != null)
              Row(
                children: [
                  const Expanded(flex: 1, child: Text("Heure de début :")),
                  Expanded(
                    flex: 2,
                    child: Text(
                      "${_startTime!.toLocal()}",
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 30),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text(
                "(*) Attention : ces paramètres ne seront pris en compte qu'au "
                "redémarrage complet de l'application.",
                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
              ),
            ),
            ElevatedButton(
              onPressed: _saveSettings,
              child: const Text("Enregistrer"),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: () async {
                await clearSettings();
              },
              child: const Text("Recharger les paramètres d'usine"),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: () {
                showLicensePage(
                  context: context,
                  applicationName: 'StarWords',
                  applicationVersion: "$version",
                  applicationLegalese: '© 2026 Thierry Chen',
                );
              },
              child: const Text("À propos de StarWords"),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller, {
    bool enabled = true,
    TextInputType keyboardType = TextInputType.text,
    String hintText = '',
  }) {
    return Row(
      children: [
        Expanded(flex: 1, child: Text(label)),
        Expanded(
          flex: 2,
          child: TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 10,
              ),
              hintText: hintText,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLanguageSelector() {
    return FutureBuilder<bool>(
      future: gameStorage.isEmpty, // futur booléen
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final canChangeLanguage = snapshot.data!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Dictionnaire :",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<Language>(
              value: languageFromString(settings.language),
              items:
                  Language.values
                      .map(
                        (lang) => DropdownMenuItem(
                          value: lang,
                          child: Text(lang.label),
                        ),
                      )
                      .toList(),
              onChanged:
                  canChangeLanguage
                      ? (Language? newLang) async {
                        if (newLang == null) return;
                        final newLanguageStr = languageToString(newLang);

                        setState(() {
                          settings = settings.copyWith(
                            language: newLanguageStr,
                          );
                        });

                        // 🔹 Envoi au relay server pour récupérer le nouveau dictionnaire
                        try {
                          await _fetchDictionaryFromRelay(newLanguageStr);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Dictionnaire mis à jour pour $newLanguageStr',
                              ),
                            ),
                          );
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Erreur lors du téléchargement du dictionnaire',
                              ),
                            ),
                          );
                        }
                      }
                      : null,

              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            if (!canChangeLanguage) ...[
              const SizedBox(height: 8),
              const Text(
                "La langue ne peut pas être modifiée tant que des parties sont enregistrées.",
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ],
        );
      },
    );
  }
}
