#!/bin/bash
# Installa o aggiorna TorrentSiummer. Non chiede password e non tocca qBittorrent.
set -euo pipefail

main() {
  [ "$(uname)" = Darwin ] || { echo "TorrentSiummer funziona solo su Mac."; exit 1; }
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || { echo "Serve macOS 14 (Sonoma) o successivo."; exit 1; }

  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  zip="${SIUMMER_ZIP:-}"
  if [ -z "$zip" ]; then
    echo "Scarico TorrentSiummer…"
    zip="$tmp/TorrentSiummer.zip"
    curl -fL --progress-bar -o "$zip" https://github.com/mpcicco/TorrentSiummer/releases/latest/download/TorrentSiummer.zip
  fi
  ditto -x -k "$zip" "$tmp/app"
  codesign --verify --strict "$tmp/app/TorrentSiummer.app" || { echo "Il file scaricato è danneggiato: riprova."; exit 1; }

  # Se c'è già, la aggiorna dov'è.
  if [ -d "$HOME/Applications/TorrentSiummer.app" ]; then dir="$HOME/Applications"
  elif [ -w /Applications ]; then dir=/Applications
  else dir="$HOME/Applications"; mkdir -p "$dir"; fi

  if pgrep -xq TorrentSiummer; then
    osascript -e 'quit app id "it.torrentsiummer.app"' >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq TorrentSiummer || break; sleep 0.3; done
  fi
  rm -rf "$dir/TorrentSiummer.app"
  ditto "$tmp/app/TorrentSiummer.app" "$dir/TorrentSiummer.app"
  open "$dir/TorrentSiummer.app"
  echo "Fatto: TorrentSiummer è in $dir ed è aperto. Lo trovi nella barra dei menu (icona della lente)."
}

main
