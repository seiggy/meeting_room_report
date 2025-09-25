# Authentication Module Tests
# Following TDD approach - comprehensive tests for Azure CLI and Microsoft Graph authentication

BeforeAll {
    # Import the module under test (will be created)
    $ModulePath = Join-Path $PSScriptRoot ".." "src" "modules" "Authentication.psm1"

    # Mock Azure CLI and Microsoft Graph commands for testing
    $script:MockAzCliAvailable = $true
    $script:MockAzCliLoggedIn = $true
    $script:MockValidToken = "eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiIsImtpZCI6IjJaUXBKM1VwYmpBWVhZR2FYRUpsOGxWMFRPSSJ9.eyJhdWQiOiJodHRwczovL2dyYXBoLm1pY3Jvc29mdC5jb20iLCJpc3MiOiJodHRwczovL3N0cy53aW5kb3dzLm5ldC82M2RlOWZjNy1hMzgxLTQ4NTQtOTE2NC00Nzk3NTU5YWY3ODAvIiwiaWF0IjoxNzI3MTYyNDAwLCJuYmYiOjE3MjcxNjI0MDAsImV4cCI6MTcyNzE2NjMwMCwiYWlvIjoiQVNRQTIvOF5BQUFBREF5SUtHTkF5T0p1U09QRkZ0VGNMa1Z0Y05ucVdpNWNOWEw2VklGQVFXTT0iLCJhcHBfZGlzcGxheW5hbWUiOiJHcmFwaCBleHBsb3JlciIsImFwcGlkIjoiZGU4YmM4YjUtZDlmOS00OGIxLWE4YWQtYjc0OGRhNzI1MDY0IiwiYXBwaWRhY3IiOiIwIiwiZmFtaWx5X25hbWUiOiJEb2UiLCJnaXZlbl9uYW1lIjoiSm9obiIsImlkdHlwIjoidXNlciIsImlwYWRkciI6IjUyLjE0Ni4xMzUuMTExIiwibmFtZSI6IkpvaG4gRG9lIiwib2lkIjoiMTIzNDU2NzgtMTIzNC0xMjM0LTEyMzQtMTIzNDU2Nzg5YWJjIiwicGxhdGYiOiIzIiwicHVpZCI6IjEwMDMyMDAwOTY5Mjg3QTEiLCJyaCI6IjAuQVFBQXY1LWVZNEdqVkVpUlpFZVhWWnIzZ0F3QUFBQUFBQUFBd0FBQUFBQUFBQUFkQUpnLiIsInNjcCI6IkNhbGVuZGFycy5SZWFkIFVzZXIuUmVhZCIsInN1YiI6IjlmVWNnV3dPZXUzSTdKTXg1ckxOZTNBRTl5c05jSVdaMWR5V3hBNnZFT2siLCJ0ZW5hbnRfcmVnaW9uX3Njb3BlIjoiTkEiLCJ0aWQiOiI2M2RlOWZjNy1hMzgxLTQ4NTQtOTE2NC00Nzk3NTU5YWY3ODAiLCJ1bmlxdWVfbmFtZSI6ImpvaG4uZG9lQGNvbnRvc28uY29tIiwidXBuIjoiam9obi5kb2VAY29udG9zby5jb20iLCJ1dGkiOiJZUFkzX3JRdmlrcVE4dFlhTWF5QUFBIWIDJ2VyIjoiMS4wIn0.example_signature"
    $script:MockExpiredToken = "expired.token.here"
    $script:MockInvalidToken = "invalid.token.format"

    # Mock data for testing
    $script:MockAzCliOutput = @{
        accessToken = $script:MockValidToken
        expiresOn = "2025-09-24T15:00:00.000Z"
        subscription = "12345678-1234-1234-1234-123456789abc"
        tenant = "63de9fc7-a381-4854-9164-479755959f780"
        tokenType = "Bearer"
    } | ConvertTo-Json

    # Required scopes for testing
    $script:RequiredScopes = @("https://graph.microsoft.com/Calendars.Read", "https://graph.microsoft.com/User.Read")
}

Describe "Authentication Module" {
    Context "Module Loading" {
        It "Should load the Authentication module without errors" {
            { Import-Module $ModulePath -Force } | Should -Not -Throw
        }

        It "Should export required functions" {
            Import-Module $ModulePath -Force
            $ExportedFunctions = Get-Command -Module (Get-Module Authentication) -CommandType Function
            $ExportedFunctions.Name | Should -Contain "Test-AzureCliAvailable"
            $ExportedFunctions.Name | Should -Contain "Test-AzureCliAuthenticated"
            $ExportedFunctions.Name | Should -Contain "Get-AzureCliAccessToken"
            $ExportedFunctions.Name | Should -Contain "Connect-MicrosoftGraph"
            $ExportedFunctions.Name | Should -Contain "Test-GraphConnection"
            $ExportedFunctions.Name | Should -Contain "Disconnect-MicrosoftGraph"
        }
    }

    Context "Azure CLI Detection" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should detect when Azure CLI is available" {
            Mock Invoke-Command { return @{ ExitCode = 0; Output = "azure-cli 2.63.0" } } -ModuleName Authentication

            $Result = Test-AzureCliAvailable
            $Result.IsAvailable | Should -Be $true
            $Result.Version | Should -BeLike "*2.63.0*"
        }

        It "Should detect when Azure CLI is not available" {
            Mock Invoke-Command { throw "Command 'az' not found" } -ModuleName Authentication

            $Result = Test-AzureCliAvailable
            $Result.IsAvailable | Should -Be $false
            $Result.ErrorMessage | Should -Match "not found"
        }

        It "Should provide helpful error message when Azure CLI is missing" {
            Mock Invoke-Command { throw "Command 'az' not found" } -ModuleName Authentication

            $Result = Test-AzureCliAvailable
            $Result.Suggestion | Should -Match "Install Azure CLI"
        }
    }

    Context "Azure CLI Authentication Status" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should detect when user is logged in to Azure CLI" {
            Mock Invoke-Command {
                return @{
                    ExitCode = 0
                    Output = '{"id": "12345678-1234-1234-1234-123456789abc", "name": "Test Subscription", "tenantId": "63de9fc7-a381-4854-9164-479755959f780", "user": {"name": "john.doe@contoso.com", "type": "user"}}'
                }
            } -ModuleName Authentication

            $Result = Test-AzureCliAuthenticated
            $Result.IsAuthenticated | Should -Be $true
            $Result.UserPrincipal | Should -Be "john.doe@contoso.com"
            $Result.TenantId | Should -Be "63de9fc7-a381-4854-9164-479755959f780"
        }

        It "Should detect when user is not logged in to Azure CLI" {
            Mock Invoke-Command {
                return @{
                    ExitCode = 1
                    Output = "Please run 'az login' to setup account."
                }
            } -ModuleName Authentication

            $Result = Test-AzureCliAuthenticated
            $Result.IsAuthenticated | Should -Be $false
            $Result.ErrorMessage | Should -Match "Please run 'az login'"
        }

        It "Should provide helpful suggestion when not authenticated" {
            Mock Invoke-Command {
                return @{
                    ExitCode = 1
                    Output = "Please run 'az login' to setup account."
                }
            } -ModuleName Authentication

            $Result = Test-AzureCliAuthenticated
            $Result.Suggestion | Should -Match "Run 'az login'"
        }
    }

    Context "Access Token Acquisition" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should successfully acquire access token from Azure CLI" {
            Mock Invoke-Command {
                return @{
                    ExitCode = 0
                    Output = $script:MockAzCliOutput
                }
            } -ModuleName Authentication

            $Result = Get-AzureCliAccessToken
            $Result.IsSuccess | Should -Be $true
            $Result.AccessToken | Should -Be $script:MockValidToken
            $Result.TokenType | Should -Be "Bearer"
            $Result.ExpiresOn | Should -Be "2025-09-24T15:00:00.000Z"
        }

        It "Should handle Azure CLI token acquisition failures" {
            Mock Invoke-Command {
                return @{
                    ExitCode = 1
                    Output = "ERROR: Please run 'az login' to setup account."
                }
            } -ModuleName Authentication

            $Result = Get-AzureCliAccessToken
            $Result.IsSuccess | Should -Be $false
            $Result.ErrorMessage | Should -Match "Please run 'az login'"
        }

        It "Should validate token format" {
            Mock Invoke-Command {
                return @{
                    ExitCode = 0
                    Output = '{"accessToken": "invalid-token-format", "tokenType": "Bearer"}'
                }
            } -ModuleName Authentication

            $Result = Get-AzureCliAccessToken
            $Result.IsSuccess | Should -Be $false
            $Result.ErrorMessage | Should -Match "Invalid token format"
        }

        It "Should handle JSON parsing errors gracefully" {
            Mock Invoke-Command {
                return @{
                    ExitCode = 0
                    Output = "invalid json output"
                }
            } -ModuleName Authentication

            $Result = Get-AzureCliAccessToken
            $Result.IsSuccess | Should -Be $false
            $Result.ErrorMessage | Should -Match "Failed to parse"
        }
    }

    Context "Microsoft Graph Connection" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should successfully connect to Microsoft Graph with valid token" {
            Mock Connect-MgGraph { return $null } -ModuleName Authentication
            Mock Get-MgContext {
                return @{
                    Scopes = @("https://graph.microsoft.com/Calendars.Read", "https://graph.microsoft.com/User.Read")
                    AuthType = "UserProvidedAccessToken"
                    Account = "john.doe@contoso.com"
                    TenantId = "63de9fc7-a381-4854-9164-479755959f780"
                }
            } -ModuleName Authentication

            $Result = Connect-MicrosoftGraph -AccessToken $script:MockValidToken
            $Result.IsConnected | Should -Be $true
            $Result.AuthType | Should -Be "UserProvidedAccessToken"
            $Result.Account | Should -Be "john.doe@contoso.com"
        }

        It "Should handle Microsoft Graph connection failures" {
            Mock Connect-MgGraph { throw "IDX14102: Unable to decode the header" } -ModuleName Authentication

            $Result = Connect-MicrosoftGraph -AccessToken $script:MockInvalidToken
            $Result.IsConnected | Should -Be $false
            $Result.ErrorMessage | Should -Match "Unable to decode"
        }

        It "Should validate required scopes are present" {
            Mock Connect-MgGraph { return $null } -ModuleName Authentication
            Mock Get-MgContext {
                return @{
                    Scopes = @("https://graph.microsoft.com/User.Read")  # Missing Calendars.Read
                    AuthType = "UserProvidedAccessToken"
                }
            } -ModuleName Authentication

            $Result = Connect-MicrosoftGraph -AccessToken $script:MockValidToken -RequiredScopes $script:RequiredScopes
            $Result.IsConnected | Should -Be $false
            $Result.ErrorMessage | Should -Match "insufficient.*scope"
            $Result.MissingScopes | Should -Contain "https://graph.microsoft.com/Calendars.Read"
        }

        It "Should succeed when all required scopes are present" {
            Mock Connect-MgGraph { return $null } -ModuleName Authentication
            Mock Get-MgContext {
                return @{
                    Scopes = @("https://graph.microsoft.com/Calendars.Read", "https://graph.microsoft.com/User.Read", "https://graph.microsoft.com/OnlineMeetings.Read")
                    AuthType = "UserProvidedAccessToken"
                }
            } -ModuleName Authentication

            $Result = Connect-MicrosoftGraph -AccessToken $script:MockValidToken -RequiredScopes $script:RequiredScopes
            $Result.IsConnected | Should -Be $true
            $Result.MissingScopes | Should -BeNullOrEmpty
        }
    }

    Context "Graph Connection Testing" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should verify active Microsoft Graph connection" {
            Mock Get-MgContext {
                return @{
                    Scopes = @("https://graph.microsoft.com/Calendars.Read", "https://graph.microsoft.com/User.Read")
                    AuthType = "UserProvidedAccessToken"
                    Account = "john.doe@contoso.com"
                    TenantId = "63de9fc7-a381-4854-9164-479755959f780"
                }
            } -ModuleName Authentication

            $Result = Test-GraphConnection
            $Result.IsConnected | Should -Be $true
            $Result.Account | Should -Be "john.doe@contoso.com"
            $Result.TenantId | Should -Be "63de9fc7-a381-4854-9164-479755959f780"
        }

        It "Should detect when not connected to Microsoft Graph" {
            Mock Get-MgContext { return $null } -ModuleName Authentication

            $Result = Test-GraphConnection
            $Result.IsConnected | Should -Be $false
            $Result.ErrorMessage | Should -Match "not.*connected"
        }

        It "Should perform basic Graph API connectivity test" {
            Mock Get-MgContext {
                return @{
                    Scopes = @("https://graph.microsoft.com/User.Read")
                    AuthType = "UserProvidedAccessToken"
                }
            } -ModuleName Authentication
            Mock Get-MgUser {
                return @{ DisplayName = "John Doe"; Id = "12345678-1234-1234-1234-123456789abc" }
            } -ModuleName Authentication

            $Result = Test-GraphConnection -TestConnectivity
            $Result.IsConnected | Should -Be $true
            $Result.ConnectivityTest | Should -Be $true
            $Result.TestUser | Should -Match "John Doe"
        }

        It "Should handle Graph API connectivity test failures" {
            Mock Get-MgContext {
                return @{
                    Scopes = @("https://graph.microsoft.com/User.Read")
                    AuthType = "UserProvidedAccessToken"
                }
            } -ModuleName Authentication
            Mock Get-MgUser { throw "Insufficient privileges to complete the operation" } -ModuleName Authentication

            $Result = Test-GraphConnection -TestConnectivity
            $Result.IsConnected | Should -Be $true  # Still connected, but connectivity test failed
            $Result.ConnectivityTest | Should -Be $false
            $Result.ConnectivityError | Should -Match "Insufficient privileges"
        }
    }

    Context "Authentication Workflow Integration" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should perform complete authentication workflow successfully" {
            # Mock successful Azure CLI detection
            Mock Invoke-Command {
                param($ScriptBlock)
                $Command = $ScriptBlock.ToString()
                if ($Command -like "*--version*") {
                    return @{ ExitCode = 0; Output = "azure-cli 2.63.0" }
                }
                elseif ($Command -like "*show*") {
                    return @{ ExitCode = 0; Output = '{"user": {"name": "john.doe@contoso.com"}}' }
                }
                elseif ($Command -like "*get-access-token*") {
                    return @{ ExitCode = 0; Output = $script:MockAzCliOutput }
                }
                else {
                    return @{ ExitCode = 1; Output = "Unknown command" }
                }
            } -ModuleName Authentication

            # Mock successful Graph connection
            Mock Connect-MgGraph { return $null } -ModuleName Authentication
            Mock Get-MgContext {
                return @{
                    Scopes = @("https://graph.microsoft.com/Calendars.Read", "https://graph.microsoft.com/User.Read")
                    AuthType = "UserProvidedAccessToken"
                }
            } -ModuleName Authentication

            $Result = Initialize-GraphAuthentication -RequiredScopes $script:RequiredScopes
            $Result.IsSuccess | Should -Be $true
            $Result.IsConnected | Should -Be $true
            $Result.AuthenticationMethod | Should -Be "AzureCLI"
        }

        It "Should fail authentication workflow when Azure CLI is unavailable" {
            Mock Invoke-Command { throw "Command 'az' not found" } -ModuleName Authentication

            $Result = Initialize-GraphAuthentication -RequiredScopes $script:RequiredScopes
            $Result.IsSuccess | Should -Be $false
            $Result.ErrorMessage | Should -Match "Azure CLI.*not.*available"
        }

        It "Should fail authentication workflow when user is not logged in" {
            Mock Invoke-Command {
                if ($args -contains "--version") {
                    return @{ ExitCode = 0; Output = "azure-cli 2.63.0" }
                }
                else {
                    return @{ ExitCode = 1; Output = "Please run 'az login'" }
                }
            } -ModuleName Authentication

            $Result = Initialize-GraphAuthentication -RequiredScopes $script:RequiredScopes
            $Result.IsSuccess | Should -Be $false
            $Result.ErrorMessage | Should -Match "Please run 'az login'"
        }
    }

    Context "Error Handling and Retry Logic" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should retry token acquisition on transient failures" {
            $script:CallCount = 0
            Mock Invoke-Command {
                $script:CallCount++
                if ($script:CallCount -lt 3) {
                    return @{ ExitCode = 1; Output = "Temporary network error" }
                }
                else {
                    return @{ ExitCode = 0; Output = $script:MockAzCliOutput }
                }
            } -ModuleName Authentication

            $Result = Get-AzureCliAccessToken -MaxRetries 3
            $Result.IsSuccess | Should -Be $true
            $script:CallCount | Should -Be 3
        }

        It "Should fail after maximum retry attempts" {
            Mock Invoke-Command {
                return @{ ExitCode = 1; Output = "Network timeout error" }
            } -ModuleName Authentication

            $Result = Get-AzureCliAccessToken -MaxRetries 2
            $Result.IsSuccess | Should -Be $false
            $Result.RetryAttempts | Should -Be 2
        }

        It "Should implement exponential backoff for retries" {
            $script:RetryCalls = @()
            Mock Start-Sleep {
                param([int]$Seconds)
                $script:RetryCalls += $Seconds
            } -ModuleName Authentication
            Mock Invoke-Command {
                return @{ ExitCode = 1; Output = "Network temporary error" }
            } -ModuleName Authentication

            $Result = Get-AzureCliAccessToken -MaxRetries 3
            $script:RetryCalls | Should -HaveCount 2  # Should sleep between retries
            $script:RetryCalls[0] | Should -Be 1  # First retry: 1 second
            $script:RetryCalls[1] | Should -Be 2  # Second retry: 2 seconds
        }
    }

    Context "Cleanup and Disconnection" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should successfully disconnect from Microsoft Graph" {
            Mock Disconnect-MgGraph { return $null } -ModuleName Authentication
            Mock Get-MgContext { return $null } -ModuleName Authentication

            $Result = Disconnect-MicrosoftGraph
            $Result.IsDisconnected | Should -Be $true
        }

        It "Should handle disconnection when not connected" {
            Mock Get-MgContext { return $null } -ModuleName Authentication

            $Result = Disconnect-MicrosoftGraph
            $Result.IsDisconnected | Should -Be $true
            $Result.Message | Should -Match "not.*connected"
        }
    }
}
