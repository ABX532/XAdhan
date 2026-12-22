#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="${SCRIPT_PATH:-$APP_DIR/xadhan.py}"
ICON_PATH="$APP_DIR/XAdhanIcon.png"
LOG_PATH="$APP_DIR/xadhan.log"
LAUNCHER_PATH="$APP_DIR/start_xadhan.sh"

AUTOSTART_DIR="$HOME/.config/autostart"
AUTOSTART_FILE="$AUTOSTART_DIR/xadhan.desktop"
APPS_DIR="$HOME/.local/share/applications"
MENU_FILE="$APPS_DIR/xadhan.desktop"
DESKTOP_DIR="${XDG_DESKTOP_DIR:-$HOME/Desktop}"
DESKTOP_FILE="$DESKTOP_DIR/xadhan.desktop"

echo "==============================================================="
echo "XAdhan Setup (Linux)"
echo "==============================================================="

ask_yes_no() {
  local prompt="$1"
  local reply
  while true; do
    read -r -p "$prompt [y/n]: " reply
    case "${reply,,}" in
      y|yes) return 0 ;;
      n|no)  return 1 ;;
      *) echo "Please answer y or n." ;;
    esac
  done
}

echo "==> Checking python3 and nohup..."
command -v python3 >/dev/null 2>&1 || { echo "Error: python3 not found"; exit 1; }
command -v nohup  >/dev/null 2>&1 || { echo "Error: nohup not found (coreutils)"; exit 1; }

if [ ! -f "$ICON_PATH" ]; then
  echo "Warning: Icon not found at $ICON_PATH"
fi

detect_distro_family() {
  local id="" id_like=""
  if [ -r /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    id="${ID:-}"
    id_like="${ID_LIKE:-}"
  fi

  local combined="${id} ${id_like}"
  case "$combined" in
    *ubuntu*|*debian*|*mint*|*pop*|*kali*|*elementary*|*zorin*)
      echo "debian"
      ;;
    *fedora*|*rhel*|*centos*|*rocky*|*alma*)
      echo "fedora"
      ;;
    *arch*|*manjaro*|*endeavouros*|*garuda*|*artix*)
      echo "arch"
      ;;
    *opensuse*|*suse*)
      echo "suse"
      ;;
    *alpine*)
      echo "alpine"
      ;;
    *)
      echo "unknown"
      ;;
  esac
}

install_tray_deps() {
  if python3 -c "import gi; gi.require_version('AyatanaAppIndicator3', '0.1')" >/dev/null 2>&1 \
     || python3 -c "import gi; gi.require_version('AppIndicator3', '0.1')" >/dev/null 2>&1; then
    echo "AppIndicator + PyGObject already available."
    return 0
  fi

  local family
  family="$(detect_distro_family)"
  echo "==> Detected Linux family: $family"

  case "$family" in
    debian)
      if command -v apt-get >/dev/null 2>&1; then
        sudo apt-get update
        sudo apt-get install -y gir1.2-ayatanaappindicator3-0.1 python3-gi || true
      fi
      ;;
    fedora)
      if command -v dnf >/dev/null 2>&1; then
        sudo dnf install -y python3-gobject libayatana-appindicator-gtk3 || true
      fi
      ;;
    arch)
      if command -v pacman >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm python-gobject libayatana-appindicator || true
      fi
      ;;
    suse)
      if command -v zypper >/dev/null 2>&1; then
        sudo zypper --non-interactive install python3-gobject libayatana-appindicator3-1 || true
      fi
      ;;
    alpine)
      if command -v apk >/dev/null 2>&1; then
        sudo apk add --no-cache py3-gobject3 libayatana-appindicator || true
      fi
      ;;
    *)
      echo "Unknown distro in /etc/os-release; trying available package manager fallback..."
      if command -v apt-get >/dev/null 2>&1; then
        sudo apt-get update && sudo apt-get install -y gir1.2-ayatanaappindicator3-0.1 python3-gi || true
      elif command -v dnf >/dev/null 2>&1; then
        sudo dnf install -y python3-gobject libayatana-appindicator-gtk3 || true
      elif command -v pacman >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm python-gobject libayatana-appindicator || true
      elif command -v zypper >/dev/null 2>&1; then
        sudo zypper --non-interactive install python3-gobject libayatana-appindicator3-1 || true
      fi
      ;;
  esac
}

echo "==> Checking Linux tray dependencies..."
install_tray_deps

TRAY_BACKEND_LINE=""
if ! python3 -c "import gi; gi.require_version('AyatanaAppIndicator3', '0.1')" >/dev/null 2>&1 \
   && ! python3 -c "import gi; gi.require_version('AppIndicator3', '0.1')" >/dev/null 2>&1; then
  echo "Warning: AppIndicator GI typelib not found; falling back to PYSTRAY_BACKEND=xorg."
  TRAY_BACKEND_LINE='export PYSTRAY_BACKEND=xorg'
fi

echo "==> Checking Python requirements..."
MISSING=()
python3 -c "import requests"          >/dev/null 2>&1 || MISSING+=("requests")
python3 -c "import pygame"            >/dev/null 2>&1 || MISSING+=("pygame")
python3 -c "import pystray"           >/dev/null 2>&1 || MISSING+=("pystray")
python3 -c "import PIL"               >/dev/null 2>&1 || MISSING+=("pillow")
python3 -c "import desktop_notifier"  >/dev/null 2>&1 || MISSING+=("desktop-notifier")

if [ "${#MISSING[@]}" -gt 0 ]; then
  echo "Installing missing packages: ${MISSING[*]}"
  if ! python3 -m pip install --upgrade "${MISSING[@]}"; then
    echo "Retrying with --break-system-packages..."
    python3 -m pip install --break-system-packages --upgrade "${MISSING[@]}"
  fi
else
  echo "All Python requirements are installed."
fi

echo "==> Creating nohup launcher: $LAUNCHER_PATH"
cat > "$LAUNCHER_PATH" <<EOF
#!/usr/bin/env bash
set -euo pipefail
cd "$APP_DIR"
${TRAY_BACKEND_LINE}

# Avoid duplicate background instances
if pgrep -f "python3 -u $SCRIPT_PATH" >/dev/null 2>&1; then
  exit 0
fi

nohup python3 -u "$SCRIPT_PATH" >> "$LOG_PATH" 2>&1 < /dev/null &
EOF
chmod +x "$LAUNCHER_PATH"

echo ""
if ask_yes_no "Add XADHAN to Autostart (run on login)?"; then
  mkdir -p "$AUTOSTART_DIR"
  cat > "$AUTOSTART_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=XAdhan
Comment=Auto-detect Salah times, play Adhan, and show tray controls
Exec=$LAUNCHER_PATH
Icon=$ICON_PATH
Terminal=false
X-GNOME-Autostart-enabled=true
EOF
  echo "  -> Added Autostart entry: $AUTOSTART_FILE"
else
  echo "  -> Skipped Autostart entry."
fi

if ask_yes_no "Add XADHAN to the Start / Applications Menu?"; then
  mkdir -p "$APPS_DIR"
  cat > "$MENU_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=XAdhan
Comment=Auto-detect Salah times, play Adhan, and show tray controls
Exec=$LAUNCHER_PATH
Icon=$ICON_PATH
Terminal=false
Categories=Utility;
StartupNotify=false
EOF
  chmod +x "$MENU_FILE"
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APPS_DIR" || true
  fi
  echo "  -> Added Start Menu entry: $MENU_FILE"
else
  echo "  -> Skipped Start Menu entry."
fi

if ask_yes_no "Add XADHAN shortcut to your Desktop"; then
  mkdir -p "$DESKTOP_DIR"
  cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=XAdhan
Comment=Auto-detect Salah times, play Adhan, and show tray controls
Exec=$LAUNCHER_PATH
Icon=$ICON_PATH
Terminal=false
Categories=Utility;
StartupNotify=false
EOF
  chmod +x "$DESKTOP_FILE"
  # Mark as trusted on GNOME/XFCE if gio is available
  if command -v gio >/dev/null 2>&1; then
    gio set "$DESKTOP_FILE" metadata::trusted true >/dev/null 2>&1 || true
  fi
  echo "  -> Added Desktop shortcut: $DESKTOP_FILE"
else
  echo "  -> Skipped Desktop shortcut."
fi

echo ""
if ask_yes_no "Start XAdhan Right Now?"; then
    echo "==> Starting XADHAN with nohup..."
    "$LAUNCHER_PATH"
else
    echo "  -> Skipped XAdhan Start."
fi

echo "Done!"
echo "  Launcher: $LAUNCHER_PATH"
echo "  Icon:     $ICON_PATH"
echo "  Logs:     $LOG_PATH"
echo "  Stop:     pkill -f 'python3 -u $SCRIPT_PATH'"
