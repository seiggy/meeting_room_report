#!/usr/bin/env pwsh
# Verify-Prerequisites.ps1
# Meeting Room Analytics Tool - Prerequisites Verification Script

#Requires -Version 7.2

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [switch]$InstallMissing,

    [Parameter(Mandatory = $false)]
    [switch]$Detailed = $true,

    [Parameter(Mandatory = $false, HelpMessage='Attempt to validate Teams application access policy for configured appRegistration')]
    [switch]$CheckTeamsPolicy = $true,

    [Parameter(Mandatory = $false, HelpMessage='Path to config.json (default ./config.json)')]
    [string]$ConfigPath = './config.json'
)

function Resolve-AppSecretValue {
    param([string]$Raw)
    if (-not $Raw) { return $null }
    if ($Raw -like '__ENV:*') {
        $envName = $Raw.Substring(7)
        return (Get-Item Env:$envName -ErrorAction SilentlyContinue).Value
    }
    if ($Raw -like '__FILE:*') {
        $filePath = $Raw.Substring(8)
        if (Test-Path $filePath) { return (Get-Content -Path $filePath -Raw | Trim) }
        return $null
    }
    return $Raw
}

function Test-Prerequisites {
    [CmdletBinding()]
    param(
        [switch]$InstallMissing,
        [switch]$Detailed,
        [switch]$CheckTeamsPolicy,
        [string]$ConfigPath
    )

    $Results = @()

    Write-Host "🔍 Meeting Room Analytics Tool - Prerequisites Check" -ForegroundColor Cyan
    Write-Host "====================================================" -ForegroundColor Cyan
    Write-Host ""

    # Check PowerShell version
    Write-Host "Checking PowerShell version..." -ForegroundColor Yellow
    if ($PSVersionTable.PSVersion.Major -ge 7 -and $PSVersionTable.PSVersion.Minor -ge 2) {
        $Results += @{
            Name = "PowerShell"
            Status = "✅"
            Version = $PSVersionTable.PSVersion.ToString()
            Message = "Version OK"
            Required = "7.2+"
            Critical = $true
        }
        if ($Detailed) {
            Write-Host "   Edition: $($PSVersionTable.PSEdition)" -ForegroundColor Gray
            Write-Host "   OS: $($PSVersionTable.OS)" -ForegroundColor Gray
        }
    } else {
        $Results += @{
            Name = "PowerShell"
            Status = "❌"
            Version = $PSVersionTable.PSVersion.ToString()
            Message = "Upgrade to 7.2+ required"
            Required = "7.2+"
            Critical = $true
        }
    }

    # Check Azure CLI
    Write-Host "Checking Azure CLI..." -ForegroundColor Yellow
    try {
        $AzOutput = az --version 2>$null
        if ($AzOutput) {
            $AzVersion = ($AzOutput[0] -split ' ')[1]
            $Results += @{
                Name = "Azure CLI"
                Status = "✅"
                Version = $AzVersion
                Message = "Available"
                Required = "2.50.0+"
                Critical = $true
            }
            if ($Detailed) {
                Write-Host "   Location: $(Get-Command az -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)" -ForegroundColor Gray
            }
        } else {
            throw "Not found"
        }
    } catch {
        $Results += @{
            Name = "Azure CLI"
            Status = "❌"
            Version = "Not Found"
            Message = "Installation required"
            Required = "2.50.0+"
            Critical = $true
        }
    }

    # Check Azure CLI authentication
    Write-Host "Checking Azure CLI authentication..." -ForegroundColor Yellow
    try {
        $AccountInfo = az account show --query "{name:user.name, tenant:tenantId, subscription:name}" --output json 2>$null
        if ($AccountInfo) {
            $Account = $AccountInfo | ConvertFrom-Json
            $Results += @{
                Name = "Azure Login"
                Status = "✅"
                Version = $Account.name
                Message = "Authenticated"
                Required = "Valid login"
                Critical = $true
            }
            if ($Detailed) {
                Write-Host "   Tenant: $($Account.tenant)" -ForegroundColor Gray
                Write-Host "   Subscription: $($Account.subscription)" -ForegroundColor Gray
            }
        } else {
            throw "Not authenticated"
        }
    } catch {
        $Results += @{
            Name = "Azure Login"
            Status = "⚠️"
            Version = "Not Authenticated"
            Message = "Run 'az login'"
            Required = "Valid login"
            Critical = $true
        }
    }

    # Test Graph API token acquisition
    Write-Host "Testing Microsoft Graph API access..." -ForegroundColor Yellow
    try {
        $TokenTest = az account get-access-token --resource https://graph.microsoft.com --query "accessToken" --output tsv 2>$null
        if ($TokenTest -and $TokenTest.Length -gt 50) {
            $Results += @{
                Name = "Graph API Access"
                Status = "✅"
                Version = "Token acquired"
                Message = "Access confirmed"
                Required = "Valid token"
                Critical = $true
            }
        } else {
            throw "Token acquisition failed"
        }
    } catch {
        $Results += @{
            Name = "Graph API Access"
            Status = "❌"
            Version = "Failed"
            Message = "Cannot acquire Graph API token"
            Required = "Valid token"
            Critical = $true
        }
    }

    # Check Microsoft Graph modules
    Write-Host "Checking Microsoft Graph PowerShell modules..." -ForegroundColor Yellow
    $RequiredModules = @(
        @{ Name = "Microsoft.Graph.Authentication"; Purpose = "Authentication and token management" },
        @{ Name = "Microsoft.Graph.Calendar"; Purpose = "Calendar events and meeting data access" }
    )

    foreach ($ModuleInfo in $RequiredModules) {
        $ModuleName = $ModuleInfo.Name
        $Module = Get-Module -ListAvailable $ModuleName | Sort-Object Version -Descending | Select-Object -First 1
        if ($Module) {
            $Results += @{
                Name = $ModuleName
                Status = "✅"
                Version = $Module.Version.ToString()
                Message = "Installed"
                Required = "Latest"
                Critical = $false
            }
            if ($Detailed) {
                Write-Host "   Purpose: $($ModuleInfo.Purpose)" -ForegroundColor Gray
                Write-Host "   Path: $($Module.ModuleBase)" -ForegroundColor Gray
            }
        } else {
            $Results += @{
                Name = $ModuleName
                Status = "❌"
                Version = "Not Found"
                Message = "Installation required"
                Required = "Latest"
                Critical = $false
            }

            if ($InstallMissing) {
                Write-Host "   Installing $ModuleName..." -ForegroundColor Yellow
                try {
                    Install-Module $ModuleName -Scope CurrentUser -Force -AllowClobber -Repository PSGallery
                    $InstalledModule = Get-Module -ListAvailable $ModuleName | Sort-Object Version -Descending | Select-Object -First 1
                    if ($InstalledModule) {
                        $Results[-1].Status = "✅"
                        $Results[-1].Version = $InstalledModule.Version.ToString()
                        $Results[-1].Message = "Installed automatically"
                        Write-Host "   ✅ Successfully installed $ModuleName $($InstalledModule.Version)" -ForegroundColor Green
                    }
                } catch {
                    Write-Host "   ❌ Failed to install $ModuleName`: $($_.Exception.Message)" -ForegroundColor Red
                }
            }
        }
    }

    # Attempt to load configuration for appRegistration checks
    $AppReg = $null
    if (Test-Path $ConfigPath) {
        try {
            $cfgJson = Get-Content -Path $ConfigPath -Raw -Encoding UTF8
            if ($cfgJson -and (Test-Json $cfgJson)) {
                $cfg = $cfgJson | ConvertFrom-Json
                if ($cfg.appRegistration) { $AppReg = $cfg.appRegistration }
            }
        } catch { Write-Verbose "Config parse failed: $($_.Exception.Message)" }
    } else {
        Write-Verbose "Config file not found: $ConfigPath (skipping appRegistration checks)"
    }

    if ($AppReg) {
        Write-Host "Checking appRegistration section..." -ForegroundColor Yellow
        $guidPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
        if ($AppReg.tenantId -and $AppReg.tenantId -match $guidPattern) {
            $Results += @{ Name = 'AppReg TenantId'; Status = '✅'; Version = $AppReg.tenantId; Message = 'Valid'; Required='GUID'; Critical=$false }
        } else {
            $Results += @{ Name = 'AppReg TenantId'; Status = '❌'; Version = ($AppReg.tenantId ?? 'Missing'); Message = 'Invalid tenantId'; Required='GUID'; Critical=$false }
        }
        if ($AppReg.clientId -and $AppReg.clientId -match $guidPattern) {
            $Results += @{ Name = 'AppReg ClientId'; Status = '✅'; Version = $AppReg.clientId; Message = 'Valid'; Required='GUID'; Critical=$false }
        } else {
            $Results += @{ Name = 'AppReg ClientId'; Status = '❌'; Version = ($AppReg.clientId ?? 'Missing'); Message = 'Invalid clientId'; Required='GUID'; Critical=$false }
        }
        $resolvedSecret = Resolve-AppSecretValue -Raw $AppReg.clientSecret
        if ($resolvedSecret) {
            $Results += @{ Name = 'AppReg Secret'; Status = '✅'; Version = 'Resolved'; Message = 'Available'; Required='Present'; Critical=$false }
        } else {
            $Results += @{ Name = 'AppReg Secret'; Status = '⚠️'; Version = 'Not Resolved'; Message = 'Set clientSecret or env/file indirection'; Required='Present'; Critical=$false }
        }
    } else {
        $Results += @{ Name = 'AppReg Config'; Status = '⚠️'; Version = 'Not Present'; Message = 'Add appRegistration for application attendance mode'; Required='Optional'; Critical=$false }
    }

    # Teams application access policy validation (optional)
    if ($CheckTeamsPolicy -and $AppReg) {
        Write-Host "Checking Microsoft Teams application access policy..." -ForegroundColor Yellow
        $teamsModule = Get-Module -ListAvailable MicrosoftTeams | Sort-Object Version -Descending | Select-Object -First 1
        if (-not $teamsModule) {
            if ($InstallMissing) {
                try { Install-Module MicrosoftTeams -Scope CurrentUser -Force -AllowClobber } catch { Write-Host "   ❌ Failed to install MicrosoftTeams: $($_.Exception.Message)" -ForegroundColor Red }
            }
        }
        $teamsModule = Get-Module -ListAvailable MicrosoftTeams | Sort-Object Version -Descending | Select-Object -First 1
        if (-not $teamsModule) {
            $Results += @{ Name='Teams Module'; Status='❌'; Version='Missing'; Message='Install MicrosoftTeams to check policy'; Required='Latest'; Critical=$false }
        } else {
            $Results += @{ Name='Teams Module'; Status='✅'; Version=$teamsModule.Version.ToString(); Message='Installed'; Required='Latest'; Critical=$false }
            try {
                if (-not (Get-Module MicrosoftTeams)) { Import-Module MicrosoftTeams -ErrorAction Stop }
                # Only attempt connect if not already connected (heuristic: check a cmdlet that requires connection)
                $policyList = $null
                try { $policyList = Get-CsApplicationAccessPolicy -ErrorAction Stop } catch {
                    Write-Host '   Connecting to Microsoft Teams (interactive)...' -ForegroundColor Gray
                    Connect-MicrosoftTeams | Out-Null
                    $policyList = Get-CsApplicationAccessPolicy -ErrorAction Stop
                }
                $match = $policyList | Where-Object { $_.AppIds -contains $AppReg.clientId }
                if ($match) {
                    $Results += @{ Name='Teams App Policy'; Status='✅'; Version=$match.Identity; Message='AppId present'; Required='Policy'; Critical=$false }
                } else {
                    $Results += @{ Name='Teams App Policy'; Status='❌'; Version='Not Found'; Message='Create & Grant policy for appId'; Required='Policy'; Critical=$false }
                }
            } catch {
                $Results += @{ Name='Teams Policy Check'; Status='⚠️'; Version='Failed'; Message=$_.Exception.Message; Required='Optional'; Critical=$false }
            }
        }
    } elseif ($CheckTeamsPolicy) {
        $Results += @{ Name='Teams Policy Check'; Status='⚠️'; Version='Skipped'; Message='No appRegistration in config'; Required='Optional'; Critical=$false }
    }

    # Display results summary
    Write-Host "`n📋 Prerequisites Check Results:" -ForegroundColor Cyan
    Write-Host "=================================" -ForegroundColor Cyan

    foreach ($Result in $Results) {
        $StatusColor = switch ($Result.Status) {
            "✅" { "Green" }
            "⚠️" { "Yellow" }
            "❌" { "Red" }
        }

        $CriticalIndicator = if ($Result.Critical) { " [CRITICAL]" } else { "" }
        Write-Host "$($Result.Status) $($Result.Name)$CriticalIndicator" -ForegroundColor $StatusColor -NoNewline
        Write-Host ": $($Result.Version) - $($Result.Message)" -ForegroundColor White
    }

    # Analysis and recommendations
    Write-Host "`n📊 Analysis:" -ForegroundColor Cyan
    Write-Host "============" -ForegroundColor Cyan

    $CriticalIssues = $Results | Where-Object { $_.Critical -and $_.Status -eq "❌" }
    $Warnings = $Results | Where-Object { $_.Status -eq "⚠️" }
    $MissingModules = $Results | Where-Object { -not $_.Critical -and $_.Status -eq "❌" }

    if ($CriticalIssues.Count -eq 0 -and $Warnings.Count -eq 0 -and $MissingModules.Count -eq 0) {
        Write-Host "🎉 Perfect! All prerequisites are satisfied." -ForegroundColor Green
        Write-Host "   Ready to run the Meeting Room Analytics Tool!" -ForegroundColor Green
        return $true
    }
    elseif ($CriticalIssues.Count -eq 0 -and $Warnings.Count -eq 0) {
        Write-Host "✅ Core prerequisites satisfied." -ForegroundColor Green
        Write-Host "⚠️  Some PowerShell modules are missing but will be installed automatically." -ForegroundColor Yellow
        return $true
    }
    else {
        Write-Host "❌ Issues found that need attention:" -ForegroundColor Red

        if ($CriticalIssues.Count -gt 0) {
            Write-Host "`n🚨 Critical Issues (must fix before running):" -ForegroundColor Red
            foreach ($Issue in $CriticalIssues) {
                Write-Host "   • $($Issue.Name): $($Issue.Message)" -ForegroundColor Red
            }
        }

        if ($Warnings.Count -gt 0) {
            Write-Host "`n⚠️  Warnings (recommended to fix):" -ForegroundColor Yellow
            foreach ($Warning in $Warnings) {
                Write-Host "   • $($Warning.Name): $($Warning.Message)" -ForegroundColor Yellow
            }
        }

        Write-Host "`n💡 Next Steps:" -ForegroundColor Cyan
        if ($CriticalIssues | Where-Object { $_.Name -eq "PowerShell" }) {
            Write-Host "   1. Install PowerShell 7.2+: https://github.com/PowerShell/PowerShell/releases" -ForegroundColor White
        }
        if ($CriticalIssues | Where-Object { $_.Name -eq "Azure CLI" }) {
            Write-Host "   2. Install Azure CLI: https://docs.microsoft.com/en-us/cli/azure/install-azure-cli" -ForegroundColor White
        }
        if ($Warnings | Where-Object { $_.Name -eq "Azure Login" }) {
            Write-Host "   3. Authenticate with Azure: az login" -ForegroundColor White
        }
        if ($MissingModules.Count -gt 0) {
            Write-Host "   4. Run again with -InstallMissing to auto-install PowerShell modules" -ForegroundColor White
        }

        return $false
    }
}

# Main execution
$Success = Test-Prerequisites -InstallMissing:$InstallMissing -Detailed:$Detailed -CheckTeamsPolicy:$CheckTeamsPolicy -ConfigPath $ConfigPath

Write-Host "`n" -NoNewline
if ($Success) {
    Write-Host "🚀 You're ready to run: .\Get-MeetingRoomReport.ps1" -ForegroundColor Green
    exit 0
} else {
    Write-Host "🔧 Please address the issues above and run this script again." -ForegroundColor Yellow
    exit 1
}
