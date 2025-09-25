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

    [Parameter(Mandatory = $false, HelpMessage = 'Include Teams attendance report enrichment (requires OnlineMeetings / attendance permissions)')]
    [switch]$IncludeAttendance,

    [Parameter(Mandatory = $false, HelpMessage = 'Force use of communications endpoint for attendance (application perms)')]
    [switch]$UseCommunicationsEndpoint,

    [Parameter(Mandatory = $false, HelpMessage = 'Directory to write raw calendar event JSON for diagnostics')]
    [string]$RawEventLogPath
)

# Verbose preference is automatically handled by [CmdletBinding()]

# Import all required modules
$ModulesPath = Join-Path $PSScriptRoot "src" "modules"
Import-Module (Join-Path $ModulesPath "Configuration.psm1") -Force
Import-Module (Join-Path $ModulesPath "Authentication.psm1") -Force
Import-Module (Join-Path $ModulesPath "GraphAPI.psm1") -Force
Import-Module (Join-Path $ModulesPath "DataProcessing.psm1") -Force
Import-Module (Join-Path $ModulesPath "JSONOutput.psm1") -Force

Write-Host "🏢 Meeting Room Analytics Tool - Complete MVP" -ForegroundColor Cyan
Write-Host "=============================================" -ForegroundColor Cyan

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

    # Step 3: Authentication
    Write-Host "🔐 Initializing Microsoft Graph authentication..." -ForegroundColor Yellow

    $AuthMethod = $null
    $AuthTenant  = $null
    $GraphContext = $null

    $UsingAppRegistration = $false
    if ($Configuration.PSObject.Properties.Name -contains 'appRegistration' -and $Configuration.appRegistration) {
        $app = $Configuration.appRegistration
        if ($app.tenantId -and $app.clientId -and $app.clientSecret) {
            $UsingAppRegistration = $true
            Write-Host "   • Using application registration credentials from configuration" -ForegroundColor Gray
            try {
                # Resolve secret indirection (__ENV:VAR or __FILE:path)
                $secretValue = $app.clientSecret
                if ($secretValue -like '__ENV:*') {
                    $envName = $secretValue.Substring(6)
                    $secretValue = [Environment]::GetEnvironmentVariable($envName, 'Process')
                    if (-not $secretValue) { $secretValue = [Environment]::GetEnvironmentVariable($envName, 'Machine') }
                    if (-not $secretValue) { throw "Environment variable '$envName' referenced by clientSecret not found." }
                } elseif ($secretValue -like '__FILE:*') {
                    $path = $secretValue.Substring(7)
                    if (-not (Test-Path -LiteralPath $path)) { throw "Secret file '$path' referenced by clientSecret not found." }
                    $secretValue = Get-Content -LiteralPath $path -Raw
                }
                if (-not $secretValue) { throw "Client secret value could not be resolved." }

                $secure = ConvertTo-SecureString -String ($secretValue.Trim()) -AsPlainText -Force
                $cred = New-Object System.Management.Automation.PSCredential ($app.clientId, $secure)

                try { Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null } catch {}
                Connect-MgGraph -TenantId $app.tenantId -ClientSecretCredential $cred -NoWelcome | Out-Null
                $GraphContext = Get-MgContext
                if (-not $GraphContext) { throw "Graph context not established after app registration connect." }
                $AuthMethod = 'Application'
                $AuthTenant = $GraphContext.TenantId
            }
            catch {
                Write-Warning "Application credential authentication failed: $($_.Exception.Message)"
                $UsingAppRegistration = $false  # fall back to user/CLI auth
            }
        }
    }

    if (-not $UsingAppRegistration) {
        $RequiredScopes = @(
            'Calendars.Read',
            'Calendars.Read.Shared',
            'User.Read',
            'OnlineMeetings.Read.All',
            'OnlineMeetingArtifact.Read.All',
            'Group.Read.All',
            'CrossTenantInformation.ReadBasic.All',
            'Organization.Read.All'
        )
        $AuthResult = Initialize-GraphAuthentication -RequiredScopes $RequiredScopes -EnableInteractiveFallback
        if (-not $AuthResult.IsSuccess) {
            throw "Authentication failed: $($AuthResult.ErrorMessage)"
        }
        $AuthMethod = $AuthResult.AuthenticationMethod
        $AuthTenant  = $AuthResult.TenantId
    }

    Write-Host "✅ Authentication successful via $AuthMethod" -ForegroundColor Green
    Write-Host "   • Tenant: $AuthTenant" -ForegroundColor Gray

    # Step 4: Data Extraction
    Write-Host "📊 Extracting meeting data from $($Configuration.meetingRooms.Count) room(s)..." -ForegroundColor Yellow

    $AllMeetingData = @()
    $ProcessedRooms = 0

    foreach ($MeetingRoom in $Configuration.meetingRooms) {
        Write-Host "   • Processing room: $MeetingRoom" -ForegroundColor Gray

        try {
            # Get calendar events for this room
            $Events = Get-CalendarEvents -MeetingRoomId $MeetingRoom -StartDate $Configuration.startDate -EndDate $Configuration.endDate
            $debugFile  = Join-Path $RawEventLogPath ("raw-events-debug-" + $safeRoom + ".json")
            $Events | ConvertTo-Json -Depth 18 | Out-File -FilePath $debugFile -Encoding utf8NoBOM

            if ($Events -and $Events.Count -gt 0) {
                # Convert raw events to structured meeting data (parameter name fix: -CalendarEvents)
                $MeetingData = ConvertTo-MeetingData -CalendarEvents $Events -MeetingRoomId $MeetingRoom

                if ($IncludeAttendance) {
                    Write-Host "     ↻ Enriching with attendance records (Teams)..." -ForegroundColor Gray
                    $MeetingData = Add-AttendanceToMeetingData -MeetingRoomId $MeetingRoom -MeetingData $MeetingData -UseCommunicationsEndpoint:$UseCommunicationsEndpoint -EnableAttendanceDebug -AttendanceDebugPath $RawEventLogPath
                }
                # Detailed raw event logging AFTER enrichment (always includes original + enriched + expanded attendance if present)
                if ($RawEventLogPath) {
                    try {
                        if (-not (Test-Path -LiteralPath $RawEventLogPath)) { New-Item -ItemType Directory -Path $RawEventLogPath -Force | Out-Null }
                        $safeRoom = ($MeetingRoom -replace '[^A-Za-z0-9_.-]','_')
                        $detailedFile  = Join-Path $RawEventLogPath ("raw-events-detailed-" + $safeRoom + ".json")
                        # Build lookup of original events by Id for correlation
                        $originalLookup = @{}
                        foreach ($e in $Events) { if ($e.Id) { $originalLookup[$e.Id] = $e } }
                        $composite = @()
                        foreach ($md in $MeetingData) {
                            $orig = $null
                            if ($md.MeetingId -and $originalLookup.ContainsKey($md.MeetingId)) { $orig = $originalLookup[$md.MeetingId] }
                            $composite += [pscustomobject]@{
                                MeetingId              = $md.MeetingId
                                OriginalEvent          = $orig
                                StandardizedMeeting    = $md
                                SubjectMatchOrganizer  = (($md.Subject -eq $md.Organizer.Name) -and [string]::IsNullOrWhiteSpace($md.Organizer.Email))
                                HasExpandedAttendance  = ($md.OnlineMeetingDetails -and $md.OnlineMeetingDetails.AttendanceRecords -and $md.OnlineMeetingDetails.AttendanceRecords.Count -gt 0)
                            }
                        }
                        $composite | ConvertTo-Json -Depth 18 | Out-File -FilePath $detailedFile -Encoding UTF8NoBOM
                        Write-Host "     ↻ Detailed raw composite dumped to $detailedFile" -ForegroundColor DarkGray
                    } catch {
                        Write-Warning "Failed to write detailed raw composite for room $MeetingRoom : $($_.Exception.Message)"
                    }
                }
                $AllMeetingData += $MeetingData

                Write-Host "     ✓ Found $($MeetingData.Count) meeting(s)" -ForegroundColor Gray
            } else {
                Write-Host "     ℹ No meetings found" -ForegroundColor Gray
            }

            $ProcessedRooms++
        }
        catch {
            Write-Warning "Failed to process room $MeetingRoom`: $($_.Exception.Message)"
            Write-Verbose "Room processing error details: $($_.Exception | Format-List | Out-String)"
        }
    }

    Write-Host "✅ Data extraction complete" -ForegroundColor Green
    Write-Host "   • Rooms processed: $ProcessedRooms" -ForegroundColor Gray
    Write-Host "   • Total meetings: $($AllMeetingData.Count)" -ForegroundColor Gray

    # Step 5: Data Processing
    Write-Host "🔄 Processing meeting data and generating analytics..." -ForegroundColor Yellow

    if ($AllMeetingData.Count -eq 0) {
        Write-Warning "No meeting data found. The report will be empty."
        $ProcessedData = @()
    } else {
        # Convert to processed meeting data with analytics
    # Convert to processed meeting data (pipeline based on function signature)
    $ProcessedData = $AllMeetingData | ConvertTo-ProcessedMeetingData

        Write-Host "✅ Data processing complete" -ForegroundColor Green
        Write-Host "   • Processed meetings: $($ProcessedData.Count)" -ForegroundColor Gray
    }

    # Step 6: Report Generation
    Write-Host "📄 Generating JSON report..." -ForegroundColor Yellow

    $ReportResult = Export-MeetingReport -ProcessedData $ProcessedData -Config $Configuration -OutputPath $Configuration.outputPath
    # Export-MeetingReport currently returns just the filename (string). Previous logic
    # expected a rich object with Success/FilePath etc. Adjust to support both for forward compatibility.
    $ReportFileName = $null
    $ReportFilePath = $null
    $ReportFileSize = $null

    if ($null -eq $ReportResult) {
        throw "Report generation failed: Export returned no result"
    }

    if ($ReportResult -is [string]) {
        $ReportFileName = $ReportResult
        $ReportFilePath = Join-Path $Configuration.outputPath $ReportFileName
    } elseif ($ReportResult.PSObject.Properties.Name -contains 'FilePath') {
        # Future-proof: handle object shape { Success, FilePath, FileSize, ErrorMessage }
        if ($ReportResult.Success -eq $false) {
            throw "Report generation failed: $($ReportResult.ErrorMessage)"
        }
        $ReportFilePath = $ReportResult.FilePath
        $ReportFileName = Split-Path $ReportFilePath -Leaf
        if ($ReportResult.PSObject.Properties.Name -contains 'FileSize') {
            $ReportFileSize = $ReportResult.FileSize
        }
    } else {
        # Unknown shape – try best-effort detection
        if ($ReportResult.PSObject.Properties.Name -contains 'FileName') {
            $ReportFileName = $ReportResult.FileName
            $ReportFilePath = Join-Path $Configuration.outputPath $ReportFileName
        } else {
            throw "Report generation failed: Unrecognized return type from Export-MeetingReport"
        }
    }

    if (-not (Test-Path $ReportFilePath)) {
        throw "Report generation failed: Expected file not found at $ReportFilePath"
    }

    if (-not $ReportFileSize) {
        try { $ReportFileSize = (Get-Item $ReportFilePath).Length } catch { $ReportFileSize = 0 }
    }

    Write-Host "✅ Report generated successfully!" -ForegroundColor Green
    Write-Host "   • File: $ReportFilePath" -ForegroundColor Gray
    Write-Host "   • Size: $([math]::Round($ReportFileSize / 1KB, 2)) KB" -ForegroundColor Gray

    # Step 7: Cleanup
    Write-Host "🧹 Cleaning up..." -ForegroundColor Yellow
    try {
        Disconnect-MicrosoftGraph
        Write-Host "✅ Disconnected from Microsoft Graph" -ForegroundColor Gray
    }
    catch {
        Write-Verbose "Graph disconnect warning: $($_.Exception.Message)"
    }

    Write-Host ""
    Write-Host "🎉 Meeting Room Analytics Report Complete!" -ForegroundColor Green
    Write-Host "📁 Report Location: $ReportFilePath" -ForegroundColor Cyan
    Write-Host "📊 Total Meetings Analyzed: $($ProcessedData.Count)" -ForegroundColor Cyan
}
catch {
    Write-Host "❌ Error: $($_.Exception.Message)" -ForegroundColor Red
    Write-Verbose "Exception Details: $($_.Exception | Format-List | Out-String)"

    # Cleanup on error
    try {
        Disconnect-MicrosoftGraph -ErrorAction SilentlyContinue
    }
    catch {
        # Ignore cleanup errors
    }

    exit 1
}
