# 🕌 XAdhan

A lightweight, cross-platform Python prayer time notifier and Adhan player that runs quietly in your system tray. It auto-detects your location, fetches accurate daily prayer times via the **AlAdhan API**, sends persistent desktop notifications with a **Stop Adhan** button, and plays the Adhan automatically.

---

## ✨ Features

* **Auto Location Detection:** Uses IP geolocation (`ipapi.co` / `ip-api.com` fallbacks) to detect your coordinates without manual setup.
* **Accurate Prayer Times:** Fetches daily schedules from the [AlAdhan API](https://aladhan.com/prayer-times-api) with local daily caching and country-specific calculation methods (e.g., Tunisia method `18`).
* **Next Prayer Countdown:** Tracks the remaining time until the next Salah (`NextSalat`).
* **Persistent Notifications:** Built with `desktop-notifier` supporting custom icons (`XAdhanIcon.png`), `timeout=0` (stays until dismissed), and an interactive **Stop Adhan** action button.
* **System Tray Menu:** Discord-style tray controller (`pystray` + `Pillow`) with options to:
  * Stop Adhan
  * Test Adhan
  * Refresh Prayer Times
  * Quit XAdhan
* **Silent Background Execution:** Runs detached from the terminal on Linux/macOS (`nohup`) and windowless on Windows (`pythonw.exe` / VBS launcher), with duplicate-instance protection.
* **One-Command Setup:** Interactive setup scripts for **Linux**, **macOS**, and **Windows** with optional Autostart, Start Menu / Applications, and Desktop shortcuts.

---

## 📁 Project Structure

```text
XAdhan/
├── xadhan.py             # Main application script
├── XAdhanIcon.png        # Custom app & notification icon
├── setup.sh              # Interactive installer for Linux
├── setup_mac.sh          # Interactive installer for macOS
├── setup_windows.ps1     # Interactive installer for Windows
├── xadhan.log            # Runtime log (generated after launch)
└── README.md
```

## 🚀 Quick Setup
Clone the repository and run the setup script for your OS:

```Bash
git clone [https://github.com/](https://github.com/)<your-username>/XAdhan.git
cd XAdhan
```

### Linux
Supports automatic tray dependency installation (`AppIndicator3` / `AyatanaAppIndicator3` + `PyGObject`) across Debian/Ubuntu, Fedora/RHEL, Arch, openSUSE, and Alpine—with a PYSTRAY_BACKEND=xorg fallback if needed.

```Bash
chmod +x setup.sh
./setup.sh
```

### macOS
Creates a background launcher, optional LaunchAgent for login autostart, and an XAdhan.app bundle in ~/Applications with .icns icon conversion.

```Bash
chmod +x setup_mac.sh
./setup_mac.sh
```

### Windows (PowerShell)
Installs missing Python packages, converts XAdhanIcon.png to .ico, creates a silent start_xadhan.vbs launcher, and offers Startup, Start Menu, and Desktop shortcuts.

```PowerShell
powershell -ExecutionPolicy Bypass -File .\setup_windows.ps1
```
> [!NOTE]
> During setup, you will be prompted (y/n) to add XAdhan to Autostart, Start Menu / Applications, Desktop, and whether to start it immediately.

## 🧰 Manual Requirements
If you prefer installing dependencies manually:

```Bash
python3 -m pip install --upgrade requests pygame pystray pillow desktop-notifier
```

### Linux System Tray Packages
`pystray` requires GI typelibs on Linux:

Distro Family	         | Install Command
-----------------------|------------------------------------------------------------------
Debian / Ubuntu / Mint | sudo apt install -y gir1.2-ayatanaappindicator3-0.1 python3-gi
-----------------------|------------------------------------------------------------------
Fedora / RHEL	         | sudo dnf install -y python3-gobject libayatana-appindicator-gtk3
-----------------------|------------------------------------------------------------------
Arch / Manjaro	       | sudo pacman -S --needed python-gobject libayatana-appindicator
-----------------------|------------------------------------------------------------------
openSUSE	             | sudo zypper install python3-gobject libayatana-appindicator3-1
-----------------------|------------------------------------------------------------------
Alpine	               | sudo apk add py3-gobject3 libayatana-appindicator

If your distro lacks AppIndicator typelibs, run with the Xorg backend:

```Bash
PYSTRAY_BACKEND=xorg python3 xadhan.py
```
## 🛠️ Managing the Background Process
### Linux / macOS
* **Check if running:**

```Bash
pgrep -af "xadhan.py"
```

* **View logs:**

```Bash
tail -n 20 xadhan.log
```

* **Stop:**
Use Quit XAdhan from the system tray, or run:

```Bash
pkill -f "python3 -u .*xadhan.py"
```

### Windows (PowerShell)

* **Stop:**

```PowerShell
Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*xadhan.py*' } | Invoke-CimMethod -MethodName Terminate
```

## 📄 License
Distributed under the GPLv3 License. See `LICENSE` for more information.
