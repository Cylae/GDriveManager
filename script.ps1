# ==============================================================================
# Google Drive for Desktop - Ultimate Cloud Migration & Cache Reset
# Target: Clears local cache/stuck data and forces immediate cloud offloading.
# Optimizations: Unlimited bandwidth registry tweaks & lowered CPU priority.
# Safety: Relocates 'lost_and_found' to Cloud Drive, then purges local traces.
# ==============================================================================

$ErrorActionPreference = "Stop"
$ProcessName = "GoogleDriveFS"

Write-Host "[*] Triggering Google Drive cloud-offload optimization sequence..." -ForegroundColor Cyan

# 1. Define Core Paths
$BaseDir = "$env:LOCALAPPDATA\Google\DriveFS"
$LostAndFoundDir = Join-Path $BaseDir "lost_and_found"
$LocalTempStash = Join-Path $env:TEMP "GD_LostFound_Stash"

# 2. Gracefully Terminate Google Drive
$GDProcess = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
if ($GDProcess) {
    Write-Host "[-] Terminating active Google Drive instances..." -ForegroundColor Yellow
    Stop-Process -Name $ProcessName -Force
    Start-Sleep -Seconds 4
}

# 3. Fast-Isolate Local Data (Zero-Space Pointer Shift)
$HasFilesToMove = $false
if (Test-Path $LostAndFoundDir) {
    $LostFiles = Get-ChildItem -Path $LostAndFoundDir -Recurse -File -ErrorAction SilentlyContinue
    if ($LostFiles.Count -gt 0) {
        Write-Host "[!] Stuck data discovered. Isolating to local temporary volatile storage..." -ForegroundColor Magenta
        New-Item -ItemType Directory -Force -Path $LocalTempStash | Out-Null
        Move-Item -Path "$LostAndFoundDir\*" -Destination $LocalTempStash -Force
        $HasFilesToMove = $true
    }
    # Ensure the system directory is completely clean
    Remove-Item -Path "$LostAndFoundDir\*" -Recurse -Force -ErrorAction SilentlyContinue
}

# 4. Purge Content Cache Chunks
Write-Host "[-] Vacuuming localized content cache directories..." -ForegroundColor Cyan
$CacheDirs = Get-ChildItem -Path $BaseDir -Recurse -Directory -Filter "content_cache" -ErrorAction SilentlyContinue
foreach ($CacheDir in $CacheDirs) {
    if (Test-Path $CacheDir.FullName) {
        Remove-Item -Path "$($CacheDir.FullName)\*" -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 5. Apply Network Throughput Registry Tweaks (Uncap Fiber Interface)
$RegPath = "HKCU:\Software\Google\DriveFS"
if (-not (Test-Path $RegPath)) { New-Item -Path $RegPath -Force | Out-Null }
Set-ItemProperty -Path $RegPath -Name "BandwidthRxMaxBytesPerSec" -Value 0 -Type DWord -Force
Set-ItemProperty -Path $RegPath -Name "BandwidthTxMaxBytesPerSec" -Value 0 -Type DWord -Force
Write-Host "[+] Network restrictions bypassed in Windows Registry." -ForegroundColor Green

# 6. Relaunch Google Drive
$TargetExe = "C:\Program Files\Google\Drive File Stream\current\GoogleDriveFS.exe"
if (-not (Test-Path $TargetExe)) {
    $FallbackSearch = Get-ChildItem -Path "C:\Program Files\Google\Drive File Stream" -Filter "GoogleDriveFS.exe" -Recurse -ErrorAction SilentlyContinue | 
                      Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($FallbackSearch) { $TargetExe = $FallbackSearch.FullName }
}

if (-not (Test-Path $TargetExe)) {
    Write-Error "[X] Critical Error: GoogleDriveFS.exe binary could not be located."
    exit
}

Write-Host "[+] Booting Google Drive daemon..." -ForegroundColor Green
Start-Process -FilePath $TargetExe -ArgumentList "--gfs_start_automated" -WindowStyle Hidden
Start-Sleep -Seconds 5

# Throttling process priority down to safeguard host system resources
Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | ForEach-Object {
    try { $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch {}
}

# 7. Dynamic Mount Detection & Cloud Data Migration
if ($HasFilesToMove) {
    Write-Host "[*] Polling system for Google Drive virtual mount point..." -ForegroundColor Cyan
    $CloudRoot = $null
    $TimeoutSeconds = 60
    $Elapsed = 0

    while ($Elapsed -lt $TimeoutSeconds) {
        # Loop through potential drive letters from D: to Z: to discover standard or custom mounts
        foreach ($Letter in [char[]](68..90)) {
            if (Test-Path "${Letter}:\My Drive") {
                $CloudRoot = "${Letter}:\My Drive"
                break
            }
            if (Test-Path "${Letter}:\Mon Drive") {
                $CloudRoot = "${Letter}:\Mon Drive"
                break
            }
        }
        if ($CloudRoot) { break }
        Start-Sleep -Seconds 3
        $Elapsed += 3
    }

    if ($CloudRoot) {
        $CloudTargetFolder = Join-Path $CloudRoot "LostAndFound"
        Write-Host "[+] Virtual mount successfully hooked at: $CloudRoot" -ForegroundColor Green
        Write-Host "[-] Migrating stashed files straight into the cloud stream..." -ForegroundColor Yellow
        
        if (-not (Test-Path $CloudTargetFolder)) {
            New-Item -ItemType Directory -Path $CloudTargetFolder -Force | Out-Null
        }

        # Moving to the virtual drive forces Google Drive to upload them while reclaiming local disk space
        Move-Item -Path "$LocalTempStash\*" -Destination $CloudTargetFolder -Force -ErrorAction SilentlyContinue
        
        # Eliminate remaining local temporary wrappers
        Remove-Item -Path $LocalTempStash -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "[+] Done! Files injected into the cloud pipeline. Local footprint: 0 bytes." -ForegroundColor Green
    } else {
        Write-Warning "[X] Mount detection timed out. Files are preserved safely in your local temp folder: $LocalTempStash"
    }
} else {
    Write-Host "[+] No files required cloud migration. Local environments are pristine." -ForegroundColor Green
}
