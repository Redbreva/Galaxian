#!/bin/sh
# Runs the Swift tests, building outside iCloud Drive in ~/Developer/Builds/Galaxian/.build.
cd "$(dirname "$0")" || exit 1
exec swift test --scratch-path "${GALAXIAN_BUILD_DIR:-$HOME/Developer/Builds/Galaxian}/.build" "$@"
