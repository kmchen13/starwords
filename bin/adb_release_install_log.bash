#!/bin/bash
#
# Build + install + log pour starWords (Android APK + iOS IPA)
# Usage: bin/build_install.bash [-t] [-c] [-a|-i] [filtre_log]
#
#   t : Affiche les commandes exécutées (set -x)
#   c : Compile avant d'installer
#   a : Cible Android uniquement (APK)
#   i : Cible iOS uniquement (IPA)
#   (sans -a/-i : compile les deux et installe sur les devices détectés)

set -e

# ---------------------------------------------------------------------------
# 1. Mise à jour des numéros de version (constants.dart + pubspec.yaml)
# ---------------------------------------------------------------------------
bin/version_update.bash

CONSTANTS_FILE="/data/flutter/scrabble_chen/lib/constants.dart"
PUBSPEC_FILE="/data/flutter/scrabble_chen/pubspec.yaml"

APK_DIR="build/app/outputs/flutter-apk"
APK_NAME="app-release.apk"

IPA_DIR="build/ios/ipa"
IPA_NAME="app.ipa"

VERSION=$(bin/version_last.bash)
if [ -z "$VERSION" ]; then
    echo "Erreur : Impossible de trouver la version dans $CONSTANTS_FILE."
    exit 1
fi

# Récupère la version complète depuis pubspec.yaml (X.Y.Z+N)
PUBSPEC_VERSION_LINE=$(grep -E '^version: ' "$PUBSPEC_FILE")
PUBSPEC_FULL_VERSION=$(echo "$PUBSPEC_VERSION_LINE" | sed -E 's/^version: ([^ ]+).*/\1/')
BUILD_NUMBER=$(echo "$PUBSPEC_FULL_VERSION" | sed -E 's/^[0-9]+\.[0-9]+\.[0-9]+\+?([0-9]*)$/\1/')

if [ "$VERSION" != "$(echo "$PUBSPEC_FULL_VERSION" | sed -E 's/^([0-9]+\.[0-9]+\.[0-9]+).*/\1/')" ]; then
    echo "❌ ERREUR : incohérence de version !"
    echo "   constants.dart / changelog.txt : $VERSION"
    echo "   pubspec.yaml                   : $PUBSPEC_FULL_VERSION"
    exit 1
fi

echo "📦 Compilation version $VERSION (build $BUILD_NUMBER)"

NEW_APK_NAME="starWords-v$VERSION.apk"
NEW_IPA_NAME="starWords-v$VERSION.ipa"

# ---------------------------------------------------------------------------
# Aide
# ---------------------------------------------------------------------------
if [[ "$1" == "?" || "$1" == "h" ]]; then
    echo "
    Compile la release $NEW_APK_NAME (et $NEW_IPA_NAME) puis installe
    sur les devices détectés (Android via adb, iOS via ios-deploy/devicectl),
    et lance les logs filtrés.

    Syntaxe: $0 <-tcia> <string>
        t: Affiche les commandes exécutées
        c: compiler avant d'installer
        a: cible Android uniquement
        i: cible iOS uniquement

        <string> filtre de log ('flutter' par défaut)."
    exit 1
fi

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------
if [[ "$1" == -*'t'* ]]; then
    set -x
fi

DO_ANDROID=1
DO_IOS=1
if [[ "$1" == -*'a'* && "$1" != -*'i'* ]]; then
    DO_ANDROID=1; DO_IOS=0
elif [[ "$1" == -*'i'* && "$1" != -*'a'* ]]; then
    DO_ANDROID=0; DO_IOS=1
fi

LOG_FILTER="flutter"
if [[ "$1" != -* ]]; then
    LOG_FILTER="$1"
fi

# ---------------------------------------------------------------------------
# Compilation (les deux artefacts sont tentés indépendamment)
# ---------------------------------------------------------------------------
if [[ "$1" == -*'c'* ]]; then
    echo "1. Nettoyage des builds précédents..."
    flutter clean

    echo "2. Récupération des dépendances..."
    flutter pub get

    # --- APK Android ---------------------------------------------------------
    if [[ "$DO_ANDROID" == "1" ]]; then
        echo "3. Compilation APK release (version $VERSION, build $BUILD_NUMBER)..."
        if flutter build apk --release --target-platform android-arm,android-arm64; then
            echo "4. Copie et renommage de l'apk..."
            cp "$APK_DIR/$APK_NAME" "$APK_DIR/$NEW_APK_NAME"

            if command -v aapt >/dev/null 2>&1; then
                echo "5. Vérification de l'APK compilé..."
                aapt dump badging "$APK_DIR/$APK_NAME" \
                    | grep -E "package:|versionCode|versionName" \
                    | sed 's/^/   /'
            else
                echo "5. (aapt non disponible, vérification APK ignorée)"
            fi
        else
            echo "⚠️  Échec de la compilation APK (SDK Android manquant ?)."
        fi
    fi

    # --- IPA iOS -------------------------------------------------------------
    if [[ "$DO_IOS" == "1" ]]; then
        echo "3b. Installation des pods CocoaPods..."
        if (cd ios && pod install); then
            echo "3c. Compilation IPA release (version $VERSION, build $BUILD_NUMBER)..."
            if flutter build ipa --release; then
                echo "4b. Copie et renommage de l'ipa..."
                cp "$IPA_DIR/$IPA_NAME" "$IPA_DIR/$NEW_IPA_NAME"

                echo "5b. Vérification de l'IPA compilé..."
                TMPDIR=$(mktemp -d)
                unzip -q "$IPA_DIR/$NEW_IPA_NAME" -d "$TMPDIR"
                PLIST="$TMPDIR/Payload/Runner.app/Info.plist"
                if [ -f "$PLIST" ]; then
                    echo "   CFBundleIdentifier        : $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")"
                    echo "   CFBundleShortVersionString: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
                    echo "   CFBundleVersion           : $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")"
                else
                    echo "   ⚠️  Info.plist introuvable dans l'IPA"
                fi
                rm -rf "$TMPDIR"
            else
                echo "⚠️  Échec de la compilation IPA (Xcode / certificat manquant ?)."
            fi
        else
            echo "⚠️  Échec de 'pod install' (CocoaPods manquant ?)."
        fi
    fi
fi

# ---------------------------------------------------------------------------
# Détection des devices
# ---------------------------------------------------------------------------
ANDROID_DEVICE=""
IOS_DEVICE=""

if command -v adb >/dev/null 2>&1; then
    ANDROID_DEVICE=$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')
fi

if command -v ios-deploy >/dev/null 2>&1; then
    IOS_DEVICE=$(ios-deploy --detect --timeout 2 2>/dev/null | awk '/Found .*iPhone|Found .*iPad/ {print $1; exit}')
elif command -v xcrun >/dev/null 2>&1 && xcrun devicectl list devices >/dev/null 2>&1; then
    IOS_DEVICE=$(xcrun devicectl list devices 2>/dev/null | awk 'NR>1 && $0 ~ /connected/ {print $1; exit}')
fi

# ---------------------------------------------------------------------------
# Installation
# ---------------------------------------------------------------------------
INSTALLED_ANDROID=0
INSTALLED_IOS=0

if [[ "$DO_ANDROID" == "1" ]]; then
    if [[ -n "$ANDROID_DEVICE" && -f "$APK_DIR/$NEW_APK_NAME" ]]; then
        echo "6. Installation APK sur le device Android ($ANDROID_DEVICE)..."
        adb -s "$ANDROID_DEVICE" install -r "$APK_DIR/$NEW_APK_NAME"
        INSTALLED_ANDROID=1
    else
        [[ -z "$ANDROID_DEVICE" ]] && echo "⚠️  Aucun device Android connecté."
        [[ ! -f "$APK_DIR/$NEW_APK_NAME" ]] && echo "⚠️  APK introuvable : $APK_DIR/$NEW_APK_NAME"
    fi
fi

if [[ "$DO_IOS" == "1" ]]; then
    if [[ -n "$IOS_DEVICE" && -f "$IPA_DIR/$NEW_IPA_NAME" ]]; then
        if command -v ios-deploy >/dev/null 2>&1; then
            echo "6b. Installation IPA sur le device iOS ($IOS_DEVICE) via ios-deploy..."
            ios-deploy --id "$IOS_DEVICE" --bundle "$IPA_DIR/$NEW_IPA_NAME" --no-wifi
        else
            echo "6b. Installation IPA sur le device iOS ($IOS_DEVICE) via xcrun devicectl..."
            xcrun devicectl device install app --device "$IOS_DEVICE" "$IPA_DIR/$NEW_IPA_NAME"
        fi
        INSTALLED_IOS=1
    else
        [[ -z "$IOS_DEVICE" ]] && echo "⚠️  Aucun device iOS connecté."
        [[ ! -f "$IPA_DIR/$NEW_IPA_NAME" ]] && echo "⚠️  IPA introuvable : $IPA_DIR/$NEW_IPA_NAME"
    fi
fi

# ---------------------------------------------------------------------------
# Logs (sur les cibles réellement installées)
# ---------------------------------------------------------------------------
echo "7. Lancement des logs filtrés sur '$LOG_FILTER' (CTRL+C pour arrêter)..."

if [[ "$INSTALLED_ANDROID" == "1" && "$INSTALLED_IOS" == "0" ]]; then
    adb -s "$ANDROID_DEVICE" logcat | grep --line-buffered "$LOG_FILTER"
elif [[ "$INSTALLED_IOS" == "1" && "$INSTALLED_ANDROID" == "0" ]]; then
    if command -v idevicesyslog >/dev/null 2>&1; then
        idevicesyslog -u "$IOS_DEVICE" | grep --line-buffered "$LOG_FILTER"
    else
        log stream --predicate 'processImagePath CONTAINS "Runner"' \
            | grep --line-buffered "$LOG_FILTER"
    fi
elif [[ "$INSTALLED_ANDROID" == "1" && "$INSTALLED_IOS" == "1" ]]; then
    echo "   (deux cibles installées : logs Android + iOS en parallèle)"
    adb -s "$ANDROID_DEVICE" logcat | grep --line-buffered "$LOG_FILTER" &
    if command -v idevicesyslog >/dev/null 2>&1; then
        idevicesyslog -u "$IOS_DEVICE" | grep --line-buffered "$LOG_FILTER"
    else
        log stream --predicate 'processImagePath CONTAINS "Runner"' \
            | grep --line-buffered "$LOG_FILTER"
    fi
else
    echo "⚠️  Aucune cible installée : logs non lancés."
    exit 1
fi
