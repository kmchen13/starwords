#!/usr/bin/env bash
# Ajoute l'en-tête SPDX BUSL-1.1 à tous les fichiers de lib/
# Usage: ./add_license_header.sh
# Idempotent : n'ajoute pas l'en-tête s'il est déjà présent.

set -euo pipefail

ROOT_DIR="lib"
COPYRIGHT="SPDX-FileCopyrightText: 2026 Thierry Chen"
LICENSE_ID="SPDX-License-Identifier: BUSL-1.1"
MARKER="SPDX-License-Identifier"

# Extensions de fichiers à traiter (Dart + fichiers de config courants dans lib/)
EXTENSIONS=("dart" "yaml" "json" "txt")

# Extensions où l'en-tête doit être en style // (code)
CODE_EXTS=("dart")
# Extensions où l'en-tête doit être en style # (config)
HASH_EXTS=("yaml" "json" "txt")

count=0
skipped=0

for ext in "${EXTENSIONS[@]}"; do
  while IFS= read -r -d '' file; do
    # Vérifie si l'en-tête est déjà présent (dans les 5 premières lignes)
    if head -n 5 "$file" | grep -q "$MARKER"; then
      skipped=$((skipped + 1))
      continue
    fi

    # Détermine le style de commentaire selon l'extension
    if [[ " ${CODE_EXTS[*]} " == *" $ext "* ]]; then
      header="// $COPYRIGHT\n// $LICENSE_ID\n"
    else
      header="# $COPYRIGHT\n# $LICENSE_ID\n"
    fi

    # Préserve un éventuel shebang en première ligne
    if head -n 1 "$file" | grep -q '^#!'; then
      shebang=$(head -n 1 "$file")
      tail -n +2 "$file" > "$file.tmp"
      { printf '%s\n' "$shebang"; printf '%b' "$header"; cat "$file.tmp"; } > "$file"
      rm "$file.tmp"
    else
      { printf '%b' "$header"; cat "$file"; } > "$file.tmp"
      mv "$file.tmp" "$file"
    fi

    count=$((count + 1))
  done < <(find "$ROOT_DIR" -type f -name "*.$ext" -print0)
done

echo "En-têtes ajoutés : $count fichier(s)"
echo "Déjà présents (ignorés) : $skipped fichier(s)"
