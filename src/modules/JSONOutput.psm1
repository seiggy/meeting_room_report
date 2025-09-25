<#
.SYNOPSIS
    JSON Output Module for Meeting Room Analytics Tool

.DESCRIPTION
    This module provides functionality to generate JSON reports from processed meeting data.
    It handles report generation, file output, and standardized JSON formatting with UTF-8 encoding.

.NOTES
    Version: 1.0.0
    Author: Meeting Room Analytics Tool
    Dependencies: DataProcessing.psm1, Configuration.psm1
#>

# Functions will be exported at the end of the module

<#
.SYNOPSIS
    Creates a timestamped filename for meeting room reports

.DESCRIPTION
    Creates a unique filename with timestamp in format: prefix-YYYYMMDD-HHMMSS.json
    Default prefix is "meeting-room-report"

.PARAMETER Prefix
    Optional prefix for the filename. Defaults to "meeting-room-report"

.EXAMPLE
    New-ReportFilename
    # Returns: meeting-room-report-20250925-143052.json

.EXAMPLE
    New-ReportFilename -Prefix "quarterly-report"
    # Returns: quarterly-report-20250925-143052.json
#>
function New-ReportFilename {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [string]$Prefix = "meeting-room-report"
    )

    try {
        # Handle empty prefix
        if ([string]::IsNullOrWhiteSpace($Prefix)) {
            $Prefix = "meeting-room-report"
        }

        # Generate timestamp in filename-safe format with milliseconds for uniqueness
        $timestamp = Get-Date -Format "yyyyMMdd-HHmmss-fff"

        # Construct filename
        $filename = "$Prefix-$timestamp.json"

        Write-Verbose "Generated filename: $filename"
        return $filename
    }
    catch {
        Write-Error "Failed to generate report filename: $($_.Exception.Message)"
        throw
    }
}

<#
.SYNOPSIS
    Creates standardized JSON output structure from processed meeting data

.DESCRIPTION
    Generates a JSON object with metadata, meeting data, and summary statistics
    following the standardized schema for meeting room analytics reports

.PARAMETER ProcessedData
    Array of ProcessedMeetingData objects from DataProcessing module

.PARAMETER Config
    Configuration object containing meeting rooms and date range information

.EXAMPLE
    $jsonOutput = New-JSONOutput -ProcessedData $processedMeetings -Config $config
#>
function New-JSONOutput {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [AllowEmptyCollection()]
        [AllowNull()]
        [PSObject[]]$ProcessedData,

        [Parameter(Mandatory = $true)]
        [PSObject]$Config
    )

    try {
        if ($null -eq $Config) {
            throw "Configuration parameter cannot be null"
        }

        # Ensure ProcessedData is not null
        if ($null -eq $ProcessedData) {
            $ProcessedData = @()
        }

        # Generate report metadata
        # Normalize date values (config may store them as strings already in yyyy-MM-dd format)
        $startValue = $Config.StartDate
        $endValue = $Config.EndDate
        try {
            if ($null -ne $startValue -and -not [string]::IsNullOrWhiteSpace($startValue)) {
                $startDt = [DateTime]::Parse($startValue)
                $startValue = $startDt.ToString('yyyy-MM-dd')
            }
        } catch { }
        try {
            if ($null -ne $endValue -and -not [string]::IsNullOrWhiteSpace($endValue)) {
                $endDt = [DateTime]::Parse($endValue)
                $endValue = $endDt.ToString('yyyy-MM-dd')
            }
        } catch { }

        $metadata = @{
            generatedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
            dateRange   = @{
                start = $startValue
                end   = $endValue
            }
            meetingRooms = $Config.MeetingRooms
        }

        # Calculate summary statistics
        $totalMeetings = $ProcessedData.Count
        $averageAttendance = if ($totalMeetings -gt 0) {
            ($ProcessedData | Measure-Object -Property ActualAttendeeCount -Average).Average
        } else {
            0
        }
        $totalDurationHours = if ($totalMeetings -gt 0) {
            ($ProcessedData | Measure-Object -Property { $_.Duration.TotalHours } -Sum).Sum
        } else {
            0
        }

        $summary = @{
            totalMeetings = $totalMeetings
            averageAttendance = [Math]::Round($averageAttendance, 1)
            totalDurationHours = [Math]::Round($totalDurationHours, 1)
        }

        # Create complete JSON structure
        $jsonOutput = @{
            reportMetadata = $metadata
            meetingData = @($ProcessedData)  # Ensure it's always an array
            summary = $summary
        }

        Write-Verbose "Created JSON output with $totalMeetings meetings"
        return $jsonOutput
    }
    catch {
        Write-Error "Failed to create JSON output: $($_.Exception.Message)"
        throw
    }
}

<#
.SYNOPSIS
    Validates and optionally creates output directory path

.DESCRIPTION
    Tests if the specified path exists and is a valid directory.
    Optionally creates the directory if it doesn't exist.

.PARAMETER Path
    Directory path to validate

.PARAMETER CreateIfNotExists
    Switch to create directory if it doesn't exist

.EXAMPLE
    Test-OutputPath -Path "C:\Reports" -CreateIfNotExists
    # Returns: $true and creates directory if needed
#>
function Test-OutputPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $false)]
        [switch]$CreateIfNotExists
    )

    try {
        # Validate path syntax
        if ([string]::IsNullOrWhiteSpace($Path)) {
            throw "Path cannot be null or empty"
        }

        # Validate path syntax using .NET method
        try {
            [System.IO.Path]::GetFullPath($Path) | Out-Null
        }
        catch {
            throw "Invalid path syntax: $Path"
        }

        # Test if path exists
        if (Test-Path -Path $Path -PathType Container) {
            Write-Verbose "Output path exists: $Path"
            return $true
        }

        # Create directory if requested
        if ($CreateIfNotExists) {
            try {
                New-Item -Path $Path -ItemType Directory -Force | Out-Null
                Write-Verbose "Created output directory: $Path"
                return $true
            }
            catch {
                Write-Error "Failed to create directory '$Path': $($_.Exception.Message)"
                throw
            }
        }

        # Path doesn't exist and not creating
        Write-Verbose "Output path does not exist: $Path"
        return $false
    }
    catch {
        Write-Error "Failed to validate output path '$Path': $($_.Exception.Message)"
        throw
    }
}

<#
.SYNOPSIS
    Exports processed meeting data to a JSON report file

.DESCRIPTION
    Creates a complete JSON report file with processed meeting data using
    standardized formatting and UTF-8 encoding without BOM

.PARAMETER ProcessedData
    Array of ProcessedMeetingData objects to include in the report

.PARAMETER Config
    Configuration object with meeting rooms and date range

.PARAMETER OutputPath
    Directory path where the JSON file will be created

.PARAMETER Force
    Switch to overwrite existing files

.EXAMPLE
    $filename = Export-MeetingReport -ProcessedData $meetings -Config $config -OutputPath "C:\Reports"
    # Returns: meeting-room-report-20250925-143052.json
#>
function Export-MeetingReport {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [PSObject[]]$ProcessedData,

        [Parameter(Mandatory = $true)]
        [PSObject]$Config,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath,

        [Parameter(Mandatory = $false)]
        [switch]$Force
    )

    try {
        # Validate and create output directory
        $pathValid = Test-OutputPath -Path $OutputPath -CreateIfNotExists
        if (-not $pathValid) {
            throw "Cannot create or access output path: $OutputPath"
        }

        # Generate unique filename
        $filename = New-ReportFilename
        $fullPath = Join-Path $OutputPath $filename

        # Check for existing file if not forcing overwrite
        if ((Test-Path $fullPath) -and -not $Force) {
            # Generate new filename to avoid conflict
            Start-Sleep -Milliseconds 1000  # Ensure different timestamp
            $filename = New-ReportFilename
            $fullPath = Join-Path $OutputPath $filename
        }

        # Create JSON output structure
        $jsonOutput = New-JSONOutput -ProcessedData $ProcessedData -Config $Config

        # Convert to JSON with proper formatting
        $jsonString = $jsonOutput | ConvertTo-Json -Depth 10 -Compress:$false

        # Export to file with UTF-8 encoding without BOM
        $jsonString | Out-File -FilePath $fullPath -Encoding UTF8NoBOM -Force:$Force

        Write-Verbose "Exported meeting report to: $fullPath"
        Write-Information "Meeting report saved: $filename" -InformationAction Continue

        return $filename
    }
    catch {
        Write-Error "Failed to export meeting report: $($_.Exception.Message)"
        throw
    }
}

# Export functions
Export-ModuleMember -Function @(
    'New-ReportFilename',
    'New-JSONOutput',
    'Export-MeetingReport',
    'Test-OutputPath'
)
