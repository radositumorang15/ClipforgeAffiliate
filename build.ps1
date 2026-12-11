# ============================================================================
# AffiliateClip - build.ps1
# Script untuk build, restart, dan manajemen semua service AffiliateClip
# ============================================================================
#
# USAGE:
#   .\build.ps1                    # Build Rust + Flutter & start backend
#   .\build.ps1 -RunApp            # Build, start backend & jalankan Flutter app
#   .\build.ps1 -SkipBuild         # Restart backend tanpa rebuild Rust
#   .\build.ps1 -SkipBuild -RunApp # Langsung jalankan backend + Flutter app
#   .\build.ps1 -BuildApp          # Build release Rust + bundle Flutter Windows
#   .\build.ps1 -Only rust         # Hanya build & restart Rust backend
#   .\build.ps1 -Only flutter      # Hanya build/run Flutter app
#   .\build.ps1 -Only test         # Jalankan semua unit & widget test (Rust + Flutter)
#   .\build.ps1 -Device chrome     # Target device Flutter (windows, chrome, edge, dll.)
#   .\build.ps1 -Stop              # Hentikan semua service
#   .\build.ps1 -Status            # Cek status backend, FFmpeg, watcher, DB & GPU
#   .\build.ps1 -Clean             # Clean build artifacts lalu build ulang
#   .\scripts\doctor.ps1           # Cek kelengkapan lingkungan (PC baru / beda GPU)
#
# ============================================================================

param(
    [switch]$SkipBuild,
    [switch]$Stop,
    [switch]$Status,
    [switch]$Clean,
    [switch]$BuildApp,
    [switch]$RunApp,
    [ValidateSet("rust", "flutter", "test")]
    [string]$Only = "",
    [string]$Device = "windows",
    [int]$Port = 47890
)

# --- Konfigurasi ------------------------------------------------------------
$ROOT_DIR       = $PSScriptRoot
$BACKEND_DIR    = "$ROOT_DIR\backend"
$FLUTTER_DIR    = "$ROOT_DIR\app"
$LOG_DIR        = "$ROOT_DIR\logs"
$TOKEN_FILE     = "$LOG_DIR\.dev_token"
$RUST_PORT      = $Port
$RUST_BIN_NAME  = "affiliateclip-server"
$APP_DATA_DIR   = if ($env:LOCALAPPDATA) { "$env:LOCALAPPDATA\AffiliateClip" } else { "$ROOT_DIR\.affiliateclip_data" }

# --- Output Helpers ---------------------------------------------------------
function Write-Header($msg) {
    Write-Host ""
    Write-Host "================================================================" -ForegroundColor Cyan
    Write-Host "  $msg" -ForegroundColor Cyan
    Write-Host "================================================================" -ForegroundColor Cyan
}

function Write-Step($step, $msg) {
    Write-Host "  [$step] " -ForegroundColor Yellow -NoNewline
    Write-Host $msg
}

function Write-Ok($msg) {
    Write-Host "  [OK]   " -ForegroundColor Green -NoNewline
    Write-Host $msg
}

function Write-Fail($msg) {
    Write-Host "  [FAIL] " -ForegroundColor Red -NoNewline
    Write-Host $msg
}

function Write-Info($msg) {
    Write-Host "  [INFO] " -ForegroundColor DarkGray -NoNewline
    Write-Host $msg
}

function Write-Warn($msg) {
    Write-Host "  [WARN] " -ForegroundColor Yellow -NoNewline
    Write-Host $msg
}

# --- Pastikan folder log ada ------------------------------------------------
if (-not (Test-Path $LOG_DIR)) {
    New-Item -ItemType Directory -Path $LOG_DIR -Force | Out-Null
}

# --- Dev Token Helper -------------------------------------------------------
function Get-OrCreateDevToken {
    if ($env:AFFILIATECLIP_TOKEN) {
        return $env:AFFILIATECLIP_TOKEN
    }
    if (Test-Path $TOKEN_FILE) {
        $existing = (Get-Content $TOKEN_FILE -Raw).Trim()
        if ($existing.Length -ge 16) {
            return $existing
        }
    }
    $bytes = New-Object byte[] 24
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    $token = ([System.BitConverter]::ToString($bytes) -replace "-", "").ToLower()
    Set-Content -Path $TOKEN_FILE -Value $token -NoNewline
    return $token
}

# --- Test Port --------------------------------------------------------------
function Test-Port($targetPort) {
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $tcp.Connect("127.0.0.1", $targetPort)
        $tcp.Close()
        return $true
    } catch {
        return $false
    }
}

# --- Wait sampai port terbuka -----------------------------------------------
function Wait-ForPort($targetPort, $serviceName, $timeoutSec = 45, $process = $null) {
    Write-Info "Menunggu $serviceName di port $targetPort..."
    $elapsed = 0
    while ($elapsed -lt $timeoutSec) {
        if (Test-Port $targetPort) {
            Write-Ok "$serviceName aktif di port $targetPort (${elapsed}s)"
            return $true
        }
        if ($process -and $process.HasExited) {
            Write-Fail "$serviceName berhenti/crash sebelum port $targetPort terbuka (ExitCode: $($process.ExitCode))!"
            $errLog = "$LOG_DIR\rust_backend_err.log"
            if (Test-Path $errLog) {
                Get-Content $errLog -Tail 10 | ForEach-Object { Write-Warn "  $_" }
            }
            return $false
        }
        Start-Sleep -Seconds 2
        $elapsed += 2
    }
    Write-Fail "$serviceName GAGAL start setelah ${timeoutSec}s"
    return $false
}

# --- Kill proses di port tertentu -------------------------------------------
function Stop-ServiceOnPort($targetPort, $serviceName) {
    $matchedPids = netstat -ano | Select-String "LISTENING" |
        Select-String ":$targetPort\s" |
        ForEach-Object { ($_ -split '\s+')[-1] } |
        Sort-Object -Unique

    if ($matchedPids) {
        foreach ($p in $matchedPids) {
            try {
                $proc = Get-Process -Id $p -ErrorAction SilentlyContinue
                if ($proc) {
                    Write-Info "Menghentikan $serviceName (PID: $p - $($proc.ProcessName))..."
                    Stop-Process -Id $p -Force -ErrorAction SilentlyContinue
                }
            } catch {}
        }
        Start-Sleep -Seconds 1
        Write-Ok "$serviceName dihentikan"
    } else {
        Write-Info "$serviceName tidak sedang berjalan"
    }
}

# --- GPU Info ---------------------------------------------------------------
function Get-GpuInfo {
    try {
        $gpu = & nvidia-smi --query-gpu=name,memory.used,memory.total,temperature.gpu --format=csv,noheader,nounits 2>$null
        if ($gpu) {
            $parts = $gpu -split ","
            return @{
                Name  = $parts[0].Trim()
                Used  = $parts[1].Trim()
                Total = $parts[2].Trim()
                Temp  = $parts[3].Trim()
            }
        }
    } catch {}
    return $null
}

# ============================================================================
# STATUS - Cek status semua layanan
# ============================================================================
function Show-Status {
    Write-Header "AffiliateClip - Status Layanan"
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Write-Host "  Waktu: $timestamp" -ForegroundColor DarkGray
    Write-Host ""

    # 1. Rust Backend
    Write-Step "1/5" "Rust Backend Server (Port $RUST_PORT)"
    $healthData = $null
    if (Test-Port $RUST_PORT) {
        try {
            $healthData = Invoke-RestMethod -Uri "http://127.0.0.1:$RUST_PORT/api/v1/health" -TimeoutSec 5 -ErrorAction Stop
            Write-Ok "ONLINE - v$($healthData.backend_version) (API v$($healthData.api_version))"
        } catch {
            Write-Warn "Port terbuka tapi health check gagal"
        }
    } else {
        Write-Fail "OFFLINE"
    }

    # 2. FFmpeg
    Write-Step "2/5" "FFmpeg Media Engine"
    if ($healthData -and $healthData.ffmpeg_available) {
        Write-Ok "READY - $($healthData.ffmpeg_version)"
    } elseif (Get-Command ffmpeg -ErrorAction SilentlyContinue) {
        $ffVer = (& ffmpeg -version 2>$null | Select-Object -First 1)
        Write-Ok "TERPASANG - $ffVer"
    } else {
        Write-Fail "FFmpeg tidak ditemukan di PATH"
    }

    # 3. Folder Watcher
    Write-Step "3/5" "Folder Watcher (Downloads Auto-Import)"
    if ($healthData -and $healthData.watcher_active) {
        Write-Ok "AKTIF - $($healthData.watch_folder)"
    } elseif ($healthData) {
        Write-Warn "BELUM DIKONFIGURASI (atur di Setup atau Pengaturan -> Folder)"
    } else {
        Write-Info "Menunggu backend aktif"
    }

    # 4. SQLite Database
    Write-Step "4/5" "SQLite Local Database"
    $dbPath = "$APP_DATA_DIR\app.db"
    if (Test-Path $dbPath) {
        $sizeKb = [math]::Round((Get-Item $dbPath).Length / 1KB, 1)
        Write-Ok "ADA ($sizeKb KB) - $dbPath"
    } else {
        Write-Info "Belum dibuat (akan dibuat otomatis saat backend pertama kali jalan)"
    }

    # 5. GPU NVIDIA (NVENC opsional)
    Write-Step "5/5" "GPU NVIDIA (opsional untuk NVENC)"
    $gpu = Get-GpuInfo
    if ($gpu) {
        Write-Ok "$($gpu.Name) - VRAM: $($gpu.Used)MB / $($gpu.Total)MB - Suhu: $($gpu.Temp) C"
    } else {
        Write-Info "Tidak terdeteksi (encoding memakai libx264 CPU)"
    }

    Write-Host ""
}

# ============================================================================
# STOP - Hentikan semua service
# ============================================================================
function Stop-AllServices {
    Write-Header "AffiliateClip - Menghentikan Semua Service"

    Stop-ServiceOnPort $RUST_PORT "Rust Backend"

    Get-Process -Name $RUST_BIN_NAME -ErrorAction SilentlyContinue | ForEach-Object {
        Write-Info "Menghentikan proses $RUST_BIN_NAME (PID: $($_.Id))..."
        Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
    }

    Get-Process -Name "affiliateclip" -ErrorAction SilentlyContinue | ForEach-Object {
        Write-Info "Menghentikan Flutter app (PID: $($_.Id))..."
        Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
    }

    Write-Ok "Semua service dihentikan"
}

# ============================================================================
# START RUST BACKEND
# ============================================================================
function Start-RustBackend {
    Write-Step "RS " "Memulai Rust Backend Server..."

    Stop-ServiceOnPort $RUST_PORT "Rust Backend (lama)"
    Start-Sleep -Milliseconds 300

    $token = Get-OrCreateDevToken
    $env:AFFILIATECLIP_PORT  = "$RUST_PORT"
    $env:AFFILIATECLIP_TOKEN = $token

    $releaseBin = "$BACKEND_DIR\target\release\$RUST_BIN_NAME.exe"
    $debugBin   = "$BACKEND_DIR\target\debug\$RUST_BIN_NAME.exe"

    $binPath = if (Test-Path $releaseBin) {
        $releaseBin
    } elseif (Test-Path $debugBin) {
        $debugBin
    } else {
        "cargo"
    }

    $argList = if ($binPath -eq "cargo") {
        @("run", "-p", "api")
    } else {
        @()
    }

    $logFile = "$LOG_DIR\rust_backend.log"
    $errFile = "$LOG_DIR\rust_backend_err.log"

    if ($argList.Count -gt 0) {
        $proc = Start-Process -FilePath $binPath `
            -ArgumentList $argList `
            -WorkingDirectory $BACKEND_DIR `
            -WindowStyle Hidden `
            -RedirectStandardOutput $logFile `
            -RedirectStandardError  $errFile `
            -PassThru
    } else {
        $proc = Start-Process -FilePath $binPath `
            -WorkingDirectory $BACKEND_DIR `
            -WindowStyle Hidden `
            -RedirectStandardOutput $logFile `
            -RedirectStandardError  $errFile `
            -PassThru
    }

    Wait-ForPort $RUST_PORT "Rust Backend" 45 $proc
}

# ============================================================================
# BUILD & TEST
# ============================================================================
function Build-Rust {
    Write-Step "BLD" "Membangun Rust workspace ($BACKEND_DIR)..."

    if (-not (Test-Path "$BACKEND_DIR\Cargo.toml")) {
        Write-Fail "Cargo.toml tidak ditemukan di $BACKEND_DIR"
        return $false
    }

    Push-Location $BACKEND_DIR
    try {
        # Hentikan binary lama agar tidak terkunci oleh Windows
        Get-Process -Name $RUST_BIN_NAME -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 300

        if ($Clean) {
            Write-Info "Membersihkan build artifacts Rust (cargo clean)..."
            & cargo clean 2>&1 | Out-Null
        }

        Write-Info "cargo build --release ..."
        & cargo build --release
        if ($LASTEXITCODE -ne 0) {
            Write-Fail "Rust build GAGAL!"
            return $false
        }
        Write-Ok "Rust release build berhasil"

        Write-Info "cargo test --quiet ..."
        & cargo test --quiet
        if ($LASTEXITCODE -ne 0) {
            Write-Fail "Rust unit/API test GAGAL!"
            return $false
        }
        Write-Ok "Seluruh test Rust lulus"

        return $true
    } finally {
        Pop-Location
    }
}

function Build-Flutter {
    Write-Step "FLT" "Mempersiapkan & membangun Flutter app ($FLUTTER_DIR)..."

    if (-not (Test-Path "$FLUTTER_DIR\pubspec.yaml")) {
        Write-Fail "Flutter project tidak ditemukan di $FLUTTER_DIR"
        return $false
    }

    Push-Location $FLUTTER_DIR
    try {
        if ($Clean) {
            Write-Info "flutter clean..."
            & flutter clean 2>&1 | Out-Null
        }

        Write-Info "flutter pub get..."
        & flutter pub get 2>&1 | Out-Null

        Write-Info "flutter analyze --no-fatal-infos..."
        & flutter analyze --no-fatal-infos
        if ($LASTEXITCODE -ne 0) {
            Write-Fail "Flutter analyze menemukan error!"
            return $false
        }
        Write-Ok "Flutter analyze bersih (0 errors)"

        if ($BuildApp) {
            Write-Info "Menghentikan instance affiliateclip lama..."
            Get-Process -Name "affiliateclip" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 1

            Write-Info "Membangun binary Windows (flutter build windows --release)..."
            & flutter build windows --release
            if ($LASTEXITCODE -eq 0) {
                $bundleDir  = "$FLUTTER_DIR\build\windows\x64\runner\Release"
                $releaseBin = "$BACKEND_DIR\target\release\$RUST_BIN_NAME.exe"
                if ((Test-Path $bundleDir) -and (Test-Path $releaseBin)) {
                    Copy-Item -Path $releaseBin -Destination "$bundleDir\$RUST_BIN_NAME.exe" -Force
                    Write-Ok "Sidecar $RUST_BIN_NAME.exe disalin ke bundle Windows!"
                }
                Write-Ok "Flutter Windows release build berhasil!"
            } else {
                Write-Fail "Flutter Windows build gagal!"
                return $false
            }
        }

        if ($RunApp) {
            Start-FlutterApp
        }

        return $true
    } finally {
        Pop-Location
    }
}

function Start-FlutterApp {
    Write-Step "APP" "Menjalankan Flutter app (device: $Device)..."

    Get-Process -Name "affiliateclip" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 500

    $token = Get-OrCreateDevToken
    $backendUrl = "http://127.0.0.1:$RUST_PORT"
    $flutterExe = if (Get-Command flutter.bat -ErrorAction SilentlyContinue) {
        (Get-Command flutter.bat).Source
    } else {
        "flutter.bat"
    }

    $cmdArgs = "/c `"$flutterExe`" run -d $Device --dart-define=BACKEND_URL=$backendUrl --dart-define=BACKEND_TOKEN=$token"
    Write-Info "Meluncurkan: flutter run -d $Device (terhubung ke $backendUrl)"
    Start-Process -FilePath "cmd.exe" -ArgumentList $cmdArgs -WorkingDirectory $FLUTTER_DIR
    Write-Ok "Flutter app dijalankan di jendela baru"
}

function Run-AllTests {
    Write-Header "Menjalankan Semua Test (Rust + Flutter)"

    Push-Location $BACKEND_DIR
    try {
        Write-Step "1/2" "Rust cargo test..."
        & cargo test
        if ($LASTEXITCODE -ne 0) { Write-Fail "Rust test gagal!"; exit 1 }
        Write-Ok "Rust test lulus"
    } finally {
        Pop-Location
    }

    Push-Location $FLUTTER_DIR
    try {
        Write-Step "2/2" "Flutter test..."
        & flutter test
        if ($LASTEXITCODE -ne 0) { Write-Fail "Flutter test gagal!"; exit 1 }
        Write-Ok "Flutter test lulus"
    } finally {
        Pop-Location
    }
}

# ============================================================================
# MAIN - Alur Utama
# ============================================================================
$startTime = Get-Date

Write-Host ""
Write-Host "================================================================" -ForegroundColor Magenta
Write-Host "       AffiliateClip - Build & Service Manager                  " -ForegroundColor Magenta
Write-Host "================================================================" -ForegroundColor Magenta
Write-Host ""

if ($Status) {
    Show-Status
    exit 0
}

if ($Stop) {
    Stop-AllServices
    exit 0
}

if ($Only -ne "") {
    switch ($Only) {
        "rust" {
            if (-not $SkipBuild) {
                if (-not (Build-Rust)) { exit 1 }
            }
            Start-RustBackend
        }
        "flutter" {
            if (-not $SkipBuild) {
                if (-not (Build-Flutter)) { exit 1 }
            } elseif ($RunApp) {
                Start-FlutterApp
            }
        }
        "test" {
            Run-AllTests
        }
    }
    Write-Host ""
    Show-Status
    exit 0
}

# --- Mode: Full Build & Restart ---
Write-Header "Fase 1: Build"

if (-not $SkipBuild) {
    $rustOk = Build-Rust
    if (-not $rustOk) {
        Write-Fail "Build Rust gagal, menghentikan proses."
        exit 1
    }
    $fltOk = Build-Flutter
    if (-not $fltOk) {
        Write-Fail "Build Flutter gagal."
        exit 1
    }
} else {
    Write-Info "Build di-skip (flag -SkipBuild)"
}

Write-Header "Fase 2: Memulai Rust Backend"
$started = Start-RustBackend
if (-not $started) {
    Write-Fail "Rust Backend gagal dimulai."
    exit 1
}

if ($SkipBuild -and $RunApp) {
    Start-FlutterApp
}

Write-Header "Fase 3: Verifikasi"
Show-Status

# --- Ringkasan --------------------------------------------------------------
$elapsed = (Get-Date) - $startTime
Write-Host ""
Write-Host "================================================================" -ForegroundColor Green
Write-Host "  Selesai dalam $([math]::Round($elapsed.TotalSeconds))s" -ForegroundColor Green
Write-Host ""
Write-Host "  Backend URL : http://127.0.0.1:$RUST_PORT" -ForegroundColor DarkGray
Write-Host "  Log Backend : $LOG_DIR\rust_backend.log" -ForegroundColor DarkGray
Write-Host "  Log Error   : $LOG_DIR\rust_backend_err.log" -ForegroundColor DarkGray
Write-Host ""
Write-Host "  Perintah cepat:" -ForegroundColor Cyan
Write-Host "     .\build.ps1 -Status            # Cek status layanan" -ForegroundColor Cyan
Write-Host "     .\build.ps1 -SkipBuild -RunApp # Start cepat + buka Flutter app" -ForegroundColor Cyan
Write-Host "     .\build.ps1 -BuildApp          # Build bundle rilis Windows" -ForegroundColor Cyan
Write-Host "     .\build.ps1 -Stop              # Hentikan semua layanan" -ForegroundColor Cyan
Write-Host "================================================================" -ForegroundColor Green
Write-Host ""
