#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$AppDir       = Split-Path -Parent $MyInvocation.MyCommand.Path
$ScriptPath   = if ($env:SCRIPT_PATH) { $env:SCRIPT_PATH } else { Join-Path $AppDir "xadhan.py" }
$IconPng      = Join-Path $AppDir "XAdhanIcon.png"
$IconIco      = Join-Path $AppDir "XAdhanIcon.ico"
$LogPath      = Join-Path $AppDir "xadhan.log"
$LauncherPath = Join-Path $AppDir "start_xadhan.vbs"

$StartupDir   = [Environment]::GetFolderPath("Startup")
$StartMenuDir = Join-Path ([Environment]::GetFolderPath("Programs")) "XAdhan"
$DesktopDir   = [Environment]::GetFolderPath("Desktop")

$StartupLnk   = Join-Path $StartupDir "XAdhan.lnk"
$StartMenuLnk = Join-Path $StartMenuDir "XAdhan.lnk"
$DesktopLnk   = Join-Path $DesktopDir "XAdhan.lnk"

Write-Host "==============================================================="
Write-Host "XAdhan Setup (Windows)"
Write-Host "==============================================================="

function Ask-YesNo([string]$Prompt) {
    while ($true) {
        $reply = (Read-Host "$Prompt [y/n]").Trim().ToLowerInvariant()
        if ($reply -in @("y", "yes")) { return $true }
        if ($reply -in @("n", "no"))  { return $false }
        Write-Host "Please answer y or n."
    }
}

Write-Host "==> Checking Python..."
$pyCmd = Get-Command python -ErrorAction SilentlyContinue
if (-not $pyCmd) {
    Write-Error "Python not found in PATH. Install Python 3 from python.org."
    exit 1
}

$pyExe = $pyCmd.Source
$pywExe = Join-Path (Split-Path $pyExe) "pythonw.exe"
if (-not (Test-Path $pywExe)) { $pywExe = $pyExe }

Write-Host "==> Checking Python requirements..."
$required = @(
    @{ Import = "requests";         Pip = "requests" },
    @{ Import = "pygame";           Pip = "pygame" },
    @{ Import = "pystray";          Pip = "pystray" },
    @{ Import = "PIL";              Pip = "pillow" },
    @{ Import = "desktop_notifier"; Pip = "desktop-notifier" }
)
$missing = @()
foreach ($pkg in $required) {
    & $pyExe -c "import $($pkg.Import)" 2>$null
    if ($LASTEXITCODE -ne 0) { $missing += $pkg.Pip }
}

if ($missing.Count -gt 0) {
    Write-Host "Installing missing packages: $($missing -join ' ')"
    & $pyExe -m pip install --upgrade @missing
} else {
    Write-Host "All Python requirements are installed."
}

if ((Test-Path $IconPng) -and (-not (Test-Path $IconIco))) {
    & $pyExe -c "from PIL import Image; im = Image.open(r'$IconPng').convert('RGBA'); im.save(r'$IconIco', sizes=[(16,16),(32,32),(48,48),(256,256)])" 2>$null
}
$IconToUse = if (Test-Path $IconIco) { $IconIco } elseif (Test-Path $IconPng) { $IconPng } else { $pyExe }

Write-Host "==> Creating silent background launcher: $LauncherPath"
$vbsContent = @"
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

' Avoid duplicate instances of xadhan.py
Set wmi = GetObject("winmgmts:\\.\root\cimv2")
Set procs = wmi.ExecQuery("SELECT CommandLine FROM Win32_Process WHERE CommandLine LIKE '%xadhan.py%'")
If procs.Count > 0 Then
    WScript.Quit 0
End If

shell.CurrentDirectory = "$AppDir"
cmd = "cmd /c """"$pywExe"" -u ""$ScriptPath"" >> ""$LogPath"" 2>&1"""
shell.Run cmd, 0, False
"@
Set-Content -Path $LauncherPath -Value $vbsContent -Encoding ASCII

function New-Shortcut([string]$LnkPath) {
    $parent = Split-Path -Parent $LnkPath
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $wsh = New-Object -ComObject WScript.Shell
    $sc = $wsh.CreateShortcut($LnkPath)
    $sc.TargetPath = "wscript.exe"
    $sc.Arguments = "`"$LauncherPath`""
    $sc.WorkingDirectory = $AppDir
    $sc.IconLocation = $IconToUse
    $sc.Description = "XAdhan - Salah times, Adhan playback, and tray controls"
    $sc.Save()
}

Write-Host ""
if (Ask-YesNo "Add XAdhan to Autostart (run on login)?") {
    New-Shortcut $StartupLnk
    Write-Host "  -> Added Autostart entry: $StartupLnk"
} else {
    Write-Host "  -> Skipped Autostart entry."
}

if (Ask-YesNo "Add XAdhan to the Start Menu?") {
    New-Shortcut $StartMenuLnk
    Write-Host "  -> Added Start Menu entry: $StartMenuLnk"
} else {
    Write-Host "  -> Skipped Start Menu entry."
}

if (Ask-YesNo "Add XAdhan shortcut to your Desktop?") {
    New-Shortcut $DesktopLnk
    Write-Host "  -> Added Desktop shortcut: $DesktopLnk"
} else {
    Write-Host "  -> Skipped Desktop shortcut."
}

Write-Host ""
if (Ask-YesNo "Start XAdhan Right Now?") {
    Write-Host "==> Starting XAdhan in background..."
    Start-Process -FilePath "wscript.exe" -ArgumentList "`"$LauncherPath`""
} else {
    Write-Host "  -> Skipped XAdhan Start."
}

Write-Host "Done!"
Write-Host "  Launcher: $LauncherPath"
Write-Host "  Icon:     $IconToUse"
Write-Host "  Logs:     $LogPath"
Write-Host "  Stop:     Get-CimInstance Win32_Process | Where-Object { `$_.CommandLine -like '*xadhan.py*' } | Invoke-CimMethod -MethodName Terminate"
