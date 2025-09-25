# Authentication.psm1
# Meeting Room Analytics Authentication Management Module
# Implements Azure CLI authentication and Microsoft Graph API connection

#Requires -Version 7.2
#Requires -Modules Microsoft.Graph.Authentication

# Import required modules
using namespace System.Collections.Generic
using namespace System.Management.Automation

# Define custom classes for authentication management
class AzureCliStatus {
    [bool]$IsAvailable
    [string]$Version
    [string]$ErrorMessage
    [string]$Suggestion

    AzureCliStatus() {
        $this.IsAvailable = $false
        $this.Version = ""
        $this.ErrorMessage = ""
        $this.Suggestion = ""
    }
}

class AuthenticationStatus {
    [bool]$IsAuthenticated
    [string]$UserPrincipal
    [string]$TenantId
    [string]$SubscriptionId
    [string]$ErrorMessage
    [string]$Suggestion

    AuthenticationStatus() {
        $this.IsAuthenticated = $false
        $this.UserPrincipal = ""
        $this.TenantId = ""
        $this.SubscriptionId = ""
        $this.ErrorMessage = ""
        $this.Suggestion = ""
    }
}

class TokenAcquisitionResult {
    [bool]$IsSuccess
    [string]$AccessToken
    [string]$TokenType
    [string]$ExpiresOn
    [string]$TenantId
    [string]$SubscriptionId
    [string]$ErrorMessage
    [int]$RetryAttempts

    TokenAcquisitionResult() {
        $this.IsSuccess = $false
        $this.AccessToken = ""
        $this.TokenType = ""
        $this.ExpiresOn = ""
        $this.TenantId = ""
        $this.SubscriptionId = ""
        $this.ErrorMessage = ""
        $this.RetryAttempts = 0
    }
}

class GraphConnectionResult {
    [bool]$IsConnected
    [string]$AuthType
    [string]$Account
    [string]$TenantId
    [List[string]]$Scopes
    [List[string]]$MissingScopes
    [string]$ErrorMessage
    [bool]$ConnectivityTest
    [string]$ConnectivityError
    [string]$TestUser

    GraphConnectionResult() {
        $this.IsConnected = $false
        $this.AuthType = ""
        $this.Account = ""
        $this.TenantId = ""
        $this.Scopes = [List[string]]::new()
        $this.MissingScopes = [List[string]]::new()
        $this.ErrorMessage = ""
        $this.ConnectivityTest = $false
        $this.ConnectivityError = ""
        $this.TestUser = ""
    }
}

class AuthenticationWorkflowResult {
    [bool]$IsSuccess
    [bool]$IsConnected
    [string]$AuthenticationMethod
    [string]$Account
    [string]$TenantId
    [List[string]]$Scopes
    [string]$ErrorMessage
    [string]$Suggestion

    AuthenticationWorkflowResult() {
        $this.IsSuccess = $false
        $this.IsConnected = $false
        $this.AuthenticationMethod = ""
        $this.Account = ""
        $this.TenantId = ""
        $this.Scopes = [List[string]]::new()
        $this.ErrorMessage = ""
        $this.Suggestion = ""
    }
}

class DisconnectionResult {
    [bool]$IsDisconnected
    [string]$Message

    DisconnectionResult() {
        $this.IsDisconnected = $false
        $this.Message = ""
    }
}

<#
.SYNOPSIS
    Tests if Azure CLI is available on the system.

.DESCRIPTION
    Checks if Azure CLI is installed and accessible, returning version information
    and helpful suggestions if not available.

.EXAMPLE
    $Status = Test-AzureCliAvailable
    if ($Status.IsAvailable) {
        Write-Host "Azure CLI is available: $($Status.Version)"
    }
#>
function Test-AzureCliAvailable {
    [CmdletBinding()]
    param()
    $Result = [AzureCliStatus]::new()
    try {
        Write-Verbose "Checking Azure CLI availability..."
        $output = & az --version 2>&1
        if ($LASTEXITCODE -eq 0 -and $output) {
            $Result.IsAvailable = $true
            $Result.Version = ($output -split "`n" | Select-Object -First 1).Trim()
            Write-Verbose "Azure CLI detected: $($Result.Version)"
        }
        else {
            $Result.IsAvailable = $false
            $Result.ErrorMessage = ($output | Select-Object -First 1)
            $Result.Suggestion = "Install Azure CLI from https://learn.microsoft.com/cli/azure/install-azure-cli"
        }
    }
    catch {
        $Result.IsAvailable = $false
        $Result.ErrorMessage = $_.Exception.Message
        $Result.Suggestion = "Install Azure CLI from https://learn.microsoft.com/cli/azure/install-azure-cli"
        Write-Verbose "Azure CLI not found: $($_.Exception.Message)"
    }
    return $Result
}

<#
.SYNOPSIS
    Tests if the user is authenticated with Azure CLI.

.DESCRIPTION
    Checks the current Azure CLI authentication status and returns user information
    if authenticated.

.EXAMPLE
    $AuthStatus = Test-AzureCliAuthenticated
    if ($AuthStatus.IsAuthenticated) {
        Write-Host "Authenticated as: $($AuthStatus.UserPrincipal)"
    }
#>
function Test-AzureCliAuthenticated {
    [CmdletBinding()]
    param()
    $Result = [AuthenticationStatus]::new()
    try {
        Write-Verbose "Checking Azure CLI authentication status..."
        $json = & az account show --output json 2>$null
        if ($LASTEXITCODE -eq 0 -and $json) {
            $AccountInfo = $json | ConvertFrom-Json
            $Result.IsAuthenticated = $true
            $Result.UserPrincipal = $AccountInfo.user.name
            $Result.TenantId = $AccountInfo.tenantId
            $Result.SubscriptionId = $AccountInfo.id
            Write-Verbose "Authenticated as: $($Result.UserPrincipal)"
        }
        else {
            $Result.IsAuthenticated = $false
            $Result.ErrorMessage = "Not logged in to Azure CLI"
            $Result.Suggestion = "Run 'az login' to authenticate with Azure CLI"
        }
    }
    catch {
        $Result.IsAuthenticated = $false
        $Result.ErrorMessage = $_.Exception.Message
        $Result.Suggestion = "Run 'az login' to authenticate with Azure CLI"
        Write-Verbose "Azure CLI authentication check failed: $($_.Exception.Message)"
    }
    return $Result
}

<#
.SYNOPSIS
    Acquires an access token from Azure CLI for Microsoft Graph.

.DESCRIPTION
    Uses Azure CLI to obtain an access token for Microsoft Graph API,
    with retry logic for transient failures.

.PARAMETER MaxRetries
    Maximum number of retry attempts for transient failures. Default is 3.

.EXAMPLE
    $TokenResult = Get-AzureCliAccessToken
    if ($TokenResult.IsSuccess) {
        Write-Host "Token acquired successfully"
    }
#>
function Get-AzureCliAccessToken {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [int]$MaxRetries = 3
    )

    $Result = [TokenAcquisitionResult]::new()

    for ($RetryCount = 0; $RetryCount -le $MaxRetries; $RetryCount++) {
        try {
            Write-Verbose "Acquiring access token from Azure CLI (attempt $($RetryCount + 1))..."
            $tokenJson = & az account get-access-token --resource https://graph.microsoft.com --output json 2>&1
            if ($LASTEXITCODE -eq 0 -and $tokenJson) {
                try {
                    $TokenInfo = $tokenJson | ConvertFrom-Json

                    # Validate token format (basic JWT validation)
                    if ($TokenInfo.accessToken -match '^[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]*$') {
                        $Result.IsSuccess = $true
                        $Result.AccessToken = $TokenInfo.accessToken
                        $Result.TokenType = $TokenInfo.tokenType

                        # Convert Azure CLI date format to ISO 8601 format expected by tests
                        if ($TokenInfo.expiresOn) {
                            try {
                                $DateTime = [DateTime]::Parse($TokenInfo.expiresOn)
                                $Result.ExpiresOn = $DateTime.ToString("yyyy-MM-ddTHH:mm:ss.fffZ")
                            }
                            catch {
                                $Result.ExpiresOn = $TokenInfo.expiresOn  # Use original if conversion fails
                            }
                        }

                        $Result.TenantId = $TokenInfo.tenant
                        $Result.SubscriptionId = $TokenInfo.subscription
                        $Result.RetryAttempts = $RetryCount + 1
                        Write-Verbose "Access token acquired successfully"
                        return $Result
                    }
                    else {
                        $Result.IsSuccess = $false
                        $Result.ErrorMessage = "Invalid token format received from Azure CLI"
                        Write-Verbose "Invalid token format detected"
                        return $Result
                    }
                }
                catch {
                    $Result.IsSuccess = $false
                    $Result.ErrorMessage = "Failed to parse Azure CLI response: $($_.Exception.Message)"
                    Write-Verbose "JSON parsing failed: $($_.Exception.Message)"
                    return $Result
                }
            }
            else {
                $Result.IsSuccess = $false
                $Result.ErrorMessage = ($tokenJson | Select-Object -First 1)

                # Check if this is a transient error that should be retried
                if ($Result.ErrorMessage -match "network|timeout|temporary" -and $RetryCount -lt ($MaxRetries - 1)) {
                    $SleepTime = $RetryCount + 1  # Simple backoff
                    Write-Verbose "Transient error detected, retrying in $SleepTime seconds..."
                    Start-Sleep -Seconds $SleepTime
                }
                else {
                    $Result.RetryAttempts = $RetryCount + 1
                    return $Result
                }
            }
        }
        catch {
            $Result.IsSuccess = $false
            $Result.ErrorMessage = $_.Exception.Message

            # Check if this is a transient error that should be retried
            if ($_.Exception.Message -match "network|timeout|temporary" -and $RetryCount -lt ($MaxRetries - 1)) {
                $SleepTime = $RetryCount + 1  # Simple backoff: 1, 2, 3 seconds
                Write-Verbose "Transient exception detected, retrying in $SleepTime seconds..."
                Start-Sleep -Seconds $SleepTime
            }
            else {
                $Result.RetryAttempts = $RetryCount + 1
                return $Result
            }
        }
    }

    $Result.RetryAttempts = $MaxRetries
    return $Result
}

<#
.SYNOPSIS
    Connects to Microsoft Graph using an access token.

.DESCRIPTION
    Establishes a connection to Microsoft Graph API using the provided access token
    and validates that required scopes are available.

.PARAMETER AccessToken
    The access token to use for authentication.

.PARAMETER RequiredScopes
    Array of required scopes that must be present for successful connection.

.EXAMPLE
    $Connection = Connect-MicrosoftGraph -AccessToken $Token -RequiredScopes @("https://graph.microsoft.com/Calendars.Read")
#>
function Connect-MicrosoftGraph {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$AccessToken,

        [Parameter(Mandatory = $false)]
        [string[]]$RequiredScopes = @()
    )

    $Result = [GraphConnectionResult]::new()

    try {
        Write-Verbose "Connecting to Microsoft Graph with access token..."

        # Convert string token to SecureString for Connect-MgGraph
        $SecureToken = ConvertTo-SecureString -String $AccessToken -AsPlainText -Force

        Connect-MgGraph -AccessToken $SecureToken -NoWelcome

        # Verify connection
        $Context = Get-MgContext
        if ($Context) {
            $Result.IsConnected = $true
            $Result.AuthType = $Context.AuthType
            $Result.Account = $Context.Account
            $Result.TenantId = $Context.TenantId
            if ($Context.Scopes) {
                foreach ($scope in $Context.Scopes) {
                    $Result.Scopes.Add($scope)
                }
            }

            Write-Verbose "Connected to Microsoft Graph as: $($Result.Account)"

            # Validate required scopes
            if ($RequiredScopes.Count -gt 0) {
                foreach ($RequiredScope in $RequiredScopes) {
                    if ($Context.Scopes -notcontains $RequiredScope) {
                        $Result.MissingScopes.Add($RequiredScope)
                    }
                }
                if ($Result.MissingScopes.Count -gt 0) {
                    $Result.IsConnected = $false
                    $Result.ErrorMessage = "Connection established but insufficient scopes. Missing: $($Result.MissingScopes -join ', ')"
                    Write-Verbose "Missing required scopes: $($Result.MissingScopes -join ', ')"

                    # Disconnect due to insufficient scopes
                    Disconnect-MgGraph | Out-Null
                }
            }
        }
        else {
            $Result.IsConnected = $false
            $Result.ErrorMessage = "Failed to establish Microsoft Graph connection context"
        }
    }
    catch {
        $Result.IsConnected = $false
        $Result.ErrorMessage = $_.Exception.Message
        Write-Verbose "Microsoft Graph connection failed: $($_.Exception.Message)"
    }

    return $Result
}

<#
.SYNOPSIS
    Tests the Microsoft Graph connection status.

.DESCRIPTION
    Verifies if there is an active Microsoft Graph connection and optionally
    performs a basic connectivity test.

.PARAMETER TestConnectivity
    If specified, performs a basic API call to test connectivity.

.EXAMPLE
    $Status = Test-GraphConnection -TestConnectivity
#>
function Test-GraphConnection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [switch]$TestConnectivity
    )

    $Result = [GraphConnectionResult]::new()

    try {
        $Context = Get-MgContext
        if ($Context) {
            $Result.IsConnected = $true
            $Result.AuthType = $Context.AuthType
            $Result.Account = $Context.Account
            $Result.TenantId = $Context.TenantId
            if ($Context.Scopes) {
                foreach ($scope in $Context.Scopes) {
                    $Result.Scopes.Add($scope)
                }
            }

            Write-Verbose "Microsoft Graph connection verified: $($Result.Account)"

            # Perform connectivity test if requested
            if ($TestConnectivity) {
                try {
                    $User = Get-MgUser -UserId "me" -Property DisplayName, Id
                    $Result.ConnectivityTest = $true
                    $Result.TestUser = $User.DisplayName
                    Write-Verbose "Connectivity test successful: $($Result.TestUser)"
                }
                catch {
                    $Result.ConnectivityTest = $false
                    $Result.ConnectivityError = $_.Exception.Message
                    Write-Verbose "Connectivity test failed: $($_.Exception.Message)"
                }
            }
        }
        else {
            $Result.IsConnected = $false
            $Result.ErrorMessage = "Not connected to Microsoft Graph"
        }
    }
    catch {
        $Result.IsConnected = $false
        $Result.ErrorMessage = $_.Exception.Message
        Write-Verbose "Graph connection test failed: $($_.Exception.Message)"
    }

    return $Result
}

<#
.SYNOPSIS
    Initializes complete authentication workflow for Microsoft Graph.

.DESCRIPTION
    Performs the complete authentication workflow including Azure CLI validation,
    token acquisition, and Microsoft Graph connection with scope validation.

.PARAMETER RequiredScopes
    Array of required Microsoft Graph scopes.

.EXAMPLE
    $Auth = Initialize-GraphAuthentication -RequiredScopes @("https://graph.microsoft.com/Calendars.Read", "https://graph.microsoft.com/User.Read")
#>
function Initialize-GraphAuthentication {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$RequiredScopes,
        [Parameter(Mandatory = $false)]
        [switch]$EnableInteractiveFallback
    )

    $Result = [AuthenticationWorkflowResult]::new()

    try {
        Write-Verbose "Starting authentication workflow..."

        # Step 1: Check Azure CLI availability
        $CliStatus = Test-AzureCliAvailable
        $UseCli = $CliStatus.IsAvailable

        if ($UseCli) {
            # Step 2: Check authentication status
            $AuthStatus = Test-AzureCliAuthenticated
            if (-not $AuthStatus.IsAuthenticated) {
                if ($EnableInteractiveFallback) {
                    Write-Verbose "Azure CLI not authenticated. Falling back to interactive Graph authentication..."
                    $UseCli = $false
                }
                else {
                    $Result.IsSuccess = $false
                    $Result.ErrorMessage = "User is not authenticated with Azure CLI: $($AuthStatus.ErrorMessage)"
                    $Result.Suggestion = $AuthStatus.Suggestion
                    return $Result
                }
            }
        }

        if ($UseCli) {
            # Step 3: Acquire access token
            $TokenResult = Get-AzureCliAccessToken
            if (-not $TokenResult.IsSuccess) {
                if ($EnableInteractiveFallback) {
                    Write-Verbose "Token acquisition via CLI failed. Falling back to interactive Graph authentication..."
                    $UseCli = $false
                }
                else {
                    $Result.IsSuccess = $false
                    $Result.ErrorMessage = "Failed to acquire access token: $($TokenResult.ErrorMessage)"
                    $Result.Suggestion = "Ensure you have the required permissions and try running 'az login' again"
                    return $Result
                }
            }
        }

        $ConnectionResult = $null
        if ($UseCli) {
            $ConnectionResult = Connect-MicrosoftGraph -AccessToken $TokenResult.AccessToken -RequiredScopes $RequiredScopes
        }
        else {
            if (-not $EnableInteractiveFallback) {
                $Result.IsSuccess = $false
                $Result.ErrorMessage = "Azure CLI is not available: $($CliStatus.ErrorMessage)"
                $Result.Suggestion = $CliStatus.Suggestion
                return $Result
            }
            Write-Verbose "Attempting interactive Connect-MgGraph with scopes: $($RequiredScopes -join ', ')"
            try {
                Connect-MgGraph -Scopes $RequiredScopes -NoWelcome -ErrorAction Stop | Out-Null
                $ConnectionResult = Test-GraphConnection
            }
            catch {
                $Result.IsSuccess = $false
                $Result.ErrorMessage = "Interactive Graph authentication failed: $($_.Exception.Message)"
                return $Result
            }
        }

        # Fallback if CLI token missing scopes
        if ($UseCli -and $EnableInteractiveFallback -and $ConnectionResult -and $ConnectionResult.MissingScopes.Count -gt 0) {
            Write-Verbose "CLI token missing required scopes ($($ConnectionResult.MissingScopes -join ', ')). Retrying with interactive authentication..."
            try { Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null } catch {}
            try {
                Connect-MgGraph -Scopes $RequiredScopes -NoWelcome -ErrorAction Stop | Out-Null
                $ConnectionResult = Test-GraphConnection
                $UseCli = $false
            }
            catch {
                $Result.IsSuccess = $false
                $Result.ErrorMessage = "Interactive fallback failed after CLI scope deficiency: $($_.Exception.Message)"
                return $Result
            }
        }

        if (-not $ConnectionResult -or -not $ConnectionResult.IsConnected) {
            $Result.IsSuccess = $false
            $Result.ErrorMessage = "Failed to connect to Microsoft Graph: $($ConnectionResult.ErrorMessage)"
            $Result.Suggestion = "Ensure you have the required Graph API permissions: $($RequiredScopes -join ', ')"
            return $Result
        }
        elseif ($ConnectionResult.MissingScopes.Count -gt 0) {
            $Result.IsSuccess = $false
            $Result.ErrorMessage = "Connection established but insufficient scopes. Missing: $($ConnectionResult.MissingScopes -join ', ')"
            $Result.Suggestion = "Grant the missing delegated permissions and consent, then retry."
            return $Result
        }

        # Success!
        $Result.IsSuccess = $true
        $Result.IsConnected = $true
    $Result.AuthenticationMethod = if ($UseCli) { "AzureCLI" } else { "Interactive" }
        $Result.Account = $ConnectionResult.Account
        $Result.TenantId = $ConnectionResult.TenantId
        foreach ($scope in $ConnectionResult.Scopes) {
            $Result.Scopes.Add($scope)
        }

        Write-Verbose "Authentication workflow completed successfully"
    }
    catch {
        $Result.IsSuccess = $false
        $Result.ErrorMessage = "Authentication workflow failed: $($_.Exception.Message)"
        Write-Verbose "Authentication workflow exception: $($_.Exception.Message)"
    }

    return $Result
}

<#
.SYNOPSIS
    Disconnects from Microsoft Graph.

.DESCRIPTION
    Cleanly disconnects the current Microsoft Graph session.

.EXAMPLE
    $Disconnect = Disconnect-MicrosoftGraph
#>
function Disconnect-MicrosoftGraph {
    [CmdletBinding()]
    param()

    $Result = [DisconnectionResult]::new()

    try {
        $Context = Get-MgContext
        if ($Context) {
            Disconnect-MgGraph
            $Result.IsDisconnected = $true
            $Result.Message = "Successfully disconnected from Microsoft Graph"
            Write-Verbose "Disconnected from Microsoft Graph"
        }
        else {
            $Result.IsDisconnected = $true
            $Result.Message = "Not connected to Microsoft Graph"
            Write-Verbose "No active connection to disconnect"
        }
    }
    catch {
        $Result.IsDisconnected = $false
        $Result.Message = "Failed to disconnect: $($_.Exception.Message)"
        Write-Verbose "Disconnection failed: $($_.Exception.Message)"
    }

    return $Result
}

# Export public functions
Export-ModuleMember -Function @(
    'Test-AzureCliAvailable',
    'Test-AzureCliAuthenticated',
    'Get-AzureCliAccessToken',
    'Connect-MicrosoftGraph',
    'Test-GraphConnection',
    'Initialize-GraphAuthentication',
    'Disconnect-MicrosoftGraph'
)
