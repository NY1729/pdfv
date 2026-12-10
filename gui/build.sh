#!/bin/sh
# GUI 版 (Objective-C + C) を pdfv.app にビルド: gui/build/pdfv.app
set -e
cd "$(dirname "$0")"
APP=build/pdfv.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
clang -O2 -fobjc-arc -Wall -Wextra -Wno-unused-parameter -framework Cocoa -framework PDFKit -framework UniformTypeIdentifiers \
      main.m -o "$APP/Contents/MacOS/pdfv"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null 2>&1
du -sh "$APP" | cut -f1 | sed 's/^/pdfv.app: /'
