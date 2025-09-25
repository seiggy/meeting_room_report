using namespace System
using namespace System.Collections.Generic

# PowerShell Classes for Data Processing

class ProcessedMeetingData {
    [string]$MeetingId
    [string]$Subject
    [DateTime]$StartTimeUtc
    [DateTime]$EndTimeUtc
    [int]$DurationMinutes
    [string]$MeetingRoomId
    [string]$OrganizerName
    [string]$OrganizerEmail
    [int]$AttendeeCount
    [int]$ActualAttendeeCount
    [hashtable]$ResponseStatistics
    [hashtable]$OnlineMeetingDetails

    ProcessedMeetingData() {
        $this.ResponseStatistics = @{
            Accepted = 0
            Declined = 0
            Tentative = 0
            NoResponse = 0
        }
    }

    [void] CalculateDuration() {
        if ($this.StartTimeUtc -and $this.EndTimeUtc) {
            $duration = $this.EndTimeUtc - $this.StartTimeUtc
            $this.DurationMinutes = [int]$duration.TotalMinutes
        }
    }
}

class UtilizationMetrics {
    [string]$MeetingRoomId
    [hashtable]$DateRange
    [int]$TotalMeetings
    [int]$TotalDurationMinutes
    [double]$AverageDurationMinutes
    [double]$UtilizationPercentage
    [string[]]$PeakUsageHours

    UtilizationMetrics() {
        $this.DateRange = @{}
        $this.PeakUsageHours = @()
    }

    [void] CalculateUtilization() {
        # Calculate average duration
        if ($this.TotalMeetings -gt 0) {
            $this.AverageDurationMinutes = $this.TotalDurationMinutes / $this.TotalMeetings
        }

        # Calculate utilization percentage (assuming 8-hour work day)
        if ($this.DateRange.StartDate -and $this.DateRange.EndDate) {
            $workingDays = ($this.DateRange.EndDate - $this.DateRange.StartDate).Days + 1
            $totalAvailableMinutes = $workingDays * 8 * 60  # 8 hours per day

            if ($totalAvailableMinutes -gt 0) {
                $this.UtilizationPercentage = [Math]::Round(($this.TotalDurationMinutes / $totalAvailableMinutes) * 100, 2)
            }
        }
    }
}

class AttendeeAnalytics {
    [string]$MeetingId
    [int]$TotalInvited
    [int]$AcceptedCount
    [int]$DeclinedCount
    [int]$TentativeCount
    [int]$NoResponseCount
    [double]$AcceptanceRate

    [void] CalculateAcceptanceRate() {
        if ($this.TotalInvited -gt 0) {
            $this.AcceptanceRate = [Math]::Round(($this.AcceptedCount / $this.TotalInvited) * 100, 2)
        } else {
            $this.AcceptanceRate = 0
        }
    }
}

# Data Transformation Functions

function ConvertTo-ProcessedMeetingData {
    <#
    .SYNOPSIS
    Converts StandardizedMeetingData objects to ProcessedMeetingData objects with timezone normalization.

    .DESCRIPTION
    Transforms raw meeting data from Microsoft Graph API into processed format suitable for analytics.
    Handles timezone conversion to UTC and calculates meeting duration.

    .PARAMETER InputObject
    StandardizedMeetingData object(s) from the GraphAPI module

    .EXAMPLE
    $meetingData | ConvertTo-ProcessedMeetingData
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [ValidateNotNull()]
        $InputObject
    )

    begin {
        Write-Verbose "Starting meeting data processing and timezone conversion"
    }

    process {
        try {
            # Validate input has required properties (more flexible than type checking)
            if (-not ($InputObject.PSObject.Properties.Name -contains 'MeetingId' -and
                      $InputObject.PSObject.Properties.Name -contains 'StartTime' -and
                      $InputObject.PSObject.Properties.Name -contains 'EndTime')) {
                throw [System.ArgumentException]::new("Invalid meeting data. Missing required properties.")
            }

            $processed = [ProcessedMeetingData]::new()

            # Basic properties
            $processed.MeetingId = $InputObject.MeetingId
            $processed.Subject = $InputObject.Subject
            # Organizer mapping (StandardizedMeetingData.Organizer has keys Name, Email)
            if ($InputObject.PSObject.Properties.Name -contains 'Organizer') {
                $processed.OrganizerName  = $InputObject.Organizer.Name
                # Older versions may have Email or EmailAddress; prefer Email
                if ($InputObject.Organizer.PSObject.Properties.Name -contains 'Email') {
                    $processed.OrganizerEmail = $InputObject.Organizer.Email
                } elseif ($InputObject.Organizer.PSObject.Properties.Name -contains 'EmailAddress') {
                    $processed.OrganizerEmail = $InputObject.Organizer.EmailAddress
                }
            }

            # Timezone conversion to UTC using documented patterns
            try {
                # Handle string datetime inputs from StandardizedMeetingData
                $startDateTime = if ($InputObject.StartTime -is [string]) {
                    [DateTime]::Parse($InputObject.StartTime)
                } else {
                    $InputObject.StartTime
                }

                $endDateTime = if ($InputObject.EndTime -is [string]) {
                    [DateTime]::Parse($InputObject.EndTime)
                } else {
                    $InputObject.EndTime
                }

                $processed.StartTimeUtc = $startDateTime.ToUniversalTime()
                $processed.EndTimeUtc = $endDateTime.ToUniversalTime()

                # Ensure DateTime.Kind is set to UTC
                if ($processed.StartTimeUtc.Kind -ne [DateTimeKind]::Utc) {
                    $processed.StartTimeUtc = [DateTime]::SpecifyKind($processed.StartTimeUtc, [DateTimeKind]::Utc)
                }
                if ($processed.EndTimeUtc.Kind -ne [DateTimeKind]::Utc) {
                    $processed.EndTimeUtc = [DateTime]::SpecifyKind($processed.EndTimeUtc, [DateTimeKind]::Utc)
                }
            }
            catch {
                throw [System.InvalidOperationException]::new("Failed to convert meeting times to UTC: $($_.Exception.Message)")
            }

            # Calculate duration
            $processed.CalculateDuration()

            # Meeting room correlation (will be resolved later)
            $processed.MeetingRoomId = if ($InputObject.Location) {
                $InputObject.Location
            } else {
                "unknown"
            }

            # Pass through OnlineMeetingDetails (with enriched metrics) if present
            if ($InputObject.PSObject.Properties.Name -contains 'OnlineMeetingDetails') {
                $processed.OnlineMeetingDetails = $InputObject.OnlineMeetingDetails
            }

            # Process attendee responses using hashtable data from StandardizedMeetingData
            if ($InputObject.InvitationResponses -and $InputObject.InvitationResponses.Count -gt 0) {
                $processed.ResponseStatistics.Accepted = if ($InputObject.InvitationResponses.ContainsKey('Accepted')) { $InputObject.InvitationResponses.Accepted } else { 0 }
                $processed.ResponseStatistics.Declined = if ($InputObject.InvitationResponses.ContainsKey('Declined')) { $InputObject.InvitationResponses.Declined } else { 0 }
                $processed.ResponseStatistics.Tentative = if ($InputObject.InvitationResponses.ContainsKey('TentativelyAccepted')) { $InputObject.InvitationResponses.TentativelyAccepted } else { 0 }
                $processed.ResponseStatistics.NoResponse = if ($InputObject.InvitationResponses.ContainsKey('NotResponded')) { $InputObject.InvitationResponses.NotResponded } else { 0 }

                $processed.AttendeeCount = $processed.ResponseStatistics.Accepted + $processed.ResponseStatistics.Declined + $processed.ResponseStatistics.Tentative + $processed.ResponseStatistics.NoResponse
            } else {
                $processed.AttendeeCount = 0
            }

                # Pass through ActualAttendeeCount if present on input (enriched data path)
                if ($InputObject.PSObject.Properties.Name -contains 'ActualAttendeeCount') {
                    $processed.ActualAttendeeCount = [int]($InputObject.ActualAttendeeCount)
                } else {
                    $processed.ActualAttendeeCount = 0
                }

            return $processed
        }
        catch {
            Write-Error "Error processing meeting data for ID '$($InputObject.MeetingId)': $($_.Exception.Message)" -ErrorAction Stop
        }
    }

    end {
        Write-Verbose "Completed meeting data processing"
    }
}

function Get-AttendeeResponseAnalytics {
    <#
    .SYNOPSIS
    Generates attendee response analytics from processed meeting data.

    .DESCRIPTION
    Creates AttendeeAnalytics objects with response statistics and acceptance rates.

    .PARAMETER InputObject
    ProcessedMeetingData object(s)

    .EXAMPLE
    $processedData | Get-AttendeeResponseAnalytics
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        $InputObject
    )

    begin {
        Write-Verbose "Starting attendee response analytics generation"
    }

    process {
        if ($null -eq $InputObject) {
            return
        }

        try {
            $analytics = [AttendeeAnalytics]::new()

            $analytics.MeetingId = $InputObject.MeetingId
            $analytics.TotalInvited = $InputObject.AttendeeCount
            $analytics.AcceptedCount = $InputObject.ResponseStatistics.Accepted
            $analytics.DeclinedCount = $InputObject.ResponseStatistics.Declined
            $analytics.TentativeCount = $InputObject.ResponseStatistics.Tentative
            $analytics.NoResponseCount = $InputObject.ResponseStatistics.NoResponse

            # Calculate acceptance rate
            $analytics.CalculateAcceptanceRate()

            return $analytics
        }
        catch {
            Write-Error "Error generating attendee analytics for meeting '$($InputObject.MeetingId)': $($_.Exception.Message)" -ErrorAction Stop
        }
    }

    end {
        Write-Verbose "Completed attendee response analytics generation"
    }
}

function Get-MeetingRoomUtilization {
    <#
    .SYNOPSIS
    Calculates meeting room utilization metrics from processed meeting data.

    .DESCRIPTION
    Aggregates meeting data by room to calculate utilization statistics using hashtable optimization.

    .PARAMETER InputObject
    ProcessedMeetingData object(s)

    .EXAMPLE
    $processedData | Get-MeetingRoomUtilization
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        $InputObject
    )

    begin {
        Write-Verbose "Starting meeting room utilization calculation"
        # Use hashtable for performance optimization
        $roomMetrics = @{}
    }

    process {
        if ($null -eq $InputObject) {
            return
        }

        try {
            $roomId = $InputObject.MeetingRoomId

            # Initialize room metrics if not exists
            if (-not $roomMetrics.ContainsKey($roomId)) {
                $roomMetrics[$roomId] = [UtilizationMetrics]::new()
                $roomMetrics[$roomId].MeetingRoomId = $roomId
                $roomMetrics[$roomId].DateRange = @{
                    StartDate = $InputObject.StartTimeUtc.Date
                    EndDate = $InputObject.StartTimeUtc.Date
                }
            }

            # Update metrics
            $metrics = $roomMetrics[$roomId]
            $metrics.TotalMeetings++
            $metrics.TotalDurationMinutes += $InputObject.DurationMinutes

            # Update date range
            if ($InputObject.StartTimeUtc.Date -lt $metrics.DateRange.StartDate) {
                $metrics.DateRange.StartDate = $InputObject.StartTimeUtc.Date
            }
            if ($InputObject.StartTimeUtc.Date -gt $metrics.DateRange.EndDate) {
                $metrics.DateRange.EndDate = $InputObject.StartTimeUtc.Date
            }
        }
        catch {
            Write-Error "Error calculating utilization for room '$($InputObject.MeetingRoomId)': $($_.Exception.Message)" -ErrorAction Continue
        }
    }

    end {
        # Calculate final utilization metrics
        foreach ($metrics in $roomMetrics.Values) {
            $metrics.CalculateUtilization()
        }

        Write-Verbose "Completed meeting room utilization calculation for $($roomMetrics.Count) rooms"
        return $roomMetrics.Values
    }
}

function Resolve-MeetingRoomMapping {
    <#
    .SYNOPSIS
    Resolves meeting room locations to standardized room IDs.

    .DESCRIPTION
    Maps meeting location strings to meeting room ObjectIds using email address or display name matching.

    .PARAMETER MeetingData
    Array of meeting data objects with Location property

    .PARAMETER MeetingRooms
    Array of meeting room objects with ObjectId, DisplayName, and EmailAddress properties

    .EXAMPLE
    Resolve-MeetingRoomMapping -MeetingData $meetings -MeetingRooms $rooms
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [array]$MeetingData,

        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [array]$MeetingRooms
    )

    begin {
        Write-Verbose "Starting meeting room mapping resolution"

        # Create hashtable lookups for performance
        $emailLookup = @{}
        $nameLookup = @{}

        foreach ($room in $MeetingRooms) {
            if ($room.EmailAddress) {
                $emailLookup[$room.EmailAddress.ToLower()] = $room.ObjectId
            }
            if ($room.DisplayName) {
                $nameLookup[$room.DisplayName.ToLower()] = $room.ObjectId
            }
        }

        Write-Verbose "Created lookup tables for $($MeetingRooms.Count) meeting rooms"
    }

    process {
        try {
            $resolvedMeetings = foreach ($meeting in $MeetingData) {
                $resolvedMeeting = $meeting.PSObject.Copy()

                if ($meeting.Location) {
                    $location = $meeting.Location.ToLower()

                    # Try email address match first
                    if ($emailLookup.ContainsKey($location)) {
                        $resolvedMeeting.MeetingRoomId = $emailLookup[$location]
                    }
                    # Try display name match
                    elseif ($nameLookup.ContainsKey($location)) {
                        $resolvedMeeting.MeetingRoomId = $nameLookup[$location]
                    }
                    # Unknown room
                    else {
                        $resolvedMeeting.MeetingRoomId = "unknown"
                        Write-Verbose "Could not resolve meeting room for location: $($meeting.Location)"
                    }
                } else {
                    $resolvedMeeting.MeetingRoomId = "unknown"
                }

                $resolvedMeeting
            }

            return $resolvedMeetings
        }
        catch {
            throw [System.InvalidOperationException]::new("Error resolving meeting room mappings: $($_.Exception.Message)")
        }
    }

    end {
        Write-Verbose "Completed meeting room mapping resolution"
    }
}

# Export module members
Export-ModuleMember -Function @(
    'ConvertTo-ProcessedMeetingData',
    'Get-AttendeeResponseAnalytics',
    'Get-MeetingRoomUtilization',
    'Resolve-MeetingRoomMapping'
) -Cmdlet @() -Variable @() -Alias @()

# Export classes - PowerShell classes are automatically available when module is imported
