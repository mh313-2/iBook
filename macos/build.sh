#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
echo '2a510c79a0b06bec67f0d0d6fb11385de84b86804fa16c1e7e78d8b4b127fc87  iBook-Android-v0.6.1.zip' | shasum -a 256 -c -
mkdir -p dist/iBook.app/Contents/{MacOS,Resources}
app=dist/iBook.app/Contents
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unzip -q iBook-Android-v0.6.1.zip -d "$tmp"
python3 "$tmp/validate_library.py" "$tmp/library.json"
cp "$tmp/library.json" "$app/Resources/library.json"
python3 - "$tmp/android/app/src/main/assets/index.html" "$app/Resources/index.html" <<'PY'
from pathlib import Path
import sys
s = Path(sys.argv[1]).read_text(encoding="utf-8")
anchor = "workspaceReady=true;activateWorkspace();"
assert s.count(anchor) == 1, "Shared UI changed; review Mac adapter"
s = s.replace(anchor, anchor + """
window.folioMacCommand = name => {
 if (name === 'back') appBack();
 if (name === 'new') addHomeTab();
 if (name === 'tabs') { if ($('tabOverview').hidden) showTabs(); else hideTabs(); }
 if (name === 'search') { if (!$('reader').hidden) newWorkspaceTab({view:'search'}); else setTab('search'); }
 if (name === 'sync') syncPoll(true);
};
window.folioOpenBook = id => {
 if (!$('tabOverview').hidden) hideTabs();
 if (!$('reader').hidden) newWorkspaceTab({view:'library',bookId:id,chapterId:null});
 else go(id);
};
""")
s = s.replace("Reading history and tabs stay on this phone.", "Reading history and tabs stay on this Mac.")
s = s.replace("Checks on launch, every minute while active, and periodically in the background.", "Checks on launch, on returning to the app, and every minute while active. No synchronization while iBook is closed.")
s = s.replace("Read-only token (optional for public repositories)", "Token (leave empty for your public library)")
s = s.replace("</style></head>", """
@media(min-width:900px){
 .app{max-width:960px}
 .main{padding-left:32px;padding-right:32px}
 .tab-grid{max-width:1000px;grid-template-columns:repeat(3,minmax(0,1fr))}
 .tab-card{height:205px}
}
</style></head>""", 1)
Path(sys.argv[2]).write_text(s, encoding="utf-8")
PY
python3 macos/polish.py "$app/Resources/index.html"
python3 macos/interactions.py "$app/Resources/index.html"
python3 macos/document_reader.py "$app/Resources/index.html" "$app/Resources/document.html"
node shared/unified-library-test.js
node shared/discovery-test.js
python3 shared/unified-library.py "$app/Resources/index.html"
node shared/semantic-previews-test.js
python3 shared/semantic-previews.py "$app/Resources/index.html"
python3 shared/semantic-previews.py "$app/Resources/document.html"
python3 macos/recursive_interface.py "$app/Resources/index.html" "$app/Resources/recursive.html"
python3 - "$app/Resources/recursive.html" "$tmp/recursive.js" <<'PY'
from pathlib import Path
from html.parser import HTMLParser
import sys
class Scripts(HTMLParser):
    def __init__(self):
        super().__init__();self.inside=False;self.parts=[]
    def handle_starttag(self,tag,attrs):
        if tag=="script":self.inside=True
    def handle_endtag(self,tag):
        if tag=="script":self.inside=False
    def handle_data(self,data):
        if self.inside:self.parts.append(data)
p=Scripts();p.feed(Path(sys.argv[1]).read_text());Path(sys.argv[2]).write_text("\n".join(p.parts))
PY
node --check "$tmp/recursive.js"
python3 - "$app/Resources/index.html" "$tmp/interface.js" <<'PY'
import sys
from pathlib import Path
from html.parser import HTMLParser
class Scripts(HTMLParser):
    def __init__(self):
        super().__init__(); self.inside=False; self.parts=[]
    def handle_starttag(self,tag,attrs):
        if tag=="script": self.inside=True
    def handle_endtag(self,tag):
        if tag=="script": self.inside=False
    def handle_data(self,data):
        if self.inside: self.parts.append(data)
s=Scripts(); s.feed(Path(sys.argv[1]).read_text()); Path(sys.argv[2]).write_text("\n".join(s.parts))
PY
node --check "$tmp/interface.js"
python3 - "$app/Resources/document.html" "$tmp/document-interface.js" <<'PY'
from html.parser import HTMLParser
from pathlib import Path
import sys
class Scripts(HTMLParser):
    def __init__(self):
        super().__init__(); self.inside=False; self.parts=[]
    def handle_starttag(self,tag,attrs):
        if tag=="script": self.inside=True
    def handle_endtag(self,tag):
        if tag=="script": self.inside=False
    def handle_data(self,data):
        if self.inside:self.parts.append(data)
s=Scripts();s.feed(Path(sys.argv[1]).read_text());Path(sys.argv[2]).write_text("\n".join(s.parts))
PY
node --check "$tmp/document-interface.js"
echo "PASS: source checksum, library validation, interface generation, shared regression tests and JavaScript syntax"
if [[ "${1:-}" == "--preflight-only" ]]; then
  exit 0
fi
# Generate a native icon from the original vector artwork.
xcrun swift macos/icon.swift "$tmp/icon.png"
mkdir "$tmp/iBook.iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$tmp/icon.png" --out "$tmp/iBook.iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" "$tmp/icon.png" --out "$tmp/iBook.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$tmp/iBook.iconset" -o "$app/Resources/iBook.icns"
test -s "$app/Resources/iBook.icns"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>iBook</string>
<key>CFBundleIdentifier</key><string>com.foliostudio.ibook.mac</string>
<key>CFBundleName</key><string>iBook</string>
<key>CFBundleDisplayName</key><string>iBook</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>iBook.icns</string>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>iBook Interactive Document</string>
<key>CFBundleTypeRole</key><string>Editor</string>
<key>LSHandlerRank</key><string>Alternate</string>
<key>LSItemContentTypes</key><array><string>com.foliostudio.ibook.document</string></array>
<key>CFBundleTypeExtensions</key><array><string>ibook</string></array>
<key>CFBundleTypeIconFile</key><string>iBook.icns</string>
</dict></array>
<key>UTExportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>com.foliostudio.ibook.document</string>
<key>UTTypeDescription</key><string>iBook Interactive Document</string>
<key>UTTypeConformsTo</key><array><string>public.data</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>ibook</string></array></dict>
</dict></array>
<key>CFBundleShortVersionString</key><string>1.16.0</string>
<key>CFBundleVersion</key><string>30</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
plutil -lint "$app/Info.plist"
sdk=$(xcrun --sdk macosx --show-sdk-path)
cp macos/iBook.swift "$tmp/main.swift"
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 5 -O -sdk "$sdk" -target "$arch-apple-macos12.0" \
    -framework Cocoa -framework WebKit -framework CryptoKit -framework SwiftUI "$tmp/main.swift" macos/LibraryExplorer.swift macos/IBookDocument.swift macos/ArchiveIndex.swift macos/RemoteCatalog.swift macos/ManagedArchive.swift macos/DocumentWorkspace.swift macos/RecursiveBook.swift -o "$tmp/ibook-$arch"
done
lipo -create "$tmp/ibook-arm64" "$tmp/ibook-x86_64" -output "$app/MacOS/iBook"
lipo "$app/MacOS/iBook" -verify_arch arm64 x86_64
codesign --force --sign - dist/iBook.app
codesign --verify --deep --strict dist/iBook.app
"$app/MacOS/iBook" --self-test "$app/Resources/library.json"
ditto -c -k --keepParent dist/iBook.app dist/iBook-macOS-universal.zip
# Test the actual archive that will be distributed, not just the staging app.
mkdir "$tmp/roundtrip"
ditto -x -k dist/iBook-macOS-universal.zip "$tmp/roundtrip"
roundtrip="$tmp/roundtrip/iBook.app/Contents"
test -x "$roundtrip/MacOS/iBook"
lipo "$roundtrip/MacOS/iBook" -verify_arch arm64 x86_64
codesign --verify --deep --strict "$tmp/roundtrip/iBook.app"
cmp "$app/Resources/index.html" "$roundtrip/Resources/index.html"
cmp "$app/Resources/document.html" "$roundtrip/Resources/document.html"
cmp "$app/Resources/recursive.html" "$roundtrip/Resources/recursive.html"
cmp "$app/Resources/library.json" "$roundtrip/Resources/library.json"
"$roundtrip/MacOS/iBook" --self-test "$roundtrip/Resources/library.json"
# Native window lifetime regression; no user state or network needed.
"$roundtrip/MacOS/iBook" --window-self-test
"$roundtrip/MacOS/iBook" --recursive-ui-self-test
"$roundtrip/MacOS/iBook" --workspace-ui-self-test "$roundtrip/Resources/library.json"
echo "PASS: distributable ZIP extraction, executable permissions, architectures, signature, resources and recovery self-tests"
shasum -a 256 dist/iBook-macOS-universal.zip > dist/iBook-macOS-universal.zip.sha256
