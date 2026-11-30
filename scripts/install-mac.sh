#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/DockFolder"
APP="$HOME/Applications/Dock Folder.app"
BIN_NAME="Dock Folder"
killall "Dock Folder" 2>/dev/null || true
sleep 0.4
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
SDK="$(xcrun --show-sdk-path)"
swiftc \
  -sdk "$SDK" \
  -target arm64-apple-macosx26.0 \
  -swift-version 5 \
  -O \
  -framework AppKit \
  -framework Quartz \
  -framework QuickLookThumbnailing \
  -o "$APP/Contents/MacOS/$BIN_NAME" \
  "$SRC"/*.swift
python3 - << 'PY'
import plistlib
from pathlib import Path
app = Path.home() / "Applications" / "Dock Folder.app"
plist = {
    "CFBundleDevelopmentRegion": "en",
    "CFBundleExecutable": "Dock Folder",
    "CFBundleIdentifier": "com.andyylin.dockfolder",
    "CFBundleInfoDictionaryVersion": "6.0",
    "CFBundleName": "Dock Folder",
    "CFBundleDisplayName": "Dock Folder",
    "CFBundlePackageType": "APPL",
    "CFBundleShortVersionString": "1.0",
    "CFBundleVersion": "1",
    "LSMinimumSystemVersion": "26.0",
    "NSPrincipalClass": "NSApplication",
    "NSHighResolutionCapable": True,
    "CFBundleDocumentTypes": [
        {
            "CFBundleTypeName": "Folder",
            "CFBundleTypeRole": "Viewer",
            "LSHandlerRank": "Alternate",
            "LSItemContentTypes": ["public.folder"],
        }
    ],
}
(app / "Contents" / "Info.plist").write_bytes(plistlib.dumps(plist))
print("plist_ok", app)
PY
codesign --force --sign - "$APP"
codesign -v "$APP"
echo BUILD_OK
