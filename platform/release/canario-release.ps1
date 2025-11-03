# Canario Release Engineering Framework - PowerShell Version
# This script handles zero-downtime deployments and feature flag integration

param(
    [Parameter(Mandatory=$true)]
    [string]$Command,
    
    [Parameter(Mandatory=$false)]
    [string]$Site,
    
    [Parameter(Mandatory=$false)]
    [string]$Image,
    
    [Parameter(Mandatory=$false)]
    [string]$Port,
    
    [Parameter(Mandatory=$false)]
    [string]$FlagName,
    
    [Parameter(Mandatory=$false)]
    [string]$Enabled,
    
    [Parameter(Mandatory=$false)]
    [string]$Url
)

# Configuration
$DOCKER_NETWORK = "canario-network"
$PROJECT_ROOT = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$FEATURE_FLAGS_FILE = Join-Path $PROJECT_ROOT "feature-flags\flags.json"
$LOG_FILE = "C:\temp\canario-releases.log"

# Create log directory if it doesn't exist
$logDir = Split-Path -Parent $LOG_FILE
if (!(Test-Path $logDir)) {
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
}

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "[$timestamp] [$Level] $Message"
    
    switch ($Level) {
        "SUCCESS" { Write-Host "✅ $Message" -ForegroundColor Green }
        "ERROR" { Write-Host "❌ $Message" -ForegroundColor Red }
        "WARNING" { Write-Host "⚠️  $Message" -ForegroundColor Yellow }
        default { Write-Host "ℹ️  $Message" -ForegroundColor Blue }
    }
    
    Add-Content -Path $LOG_FILE -Value $logEntry
}

function Setup-Network {
    $networkExists = docker network ls | Select-String $DOCKER_NETWORK
    if (!$networkExists) {
        Write-Log "Creating Docker network: $DOCKER_NETWORK"
        docker network create $DOCKER_NETWORK
        Write-Log "Docker network created" "SUCCESS"
    }
}

function Load-FeatureFlags {
    param([string]$Site)
    
    if (Test-Path $FEATURE_FLAGS_FILE) {
        $flags = Get-Content $FEATURE_FLAGS_FILE | ConvertFrom-Json
        if ($flags.$Site) {
            return $flags.$Site
        }
    }
    
    Write-Log "Feature flags file not found or site not configured: $FEATURE_FLAGS_FILE" "WARNING"
    return @{}
}

function Convert-FlagsToEnv {
    param([string]$Site)
    
    $flags = Load-FeatureFlags -Site $Site
    $envVars = @()
    
    $flags.PSObject.Properties | ForEach-Object {
        $flagName = $_.Name.ToUpper()
        $enabled = $_.Value.enabled.ToString().ToLower()
        $envVars += "FEATURE_$flagName=$enabled"
    }
    
    return $envVars
}

function Test-Health {
    param([string]$Url)
    
    Write-Log "Performing health check on $Url"
    $maxAttempts = 30
    $attempt = 1
    
    while ($attempt -le $maxAttempts) {
        try {
            $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 5
            if ($response.StatusCode -eq 200) {
                Write-Log "Health check passed on attempt $attempt" "SUCCESS"
                return $true
            }
        }
        catch {
            Write-Log "Health check attempt $attempt failed, retrying in 2 seconds..."
            Start-Sleep -Seconds 2
            $attempt++
        }
    }
    
    Write-Log "Health check failed after $maxAttempts attempts" "ERROR"
    return $false
}

function Deploy-Site {
    param(
        [string]$Site,
        [string]$NewImage,
        [string]$Port
    )
    
    $containerName = "$Site-container"
    $tempContainerName = "$Site-temp-container"
    $tempPort = [int]$Port + 1000
    
    Write-Log "Starting zero-downtime deployment for $Site"
    Write-Log "Image: $NewImage, Port: $Port"
    
    # Setup network
    Setup-Network
    
    # Load feature flags
    $envFlags = Convert-FlagsToEnv -Site $Site
    Write-Log "Feature flags for ${Site}: $($envFlags -join ', ')"
    
    # Build docker run command for temporary container
    $dockerArgs = @(
        "run", "-d",
        "--name", $tempContainerName,
        "--network", $DOCKER_NETWORK,
        "-p", "$tempPort`:80"
    )
    
    # Add environment variables
    foreach ($flag in $envFlags) {
        $dockerArgs += "-e"
        $dockerArgs += $flag
    }
    
    $dockerArgs += $NewImage
    
    Write-Log "Starting new container on temporary port $tempPort"
    & docker $dockerArgs
    
    # Health check on new container
    if (!(Test-Health -Url "http://localhost:$tempPort")) {
        Write-Log "New container failed health check, rolling back" "ERROR"
        docker stop $tempContainerName 2>$null
        docker rm $tempContainerName 2>$null
        return $false
    }
    
    # Stop old container
    $existingContainer = docker ps | Select-String $containerName
    if ($existingContainer) {
        Write-Log "Stopping old container: $containerName"
        docker stop $containerName
        docker rm $containerName
    }
    
    # Stop temporary container and start production container
    Write-Log "Switching new container to production port $Port"
    docker stop $tempContainerName
    
    # Build final docker run command
    $dockerArgs = @(
        "run", "-d",
        "--name", $containerName,
        "--network", $DOCKER_NETWORK,
        "-p", "$Port`:80"
    )
    
    # Add environment variables again
    foreach ($flag in $envFlags) {
        $dockerArgs += "-e"
        $dockerArgs += $flag
    }
    
    $dockerArgs += $NewImage
    
    & docker $dockerArgs
    
    # Remove temporary container
    docker rm $tempContainerName
    
    # Final health check
    if (Test-Health -Url "http://localhost:$Port") {
        Write-Log "Zero-downtime deployment completed successfully for $Site" "SUCCESS"
        Write-Log "Site $Site is now running with image $NewImage on port $Port"
        return $true
    }
    else {
        Write-Log "Final health check failed for $Site" "ERROR"
        return $false
    }
}

function Update-FeatureFlag {
    param(
        [string]$Site,
        [string]$FlagName,
        [string]$Enabled
    )
    
    Write-Log "Updating feature flag: $Site.$FlagName = $Enabled"
    
    if (!(Test-Path $FEATURE_FLAGS_FILE)) {
        Write-Log "Feature flags file not found: $FEATURE_FLAGS_FILE" "ERROR"
        return $false
    }
    
    try {
        $flags = Get-Content $FEATURE_FLAGS_FILE | ConvertFrom-Json
        $timestamp = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
        
        if (!$flags.$Site) {
            $flags | Add-Member -NotePropertyName $Site -NotePropertyValue @{}
        }
        
        if (!$flags.$Site.$FlagName) {
            $flags.$Site | Add-Member -NotePropertyName $FlagName -NotePropertyValue @{}
        }
        
        $flags.$Site.$FlagName.enabled = [bool]::Parse($Enabled)
        $flags.$Site.$FlagName.lastUpdated = $timestamp
        
        $flags | ConvertTo-Json -Depth 4 | Set-Content $FEATURE_FLAGS_FILE
        
        Write-Log "Feature flag updated: $Site.$FlagName = $Enabled" "SUCCESS"
        
        # Restart container to pick up new flags
        Restart-SiteContainer -Site $Site
        return $true
    }
    catch {
        Write-Log "Failed to update feature flag: $($_.Exception.Message)" "ERROR"
        return $false
    }
}

function Restart-SiteContainer {
    param([string]$Site)
    
    $containerName = "$Site-container"
    $container = docker ps | Select-String $containerName
    
    if ($container) {
        Write-Log "Restarting container $containerName to apply feature flag changes"
        
        # Get current image and port
        $currentImage = docker inspect --format='{{.Config.Image}}' $containerName
        $portInfo = docker port $containerName | Select-Object -First 1
        $port = $portInfo.Split(':')[1]
        
        # Redeploy with current image but updated feature flags
        Deploy-Site -Site $Site -NewImage $currentImage -Port $port
    }
    else {
        Write-Log "Container $containerName is not running" "WARNING"
    }
}

function Show-Deployments {
    Write-Log "Current Canario deployments:"
    Write-Host ""
    docker ps --filter "network=$DOCKER_NETWORK" --format "table {{.Names}}`t{{.Image}}`t{{.Ports}}`t{{.Status}}"
    Write-Host ""
    
    Write-Log "Feature flags status:"
    if (Test-Path $FEATURE_FLAGS_FILE) {
        Get-Content $FEATURE_FLAGS_FILE | ConvertFrom-Json | ConvertTo-Json -Depth 4
    }
    else {
        Write-Log "No feature flags file found" "WARNING"
    }
}

# Main script logic
switch ($Command.ToLower()) {
    "deploy" {
        if (!$Site -or !$Image -or !$Port) {
            Write-Host "Usage: .\canario-release.ps1 deploy -Site `<site`> -Image `<image`> -Port `<port`>"
            Write-Host "Example: .\canario-release.ps1 deploy -Site eminem -Image site-eminem:latest -Port 8080"
            exit 1
        }
        Deploy-Site -Site $Site -NewImage $Image -Port $Port
    }
    
    "flag" {
        if (!$Site -or !$FlagName -or !$Enabled) {
            Write-Host "Usage: .\canario-release.ps1 flag -Site `<site`> -FlagName `<flag_name`> -Enabled `<true|false`>"
            Write-Host "Example: .\canario-release.ps1 flag -Site eminem -FlagName darkMode -Enabled true"
            exit 1
        }
        Update-FeatureFlag -Site $Site -FlagName $FlagName -Enabled $Enabled
    }
    
    "list" {
        Show-Deployments
    }
    
    "health" {
        if (!$Url) {
            Write-Host "Usage: .\canario-release.ps1 health -Url `<url`>"
            Write-Host "Example: .\canario-release.ps1 health -Url http://localhost:8080"
            exit 1
        }
        Test-Health -Url $Url
    }
    
    default {
        Write-Host "Canario Release Engineering Framework - PowerShell Edition"
        Write-Host "Usage: .\canario-release.ps1 {deploy|flag|list|health}"
        Write-Host ""
        Write-Host "Commands:"
        Write-Host "  deploy -Site `<site`> -Image `<image`> -Port `<port`>    - Deploy a site with zero downtime"
        Write-Host "  flag -Site `<site`> -FlagName `<flag`> -Enabled `<bool`> - Update a feature flag"
        Write-Host "  list                                                - List current deployments and flags"
        Write-Host "  health -Url `<url`>                                   - Perform health check on URL"
        Write-Host ""
        Write-Host "Examples:"
        Write-Host "  .\canario-release.ps1 deploy -Site eminem -Image site-eminem:latest -Port 8080"
        Write-Host "  .\canario-release.ps1 flag -Site eminem -FlagName darkMode -Enabled true"
        Write-Host "  .\canario-release.ps1 list"
        Write-Host "  .\canario-release.ps1 health -Url http://localhost:8080"
        exit 1
    }
}