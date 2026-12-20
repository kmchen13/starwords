#!/usr/bin/env bash
# logcat-starwords.sh — choisir un appareil USB et afficher les logs de starwords

set -euo pipefail

# --- Vérification d'adb ---
if ! command -v adb >/dev/null 2>&1; then
    echo "Erreur : adb introuvable dans le PATH." >&2
    exit 1
fi

# --- Lister les appareils connectés en USB ---
# On garde uniquement les lignes "device" (pas unauthorized/offline)
mapfile -t DEVICES < <(adb devices | awk 'NR>1 && $2=="device" {print $1}')

if [[ ${#DEVICES[@]} -eq 0 ]]; then
    echo "Aucun appareil USB connecté (ou non autorisé)." >&2
    adb devices
    exit 1
fi

# --- Sélection de l'appareil ---
if [[ ${#DEVICES[@]} -eq 1 ]]; then
    SERIAL="${DEVICES[0]}"
    echo "Un seul appareil détecté : $SERIAL"
else
    echo "Appareils connectés :"
    for i in "${!DEVICES[@]}"; do
        printf "  [%d] %s\n" "$((i+1))" "${DEVICES[$i]}"
    done
    read -r -p "Choisis un appareil (1-${#DEVICES[@]}) : " CHOICE
    if ! [[ "$CHOICE" =~ ^[0-9]+$ ]] || (( CHOICE < 1 || CHOICE > ${#DEVICES[@]} )); then
        echo "Choix invalide." >&2
        exit 1
    fi
    SERIAL="${DEVICES[$((CHOICE-1))]}"
fi

echo "Appareil sélectionné : $SERIAL"

# --- Récupérer le PID de starwords ---
# Le nom de package doit correspondre à celui installé sur le téléphone.
# Adapte PACKAGE si besoin (ex: com.example.starwords).
PACKAGE="${STARWORDS_PACKAGE:-com.starwords}"

PID="$(adb -s "$SERIAL" shell pidof "$PACKAGE" 2>/dev/null | tr -d '\r' || true)"

if [[ -z "$PID" ]]; then
    echo "L'application $PACKAGE n'est pas en cours d'exécution sur $SERIAL." >&2
    echo "Lance d'abord l'app sur le téléphone, puis relance ce script." >&2
    echo "(Tu peux aussi surcharger le package : STARWORDS_PACKAGE=xxx ./logcat-starwords.sh)" >&2
    exit 1
fi

echo "PID de $PACKAGE : $PID"
echo "Affichage des logs (Ctrl+C pour arrêter)..."

# --- Logs filtrés sur le PID de starwords ---
exec adb -s "$SERIAL" logcat --pid="$PID" -v threadtime
