#!/bin/bash
#
# Build + install + logcat pour scrabble_chen
# Usage: bin/build_install.bash [-t] [-c] [filtre_logcat]

set -e

# ---------------------------------------------------------------------------
# 1. Mise à jour des numéros de version (constants.dart + pubspec.yaml)
# ---------------------------------------------------------------------------
bin/version_update.bash

CONSTANTS_FILE="/data/flutter/scrabble_chen/lib/constants.dart"
PUBSPEC_FILE="/data/flutter/scrabble_chen/pubspec.yaml"
APK_DIR="build/app/outputs/flutter-apk"
APK_NAME="app-release.apk"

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

NEW_NAME="starWords-v$VERSION.apk"

# ---------------------------------------------------------------------------
# Aide
# ---------------------------------------------------------------------------
if [[ "$1" == "?" || "$1" == "h" ]]; then
    echo "
    installe la release $NEW_NAME sur le 1er device adb trouvé
    et lance le log adb filtré sur 'flutter'.

    La compilation crée un fichier app-release.apk par défaut. Ce script
    fait une copie nommée $NEW_NAME.

    Syntaxe: $0 <-tc> <string>
        t: Affiche les commandes exécutées
        c: compiler avant d'installer

        <string> filtre logcat ('flutter' par défaut)."
    exit 1
fi

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------
if [[ "$1" == -*'t'* ]]; then
    set -x
fi

LOGCAT_FILTER="flutter"
if [[ "$1" != -* ]]; then
    LOGCAT_FILTER="$1"
fi

# ---------------------------------------------------------------------------
# Compilation
# ---------------------------------------------------------------------------
if [[ "$1" == -*'c'* ]]; then
    echo "1. Nettoyage des builds précédents..."
    flutter clean

    echo "2. Récupération des dépendances..."
    flutter pub get

    echo "3. Compilation APK release (version $VERSION, build $BUILD_NUMBER)..."
    flutter build apk --release --target-platform android-arm,android-arm64

    echo "4. Copie et renommage de l'apk..."
    cp "$APK_DIR/$APK_NAME" "$APK_DIR/$NEW_NAME"

    # Vérification post-build : versionCode et versionName dans l'APK
    if command -v aapt >/dev/null 2>&1; then
        echo "5. Vérification de l'APK compilé..."
        aapt dump badging "$APK_DIR/$APK_NAME" \
            | grep -E "package:|versionCode|versionName" \
            | sed 's/^/   /'
    else
        echo "5. (aapt non disponible, vérification ignorée)"
    fi
fi

# ---------------------------------------------------------------------------
# Installation
# ---------------------------------------------------------------------------
echo "6. Installation sur le device..."
adb install -r "$APK_DIR/$NEW_NAME"

# ---------------------------------------------------------------------------
# Logcat
# ---------------------------------------------------------------------------
echo "7. Lancement de logcat filtré sur '$LOGCAT_FILTER' (CTRL+C pour arrêter)..."
adb logcat | grep "$LOGCAT_FILTER"
