#!/usr/bin/env pwsh
# Setup-Environment.ps1
# Meeting Room Analytics Tool - Automated Environment Setup

#Requires -Version 7.2

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [switch]$SkipAzureLogin,

    [Parameter(Mandatory = $false)]
    [switch]$Force
)

Write-Host "🚀 Meeting Room Analytics Tool - Environment Setup" -ForegroundColor Cyan
Write-Host "===================================================" -ForegroundColor Cyan
Write-Host ""

# Function to check if running as administrator (Windows only)
function Test-Administrator {
    if ($IsWindows) {
        $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($currentUser)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    return $false
}

# Step 1: Check prerequisites
Write-Host "Step 1: Checking current environment..." -ForegroundColor Yellow

# Check PowerShell version
if ($PSVersionTable.PSVersion.Major -lt 7 -or ($PSVersionTable.PSVersion.Major -eq 7 -and $PSVersionTable.PSVersion.Minor -lt 2)) {
    Write-Host "❌ PowerShell 7.2+ is required. Current version: $($PSVersionTable.PSVersion)" -ForegroundColor Red
    Write-Host "   Please install PowerShell 7.2+ from: https://github.com/PowerShell/PowerShell/releases" -ForegroundColor Yellow
    exit 1
}
Write-Host "✅ PowerShell $($PSVersionTable.PSVersion) is compatible" -ForegroundColor Green

# Check Azure CLI
try {
    $AzVersion = az --version 2>$null | Select-Object -First 1
    if ($AzVersion) {
        Write-Host "✅ $AzVersion" -ForegroundColor Green
    } else {
        throw "Not found"
    }
} catch {
    Write-Host "❌ Azure CLI is not installed" -ForegroundColor Red
    Write-Host "   Please install from: https://docs.microsoft.com/en-us/cli/azure/install-azure-cli" -ForegroundColor Yellow
    exit 1
}

# Step 2: Install PowerShell modules
Write-Host "`nStep 2: Installing required PowerShell modules..." -ForegroundColor Yellow

$RequiredModules = @("Microsoft.Graph.Authentication", "Microsoft.Graph.Calendar")
$InstallScope = if (Test-Administrator) { "AllUsers" } else { "CurrentUser" }

Write-Host "Installing modules for: $InstallScope" -ForegroundColor Gray

foreach ($ModuleName in $RequiredModules) {
    Write-Host "Checking $ModuleName..." -ForegroundColor Gray

    $ExistingModule = Get-Module -ListAvailable $ModuleName | Sort-Object Version -Descending | Select-Object -First 1

    if ($ExistingModule -and -not $Force) {
        Write-Host "✅ $ModuleName $($ExistingModule.Version) already installed" -ForegroundColor Green
    } else {
        try {
            Write-Host "   Installing $ModuleName..." -ForegroundColor Yellow
            Install-Module $ModuleName -Scope $InstallScope -Force -AllowClobber -Repository PSGallery

            $InstalledModule = Get-Module -ListAvailable $ModuleName | Sort-Object Version -Descending | Select-Object -First 1
            Write-Host "✅ $ModuleName $($InstalledModule.Version) installed successfully" -ForegroundColor Green
        } catch {
            Write-Host "❌ Failed to install $ModuleName`: $($_.Exception.Message)" -ForegroundColor Red

            if ($InstallScope -eq "AllUsers") {
                Write-Host "   Trying CurrentUser scope instead..." -ForegroundColor Yellow
                try {
                    Install-Module $ModuleName -Scope CurrentUser -Force -AllowClobber -Repository PSGallery
                    $InstalledModule = Get-Module -ListAvailable $ModuleName | Sort-Object Version -Descending | Select-Object -First 1
                    Write-Host "✅ $ModuleName $($InstalledModule.Version) installed for current user" -ForegroundColor Green
                } catch {
                    Write-Host "❌ Failed to install $ModuleName for current user: $($_.Exception.Message)" -ForegroundColor Red
                    exit 1
                }
            } else {
                exit 1
            }
        }
    }
}

# Step 3: Azure authentication
if (-not $SkipAzureLogin) {
    Write-Host "`nStep 3: Checking Azure authentication..." -ForegroundColor Yellow

    try {
        $Account = az account show --query "user.name" --output tsv 2>$null
        if ($Account) {
            Write-Host "✅ Already authenticated as: $Account" -ForegroundColor Green

            # Test Graph API access
            Write-Host "Testing Microsoft Graph API access..." -ForegroundColor Gray
            $Token = az account get-access-token --resource https://graph.microsoft.com --query "accessToken" --output tsv 2>$null
            if ($Token -and $Token.Length -gt 50) {
                Write-Host "✅ Graph API access confirmed" -ForegroundColor Green
            } else {
                Write-Host "⚠️  Graph API access test failed, but authentication looks valid" -ForegroundColor Yellow
            }
        } else {
            throw "Not authenticated"
        }
    } catch {
        Write-Host "⚠️  Not authenticated with Azure CLI" -ForegroundColor Yellow
        Write-Host "Please run: az login" -ForegroundColor Cyan
        Write-Host "(You can also run this setup with -SkipAzureLogin to skip this step)" -ForegroundColor Gray

        $Response = Read-Host "Would you like to authenticate now? (Y/n)"
        if ($Response -eq "" -or $Response -match "^[Yy]") {
            Write-Host "Opening Azure login..." -ForegroundColor Yellow
            az login

            # Verify after login
            $Account = az account show --query "user.name" --output tsv 2>$null
            if ($Account) {
                Write-Host "✅ Successfully authenticated as: $Account" -ForegroundColor Green
            } else {
                Write-Host "❌ Authentication failed" -ForegroundColor Red
                exit 1
            }
        } else {
            Write-Host "⚠️  Skipping authentication - you'll need to run 'az login' before using the tool" -ForegroundColor Yellow
        }
    }
} else {
    Write-Host "`nStep 3: Skipping Azure authentication (as requested)" -ForegroundColor Gray
}

# Step 4: Verify installation
Write-Host "`nStep 4: Running final verification..." -ForegroundColor Yellow

if (Test-Path ".\Verify-Prerequisites.ps1") {
    & ".\Verify-Prerequisites.ps1"
} else {
    Write-Host "⚠️  Verification script not found, running basic checks..." -ForegroundColor Yellow

    # Basic verification
    $AllGood = $true

    foreach ($ModuleName in $RequiredModules) {
        $Module = Get-Module -ListAvailable $ModuleName
        if ($Module) {
            Write-Host "✅ $ModuleName module available" -ForegroundColor Green
        } else {
            Write-Host "❌ $ModuleName module not found" -ForegroundColor Red
            $AllGood = $false
        }
    }

    if ($AllGood) {
        Write-Host "✅ Basic verification passed" -ForegroundColor Green
    } else {
        Write-Host "❌ Some modules are missing" -ForegroundColor Red
        exit 1
    }
}

Write-Host "`n🎉 Setup completed successfully!" -ForegroundColor Green
Write-Host "=================================================" -ForegroundColor Cyan

Write-Host "`n📝 Next Steps:" -ForegroundColor Cyan
Write-Host "1. Configure your meeting rooms in config.json" -ForegroundColor White
Write-Host "2. Run: .\Get-MeetingRoomReport.ps1" -ForegroundColor White
Write-Host "3. Check the generated report in the output directory" -ForegroundColor White

if (Test-Path ".\config.json") {
    Write-Host "`n💡 Found config.json - you can edit it to customize meeting rooms and date ranges" -ForegroundColor Yellow
} else {
    Write-Host "`n⚠️  No config.json found - the tool will create a default one on first run" -ForegroundColor Yellow
}
