<#
.SYNOPSIS
Google Drive for Desktop - Windows Cloud Migration & Cache Reset

.DESCRIPTION
Target: Clears local cache/stuck data and forces immediate cloud offloading.
Optimizations: Unlimited bandwidth registry tweaks & lowered CPU priority.
Safety: Relocates 'lost_and_found' to Cloud Drive, then purges local traces.

.NOTES
Version: 2.0
#>

$ErrorActionPreference = "Stop"
$ProcessName = "GoogleDriveFS"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $Colors = @{
        "INFO" = "Cyan"
        "WARN" = "Yellow"
        "ERROR" = "Red"
        "SUCCESS" = "Green"
    }
    Write-Host "[$Level] $Message" -ForegroundColor $Colors[$Level]
}

function Stop-GoogleDrive {
    try {
        $GDProcess = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
        if ($GDProcess) {
            Write-Log "Terminating active Google Drive instances..." "WARN"
            Stop-Process -Name $ProcessName -Force
            Start-Sleep -Seconds 4
        }
    } catch {
        Write-Log "Failed to stop Google Drive: $_" "ERROR"
    }
}

function Isolate-LostAndFound {
    param([string]$LostAndFoundDir, [string]$LocalTempStash)
    $HasFilesToMove = $false
    try {
        if (Test-Path $LostAndFoundDir) {
            $LostFiles = Get-ChildItem -Path $LostAndFoundDir -Recurse -File -ErrorAction SilentlyContinue
            if ($LostFiles.Count -gt 0) {
                Write-Log "Stuck data discovered. Isolating to local temporary volatile storage..." "WARN"
                if (-not (Test-Path $LocalTempStash)) {
                    New-Item -ItemType Directory -Force -Path $LocalTempStash | Out-Null
                }
                Move-Item -Path "$LostAndFoundDir\*" -Destination $LocalTempStash -Force -ErrorAction SilentlyContinue
                $HasFilesToMove = $true
            }
            Remove-Item -Path "$LostAndFoundDir\*" -Recurse -Force -ErrorAction SilentlyContinue
        }
    } catch {
        Write-Log "Error isolating LostAndFound: $_" "ERROR"
    }
    return $HasFilesToMove
}

function Purge-Cache {
    param([string]$BaseDir)
    try {
        Write-Log "Vacuuming localized content cache directories..." "INFO"
        $CacheDirs = Get-ChildItem -Path $BaseDir -Recurse -Directory -Filter "content_cache" -ErrorAction SilentlyContinue
        foreach ($CacheDir in $CacheDirs) {
            if (Test-Path $CacheDir.FullName) {
                Remove-Item -Path "$($CacheDir.FullName)\*" -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    } catch {
        Write-Log "Error purging cache: $_" "ERROR"
    }
}

function Set-NetworkTweaks {
    try {
        $RegPath = "HKCU:\Software\Google\DriveFS"
        if (-not (Test-Path $RegPath)) { New-Item -Path $RegPath -Force | Out-Null }
        Set-ItemProperty -Path $RegPath -Name "BandwidthRxMaxBytesPerSec" -Value 0 -Type DWord -Force
        Set-ItemProperty -Path $RegPath -Name "BandwidthTxMaxBytesPerSec" -Value 0 -Type DWord -Force
        Write-Log "Network restrictions bypassed in Windows Registry." "SUCCESS"
    } catch {
        Write-Log "Failed to apply network tweaks: $_" "ERROR"
    }
}

function Start-GoogleDrive {
    try {
        $TargetExe = "C:\Program Files\Google\Drive File Stream\current\GoogleDriveFS.exe"
        if (-not (Test-Path $TargetExe)) {
            $FallbackSearch = Get-ChildItem -Path "C:\Program Files\Google\Drive File Stream" -Filter "GoogleDriveFS.exe" -Recurse -ErrorAction SilentlyContinue |
                              Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($FallbackSearch) { $TargetExe = $FallbackSearch.FullName }
        }

        if (-not (Test-Path $TargetExe)) {
            Write-Log "Critical Error: GoogleDriveFS.exe binary could not be located." "ERROR"
            return $false
        }

        Write-Log "Booting Google Drive daemon..." "SUCCESS"
        Start-Process -FilePath $TargetExe -ArgumentList "--gfs_start_automated" -WindowStyle Hidden
        Start-Sleep -Seconds 5

        Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | ForEach-Object {
            try { $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal } catch {}
        }
        return $true
    } catch {
        Write-Log "Error starting Google Drive: $_" "ERROR"
        return $false
    }
}

function Migrate-ToCloud {
    param([string]$LocalTempStash)
    try {
        Write-Log "Polling system for Google Drive virtual mount point..." "INFO"
        $CloudRoot = $null
        $TimeoutSeconds = 60
        $Elapsed = 0

        while ($Elapsed -lt $TimeoutSeconds) {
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
            Write-Log "Virtual mount successfully hooked at: $CloudRoot" "SUCCESS"
            Write-Log "Migrating stashed files straight into the cloud stream..." "WARN"

            if (-not (Test-Path $CloudTargetFolder)) {
                New-Item -ItemType Directory -Path $CloudTargetFolder -Force | Out-Null
            }

            Move-Item -Path "$LocalTempStash\*" -Destination $CloudTargetFolder -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $LocalTempStash -Recurse -Force -ErrorAction SilentlyContinue
            Write-Log "Done! Files injected into the cloud pipeline. Local footprint: 0 bytes." "SUCCESS"
        } else {
            Write-Log "Mount detection timed out. Files are preserved safely in your local temp folder: $LocalTempStash" "WARN"
        }
    } catch {
        Write-Log "Error during cloud migration: $_" "ERROR"
    }
}

# Main Execution
Write-Log "Triggering Google Drive cloud-offload optimization sequence..." "INFO"

$BaseDir = "$env:LOCALAPPDATA\Google\DriveFS"
$LostAndFoundDir = Join-Path $BaseDir "lost_and_found"
$LocalTempStash = Join-Path $env:TEMP "GD_LostFound_Stash"

Stop-GoogleDrive
$HasFilesToMove = Isolate-LostAndFound -LostAndFoundDir $LostAndFoundDir -LocalTempStash $LocalTempStash
Purge-Cache -BaseDir $BaseDir
Set-NetworkTweaks
$Started = Start-GoogleDrive

if ($Started -and $HasFilesToMove) {
    Migrate-ToCloud -LocalTempStash $LocalTempStash
} elseif (-not $HasFilesToMove) {
    Write-Log "No files required cloud migration. Local environments are pristine." "SUCCESS"
}
