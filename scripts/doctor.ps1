# ============================================================================
# AffiliateClip - scripts/doctor.ps1
# Cek kelengkapan lingkungan sebelum build/run di PC baru
# ============================================================================

Write-Host ""
Write-Host "================================================================" -ForegroundColor Cyan
Write-Host "  AffiliateClip - Environment Doctor" -ForegroundColor Cyan
Write-Host "================================================================" -ForegroundColor Cyan
Write-Host ""

function Check-Tool($name, $cmd, $arg = "--version") {
    $found = Get-Command $cmd -ErrorAction SilentlyContinue
    if ($found) {
        $ver = (& $cmd $arg 2>$null | Select-Object -First 1)
        Write-Host "  [OK]   " -ForegroundColor Green -NoNewline
        Write-Host "$name : $ver"
    } else {
        Write-Host "  [FAIL] " -ForegroundColor Red -NoNewline
        Write-Host "$name : tidak ditemukan di PATH"
    }
}

Check-Tool "Flutter " "flutter" "--version"
Check-Tool "Rustc   " "rustc" "--version"
Check-Tool "Cargo   " "cargo" "--version"
Check-Tool "FFmpeg  " "ffmpeg" "-version"
Check-Tool "FFprobe " "ffprobe" "-version"

try {
    $gpu = & nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>$null
    if ($gpu) {
        Write-Host "  [OK]   " -ForegroundColor Green -NoNewline
        Write-Host "NVIDIA  : $gpu (NVENC tersedia)"
    } else {
        Write-Host "  [INFO] " -ForegroundColor DarkGray -NoNewline
        Write-Host "NVIDIA  : Tidak terdeteksi (fallback libx264 CPU)"
    }
} catch {
    Write-Host "  [INFO] " -ForegroundColor DarkGray -NoNewline
    Write-Host "NVIDIA  : Tidak terdeteksi (fallback libx264 CPU)"
}

Write-Host ""
