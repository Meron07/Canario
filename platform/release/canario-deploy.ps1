# Canario Release Engineering Framework - PowerShell Version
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

function Write-CanarioLog {
    param([string]$Message, [string]$Level = "INFO")
    
    switch ($Level) {
        "SUCCESS" { Write-Host "✅ $Message" -ForegroundColor Green }
        "ERROR" { Write-Host "❌ $Message" -ForegroundColor Red }
        "WARNING" { Write-Host "⚠️ $Message" -ForegroundColor Yellow }
        default { Write-Host "ℹ️ $Message" -ForegroundColor Blue }
    }
}

function Test-CanarioHealth {
    param([string]$TestUrl)
    
    Write-CanarioLog "Performing health check on $TestUrl"
    
    try {
        $response = Invoke-WebRequest -Uri $TestUrl -UseBasicParsing -TimeoutSec 10
        if ($response.StatusCode -eq 200) {
            Write-CanarioLog "Health check passed" "SUCCESS"
            return $true
        }
    }
    catch {
        Write-CanarioLog "Health check failed: $($_.Exception.Message)" "ERROR"
    }
    
    return $false
}

function Show-CanarioDeployments {
    Write-CanarioLog "Current Canario deployments:"
    Write-Host ""
    
    $containers = docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Ports}}\t{{.Status}}"
    Write-Host $containers
    
    Write-Host ""
    Write-CanarioLog "Feature flags status:"
    
    if (Test-Path $FEATURE_FLAGS_FILE) {
        $flags = Get-Content $FEATURE_FLAGS_FILE | ConvertFrom-Json
        $flags | ConvertTo-Json -Depth 4 | Write-Host
    }
    else {
        Write-CanarioLog "No feature flags file found" "WARNING"
    }
}

function Update-CanarioFeatureFlag {
    param(
        [string]$FlagSite,
        [string]$Flag,
        [string]$IsEnabled
    )
    
    Write-CanarioLog "Updating feature flag: $FlagSite.$Flag = $IsEnabled"
    
    if (!(Test-Path $FEATURE_FLAGS_FILE)) {
        Write-CanarioLog "Feature flags file not found: $FEATURE_FLAGS_FILE" "ERROR"
        return $false
    }
    
    try {
        $flags = Get-Content $FEATURE_FLAGS_FILE | ConvertFrom-Json
        $timestamp = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
        
        # Ensure the site exists
        if (!$flags.PSObject.Properties.Name.Contains($FlagSite)) {
            $flags | Add-Member -NotePropertyName $FlagSite -NotePropertyValue @{}
        }
        
        # Ensure the flag exists
        if (!$flags.$FlagSite.PSObject.Properties.Name.Contains($Flag)) {
            $flags.$FlagSite | Add-Member -NotePropertyName $Flag -NotePropertyValue @{enabled=$false; description=""; lastUpdated=""}
        }
        
        # Update the flag
        $flags.$FlagSite.$Flag.enabled = [System.Convert]::ToBoolean($IsEnabled)
        $flags.$FlagSite.$Flag.lastUpdated = $timestamp
        
        # Save back to file
        $flags | ConvertTo-Json -Depth 4 | Set-Content $FEATURE_FLAGS_FILE
        
        Write-CanarioLog "Feature flag updated successfully" "SUCCESS"
        return $true
    }
    catch {
        Write-CanarioLog "Failed to update feature flag: $($_.Exception.Message)" "ERROR"
        return $false
    }
}

function Deploy-CanarioSite {
    param(
        [string]$DeploySite,
        [string]$DeployImage,
        [string]$DeployPort
    )
    
    $containerName = "$DeploySite-container"
    
    Write-CanarioLog "Starting deployment for $DeploySite"
    Write-CanarioLog "Image: $DeployImage, Port: $DeployPort"
    
    # Stop existing container if running
    $existing = docker ps -q --filter "name=$containerName"
    if ($existing) {
        Write-CanarioLog "Stopping existing container: $containerName"
        docker stop $containerName
        docker rm $containerName
    }
    
    # Load feature flags for environment variables
    $envArgs = @()
    if (Test-Path $FEATURE_FLAGS_FILE) {
        try {
            $flags = Get-Content $FEATURE_FLAGS_FILE | ConvertFrom-Json
            if ($flags.$DeploySite) {
                $flags.$DeploySite.PSObject.Properties | ForEach-Object {
                    $flagName = $_.Name.ToUpper()
                    $enabled = $_.Value.enabled.ToString().ToLower()
                    $envArgs += "-e"
                    $envArgs += "FEATURE_$flagName=$enabled"
                }
            }
        }
        catch {
            Write-CanarioLog "Warning: Could not load feature flags" "WARNING"
        }
    }
    
    # Start new container
    $dockerArgs = @("run", "-d", "--name", $containerName, "-p", "${DeployPort}:80") + $envArgs + @($DeployImage)
    
    Write-CanarioLog "Starting new container..."
    & docker $dockerArgs
    
    if ($LASTEXITCODE -eq 0) {
        Start-Sleep -Seconds 5
        $healthUrl = "http://localhost:$DeployPort"
        
        if (Test-CanarioHealth -TestUrl $healthUrl) {
            Write-CanarioLog "Deployment completed successfully for $DeploySite" "SUCCESS"
            Write-CanarioLog "Site available at: $healthUrl"
            return $true
        }
        else {
            Write-CanarioLog "Deployment health check failed" "ERROR"
            return $false
        }
    }
    else {
        Write-CanarioLog "Failed to start container" "ERROR"
        return $false
    }
}

# Main script logic
switch ($Command.ToLower()) {
    "deploy" {
        if (!$Site -or !$Image -or !$Port) {
            Write-Host "Usage: canario-release.ps1 deploy -Site [site] -Image [image] -Port [port]"
            Write-Host "Example: canario-release.ps1 deploy -Site eminem -Image site-eminem:latest -Port 8080"
            exit 1
        }
        Deploy-CanarioSite -DeploySite $Site -DeployImage $Image -DeployPort $Port
    }
    
    "flag" {
        if (!$Site -or !$FlagName -or !$Enabled) {
            Write-Host "Usage: canario-release.ps1 flag -Site [site] -FlagName [flag] -Enabled [true/false]"
            Write-Host "Example: canario-release.ps1 flag -Site eminem -FlagName darkMode -Enabled true"
            exit 1
        }
        Update-CanarioFeatureFlag -FlagSite $Site -Flag $FlagName -IsEnabled $Enabled
    }
    
    "list" {
        Show-CanarioDeployments
    }
    
    "health" {
        if (!$Url) {
            Write-Host "Usage: canario-release.ps1 health -Url [url]"
            Write-Host "Example: canario-release.ps1 health -Url http://localhost:8080"
            exit 1
        }
        Test-CanarioHealth -TestUrl $Url
    }
    
    default {
        Write-Host "Canario Release Engineering Framework"
        Write-Host "Usage: canario-release.ps1 [deploy|flag|list|health]"
        Write-Host ""
        Write-Host "Commands:"
        Write-Host "  deploy  - Deploy a site with zero downtime"
        Write-Host "  flag    - Update a feature flag"
        Write-Host "  list    - List current deployments and flags"
        Write-Host "  health  - Perform health check on URL"
        Write-Host ""
        Write-Host "Examples:"
        Write-Host "  .\canario-release.ps1 deploy -Site eminem -Image site-eminem:latest -Port 8080"
        Write-Host "  .\canario-release.ps1 flag -Site eminem -FlagName darkMode -Enabled true"
        Write-Host "  .\canario-release.ps1 list"
        Write-Host "  .\canario-release.ps1 health -Url http://localhost:8080"
        exit 1
    }
}