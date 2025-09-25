# GraphAPI.psm1
# Meeting Room Analytics Microsoft Graph API Integration Module
# Implements calendar event retrieval, meeting metadata extraction, and response parsing

#Requires -Version 7.2
#Requires -Modules Microsoft.Graph.Calendar, Microsoft.Graph.Users

# Import required modules
using namespace System.Collections.Generic
using namespace System.Management.Automation

# Define custom classes for Graph API data management
class GraphConnectionStatus {
    [bool]$IsConnected
    [string]$Account
    [string]$TenantId
    [string[]]$Scopes
    [bool]$ScopesValid
    [string[]]$MissingScopes
    [string]$ErrorMessage

    GraphConnectionStatus() {
        $this.IsConnected = $false
        $this.Account = ""
        $this.TenantId = ""
        $this.Scopes = @()
        $this.ScopesValid = $false
        $this.MissingScopes = @()
        $this.ErrorMessage = ""
    }
}

class MeetingMetadata {
    [string]$Id
    [string]$Subject
    [string]$StartTime
    [string]$EndTime
    [int]$Duration
    [string]$OrganizerName
    [string]$OrganizerEmail
    [string]$LocationName
    [string]$LocationAddress
    [bool]$IsOnlineMeeting
    [string]$OnlineMeetingProvider
    [string]$JoinUrl

    MeetingMetadata() {
        $this.Id = ""
        $this.Subject = ""
        $this.StartTime = ""
        $this.EndTime = ""
        $this.Duration = 0
        $this.OrganizerName = ""
        $this.OrganizerEmail = ""
        $this.LocationName = ""
        $this.LocationAddress = ""
        $this.IsOnlineMeeting = $false
        $this.OnlineMeetingProvider = ""
        $this.JoinUrl = ""
    }
}

class AttendeeResponses {
    [int]$Accepted
    [int]$Declined
    [int]$TentativelyAccepted
    [int]$NotResponded
    [int]$Organizer
    [int]$Total
    [int]$RequiredAttendees
    [int]$OptionalAttendees

    AttendeeResponses() {
        $this.Accepted = 0
        $this.Declined = 0
        $this.TentativelyAccepted = 0
        $this.NotResponded = 0
        $this.Organizer = 0
        $this.Total = 0
        $this.RequiredAttendees = 0
        $this.OptionalAttendees = 0
    }
}

class StandardizedMeetingData {
    [string]$MeetingRoomId
    [string]$MeetingId
    [string]$Subject
    [string]$StartTime
    [string]$EndTime
    [int]$DurationMinutes
    [hashtable]$Organizer
    [string]$Location
    [hashtable]$InvitationResponses
    [bool]$IsOnlineMeeting
    [hashtable]$OnlineMeetingDetails
    [int]$ActualAttendeeCount

    StandardizedMeetingData() {
        $this.MeetingRoomId = ""
        $this.MeetingId = ""
        $this.Subject = ""
        $this.StartTime = ""
        $this.EndTime = ""
        $this.DurationMinutes = 0
        $this.Organizer = @{}
        $this.Location = ""
        $this.InvitationResponses = @{}
        $this.IsOnlineMeeting = $false
        $this.OnlineMeetingDetails = @{}
        $this.ActualAttendeeCount = 0
    }
}

<#
.SYNOPSIS
    Tests the connection status to Microsoft Graph API.

.DESCRIPTION
    Verifies that the current session is authenticated with Microsoft Graph
    and validates that required scopes are available for calendar operations.

.PARAMETER RequiredScopes
    Array of required permission scopes to validate against current connection.

.OUTPUTS
    GraphConnectionStatus object with connection details and validation results.

.EXAMPLE
    Test-GraphApiConnection -RequiredScopes @("Calendars.Read", "User.Read")
#>
function Test-GraphApiConnection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [string[]]$RequiredScopes = @()
    )

    $Result = [GraphConnectionStatus]::new()

    try {
        $Context = Get-MgContext

        if ($null -eq $Context) {
            $Result.IsConnected = $false
            $Result.ErrorMessage = "Not connected to Microsoft Graph. Please authenticate first."
            return $Result
        }

        $Result.IsConnected = $true
        $Result.Account = $Context.Account
        $Result.TenantId = $Context.TenantId
        $Result.Scopes = $Context.Scopes

        # Validate required scopes if provided
        if ($RequiredScopes.Count -gt 0) {
            $MissingScopes = @()
            foreach ($Scope in $RequiredScopes) {
                if ($Scope -notin $Result.Scopes) {
                    $MissingScopes += $Scope
                }
            }

            if ($MissingScopes.Count -eq 0) {
                $Result.ScopesValid = $true
            }
            else {
                $Result.ScopesValid = $false
                $Result.MissingScopes = $MissingScopes
                $Result.ErrorMessage = "Missing required scopes: $($MissingScopes -join ', ')"
            }
        }
        else {
            $Result.ScopesValid = $true
        }

        Write-Verbose "Graph API connection validated successfully"
        return $Result
    }
    catch {
        $Result.IsConnected = $false
        $Result.ErrorMessage = "Failed to validate Graph API connection: $($_.Exception.Message)"
        Write-Error $Result.ErrorMessage
        return $Result
    }
}

<#
.SYNOPSIS
    Retrieves calendar events for a specified meeting room within a date range.

.DESCRIPTION
    Queries Microsoft Graph Calendar API to fetch all calendar events for a given
    meeting room ID within the specified date range, with optimized property selection.

.PARAMETER MeetingRoomId
    The meeting room identifier to query. Accepts either an Entra object GUID or the
    room/resource mailbox email address (recommended for reliability).

.PARAMETER StartDate
    Start date for the query range in YYYY-MM-DD format.

.PARAMETER EndDate
    End date for the query range in YYYY-MM-DD format.

.OUTPUTS
    Array of calendar event objects from Microsoft Graph API.

.EXAMPLE
    Get-CalendarEvents -MeetingRoomId "12345678-1234-1234-1234-123456789abc" -StartDate "2025-09-01" -EndDate "2025-09-30"
#>
function Get-CalendarEvents {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$MeetingRoomId,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^\d{4}-\d{2}-\d{2}$')]
        [string]$StartDate,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^\d{4}-\d{2}-\d{2}$')]
        [string]$EndDate,

        [Parameter(Mandatory = $false)]
        [string]$TimeZone = 'UTC'
    )

    try {
        # Validate date range
        try {
            $StartDateTime = [datetime]::ParseExact($StartDate, 'yyyy-MM-dd', $null)
            $EndDateTime = [datetime]::ParseExact($EndDate, 'yyyy-MM-dd', $null)
        }
        catch {
            throw "Invalid date format. Expected format: yyyy-MM-dd"
        }

        if ($StartDateTime -gt $EndDateTime) {
            throw "Start date must be before or equal to end date"
        }

        # Normalize room identifier (GUID or email)
        $GuidPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
        $EmailPattern = '^[^@\s]+@[^@\s]+\.[^@\s]+$'

        if (($MeetingRoomId -notmatch $GuidPattern) -and ($MeetingRoomId -notmatch $EmailPattern)) {
            throw "Invalid meeting room identifier '$MeetingRoomId'. Provide a GUID or email address."
        }

        # Use calendarView endpoint (recommended for time-bounded queries) instead of filtering events
        # Construct ISO timestamps (Z suffix for UTC). Adjust if a different timezone is desired for display.
        $StartIso = ($StartDateTime.ToUniversalTime().Date).ToString('yyyy-MM-ddT00:00:00Z')
        # End set to end-of-day
        $EndOfDay = $EndDateTime.Date.AddDays(1).AddMilliseconds(-1)
        $EndIso = $EndOfDay.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')

        # Define required properties to optimize API response
        $Properties = @(
            "id",
            "subject",
            "start",
            "end",
            "organizer",
            "attendees",
            "location",
            "onlineMeeting",
            "isOnlineMeeting",
            "onlineMeetingProvider"
        )

        Write-Verbose "Querying calendar events for room $MeetingRoomId from $StartIso to $EndIso (TimeZone: $TimeZone)"

        # Prefer calendarView for performance and accurate time range bounding
    # Build Prefer header without complex escaping
    $Headers = @{ Prefer = 'outlook.timezone="' + $TimeZone + '"' }
        try {
            $Events = Get-MgUserCalendarView -UserId $MeetingRoomId -StartDateTime $StartIso -EndDateTime $EndIso -Property $Properties -All -Headers $Headers -ErrorAction Stop
        }
        catch {
            # Fallback: attempt events list with filter if calendarView fails for some legacy mailboxes
            Write-Verbose "calendarView query failed ($($_.Exception.Message)). Falling back to events + filter."
            $Filter = "start/dateTime ge '$StartIso' and end/dateTime le '$EndIso'"
            $Events = Get-MgUserEvent -UserId $MeetingRoomId -Filter $Filter -Property $Properties -All -ErrorAction Stop
        }

        Write-Verbose "Retrieved $($Events.Count) calendar events"
        return $Events
    }
    catch {
        $ErrorMessage = $_.Exception.Message

        # Handle different types of Graph API errors
        if ($ErrorMessage -match "Authentication|Unauthorized") {
            throw "Authentication failed: $ErrorMessage. Please authenticate with Microsoft Graph."
        }
        elseif ($ErrorMessage -match "Forbidden|403") {
            throw "Insufficient permissions to access calendar data: $ErrorMessage"
        }
        elseif ($ErrorMessage -match "NotFound|404") {
            throw "Meeting room not found or invalid room ID: $MeetingRoomId"
        }
        elseif ($ErrorMessage -match "TooManyRequests|429") {
            throw "API rate limit exceeded: $ErrorMessage"
        }
        else {
            throw "Failed to retrieve calendar events: $ErrorMessage"
        }
    }
}

<#
.SYNOPSIS
    Extracts meeting metadata from a calendar event object.

.DESCRIPTION
    Processes a Microsoft Graph calendar event and extracts standardized
    meeting metadata including timing, organizer, location, and online meeting details.

.PARAMETER CalendarEvent
    Calendar event object from Microsoft Graph API.

.OUTPUTS
    MeetingMetadata object with extracted and standardized meeting information.

.EXAMPLE
    Get-MeetingMetadata -CalendarEvent $CalendarEvent
#>
function Get-MeetingMetadata {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$CalendarEvent
    )

    $Metadata = [MeetingMetadata]::new()

    try {
        # Basic meeting information
        $Metadata.Id = $CalendarEvent.Id ?? ""
        $Metadata.Subject = $CalendarEvent.Subject ?? ""

        # Date and time information
        if ($CalendarEvent.Start -and $CalendarEvent.Start.DateTime) {
            $Metadata.StartTime = $CalendarEvent.Start.DateTime
        }

        if ($CalendarEvent.End -and $CalendarEvent.End.DateTime) {
            $Metadata.EndTime = $CalendarEvent.End.DateTime
        }

        # Calculate duration in minutes
        if ($Metadata.StartTime -and $Metadata.EndTime) {
            $StartDateTime = [datetime]::Parse($Metadata.StartTime)
            $EndDateTime = [datetime]::Parse($Metadata.EndTime)
            $Metadata.Duration = [math]::Round(($EndDateTime - $StartDateTime).TotalMinutes)
        }

        # Organizer information
        if ($CalendarEvent.Organizer -and $CalendarEvent.Organizer.EmailAddress) {
            $Metadata.OrganizerName = $CalendarEvent.Organizer.EmailAddress.Name ?? ""
            $Metadata.OrganizerEmail = $CalendarEvent.Organizer.EmailAddress.Address ?? ""
        }

        # Location information
        if ($CalendarEvent.Location) {
            $Metadata.LocationName = $CalendarEvent.Location.DisplayName ?? ""

            # Build address string if available
            if ($CalendarEvent.Location.Address) {
                $AddressParts = @()
                $Address = $CalendarEvent.Location.Address

                if ($Address.Street) { $AddressParts += $Address.Street }
                if ($Address.City -and $Address.State -and $Address.PostalCode) {
                    $AddressParts += "$($Address.City), $($Address.State) $($Address.PostalCode)"
                }
                elseif ($Address.City -and $Address.State) {
                    $AddressParts += "$($Address.City), $($Address.State)"
                }
                elseif ($Address.City) {
                    $AddressParts += $Address.City
                }
                elseif ($Address.State) {
                    $AddressParts += $Address.State
                }
                elseif ($Address.PostalCode) {
                    $AddressParts += $Address.PostalCode
                }
                if ($Address.CountryOrRegion) { $AddressParts += $Address.CountryOrRegion }

                $Metadata.LocationAddress = $AddressParts -join ", "
            }
        }

        # Online meeting information
        $Metadata.IsOnlineMeeting = $CalendarEvent.IsOnlineMeeting ?? $false
        $Metadata.OnlineMeetingProvider = $CalendarEvent.OnlineMeetingProvider ?? ""

        if ($CalendarEvent.OnlineMeeting -and $CalendarEvent.OnlineMeeting.JoinUrl) {
            $Metadata.JoinUrl = $CalendarEvent.OnlineMeeting.JoinUrl
        }

        Write-Verbose "Extracted metadata for meeting: $($Metadata.Subject)"
        return $Metadata
    }
    catch {
        Write-Error "Failed to extract meeting metadata: $($_.Exception.Message)"
        return $Metadata
    }
}

<#
.SYNOPSIS
    Processes attendee responses from a calendar event.

.DESCRIPTION
    Analyzes the attendee list of a calendar event and categorizes responses
    by status type, counting accepted, declined, tentative, and non-responses.

.PARAMETER CalendarEvent
    Calendar event object from Microsoft Graph API.

.OUTPUTS
    AttendeeResponses object with categorized response counts.

.EXAMPLE
    Get-AttendeeResponses -CalendarEvent $CalendarEvent
#>
function Get-AttendeeResponses {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$CalendarEvent
    )

    $Responses = [AttendeeResponses]::new()

    try {
        # Count organizer
        if ($CalendarEvent.Organizer) {
            $Responses.Organizer = 1
        }

        # Process attendees if present
        if ($CalendarEvent.Attendees -and $CalendarEvent.Attendees.Count -gt 0) {
            foreach ($Attendee in $CalendarEvent.Attendees) {
                # Count by attendee type
                switch ($Attendee.Type) {
                    "required" { $Responses.RequiredAttendees++ }
                    "optional" { $Responses.OptionalAttendees++ }
                }

                # Count by response status
                $ResponseStatus = $Attendee.Status.Response ?? "notResponded"
                switch ($ResponseStatus.ToLower()) {
                    "accepted" { $Responses.Accepted++ }
                    "declined" { $Responses.Declined++ }
                    "tentativelyaccepted" { $Responses.TentativelyAccepted++ }
                    "organizer" { $Responses.Organizer++ }
                    default { $Responses.NotResponded++ }
                }
            }
        }

        # Calculate total
        $Responses.Total = $Responses.Accepted + $Responses.Declined + $Responses.TentativelyAccepted + $Responses.NotResponded + $Responses.Organizer

        Write-Verbose "Processed attendee responses: $($Responses.Total) total, $($Responses.Accepted) accepted"
        return $Responses
    }
    catch {
        Write-Error "Failed to process attendee responses: $($_.Exception.Message)"
        return $Responses
    }
}

<#
.SYNOPSIS
    Converts calendar events to standardized meeting data format.

.DESCRIPTION
    Transforms Microsoft Graph calendar events into a standardized internal
    data format for consistent processing and reporting.

.PARAMETER CalendarEvent
    Single calendar event object to convert.

.PARAMETER CalendarEvents
    Array of calendar event objects to convert.

.PARAMETER MeetingRoomId
    The meeting room ID to associate with the converted data.

.OUTPUTS
    StandardizedMeetingData object or array of objects with normalized meeting information.

.EXAMPLE
    ConvertTo-MeetingData -CalendarEvent $Event -MeetingRoomId $RoomId
    ConvertTo-MeetingData -CalendarEvents $Events -MeetingRoomId $RoomId
#>
function ConvertTo-MeetingData {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false, ParameterSetName = "SingleEvent")]
        [object]$CalendarEvent,

        [Parameter(Mandatory = $false, ParameterSetName = "MultipleEvents")]
        [object[]]$CalendarEvents,

        [Parameter(Mandatory = $true)]
        [string]$MeetingRoomId
    )

    function ConvertSingleEvent {
        param([object]$CalendarEventItem, [string]$RoomId)

        $MeetingData = [StandardizedMeetingData]::new()

        try {
            # Basic identification
            $MeetingData.MeetingRoomId = $RoomId
            $MeetingData.MeetingId = $CalendarEventItem.Id ?? ""
            $MeetingData.Subject = $CalendarEventItem.Subject ?? ""

            # Extract metadata and responses
            $Metadata = Get-MeetingMetadata -CalendarEvent $CalendarEventItem
            $Responses = Get-AttendeeResponses -CalendarEvent $CalendarEventItem

            # Timing information
            $MeetingData.StartTime = $Metadata.StartTime
            $MeetingData.EndTime = $Metadata.EndTime
            $MeetingData.DurationMinutes = $Metadata.Duration

            # Organizer information
            $MeetingData.Organizer = @{
                Name = $Metadata.OrganizerName
                Email = $Metadata.OrganizerEmail
            }
            # Backwards / compatibility alias so downstream code that still expects EmailAddress (older mapping) or new code using Email both work.
            if ($Metadata.OrganizerEmail) {
                $MeetingData.Organizer["EmailAddress"] = $Metadata.OrganizerEmail
            }
            # If organizer email missing but attendees collection might include an organizer entry with an email, attempt recovery.
            if (-not $Metadata.OrganizerEmail -and $CalendarEventItem.Attendees) {
                $orgAttendee = $CalendarEventItem.Attendees | Where-Object { $_.Type -eq 'organizer' -and $_.EmailAddress.Address } | Select-Object -First 1
                if ($orgAttendee) {
                    $MeetingData.Organizer.Email = $orgAttendee.EmailAddress.Address
                    $MeetingData.Organizer["EmailAddress"] = $orgAttendee.EmailAddress.Address
                }
            }

            # Detect common room mailbox privacy configuration where subject is replaced by organizer name.
            # (Exchange resource mailbox setting: AddOrganizerToSubject / DeleteSubject). If detected, add marker.
            if ($MeetingData.Subject -and $MeetingData.Organizer.Name -and ($MeetingData.Subject -eq $MeetingData.Organizer.Name)) {
                $MeetingData.OnlineMeetingDetails["SubjectLikelyRedacted"] = $true
            }

            # Location
            $MeetingData.Location = $Metadata.LocationName

            # Invitation responses
            $MeetingData.InvitationResponses = @{
                Accepted = $Responses.Accepted
                Declined = $Responses.Declined
                TentativelyAccepted = $Responses.TentativelyAccepted
                NotResponded = $Responses.NotResponded
                Organizer = $Responses.Organizer
                Total = $Responses.Total
                RequiredAttendees = $Responses.RequiredAttendees
                OptionalAttendees = $Responses.OptionalAttendees
            }

            # Online meeting details
            $MeetingData.IsOnlineMeeting = $Metadata.IsOnlineMeeting
            $MeetingData.OnlineMeetingDetails = @{
                Provider = $Metadata.OnlineMeetingProvider
                JoinUrl = $Metadata.JoinUrl
            }

            return $MeetingData
        }
        catch {
            Write-Error "Failed to convert calendar event to meeting data: $($_.Exception.Message)"
            return $MeetingData
        }
    }

    # Handle single event
    if ($PSCmdlet.ParameterSetName -eq "SingleEvent") {
        return ConvertSingleEvent -CalendarEventItem $CalendarEvent -RoomId $MeetingRoomId
    }

    # Handle multiple events
    if ($PSCmdlet.ParameterSetName -eq "MultipleEvents") {
        $ConvertedData = @()
        foreach ($CalendarEventItem in $CalendarEvents) {
            $ConvertedData += ConvertSingleEvent -CalendarEventItem $CalendarEventItem -RoomId $MeetingRoomId
        }
        return $ConvertedData
    }
}

# Export functions
Export-ModuleMember -Function @(
    'Test-GraphApiConnection',
    'Get-CalendarEvents',
    'Get-MeetingMetadata',
    'Get-AttendeeResponses',
    'ConvertTo-MeetingData'
)

# --- Attendance Enrichment Additions ---

<#
.SYNOPSIS
    Retrieves the OnlineMeeting resource for a given join URL using either user-context or communications endpoint.

.PARAMETER JoinUrl
    Teams meeting JoinWebUrl.

.PARAMETER UserObjectId
    (Optional) Object Id (GUID) of the user / resource mailbox to query in user-context. If omitted, uses /communications endpoint.

.OUTPUTS
    OnlineMeeting JSON (has Id, Subject, participants, etc.) or $null.
#>
function Get-OnlineMeetingByJoinUrlInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$JoinUrl,
        [Parameter(Mandatory = $false)] [string]$UserObjectId
    )
    <#
        Re-implementation using Graph SDK cmdlets instead of manual Invoke-MgGraphRequest.
        User-context: Get-MgUserOnlineMeeting -UserId {userId} -Filter "JoinWebUrl eq '{url}'"
        App/communications-context: Get-MgCommunicationOnlineMeeting -Filter "JoinWebUrl eq '{url}'"
    #>
    try {
        if (-not $JoinUrl) {
            Write-Host "❌ No JoinUrl provided" -ForegroundColor Red
            return $null
        }
        Write-Host "🔍 Looking up meeting by JoinUrl: $($JoinUrl.Substring(0, [Math]::Min(60, $JoinUrl.Length)))..." -ForegroundColor Cyan

        if ($UserObjectId) {
            # Use direct Graph API call to ensure we get complete data matching your example
            # URL encode the JoinUrl for the OData filter
            $encodedUrl = [System.Web.HttpUtility]::UrlEncode($JoinUrl)
            $filterValue = "joinWebUrl eq '$encodedUrl'"
            $uri = "https://graph.microsoft.com/v1.0/users/$UserObjectId/onlineMeetings?`$filter=$filterValue"

            Write-Host "🔍 Direct API call: $uri" -ForegroundColor Cyan

            try {
                Write-Host "🌐 Calling Graph API directly..." -ForegroundColor Yellow
                $response = Invoke-MgGraphRequest -Uri $uri -Method GET -ErrorAction Stop
                Write-Host "🌐 Graph API returned $($response.value.Count) meetings" -ForegroundColor Yellow

                if ($response.value -and $response.value.Count -gt 0) {
                    $meeting = $response.value[0]
                    Write-Host "✅ Found online meeting with ID: $($meeting.id)" -ForegroundColor Green
                    return $meeting
                }
                else {
                    Write-Host "⚠️ No meetings found with that JoinUrl in direct API call" -ForegroundColor Yellow
                }
            } catch {
                Write-Host "❌ User-context Get-MgUserOnlineMeeting failed: $($_.Exception.Message)" -ForegroundColor Red
                try {
                    Write-Host "� Trying Get-MgUserOnlineMeeting without filter (get all)..." -ForegroundColor Yellow
                    $allMeetings = Get-MgUserOnlineMeeting -UserId $UserObjectId -ErrorAction Stop
                    Write-Host "� Got $($allMeetings.Count) total meetings, filtering by JoinUrl..." -ForegroundColor Yellow
                    $meeting = $allMeetings | Where-Object { $_.JoinWebUrl -eq $JoinUrl } | Select-Object -First 1
                    Write-Host "� Found matching meeting: $($null -ne $meeting)" -ForegroundColor Yellow
                } catch {
                    Write-Host "❌ Get-MgUserOnlineMeeting (no filter) failed: $($_.Exception.Message)" -ForegroundColor Red
                }
            }
        }
        else {
            Write-Host "❌ No UserObjectId provided - communications endpoint not supported for listing meetings" -ForegroundColor Red
        }
        return $null
    } catch {
        Write-Verbose "Failed to resolve onlineMeeting by JoinUrl: $($JoinUrl.Substring(0,[Math]::Min(40,$JoinUrl.Length)))... -> $($_.Exception.Message)"
        return $null
    }
}

<#
.SYNOPSIS
    Retrieves attendanceRecords for a given OnlineMeeting Id under either user-context or communications scope.

.PARAMETER MeetingId
    OnlineMeeting Id.
.PARAMETER UserObjectId
    Optional user context object id.
#>
function Get-OnlineMeetingAttendanceRecordsInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$MeetingId,
        [Parameter(Mandatory = $false)] [string]$UserObjectId,
        [switch]$EnableDebug,
        [string]$DebugOutputPath
    )
    <#
        Re-implementation using SDK cmdlets:
          User-context: Get-MgUserOnlineMeetingAttendanceReport ... -ExpandProperty "attendanceRecords"
          Communications-context: Get-MgCommunicationOnlineMeetingAttendanceReport ... -ExpandProperty "attendanceRecords"
    #>
    Write-Host "🧪 Looking up attendance reports using cmdlets." -ForegroundColor Yellow
    if (-not $MeetingId) { return @() }
    $allRecords = @()
    $expandedReports = @()

    if ($EnableDebug -and $DebugOutputPath) {
        try { if (-not (Test-Path -LiteralPath $DebugOutputPath)) { New-Item -ItemType Directory -Path $DebugOutputPath -Force | Out-Null } } catch {}
    }

    try {
        if ($UserObjectId) {
            Write-Verbose "📊 Pulling reports using Get-MgUserOnlineMeetingAttendanceReport."
            $reports = Get-MgUserOnlineMeetingAttendanceReport -UserId $UserObjectId -OnlineMeetingId $MeetingId -All -ErrorAction Stop
        } else {
            Write-Verbose "📊 Pulling reports using Get-MgCommunicationOnlineMeetingAttendanceReport."
            $reports = Get-MgCommunicationOnlineMeetingAttendanceReport -OnlineMeetingId $MeetingId -All -ErrorAction Stop
        }

        if ($EnableDebug -and $DebugOutputPath) {
            try {
                Write-Verbose "📄 Writing out Debug report"
                $file = Join-Path $DebugOutputPath ("report-debug-" + $MeetingId + ".json")
                $reports | ConvertTo-Json -Depth 12 | Out-File -FilePath $file -Encoding UTF8NoBOM
            } catch { Write-Verbose "Failed writing debug report: $($_.Exception.Message)" }
        }
    } catch {
        Write-Verbose "No attendance reports for meeting $MeetingId ($($_.Exception.Message))"
        return @()
    }

    foreach ($r in $reports) {
        try {
            if ($UserObjectId) {
                $expanded = Get-MgUserOnlineMeetingAttendanceReport -UserId $UserObjectId -OnlineMeetingId $MeetingId -MeetingAttendanceReportId $r.Id -ExpandProperty "attendanceRecords" -ErrorAction Stop
            } else {
                $expanded = Get-MgCommunicationOnlineMeetingAttendanceReport -OnlineMeetingId $MeetingId -MeetingAttendanceReportId $r.Id -ExpandProperty "attendanceRecords" -ErrorAction Stop
            }
            if ($expanded.attendanceRecords) { $allRecords += $expanded.attendanceRecords }
            $expandedReports += $expanded
            if ($EnableDebug -and $DebugOutputPath) {
                try {
                    $file = Join-Path $DebugOutputPath ("attendance-expanded-" + $MeetingId + "-" + $r.Id + ".json")
                    $expanded | ConvertTo-Json -Depth 12 | Out-File -FilePath $file -Encoding UTF8NoBOM
                } catch { Write-Verbose "Failed writing debug expanded report $($r.Id): $($_.Exception.Message)" }
            }
        } catch {
            Write-Verbose "Failed expanding attendance report $($r.Id): $($_.Exception.Message)"
        }
    }
    return [pscustomobject]@{ Records = $allRecords; ExpandedReports = $expandedReports }
}

<#
.SYNOPSIS
    Enriches StandardizedMeetingData objects with actual attendance counts (Teams meetings only).

.PARAMETER MeetingRoomId
    Identifier (email or GUID) originally used to pull calendar events (used to resolve user object id for user-context path).

.PARAMETER MeetingData
    Array of StandardizedMeetingData objects.

.PARAMETER UseCommunicationsEndpoint
    Switch to force use of /communications/onlineMeetings instead of user-context.
#>
function Add-AttendanceToMeetingData {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$MeetingRoomId,
        [Parameter(Mandatory)] [object[]]$MeetingData,
        [switch]$UseCommunicationsEndpoint,
        [switch]$EnableAttendanceDebug,
        [string]$AttendanceDebugPath
    )

    Write-Host "🎯 ENTRY: Add-AttendanceToMeetingData - Processing $($MeetingData.Count) meetings" -ForegroundColor Cyan
    Write-Host "🎯 ENTRY: UseCommunicationsEndpoint = $UseCommunicationsEndpoint" -ForegroundColor Cyan
    Write-Host "🎯 ENTRY: EnableAttendanceDebug = $EnableAttendanceDebug" -ForegroundColor Cyan

    if (-not $MeetingData -or $MeetingData.Count -eq 0) {
        Write-Verbose "🎯 ENTRY: No meeting data to process, returning early"
        return $MeetingData
    }

    # Resolve user object id if needed
    $userObjectId = $null
    if (-not $UseCommunicationsEndpoint) {
        try { $userObjectId = (Get-MgUser -UserId $MeetingRoomId -ErrorAction Stop).Id } catch { Write-Verbose "Could not resolve user object id for $MeetingRoomId. Falling back to communications endpoint."; $UseCommunicationsEndpoint = $true }
    }

    $processed = @()
    foreach ($m in $MeetingData) {
        Write-Host "🔍 Meeting: '$($m.Subject)' | IsOnlineMeeting: $($m.IsOnlineMeeting) | JoinUrl: $($m.OnlineMeetingDetails.JoinUrl -ne $null)" -ForegroundColor Magenta
        if ($m.IsOnlineMeeting -and $m.OnlineMeetingDetails.JoinUrl) {
            Write-Host "💻 Processing online meeting: '$($m.Subject)'" -ForegroundColor Green
            if ($UseCommunicationsEndpoint) {
                Write-Host "📞 Using communications endpoint" -ForegroundColor Green
                $online = Get-OnlineMeetingByJoinUrlInternal -JoinUrl $m.OnlineMeetingDetails.JoinUrl
            }
            else {
                Write-Host "👤 Using user context endpoint" -ForegroundColor Green
                $online = Get-OnlineMeetingByJoinUrlInternal -JoinUrl $m.OnlineMeetingDetails.JoinUrl -UserObjectId $userObjectId
            }
            Write-Host "🔗 Online meeting result: $($online -ne $null)" -ForegroundColor Green
            if ($online -and $online.Id) {
                # Repair missing organizer email from onlineMeeting participants if absent
                try {
                    if ((-not $m.OrganizerEmail -or [string]::IsNullOrWhiteSpace($m.OrganizerEmail)) -and $online.participants -and $online.participants.organizer -and $online.participants.organizer.upn) {
                        $m.OrganizerEmail = $online.participants.organizer.upn
                        $m.Organizer["EmailAddress"] = $online.participants.organizer.upn
                        $m.OnlineMeetingDetails.RecoveredOrganizerEmail = $true
                    }
                } catch { }

                # Attempt subject recovery if the resource mailbox replaced subject with organizer name
                try {
                    if ($m.Subject -ne $online.Subject) {
                        Write-Host "😒 Fixing Subject that somehow gets set to the organizer name... Setting it to $($online.Subject)"
                        $m.Subject = $online.Subject
                    }
                } catch { }
                if ($UseCommunicationsEndpoint) {
                    $recordsResult = Get-OnlineMeetingAttendanceRecordsInternal -MeetingId $online.Id -EnableDebug:$EnableAttendanceDebug -DebugOutputPath $AttendanceDebugPath
                }
                else {
                    $recordsResult = Get-OnlineMeetingAttendanceRecordsInternal -MeetingId $online.Id -UserObjectId $userObjectId -EnableDebug:$EnableAttendanceDebug -DebugOutputPath $AttendanceDebugPath
                }
                $records = if ($recordsResult -is [psobject] -and $recordsResult.PSObject.Properties.Name -contains 'Records') { $recordsResult.Records } else { $recordsResult }
                $count = ($records | Where-Object { $_ }).Count
                $m.ActualAttendeeCount = $count
                # augment OnlineMeetingDetails
                $m.OnlineMeetingDetails.OnlineMeetingId = $online.Id
                $m.OnlineMeetingDetails.AttendanceRecordCount = $count
                # Always include simplified attendee detail list
                $simplified = @()
                foreach ($rec in $records) {
                    $firstInterval = $null
                    $totalSeconds = 0
                    $joinTimes = @()
                    $leaveTimes = @()
                    $joinCount = 0
                    if ($rec.attendanceIntervals) {
                        $firstInterval = $rec.attendanceIntervals | Select-Object -First 1
                        foreach ($iv in $rec.attendanceIntervals) {
                            if ($iv.DurationInSeconds) { $totalSeconds += [int]$iv.DurationInSeconds }
                            if ($iv.JoinDateTime) { $joinTimes += $iv.JoinDateTime }
                            if ($iv.LeaveDateTime) { $leaveTimes += $iv.LeaveDateTime }
                            $joinCount++
                        }
                    }
                    $simplified += [pscustomobject]@{
                        DisplayName  = $rec.Identity.displayName
                        UserId       = $rec.Identity.id
                        Role         = $rec.Role
                        JoinTime     = $firstInterval?.JoinDateTime
                        LeaveTime    = $firstInterval?.LeaveDateTime
                        TotalAttendanceSeconds = $rec.totalAttendanceInSeconds
                        ComputedIntervalSeconds = $totalSeconds
                        IntervalCount = if ($rec.attendanceIntervals) { $rec.attendanceIntervals.Count } else { 0 }
                        JoinTimes = ($joinTimes -join ", ")
                        LeaveTimes = ($leaveTimes -join ", ")
                        MeetingJoinCount = if ($joinCount -gt 0) { $joinCount } else { 1 }
                    }
                }
                $m.OnlineMeetingDetails.AttendanceRecords = $simplified
                if ($recordsResult.PSObject.Properties.Name -contains 'ExpandedReports') {
                    $m.OnlineMeetingDetails.ExpandedAttendanceReports = $recordsResult.ExpandedReports
                }

                # Derive meeting-level metrics (duration, averages) from first expanded report
                try {
                    $primaryReport = $null
                    if ($recordsResult.PSObject.Properties.Name -contains 'ExpandedReports') {
                        $primaryReport = $recordsResult.ExpandedReports | Select-Object -First 1
                    }
                    if ($primaryReport) {
                        $startProp = $primaryReport.MeetingStartDateTime
                        $endProp   = $primaryReport.MeetingEndDateTime
                        if ($startProp -and $endProp) {
                            $startDt = [datetime]::Parse($startProp)
                            $endDt   = [datetime]::Parse($endProp)
                            $durSec  = [int]([TimeSpan]($endDt - $startDt)).TotalSeconds
                            $m.OnlineMeetingDetails.MeetingStartDateTime = $startDt.ToString('o')
                            $m.OnlineMeetingDetails.MeetingEndDateTime   = $endDt.ToString('o')
                            $m.OnlineMeetingDetails.MeetingDurationSeconds = $durSec
                            $m.OnlineMeetingDetails.MeetingDuration       = ([TimeSpan]::FromSeconds($durSec)).ToString()
                        }
                        if ($primaryReport.TotalParticipantCount) {
                            $m.OnlineMeetingDetails.TotalParticipantCount = $primaryReport.TotalParticipantCount
                        } else {
                            $m.OnlineMeetingDetails.TotalParticipantCount = $simplified.Count
                        }
                    } else {
                        # Fallback participant count
                        $m.OnlineMeetingDetails.TotalParticipantCount = $simplified.Count
                    }
                    # Average attendance time (reported totalAttendanceInSeconds property)
                    $avgSeconds = 0
                    $validRecords = $records | Where-Object { $_.totalAttendanceInSeconds -gt 0 }
                    if ($validRecords.Count -gt 0) {
                        $avgSeconds = [math]::Round((($validRecords | Measure-Object -Property totalAttendanceInSeconds -Average).Average),0)
                    }
                    $m.OnlineMeetingDetails.AverageAttendanceSeconds = $avgSeconds
                    $m.OnlineMeetingDetails.AverageAttendanceDuration = ([TimeSpan]::FromSeconds($avgSeconds)).ToString()
                } catch {
                    Write-Verbose "Failed deriving meeting-level attendance metrics: $($_.Exception.Message)"
                }
            } else {
                $m.ActualAttendeeCount = 0
            }
        }
        $processed += $m
    }
    return $processed
}

Export-ModuleMember -Function 'Add-AttendanceToMeetingData'
