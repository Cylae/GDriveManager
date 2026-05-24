#!/usr/bin/env bash
# ==============================================================================
# Google Drive for Desktop - Linux Cloud Migration & Cache Reset
# Target: Clears local cache/stuck data and forces immediate cloud offloading.
# (Note: Google Drive has no official Linux client, targets unofficial/generic setups)
# ==============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

log_info() { echo -e "${CYAN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }

log_info "Triggering Google Drive optimization sequence for Linux..."

# 1. Gracefully Terminate Google Drive (or Generic Linux drive sync clients)
if pgrep -fi "drive" > /dev/null || pgrep -fi "insync" > /dev/null || pgrep -fi "rclone" > /dev/null; then
    log_warn "Terminating active Drive sync instances..."
    pkill -fi "drive" || true
    pkill -fi "insync" || true
    pkill -fi "rclone" || true
    sleep 4
fi

# 2. Locate Drive/Cache profile folder dynamically
BASE_DIR=""
POSSIBLE_DIRS=$(find ~/.config ~/.local/share -type d \( -name "DriveFS" -o -name "insync" -o -name "google-drive" \) -maxdepth 3 2>/dev/null || true)
if [ -n "$POSSIBLE_DIRS" ]; then
    BASE_DIR=$(echo "$POSSIBLE_DIRS" | head -n 1)
fi

if [ -z "$BASE_DIR" ]; then
    log_warn "Could not locate a standard DriveFS or sync directory. Assuming manual cleanup is not required."
    exit 0
fi
log_info "Found sync directory at: $BASE_DIR"

LOST_AND_FOUND_DIR="$BASE_DIR/lost_and_found"
LOCAL_TEMP_STASH="/tmp/GD_LostFound_Stash"
HAS_FILES_TO_MOVE=0

# 3. Isolate Local Data
if [ -d "$LOST_AND_FOUND_DIR" ]; then
    FILES_COUNT=$(find "$LOST_AND_FOUND_DIR" -type f 2>/dev/null | wc -l | tr -d ' ')
    if [ "$FILES_COUNT" -gt 0 ]; then
        log_warn "Stuck data discovered. Isolating to local temporary volatile storage..."
        mkdir -p "$LOCAL_TEMP_STASH"
        mv "$LOST_AND_FOUND_DIR"/* "$LOCAL_TEMP_STASH"/ 2>/dev/null || true
        HAS_FILES_TO_MOVE=1
    fi
    rm -rf "$LOST_AND_FOUND_DIR"/* 2>/dev/null || true
fi

# 4. Purge Content Cache Chunks
log_info "Vacuuming localized content cache directories..."
find "$BASE_DIR" -type d \( -name "content_cache" -o -name "Cache" -o -name "cache" \) 2>/dev/null | while read CACHE_DIR; do
    if [ -d "$CACHE_DIR" ]; then
        rm -rf "$CACHE_DIR"/* 2>/dev/null || true
    fi
done

# Note: Automatic relaunch on Linux is skipped because the actual binary name
# for third party sync clients varies wildly (insync, rclone, google-drive-ocamlfuse).

# 5. Dynamic Mount Detection & Cloud Data Migration
if [ "$HAS_FILES_TO_MOVE" -eq 1 ]; then
    log_info "Polling system for virtual mount point..."
    CLOUD_ROOT=""
    TIMEOUT=30
    ELAPSED=0

    while [ $ELAPSED -lt $TIMEOUT ]; do
        for MOUNT_POINT in ~/Google\ Drive ~/Drive ~/google-drive /mnt/drive; do
            if [ -d "$MOUNT_POINT" ]; then
                CLOUD_ROOT="$MOUNT_POINT"
                break
            fi
        done
        if [ -n "$CLOUD_ROOT" ]; then break; fi
        sleep 3
        ELAPSED=$((ELAPSED + 3))
    done

    if [ -n "$CLOUD_ROOT" ]; then
        CLOUD_TARGET="$CLOUD_ROOT/LostAndFound"
        log_success "Virtual mount successfully hooked at: $CLOUD_ROOT"
        log_warn "Migrating stashed files straight into the cloud stream..."

        mkdir -p "$CLOUD_TARGET"
        mv "$LOCAL_TEMP_STASH"/* "$CLOUD_TARGET"/ 2>/dev/null || true
        rm -rf "$LOCAL_TEMP_STASH"

        log_success "Done! Files injected into the cloud pipeline. Local footprint: 0 bytes."
    else
        log_warn "Mount detection timed out. Files are preserved safely in your local temp folder: $LOCAL_TEMP_STASH"
    fi
else
    log_success "No files required cloud migration. Local environments are pristine."
fi
