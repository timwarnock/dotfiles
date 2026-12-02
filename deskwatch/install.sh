#!/bin/sh
# Builds ~/Applications/DeskWatch.app, signs it, and (re)starts it as a launch agent that runs at login.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
APP="$HOME/Applications/DeskWatch.app"
LABEL=local.deskwatch
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/DeskWatch.log"
IDENTITY="DeskWatch Local Signing"
DOMAIN="gui/$(id -u)"

# A stable signing identity keeps the Camera and Input Monitoring permissions across rebuilds.
if ! security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
    KEYS=$(mktemp -d)
    cat > "$KEYS/cert.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
x509_extensions = ext
[dn]
CN = $IDENTITY
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
    PASS=$(openssl rand -hex 16)
    openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -keyout "$KEYS/key.pem" -out "$KEYS/cert.pem" -config "$KEYS/cert.cnf" 2>/dev/null
    openssl pkcs12 -export -legacy -inkey "$KEYS/key.pem" -in "$KEYS/cert.pem" -out "$KEYS/id.p12" -passout "pass:$PASS"
    security import "$KEYS/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$PASS" -T /usr/bin/codesign
    rm -rf "$KEYS"
    echo "created signing identity: $IDENTITY"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.deskwatch</string>
  <key>CFBundleName</key><string>DeskWatch</string>
  <key>CFBundleExecutable</key><string>deskwatch</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSUIElement</key><true/>
  <key>NSCameraUsageDescription</key><string>Takes a photo when the screen locks or unlocks, and checks whether anyone is at the desk.</string>
</dict>
</plist>
EOF
BUILD=$(mktemp -d)
clang -c -fobjc-arc -o "$BUILD/catcher.o" "$HERE/catcher.m"
swiftc -O -import-objc-header "$HERE/catcher.h" -o "$APP/Contents/MacOS/deskwatch" "$HERE/deskwatch.swift" "$BUILD/catcher.o"
rm -rf "$BUILD"
codesign --force --sign "$IDENTITY" "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
echo "built $APP"

mkdir -p "$(dirname "$PLIST")"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/deskwatch</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
  <key>ProcessType</key><string>Interactive</string>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
EOF

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
pkill -f "$APP/Contents/MacOS/deskwatch" 2>/dev/null || true
while launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; do sleep 0.2; done
launchctl bootstrap "$DOMAIN" "$PLIST"
echo "started $LABEL (log: $LOG)"
