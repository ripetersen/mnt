#!/bin/sh
# Installs mnt and umnt into $PREFIX/bin.
#
#   curl -fsSL https://raw.githubusercontent.com/ripetersen/mnt/main/install.sh | sh
#
# Run from a checkout (./install.sh), it installs that checkout instead.
#
# Environment:
#   PREFIX   install prefix (default: ~/.local)
#   MNT_REF  branch or tag to download (default: main)

set -eu

REPO="ripetersen/mnt"

download() {
  if command -v curl > /dev/null 2>&1; then
    curl -fsSL "$1" -o "$2"
  elif command -v wget > /dev/null 2>&1; then
    wget -q "$1" -O "$2"
  else
    echo "Error: curl or wget is required" >&2
    return 1
  fi
}

# Everything runs from main, called on the last line, so that a download cut
# short cannot execute half a script.
main() {
  bin_dir="${PREFIX:-$HOME/.local}/bin"
  checkout_source="$(dirname "$0")/src/mnt"
  tmp="$(mktemp)"
  trap 'rm -f "$tmp"' EXIT

  case "$0" in
    *install.sh)
      if [ -f "$checkout_source" ]; then
        cp "$checkout_source" "$tmp"
      fi
      ;;
  esac
  if [ ! -s "$tmp" ]; then
    download "https://raw.githubusercontent.com/$REPO/${MNT_REF:-main}/src/mnt" "$tmp"
  fi

  if ! head -n 1 "$tmp" | grep -q '^#!/bin/bash'; then
    echo "Error: what was downloaded is not the mnt script" >&2
    return 1
  fi

  mkdir -p "$bin_dir"
  install -m 755 "$tmp" "$bin_dir/mnt"
  ln -sfn mnt "$bin_dir/umnt"
  echo "Installed $("$bin_dir/mnt" --version) to $bin_dir (mnt, umnt)"

  case ":$PATH:" in
    *":$bin_dir:"*) ;;
    *) echo "Note: $bin_dir is not in your PATH" ;;
  esac
  if ! command -v jq > /dev/null 2>&1; then
    echo "Note: mnt needs jq (e.g. sudo apt install jq)"
  fi
}

main
