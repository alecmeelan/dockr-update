# ------------------------------------------------------------
# Update Docker Compose containers with:
# - Logging
# - Log rotation
# - Pre and post health checks
# - Image backup and rollback if update fails
# - Quiet Docker output (no pull / extract spam)
# Location: C:\docker
# ------------------------------------------------------------

$composePath = "C:\docker"
$logFile = "C:\docker\update-log.txt"
$logMaxSizeBytes = 5MB
$logRetentionDays = 7

# From your docker compose file:
# name: homelab
$composeProjectName = "homelab"

# Track image backups for possible rollback
$global:ImageBackupList = @()

# Ensure log directory exists
$logDir = Split-Path $logFile
if (-not (Test-Path $logDir)) {
    New-Item -ItemType Directory -Path $logDir | Out-Null
}

function Rotate-Logs {
    if (Test-Path $logFile) {
        $logInfo = Get-Item $logFile
        if ($logInfo.Length -gt $logMaxSizeBytes) {
            $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
            $archiveName = Join-Path $logDir "update-log-$timestamp.txt"
            Move-Item -Path $logFile -Destination $archiveName
            New-Item -ItemType File -Path $logFile -Force | Out-Null
        }
    }

    Get-ChildItem -Path $logDir -Filter "update-log-*.txt" -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$logRetentionDays) } |
        ForEach-Object {
            Remove-Item -Path $_.FullName -Force
        }
}

function Log {
    param ([string]$Message)
    $timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $entry = "[$timestamp] $Message"
    Add-Content -Path $logFile -Value $entry
    Write-Host $entry
}

function Backup-Images {
    Log "Backing up current images for rollback..."

    # All containers in this compose project
    $images = docker ps --filter "label=com.docker.compose.project=$composeProjectName" --format "{{.Image}}" |
        Sort-Object -Unique

    foreach ($image in $images) {
        # Skip digest pinned images, they only change if you edit the compose file
        if ($image -like "*@*") {
            Log "Skipping digest pinned image for backup: ${image}"
            continue
        }

        try {
            $repo = $image
            $tag = "latest"

            if ($image.Contains(":")) {
                $parts = $image.Split(":")
                if ($parts.Count -gt 1) {
                    $tag = $parts[-1]
                    $repo = ($parts[0..($parts.Count - 2)] -join ":")
                }
            }

            $backupTag = "${repo}:${tag}-preupdate"

            Log "Creating backup tag ${backupTag} from ${image}"
            docker tag $image $backupTag 2>$null | Out-Null

            $global:ImageBackupList += @{
                Image     = $image
                BackupTag = $backupTag
            }
        }
        catch {
            Log ("Failed to back up image ${image}: $($_.Exception.Message)")
        }
    }

    if ($global:ImageBackupList.Count -eq 0) {
        Log "No tag based images were backed up. Only digest images or no containers found."
    }
    else {
        Log "Backed up $($global:ImageBackupList.Count) image(s) for rollback."
    }
}

function Check-PreUpdateHealth {
    Log "Running pre update container health check..."
    try {
        $unhealthyPre = docker ps `
            --filter "label=com.docker.compose.project=$composeProjectName" `
            --format "{{.Names}}: {{.Status}}" |
            Select-String "unhealthy" -ErrorAction SilentlyContinue

        if ($unhealthyPre) {
            Log "Warning, unhealthy containers detected before update, proceeding anyway."
            $unhealthyPre | ForEach-Object { Log $_.ToString() }
        }
        else {
            Log "All containers are healthy or have no healthcheck defined before update."
        }
    }
    catch {
        Log "Warning, pre update health check encountered an error: $($_.Exception.Message)"
    }
}

function Rollback-Containers {
    if ($global:ImageBackupList.Count -eq 0) {
        Log "No image backups available, rollback skipped."
        return
    }

    Log "Starting rollback to pre update images..."

    foreach ($entry in $global:ImageBackupList) {
        $image = $entry.Image
        $backup = $entry.BackupTag

        try {
            Log "Restoring ${image} from backup tag ${backup}"
            docker tag $backup $image 2>$null | Out-Null
        }
        catch {
            Log ("Failed to restore ${image} from backup tag ${backup}: $($_.Exception.Message)")
        }
    }

    Log "Recreating containers with restored images..."
    docker compose down --remove-orphans --timeout 30 | Out-Null
    docker compose up -d --remove-orphans --quiet-pull | Out-Null
}

function Get-UnhealthyContainers {
    try {
        docker ps `
            --filter "label=com.docker.compose.project=$composeProjectName" `
            --format "{{.Names}}: {{.Status}}" |
            Select-String "unhealthy" -ErrorAction SilentlyContinue
    }
    catch {
        Log "Health check command encountered an error: $($_.Exception.Message)"
        return $null
    }
}

Rotate-Logs
Log "===== Starting Docker Compose Update ====="

try {
    Log "Changing directory to $composePath"
    Set-Location $composePath

    Backup-Images
    Check-PreUpdateHealth

    Log "Stopping containers..."
    docker compose down --remove-orphans --timeout 30 | Out-Null
    Log "Containers stopped."

    Log "Pulling latest images..."
    docker compose pull --quiet | Out-Null
    Log "Images pulled."

    Log "Rebuilding and starting containers..."
    docker compose up -d --remove-orphans --quiet-pull | Out-Null
    Log "Containers started."

    Log "Running post update container health check..."
    $unhealthyPost = Get-UnhealthyContainers

    if ($unhealthyPost) {
        Log "Warning, unhealthy containers detected after update."
        $unhealthyPost | ForEach-Object { Log $_.ToString() }

        Rollback-Containers

        Log "Running health check after rollback..."
        $unhealthyAfterRollback = Get-UnhealthyContainers

        if ($unhealthyAfterRollback) {
            Log "Containers are still unhealthy after rollback, manual intervention required."
            $unhealthyAfterRollback | ForEach-Object { Log $_.ToString() }
            Log "===== Update FAILED, rollback did not restore healthy state ====="
            exit 1
        }
        else {
            Log "Rollback succeeded, containers report healthy or have no healthcheck."
            Log "===== Update ROLLED BACK successfully ====="
            exit 0
        }
    }
    else {
        Log "All containers report healthy or have no healthcheck after update."

        Log "Cleaning up old images..."
        docker image prune -f | Out-Null

        Log "===== Update Completed Successfully ====="
        exit 0
    }
}
catch {
    $err = $($_.Exception.Message)
    Log "Error during update: $err"
    Log "You may want to run rollback manually if containers are unhealthy."
    Log "===== Update FAILED due to error ====="
    exit 1
}
