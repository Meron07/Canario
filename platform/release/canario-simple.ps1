# Canario Release Framework - Simple PowerShell Version
param(
    [Parameter(Mandatory=$true)]
    [string]$Command,
    [string]$Site = "",
    [string]$Image = "",
    [string]$Port = "",
    [string]$FlagName = "",
    [string]$Enabled = "",
    [string]$Url = ""
)

$PROJECT_ROOT = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$FEATURE_FLAGS_FILE = Join-Path $PROJECT_ROOT "feature-flags\flags.json"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    
    switch ($Level) {
        "SUCCESS" { Write-Host "[SUCCESS] $Message" -ForegroundColor Green }
        "ERROR" { Write-Host "[ERROR] $Message" -ForegroundColor Red }
        "WARNING" { Write-Host "[WARNING] $Message" -ForegroundColor Yellow }
        default { Write-Host "[INFO] $Message" -ForegroundColor Blue }
    }
}

function Test-Health {
    param([string]$TestUrl)
    
    Write-Log "Testing health of $TestUrl"
    
    try {
        $response = Invoke-WebRequest -Uri $TestUrl -UseBasicParsing -TimeoutSec 10
        if ($response.StatusCode -eq 200) {
            Write-Log "Health check PASSED" "SUCCESS"
            return $true
        }
    }
    catch {
        Write-Log "Health check FAILED: $($_.Exception.Message)" "ERROR"
    }
    
    return $false
}

function Show-Deployments {
    Write-Log "Current deployments:"
    Write-Host ""
    
    try {
        $containers = docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Ports}}\t{{.Status}}"
        Write-Host $containers
    }
    catch {
        Write-Log "Docker not available or no containers running" "WARNING"
    }
    
    Write-Host ""
    Write-Log "Feature flags:"
    
    if (Test-Path $FEATURE_FLAGS_FILE) {
        Get-Content $FEATURE_FLAGS_FILE | Write-Host
    }
    else {
        Write-Log "No feature flags file found" "WARNING"
    }
}

function Update-Flag {
    param([string]$FlagSite, [string]$Flag, [string]$IsEnabled)
    
    Write-Log "Updating flag: $FlagSite.$Flag = $IsEnabled"
    
    if (!(Test-Path $FEATURE_FLAGS_FILE)) {
        Write-Log "Feature flags file not found" "ERROR"
        return $false
    }
    
    try {
        $flags = Get-Content $FEATURE_FLAGS_FILE | ConvertFrom-Json
        $timestamp = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
        
        if (!$flags.$FlagSite) {
            $flags | Add-Member -NotePropertyName $FlagSite -NotePropertyValue @{}
        }
        
        if (!$flags.$FlagSite.$Flag) {
            $flags.$FlagSite | Add-Member -NotePropertyName $Flag -NotePropertyValue @{enabled=$false; description=""; lastUpdated=""}
        }
        
        $flags.$FlagSite.$Flag.enabled = [System.Convert]::ToBoolean($IsEnabled)
        $flags.$FlagSite.$Flag.lastUpdated = $timestamp
        
        $flags | ConvertTo-Json -Depth 4 | Set-Content $FEATURE_FLAGS_FILE
        
        Write-Log "Feature flag updated successfully" "SUCCESS"
        return $true
    }
    catch {
        Write-Log "Failed to update flag: $($_.Exception.Message)" "ERROR"
        return $false
    }
}

function Deploy-Site {
    param([string]$DeploySite, [string]$DeployImage, [string]$DeployPort)
    
    $containerName = "$DeploySite-container"
    
    Write-Log "Deploying $DeploySite with image $DeployImage on port $DeployPort"
    
    # Stop existing container
    $existing = docker ps -q --filter "name=$containerName" 2>$null
    if ($existing) {
        Write-Log "Stopping existing container"
        docker stop $containerName
        docker rm $containerName
    }
    
    # Build environment variables from feature flags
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
            Write-Log "Could not load feature flags" "WARNING"
        }
    }
    
    # Start new container
    Write-Log "Starting new container with feature flags: $($envArgs -join ' ')"
    
    $dockerCmd = @("run", "-d", "--name", $containerName, "-p", "${DeployPort}:80") + $envArgs + @($DeployImage)
    
    & docker $dockerCmd
    
    if ($LASTEXITCODE -eq 0) {
        Start-Sleep -Seconds 3
        $healthUrl = "http://localhost:$DeployPort"
        
        if (Test-Health -TestUrl $healthUrl) {
            Write-Log "Deployment SUCCESS! Site available at $healthUrl" "SUCCESS"
            return $true
        }
        else {
            Write-Log "Deployment failed health check" "ERROR"
            return $false
        }
    }
    else {
        Write-Log "Failed to start container" "ERROR"
        return $false
    }
}

# Main execution
switch ($Command.ToLower()) {
    "deploy" {
        if (!$Site -or !$Image -or !$Port) {
            Write-Host "Usage: canario-simple.ps1 deploy -Site <name> -Image <image> -Port <port>"
            exit 1
        }
        Deploy-Site -DeploySite $Site -DeployImage $Image -DeployPort $Port
    }
    
    "flag" {
        if (!$Site -or !$FlagName -or !$Enabled) {
            Write-Host "Usage: canario-simple.ps1 flag -Site <name> -FlagName <flag> -Enabled <true/false>"
            exit 1
        }
        Update-Flag -FlagSite $Site -Flag $FlagName -IsEnabled $Enabled
    }
    
    "list" {
        Show-Deployments
    }
    
    "health" {
        if (!$Url) {
            Write-Host "Usage: canario-simple.ps1 health -Url <url>"
            exit 1
        }
        Test-Health -TestUrl $Url
    }
    
    default {
        Write-Host "Canario Release Framework"
        Write-Host "Commands: deploy, flag, list, health"
        Write-Host ""
        Write-Host "Examples:"
        Write-Host "  .\canario-simple.ps1 deploy -Site eminem -Image site-eminem:latest -Port 8080"
        Write-Host "  .\canario-simple.ps1 flag -Site eminem -FlagName darkMode -Enabled true"
        Write-Host "  .\canario-simple.ps1 list"
        Write-Host "  .\canario-simple.ps1 health -Url http://localhost:8080"
    }
}