# Get-MeetingRoomReport.ps1
# Meeting Room Analytics Tool - Main Entry Point
# Phase 1: Core MVP Analytics Engine

#Requires -Version 7.2
#Requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Calendar

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$ConfigPath = ".\config.json",

    [Parameter(Mandatory = $false)]
    [switch]$ValidateOnly,

    [Parameter(Mandatory = $false)]
    [switch]$Verbose
)

# Set verbose preference
if ($Verbose) {
    $VerbosePreference = 'Continue'
}

# Import required modules
$ModulePath = Join-Path $PSScriptRoot "src" "modules" "Configuration.psm1"
Import-Module $ModulePath -Force

Write-Host "🏢 Meeting Room Analytics Tool - Phase 1 Core MVP" -ForegroundColor Cyan
Write-Host "=================================================" -ForegroundColor Cyan

try {
    # Step 1: Load and validate configuration
    Write-Host "📋 Loading configuration from: $ConfigPath" -ForegroundColor Yellow

    if (-not (Test-Path $ConfigPath)) {
        throw "Configuration file not found: $ConfigPath. Please create a config.json file or specify a different path with -ConfigPath parameter."
    }

    $Configuration = Read-ConfigurationFile -Path $ConfigPath
    Write-Host "✅ Configuration file loaded successfully" -ForegroundColor Green

    # Step 2: Validate configuration
    Write-Host "🔍 Validating configuration..." -ForegroundColor Yellow
    $ValidationResult = Test-ConfigurationValid -Configuration $Configuration -CheckFileSystem

    if (-not $ValidationResult.IsValid) {
        Write-Host "❌ Configuration validation failed:" -ForegroundColor Red
        foreach ($ErrorMessage in $ValidationResult.Errors) {
            Write-Host "   • $ErrorMessage" -ForegroundColor Red
        }
        exit 1
    }

    Write-Host "✅ Configuration validation passed" -ForegroundColor Green
    Write-Host "   • Meeting Rooms: $($Configuration.meetingRooms.Count)" -ForegroundColor Gray
    Write-Host "   • Date Range: $($Configuration.startDate) to $($Configuration.endDate)" -ForegroundColor Gray
    Write-Host "   • Output Path: $($Configuration.outputPath)" -ForegroundColor Gray

    if ($ValidateOnly) {
        Write-Host "✅ Validation complete. Configuration is valid." -ForegroundColor Green
        exit 0
    }

    # Step 3: Authentication (Placeholder for Phase 1)
    Write-Host "🔐 Authentication integration (Phase 1 - Not yet implemented)" -ForegroundColor Yellow
    Write-Host "   Next: Implement Azure CLI authentication and Microsoft Graph API connection"

    # Step 4: Data Extraction (Placeholder for Phase 1)
    Write-Host "📊 Data extraction (Phase 1 - Not yet implemented)" -ForegroundColor Yellow
    Write-Host "   Next: Implement meeting metadata extraction from Microsoft Graph API"

    # Step 5: Report Generation (Placeholder for Phase 1)
    Write-Host "📄 Report generation (Phase 1 - Not yet implemented)" -ForegroundColor Yellow
    Write-Host "   Next: Implement JSON report generation with timestamp"

    Write-Host "🎉 Phase 1 Task 1 (JSON Configuration System) completed successfully!" -ForegroundColor Green
    Write-Host "Ready for Phase 1 Task 2: Azure CLI Authentication Integration" -ForegroundColor Cyan
}
catch {
    Write-Host "❌ Error: $($_.Exception.Message)" -ForegroundColor Red
    Write-Verbose "Exception Details: $($_.Exception | Format-List | Out-String)"
    exit 1
}
