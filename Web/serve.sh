#!/bin/zsh
# Plays the built game on this Mac only: open http://localhost:8123 (Ctrl-C to stop).
cd "${GALAXIAN_WEB_BUILD_DIR:-$HOME/Developer/Builds/Galaxian-Web}/site"
exec python3 -m http.server 8123 --bind 127.0.0.1
