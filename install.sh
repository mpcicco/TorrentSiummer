#!/bin/bash
# Installa o aggiorna Scova. Non chiede password e non tocca qBittorrent.
set -euo pipefail

main() {
  [ "$(uname)" = Darwin ] || { echo "Scova funziona solo su Mac."; exit 1; }
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || { echo "Serve macOS 14 (Sonoma) o successivo."; exit 1; }

  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  zip="${SCOVA_ZIP:-}"
  if [ -z "$zip" ]; then
    echo "Scarico Scova…"
    zip="$tmp/Scova.zip"
    curl -fL --progress-bar -o "$zip" https://github.com/mpcicco/Scova/releases/latest/download/Scova.zip
  fi
  ditto -x -k "$zip" "$tmp/app"
  codesign --verify --strict "$tmp/app/Scova.app" || { echo "Il file scaricato è danneggiato: riprova."; exit 1; }

  # Se c'è già, la aggiorna dov'è.
  if [ -d "$HOME/Applications/Scova.app" ]; then dir="$HOME/Applications"
  elif [ -w /Applications ]; then dir=/Applications
  else dir="$HOME/Applications"; mkdir -p "$dir"; fi

  if pgrep -xq Scova; then
    osascript -e 'quit app id "it.scova.app"' >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq Scova || break; sleep 0.3; done
  fi
  rm -rf "$dir/Scova.app"
  ditto "$tmp/app/Scova.app" "$dir/Scova.app"
  open "$dir/Scova.app"
  echo "Fatto: Scova è in $dir ed è aperta. La trovi nella barra dei menu (icona della lente)."
}

main
