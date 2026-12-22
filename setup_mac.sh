#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="${SCRIPT_PATH:-$APP_DIR/xadhan.py}"
ICON_PNG="$APP_DIR/XAdhanIcon.png"
LOG_PATH="$APP_DIR/xadhan.log"
LAUNCHER_PATH="$APP_DIR/start_xadhan.sh"

PLIST_LABEL="com.xadhan.agent"
PLIST_FILE="$HOME/Library/LaunchAgents/$PLIST_LABEL.plist"
APP_BUNDLE="$HOME/Applications/XAdhan.app"
DESKTOP_FILE="$HOME/Desktop/XAdhan.command"

echo "==============================================================="
echo "XAdhan Setup (macOS)"
echo "==============================================================="

ask_yes_no() {
  local prompt="$1"
  local reply
  while true; do
    read -r -p "$prompt [y/n]: " reply
    case "$(printf '%s' "$reply" | tr '[:upper:]' '[:lower:]')" in
      y|yes) return 0 ;;
      n|no)  return 1 ;;
      *) echo "Please answer y or n." ;;
    esac
  done
}

echo "==> Checking python3..."
command -v python3 >/dev/null 2>&1 || { echo "Error: python3 not found. Install via Homebrew or python.org."; exit 1; }

if [ ! -f "$ICON_PNG" ]; then
  echo "Warning: Icon not found at $ICON_PNG"
fi

echo "==> Checking Python requirements..."
MISSING=()
python3 -c "import requests"         >/dev/null 2>&1 || MISSING+=("requests")
python3 -c "import pygame"           >/dev/null 2>&1 || MISSING+=("pygame")
python3 -c "import pystray"          >/dev/null 2>&1 || MISSING+=("pystray")
python3 -c "import PIL"              >/dev/null 2>&1 || MISSING+=("pillow")
python3 -c "import desktop_notifier" >/dev/null 2>&1 || MISSING+=("desktop-notifier")

if [ "${#MISSING[@]}" -gt 0 ]; then
  echo "Installing missing packages: ${MISSING[*]}"
  python3 -m pip install --upgrade "${MISSING[@]}"
else
  echo "All Python requirements are installed."
fi

echo "==> Creating background launcher: $LAUNCHER_PATH"
cat > "$LAUNCHER_PATH" <<EOF
#!/usr/bin/env bash
set -euo pipefail
cd "$APP_DIR"

if pgrep -f "python3 -u $SCRIPT_PATH" >/dev/null 2>&1; then
  exit 0
fi

nohup python3 -u "$SCRIPT_PATH" >> "$LOG_PATH" 2>&1 < /dev/null &
EOF
chmod +x "$LAUNCHER_PATH"

build_app_bundle() {
  local contents="$APP_BUNDLE/Contents"
  local macos_dir="$contents/MacOS"
  local res_dir="$contents/Resources"

  mkdir -p "$macos_dir" "$res_dir"

  cat > "$macos_dir/XAdhan" <<EOF
#!/usr/bin/env bash
exec "$LAUNCHER_PATH"
EOF
  chmod +x "$macos_dir/XAdhan"

  local icon_name="XAdhanIcon"
  if [ -f "$ICON_PNG" ] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
    local iconset
    iconset="$(mktemp -d)/XAdhanIcon.iconset"
    mkdir -p "$iconset"
    for sz in 16 32 128 256 512; do
      sips -z "$sz" "$sz" "$ICON_PNG" --out "$iconset/icon_${sz}x${sz}.png" >/dev/null 2>&1 || true
      local sz2=$((sz * 2))
      sips -z "$sz2" "$sz2" "$ICON_PNG" --out "$iconset/icon_${sz}x${sz}@2x.png" >/dev/null 2>&1 || true
    done
    iconutil -c icns "$iconset" -o "$res_dir/XAdhanIcon.icns" >/dev/null 2>&1 || true
  fi

  cat > "$contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>XAdhan</string>
  <key>CFBundleDisplayName</key>
  <string>XAdhan</string>
  <key>CFBundleIdentifier</key>
  <string>com.xadhan.app</string>
  <key>CFBundleVersion</key>
  <string>1.0</string>
  <key>CFBundleExecutable</key>
  <string>XAdhan</string>
  <key>CFBundleIconFile</key>
  <string>$icon_name</string>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
EOF
}

echo ""
if ask_yes_no "Add XAdhan to Autostart (run on login via LaunchAgent)?"; then
  mkdir -p "$(dirname "$PLIST_FILE")"
  cat > "$PLIST_FILE" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$PLIST_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$LAUNCHER_PATH</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>$LOG_PATH</string>
  <key>StandardErrorPath</key>
  <string>$LOG_PATH</string>
</dict>
</plist>
EOF
  launchctl unload "$PLIST_FILE" >/dev/null 2>&1 || true
  launchctl load "$PLIST_FILE" >/dev/null 2>&1 || true
  echo "  -> Added Autostart entry: $PLIST_FILE"
else
  echo "  -> Skipped Autostart entry."
fi

if ask_yes_no "Add XAdhan to Applications / Spotlight?"; then
  build_app_bundle
  echo "  -> Added App bundle: $APP_BUNDLE"
else
  echo "  -> Skipped Applications entry."
fi

if ask_yes_no "Add XAdhan launcher to your Desktop?"; then
  cat > "$DESKTOP_FILE" <<EOF
#!/usr/bin/env bash
exec "$LAUNCHER_PATH"
EOF
  chmod +x "$DESKTOP_FILE"
  echo "  -> Added Desktop launcher: $DESKTOP_FILE"
else
  echo "  -> Skipped Desktop launcher."
fi

echo ""
if ask_yes_no "Start XAdhan Right Now?"; then
  echo "==> Starting XAdhan in background..."
  "$LAUNCHER_PATH"
else
  echo "  -> Skipped XAdhan Start."
fi

echo "Done!"
echo "  Launcher: $LAUNCHER_PATH"
echo "  Logs:     $LOG_PATH"
echo "  Stop:     pkill -f 'python3 -u $SCRIPT_PATH'"
