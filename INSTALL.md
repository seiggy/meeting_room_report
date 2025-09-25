# Installation and Setup Guide
# Meeting Room Analytics Tool - Prerequisites and Setup Instructions

> Last Updated: September 24, 2025
> Version: 1.0.0

## System Requirements

### Operating System
- **Windows 10/11** (Recommended)
- **Windows Server 2019/2022** 
- **macOS** (with PowerShell 7+)
- **Linux** (with PowerShell 7+)

### PowerShell Version
- **PowerShell 7.2 or later** (Required)
- **PowerShell 5.1** (Not supported - upgrade required)

### External Dependencies
- **Azure CLI 2.50.0 or later** (Required for authentication)
- **Microsoft Graph PowerShell SDK** (Installed automatically)

## Prerequisites Installation

### Step 1: Install PowerShell 7+

**Windows (using winget):**
```powershell
winget install Microsoft.PowerShell
```

**Windows (using MSI installer):**
1. Download from: https://github.com/PowerShell/PowerShell/releases
2. Install the `.msi` file for your architecture (x64 recommended)

**macOS (using Homebrew):**
```bash
brew install powershell/tap/powershell
```

**Linux (Ubuntu/Debian):**
```bash
# Update package index
sudo apt update

# Install dependencies
sudo apt install -y wget apt-transport-https software-properties-common

# Download and install PowerShell
wget -q https://packages.microsoft.com/config/ubuntu/20.04/packages-microsoft-prod.deb
sudo dpkg -i packages-microsoft-prod.deb
sudo apt update
sudo apt install -y powershell
```

### Step 2: Install Azure CLI

**Windows (using winget):**
```powershell
winget install Microsoft.AzureCLI
```

**Windows (using MSI installer):**
1. Download from: https://docs.microsoft.com/en-us/cli/azure/install-azure-cli-windows
2. Install the MSI package

**macOS (using Homebrew):**
```bash
brew install azure-cli
```

**Linux (Ubuntu/Debian):**
```bash
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
```

### Step 3: Verify Prerequisites

Run this verification script to check your environment:

```powershell
# Check PowerShell version
if ($PSVersionTable.PSVersion.Major -lt 7) {
    Write-Error "PowerShell 7.2+ is required. Current version: $($PSVersionTable.PSVersion)"
    exit 1
}
Write-Host "✅ PowerShell $($PSVersionTable.PSVersion) detected" -ForegroundColor Green

# Check Azure CLI
try {
    $AzVersion = az --version 2>$null | Select-Object -First 1
    if ($AzVersion) {
        Write-Host "✅ $AzVersion" -ForegroundColor Green
    } else {
        throw "Azure CLI not found"
    }
} catch {
    Write-Error "❌ Azure CLI is not installed or not in PATH"
    Write-Host "   Install from: https://docs.microsoft.com/en-us/cli/azure/install-azure-cli" -ForegroundColor Yellow
    exit 1
}

Write-Host "✅ Prerequisites check passed!" -ForegroundColor Green
```

## PowerShell Module Installation

### Automatic Installation (Recommended)

The tool will automatically install required PowerShell modules when first run. However, you can pre-install them:

```powershell
# Install required Microsoft Graph modules
Install-Module -Name Microsoft.Graph.Authentication, Microsoft.Graph.Calendar -Scope CurrentUser -Force -AllowClobber

# Verify installation
Get-Module -ListAvailable Microsoft.Graph.Authentication, Microsoft.Graph.Calendar
```

### Manual Installation (Alternative)

If automatic installation fails, install modules manually:

```powershell
# Option 1: Install for current user (no admin rights required)
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser -Force
Install-Module Microsoft.Graph.Calendar -Scope CurrentUser -Force

# Option 2: Install system-wide (requires admin rights)
Install-Module Microsoft.Graph.Authentication -Scope AllUsers -Force
Install-Module Microsoft.Graph.Calendar -Scope AllUsers -Force
```

### Required PowerShell Modules

| Module | Version | Purpose |
|--------|---------|---------|
| **Microsoft.Graph.Authentication** | Latest | Azure AD authentication and token management |
| **Microsoft.Graph.Calendar** | Latest | Calendar events and meeting data access |
| **Microsoft.Graph.Users** | Latest | User profile information (auto-dependency) |

## Azure Authentication Setup

### Step 1: Sign in to Azure CLI

```powershell
# Sign in with your organizational account
az login

# Verify sign-in
az account show
```

### Step 2: Set Default Subscription (if multiple)

```powershell
# List available subscriptions
az account list --output table

# Set default subscription
az account set --subscription "Your-Subscription-Name-or-ID"
```

### Step 3: Verify Graph API Access

```powershell
# Test access token acquisition
az account get-access-token --resource https://graph.microsoft.com
```

## Permissions and Access Requirements

### Required Azure AD Permissions

Your user account must have the following **delegated permissions**:

| Permission | Scope | Purpose |
|------------|-------|---------|
| **Calendars.Read** | `https://graph.microsoft.com/Calendars.Read` | Read calendar events from meeting rooms |
| **User.Read** | `https://graph.microsoft.com/User.Read` | Read user profile information |
| **OnlineMeetings.Read** | `https://graph.microsoft.com/OnlineMeetings.Read` | Access Teams meeting metadata |

### Meeting Room Access

Your account must have **reviewer or delegate access** to the meeting room calendars you want to analyze. Contact your Exchange administrator to grant:

```powershell
# Exchange PowerShell command (for admin reference)
Add-MailboxFolderPermission -Identity "room@company.com:\Calendar" -User "your-email@company.com" -AccessRights Reviewer
```

## Installation Verification Script

Save this as `Verify-Prerequisites.ps1` and run before using the tool:

```powershell
#!/usr/bin/env pwsh
#Requires -Version 7.2

param(
    [switch]$InstallMissing
)

function Test-Prerequisites {
    $Results = @()
    
    # Check PowerShell version
    if ($PSVersionTable.PSVersion.Major -ge 7 -and $PSVersionTable.PSVersion.Minor -ge 2) {
        $Results += @{ Name = "PowerShell"; Status = "✅"; Version = $PSVersionTable.PSVersion; Message = "Version OK" }
    } else {
        $Results += @{ Name = "PowerShell"; Status = "❌"; Version = $PSVersionTable.PSVersion; Message = "Upgrade to 7.2+ required" }
    }
    
    # Check Azure CLI
    try {
        $AzOutput = az --version 2>$null
        if ($AzOutput) {
            $AzVersion = ($AzOutput[0] -split ' ')[1]
            $Results += @{ Name = "Azure CLI"; Status = "✅"; Version = $AzVersion; Message = "Available" }
        } else {
            $Results += @{ Name = "Azure CLI"; Status = "❌"; Version = "Not Found"; Message = "Installation required" }
        }
    } catch {
        $Results += @{ Name = "Azure CLI"; Status = "❌"; Version = "Not Found"; Message = "Installation required" }
    }
    
    # Check Azure CLI authentication
    try {
        $Account = az account show --query "user.name" --output tsv 2>$null
        if ($Account) {
            $Results += @{ Name = "Azure Login"; Status = "✅"; Version = $Account; Message = "Authenticated" }
        } else {
            $Results += @{ Name = "Azure Login"; Status = "⚠️"; Version = "Not Authenticated"; Message = "Run 'az login'" }
        }
    } catch {
        $Results += @{ Name = "Azure Login"; Status = "⚠️"; Version = "Not Authenticated"; Message = "Run 'az login'" }
    }
    
    # Check Microsoft Graph modules
    $RequiredModules = @("Microsoft.Graph.Authentication", "Microsoft.Graph.Calendar")
    foreach ($ModuleName in $RequiredModules) {
        $Module = Get-Module -ListAvailable $ModuleName | Sort-Object Version -Descending | Select-Object -First 1
        if ($Module) {
            $Results += @{ Name = $ModuleName; Status = "✅"; Version = $Module.Version; Message = "Installed" }
        } else {
            $Results += @{ Name = $ModuleName; Status = "❌"; Version = "Not Found"; Message = "Installation required" }
            
            if ($InstallMissing) {
                Write-Host "Installing $ModuleName..." -ForegroundColor Yellow
                Install-Module $ModuleName -Scope CurrentUser -Force -AllowClobber
                $Results[-1].Status = "✅"
                $Results[-1].Message = "Installed automatically"
            }
        }
    }
    
    # Display results
    Write-Host "`n📋 Prerequisites Check Results:" -ForegroundColor Cyan
    Write-Host "=================================" -ForegroundColor Cyan
    
    foreach ($Result in $Results) {
        $StatusColor = switch ($Result.Status) {
            "✅" { "Green" }
            "⚠️" { "Yellow" }
            "❌" { "Red" }
        }
        Write-Host "$($Result.Status) $($Result.Name): $($Result.Version) - $($Result.Message)" -ForegroundColor $StatusColor
    }
    
    $FailedChecks = $Results | Where-Object { $_.Status -eq "❌" }
    if ($FailedChecks.Count -eq 0) {
        Write-Host "`n🎉 All prerequisites satisfied! Ready to run Meeting Room Analytics Tool." -ForegroundColor Green
        return $true
    } else {
        Write-Host "`n⚠️ $($FailedChecks.Count) prerequisite(s) need attention before running the tool." -ForegroundColor Red
        return $false
    }
}

# Run the check
Test-Prerequisites
```

## Quick Start

Once prerequisites are installed:

1. **Download/Clone the tool:**
   ```powershell
   git clone <repository-url>
   cd meeting_room_report
   ```

2. **Run prerequisite check:**
   ```powershell
   .\Verify-Prerequisites.ps1 -InstallMissing
   ```

3. **Configure meeting rooms:**
   ```powershell
   # Edit config.json with your meeting room Object IDs
   notepad config.json
   ```

4. **Run the tool:**
   ```powershell
   .\Get-MeetingRoomReport.ps1
   ```

## Troubleshooting

### Common Issues

**"PowerShell 7.2+ required"**
- Solution: Install PowerShell 7+ from Microsoft's GitHub releases

**"Azure CLI not found"**
- Solution: Install Azure CLI and ensure it's in your system PATH

**"Please run 'az login'"**
- Solution: Authenticate with `az login` using your organizational account

**"Insufficient privileges"**
- Solution: Contact your Exchange admin to grant calendar access permissions

**"Module not found"**
- Solution: Run `Install-Module <ModuleName> -Scope CurrentUser -Force`

### Support

For issues and questions:
1. Check this documentation first
2. Verify prerequisites with the verification script
3. Check Azure AD permissions and meeting room access
4. Review error messages in verbose mode: `.\Get-MeetingRoomReport.ps1 -Verbose`

## Security Considerations

- **Authentication:** Uses your existing Azure CLI credentials (no additional secrets)
- **Permissions:** Requires only read access to calendar data
- **Data Storage:** All data remains local (no cloud storage of meeting data)
- **Network:** HTTPS connections to Microsoft Graph API only
