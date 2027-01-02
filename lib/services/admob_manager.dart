// SPDX-FileCopyrightText: 2026 Thierry Chen
// SPDX-License-Identifier: BUSL-1.1
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:starwords/services/app_log.dart';
import 'package:starwords/constants.dart';

const bool kAdsEnabled = bool.fromEnvironment(
  'ADS_ENABLED',
  defaultValue: false,
);

class AdMobManager {
  static final AdMobManager _instance = AdMobManager._internal();
  factory AdMobManager() => _instance;
  AdMobManager._internal();

  // ---------- Initialisation unique ----------
  Future<void>? _initFuture;

  Future<void> initialize() async {
    if (!kAdsEnabled) return Future.value();
    if (_initFuture != null) return _initFuture!;
    _initFuture = MobileAds.instance
        .initialize()
        .then((_) {
          if (debug)
            AppLog().log('DEBUG', '✅ AdMob SDK initialisé avec succès');
        })
        .catchError((e) {
          if (debug)
            AppLog().log('DEBUG', '❌ Échec de l’initialisation AdMob : $e');
          // _initFuture = null; // Décommente pour autoriser une nouvelle tentative
        });
    return _initFuture!;
  }

  // ---------- Vérification des plateformes ----------
  bool get isSupportedPlatform {
    if (kIsWeb) return false;
    if (Platform.isWindows) return false;
    if (Platform.isLinux) return false;
    if (Platform.isMacOS) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  // ---------- Gestion de la bannière ----------
  BannerAd? _bannerAd;
  bool _isAdLoaded = false;
  AdSize? _adSize;

  bool get isAdLoaded => _isAdLoaded;
  AdSize? get adSize => _adSize;
  BannerAd? get bannerAd => _bannerAd;

  VoidCallback? _onAdLoaded;
  VoidCallback? _onAdFailed;

  void setCallbacks({VoidCallback? onLoaded, VoidCallback? onFailed}) {
    _onAdLoaded = onLoaded;
    _onAdFailed = onFailed;
  }

  String get adUnitId {
    if (Platform.isAndroid) {
      return 'ca-app-pub-3940256099942544/9214589741';
    }
    if (Platform.isIOS) {
      return 'ca-app-pub-3940256099942544/2435281174';
    }
    return '';
  }

  Future<void> loadBanner(BuildContext context) async {
    if (!kAdsEnabled) return Future.value();
    // ✅ Vérification et log pour les plateformes non supportées
    if (!isSupportedPlatform) {
      if (debug)
        AppLog().log(
          'DEBUG',
          'ℹ️ AdMob désactivé sur cette plateforme (${Platform.operatingSystem})',
        );
      return;
    }

    // ✅ Initialisation automatique (garantie une seule fois)
    await initialize();

    if (_bannerAd != null) return;

    try {
      final AdSize? adSize =
          await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
            MediaQuery.of(context).size.width.truncate(),
          );

      if (adSize == null) return;
      _adSize = adSize;

      _bannerAd = BannerAd(
        adUnitId: adUnitId,
        size: adSize,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            _isAdLoaded = true;
            _onAdLoaded?.call();
            if (debug)
              AppLog().log(
                'DEBUG',
                '✅ Bannière chargée ${adSize.width}x${adSize.height}',
              );
          },
          onAdFailedToLoad: (ad, error) {
            ad.dispose();
            _bannerAd = null;
            _isAdLoaded = false;
            _onAdFailed?.call();
            if (debug) AppLog().log('DEBUG', '❌ Bannière: $error');
          },
        ),
      )..load();
    } catch (e) {
      if (debug) AppLog().log('DEBUG', '⚠️ Erreur bannière: $e');
    }
  }

  double get bannerHeight {
    if (_isAdLoaded && _adSize != null) {
      return _adSize!.height.toDouble();
    }
    return 0;
  }

  void dispose() {
    _bannerAd?.dispose();
    _bannerAd = null;
    _isAdLoaded = false;
    _adSize = null;
  }
}
