#!/bin/bash
set -e

CONSTANTS_FILE="/data/flutter/scrabble_chen/lib/constants.dart"
PUBSPEC_FILE="/data/flutter/scrabble_chen/pubspec.yaml"

VERSION=$(bin/version_last.bash)

if [ -z "$VERSION" ]; then
  echo "❌ ERREUR : last_version.bash n'a retourné aucune version."
  exit 1
fi

# Version actuellement dans pubspec.yaml (sans le +N)
CURRENT_PUBSPEC_VERSION=$(grep -E '^version: ' "$PUBSPEC_FILE" | sed -E 's/^version: ([0-9]+\.[0-9]+\.[0-9]+).*/\1/')

# Mise à jour de constants.dart
sed -i "s/^const String version = \".*\";/const String version = \"$VERSION\";/" "$CONSTANTS_FILE"
echo "✅ $CONSTANTS_FILE mis à jour avec version = $VERSION"

# Mise à jour de pubspec.yaml
if [ "$VERSION" = "$CURRENT_PUBSPEC_VERSION" ]; then
  echo "ℹ️  $PUBSPEC_FILE déjà à jour (version = $VERSION), build number inchangé."
else
  BUILD_NUMBER=$(grep -E '^version: [0-9]+\.[0-9]+\.[0-9]+\+[0-9]+' "$PUBSPEC_FILE" | sed -E 's/^version: [0-9]+\.[0-9]+\.[0-9]+\+([0-9]+).*/\1/')
  if [ -n "$BUILD_NUMBER" ]; then
    NEW_BUILD=$((BUILD_NUMBER + 1))
    sed -i -E "s/^version: [0-9]+\.[0-9]+\.[0-9]+(\+[0-9]+)?/version: $VERSION+$NEW_BUILD/" "$PUBSPEC_FILE"
    echo "✅ $PUBSPEC_FILE mis à jour avec version = $VERSION+$NEW_BUILD"
  else
    sed -i -E "s/^version: [0-9]+\.[0-9]+\.[0-9]+(\+[0-9]+)?/version: $VERSION/" "$PUBSPEC_FILE"
    echo "✅ $PUBSPEC_FILE mis à jour avec version = $VERSION"
  fi
fi
