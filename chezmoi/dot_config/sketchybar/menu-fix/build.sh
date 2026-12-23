#!/bin/bash
# Build a separate SketchyBar for macOS 27 without changing Homebrew's keg.
set -euo pipefail
out=$(cd "$(dirname "$0")" && pwd)
archive="${HOME}/Library/Caches/Homebrew/sketchybar--2.24.1.tar.gz"
sha=802c689799ecec741f5bff1926c37f247fd6ad23524edfbccc9a0f817fd7238a
printf '%s  %s\n' "${sha}" "${archive}" | shasum -a 256 -c -
work=$(mktemp -d "${TMPDIR:-/tmp}/sketchybar-build.XXXXXXXX")
cd "${work}"
tar -xzf "${archive}" --strip-components 1 SketchyBar-2.24.1/{src,makefile,LICENSE.md}
patch -p1 -F0 < "${out}/892.patch"
env -u CFLAGS -u CXXFLAGS -u LDFLAGS CLANG_MODULE_CACHE_PATH="${work}/modules" make -s -j4 arm64
clang -O2 -Wl,-dead_strip -I. "${out}/../tests/menu-level.c" bin/bar.o \
  -framework Carbon -framework AppKit -o level-test
./level-test
codesign --force -s - bin/sketchybar
codesign --verify --strict bin/sketchybar
bin/sketchybar --version

# Keep the standard service label, logging, PATH, and launch behavior.
cp /opt/homebrew/opt/sketchybar/sh.brew.sketchybar.plist sketchybar.plist
plutil -remove ProgramArguments.0 sketchybar.plist
plutil -insert ProgramArguments.0 -string "${out}/sketchybar" sketchybar.plist
plutil -insert EnvironmentVariables.SKETCHYBAR_TOPMOST -string off sketchybar.plist
plutil -lint sketchybar.plist
plutil -extract ProgramArguments json -o - sketchybar.plist |
  jq -e --arg exe "${out}/sketchybar" '. == [$exe]' >/dev/null
mv bin/sketchybar LICENSE.md sketchybar.plist "${out}/"
