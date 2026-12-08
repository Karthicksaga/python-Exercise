# Builds the debug APK on this PC and installs it on the USB-connected Android phone.
#   powershell -File tools/phone_install.ps1            # build + install + launch + log
#   powershell -File tools/phone_install.ps1 -NoBuild   # install the last APK again
#   powershell -File tools/phone_install.ps1 -LogOnly   # just watch the phone's Godot log
# This is a HEAVY run: it takes the heavy slot folder (slot-game), see docs/handoff.md "Godot slots".
# Needs: adb on PATH (winget Google.PlatformTools), JDK 17 and the Android SDK set in Godot's
# editor settings, Godot 4.7.2 export templates, USB debugging on and "Install via USB" allowed.
param([switch]$NoBuild, [switch]$LogOnly, [switch]$NoLog, [int]$WaitMinutes = 60, [string]$Preset = "Android")

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$apk = Join-Path $root "build/android/chennai-open-world.apk"
$package = "com.chennaiopenworld.godot"
$lock = "D:/tmp-build/slot-game"
$env:Path = [Environment]::GetEnvironmentVariable("Path", "User") + ";" + [Environment]::GetEnvironmentVariable("Path", "Machine")

function Assert-Phone {
    $lines = (adb devices) | Select-Object -Skip 1 | Where-Object { $_ -match "\S" }
    if (-not $lines) { throw "No phone found. Plug in the USB cable, set USB mode to File transfer, allow USB debugging." }
    if ($lines -match "unauthorized") { throw "Phone says unauthorized: unlock it and tap Allow on the 'Allow USB debugging?' popup." }
    Write-Host "Phone: $($lines -join ', ')"
}

Assert-Phone
if ($LogOnly) { adb logcat -c; adb logcat -s godot:V GodotApp:V AndroidRuntime:E DEBUG:E; exit 0 }

if (-not $NoBuild) {
    # mkdir is atomic: whoever creates the folder owns Godot. Wait up to $WaitMinutes for the others.
    $until = (Get-Date).AddMinutes($WaitMinutes)
    while ($true) {
        try { New-Item -ItemType Directory -Path $lock -ErrorAction Stop | Out-Null; break } catch {
            if ((Get-Date) -gt $until) { throw "Godot lock $lock is still held after $WaitMinutes min (another Godot or Blender job, 8 GB RAM). Remove the folder only if it is stale." }
            Write-Host "Waiting for the Godot lock ($lock)..."; Start-Sleep -Seconds 20
        }
    }
    try {
        New-Item -ItemType Directory -Force (Split-Path $apk) | Out-Null
        Push-Location $root
        Write-Host "Importing and exporting $Preset (first time takes several minutes)..."
        godot --headless --import --path . | Out-Null
        # Never export from a half-edited tree (7 Dec: an APK built while another agent was mid-edit had a combat_wiring.gd that
        # did not compile, so the HIT button did nothing on the phone). Compile-check first; stop on any broken script.
        # Git's bash by path: a plain `bash` can resolve to WSL's, which has no /bin/bash here (8 Dec).
        $bash = Join-Path $env:ProgramFiles "Git\bin\bash.exe"
        if (-not (Test-Path $bash)) { $bash = "bash" }
        $check = (& $bash -c"cd '$($root.Replace('\','/'))' && SKIP_IMPORT=1 TEST_TIMEOUT=300 ./run_tests.sh --filter=test_threaded_loads 2>&1") | Out-String
        if ($check -notmatch "broken: 0") { throw "Compile check failed, not exporting. Output:`n$check" }
        Write-Host "Compile check ok: $(([regex]::Match($check,'scripts compiled: \d+, broken: \d+')).Value)"
        godot --headless --path . --export-debug $Preset $apk
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $apk)) { throw "Export failed. Read the messages above." }
        Pop-Location
    } finally {
        Remove-Item $lock -Force -Recurse -ErrorAction SilentlyContinue
    }
}

if (-not (Test-Path $apk)) { throw "No APK at $apk. Run without -NoBuild first." }
Write-Host ("Installing {0:N1} MB ..." -f ((Get-Item $apk).Length / 1MB))
adb install -r $apk
if ($LASTEXITCODE -ne 0) { throw "adb install failed. On a POCO phone turn on Developer options > Install via USB." }
adb shell monkey -p $package -c android.intent.category.LAUNCHER 1 | Out-Null
if ($NoLog) { Write-Host "Started on the phone."; exit 0 }
Write-Host "Started. Watching the Godot log (Ctrl+C to stop)..."
adb logcat -c
adb logcat -s godot:V GodotApp:V AndroidRuntime:E DEBUG:E
