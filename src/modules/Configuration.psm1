# Configuration.psm1
# Meeting Room Analytics Configuration Management Module
# Implements JSON configuration parsing, validation, and error handling

#Requires -Version 7.2

# Import required modules
using namespace System.Collections.Generic
using namespace System.IO

# Define custom classes for configuration management
class ConfigurationError {
    [string]$Field
    [string]$Message
    [string]$Suggestion

    ConfigurationError([string]$Field, [string]$Message, [string]$Suggestion) {
        $this.Field = $Field
        $this.Message = $Message
        $this.Suggestion = $Suggestion
    }

    [string] ToString() {
        return "[$($this.Field)] $($this.Message). $($this.Suggestion)"
    }
}

class ValidationResult {
    [bool]$IsValid
    [List[string]]$Errors

    ValidationResult() {
        $this.IsValid = $true
        $this.Errors = [List[string]]::new()
    }

    [void] AddError([string]$ErrorMessage) {
        $this.Errors.Add($ErrorMessage)
        $this.IsValid = $false
    }
}

# Configuration schema path (relative to module)
$script:SchemaPath = Join-Path $PSScriptRoot ".." "schema" "configuration-schema.json"

<#
.SYNOPSIS
    Reads and parses a JSON configuration file for meeting room analytics.

.DESCRIPTION
    Loads a JSON configuration file, validates its structure, and returns a parsed configuration object.
    Provides comprehensive error handling for file system and JSON parsing issues.

.PARAMETER Path
    Path to the JSON configuration file.

.EXAMPLE
    $Config = Read-ConfigurationFile -Path ".\config.json"

.OUTPUTS
    PSCustomObject representing the parsed configuration.
#>
function Read-ConfigurationFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    Write-Verbose "Reading configuration file: $Path"

    # Check if file exists
    if (-not (Test-Path -Path $Path -PathType Leaf)) {
        throw "Configuration file not found at path: $Path. Please ensure the file exists and the path is correct."
    }

    try {
        # Read file content
        $JsonContent = Get-Content -Path $Path -Raw -Encoding UTF8

        if ([string]::IsNullOrWhiteSpace($JsonContent)) {
            throw "Configuration file is empty: $Path"
        }

        # Validate JSON syntax
        if (-not (Test-Json -Json $JsonContent)) {
            throw "Configuration file contains invalid JSON syntax. Please check the file format and try again."
        }

        # Parse JSON
        $Configuration = $JsonContent | ConvertFrom-Json

        Write-Verbose "Successfully parsed configuration file"
        return $Configuration
    }
    catch [System.ArgumentException] {
        throw "Configuration file contains invalid JSON format: $($_.Exception.Message)"
    }
    catch [System.Management.Automation.RuntimeException] {
        if ($_.Exception.Message -like "*invalid JSON*") {
            throw "Configuration file contains invalid JSON syntax: $($_.Exception.Message)"
        }
        throw
    }
    catch {
        throw "Failed to read configuration file: $($_.Exception.Message)"
    }
}

<#
.SYNOPSIS
    Validates a configuration object against business rules and schema.

.DESCRIPTION
    Performs comprehensive validation of configuration object including:
    - JSON schema validation
    - GUID format validation for meeting room IDs
    - Date format and logic validation
    - File system path validation (optional)
    - Business rule validation

.PARAMETER Configuration
    Configuration object to validate (typically from Read-ConfigurationFile).

.PARAMETER CheckFileSystem
    Whether to perform file system validation for output paths.

.EXAMPLE
    $ValidationResult = Test-ConfigurationValid -Configuration $Config

.OUTPUTS
    ValidationResult object containing IsValid flag and error collection.
#>
function Test-ConfigurationValid {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [PSCustomObject]$Configuration,

        [Parameter(Mandatory = $false)]
        [switch]$CheckFileSystem
    )

    Write-Verbose "Starting configuration validation"
    $Result = [ValidationResult]::new()

    # JSON Schema Validation
    try {
        $JsonString = $Configuration | ConvertTo-Json -Depth 10
        if (Test-Path $script:SchemaPath) {
            $SchemaValid = Test-Json -Json $JsonString -SchemaFile $script:SchemaPath -ErrorAction SilentlyContinue
            if (-not $SchemaValid) {
                $Result.AddError("Configuration does not match required schema. Please check required fields and formats.")
            }
        }
    }
    catch {
        Write-Warning "Schema validation failed: $($_.Exception.Message)"
    }

    # Validate meeting rooms (now support GUID or email address for resource mailbox)
    if ($null -eq $Configuration.meetingRooms -or $Configuration.meetingRooms.Count -eq 0) {
        $Result.AddError("Configuration must include at least one meeting room identifier (GUID or email) in the meetingRooms array.")
    }
    else {
        $GuidPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
        $EmailPattern = '^[^@\s]+@[^@\s]+\.[^@\s]+$'
        $UniqueRooms = [HashSet[string]]::new()

        for ($i = 0; $i -lt $Configuration.meetingRooms.Count; $i++) {
            $RoomIdentifier = $Configuration.meetingRooms[$i]

            if ([string]::IsNullOrWhiteSpace($RoomIdentifier)) {
                $Result.AddError("[meetingRooms[$i]] Meeting room identifier cannot be empty. Provide a GUID (e.g., 198e50b8-4666-4efc-b8bd-87415c2b6020) or an email address (e.g., room1@contoso.com).")
                continue
            }

            if (($RoomIdentifier -notmatch $GuidPattern) -and ($RoomIdentifier -notmatch $EmailPattern)) {
                $Result.AddError("[meetingRooms[$i]] Invalid meeting room identifier: '$RoomIdentifier'. Provide a valid GUID or email address (room@domain.tld).")
            }

            if ($UniqueRooms.Contains($RoomIdentifier)) {
                $Result.AddError("[meetingRooms[$i]] Duplicate meeting room identifiers are not allowed: '$RoomIdentifier'")
            }
            else {
                $UniqueRooms.Add($RoomIdentifier) | Out-Null
            }
        }
    }

    # Validate date formats and logic
    $DatePattern = '^\d{4}-\d{2}-\d{2}$'
    $StartDateValid = $false
    $EndDateValid = $false

    if ([string]::IsNullOrWhiteSpace($Configuration.startDate)) {
        $Result.AddError("[startDate] Start date is required. Date format should be YYYY-MM-DD (e.g., 2025-09-01)")
    }
    elseif ($Configuration.startDate -notmatch $DatePattern) {
        $Result.AddError("[startDate] Invalid date format: '$($Configuration.startDate)'. Date format should be YYYY-MM-DD (e.g., 2025-09-01)")
    }
    else {
        try {
            $StartDate = [DateTime]::ParseExact($Configuration.startDate, 'yyyy-MM-dd', $null)
            $StartDateValid = $true

            # Check reasonable date bounds (not too far in past or future)
            $MinDate = [DateTime]::Now.AddYears(-10)
            $MaxDate = [DateTime]::Now.AddYears(5)

            if ($StartDate -lt $MinDate -or $StartDate -gt $MaxDate) {
                $Result.AddError("[startDate] Date out of reasonable range: '$($Configuration.startDate)'. Please use dates within 10 years past to 5 years future.")
            }
        }
        catch {
            $Result.AddError("[startDate] Invalid date format: '$($Configuration.startDate)'. Please ensure the date is valid (e.g., 2025-09-01)")
        }
    }    if ([string]::IsNullOrWhiteSpace($Configuration.endDate)) {
        $Result.AddError("[endDate] End date is required. Date format should be YYYY-MM-DD (e.g., 2025-09-30)")
    }
    elseif ($Configuration.endDate -notmatch $DatePattern) {
        $Result.AddError("[endDate] Invalid date format: '$($Configuration.endDate)'. Date format should be YYYY-MM-DD (e.g., 2025-09-30)")
    }
    else {
        try {
            $EndDate = [DateTime]::ParseExact($Configuration.endDate, 'yyyy-MM-dd', $null)
            $EndDateValid = $true

            # Check reasonable date bounds
            $MinDate = [DateTime]::Now.AddYears(-10)
            $MaxDate = [DateTime]::Now.AddYears(5)

            if ($EndDate -lt $MinDate -or $EndDate -gt $MaxDate) {
                $Result.AddError("[endDate] Date out of reasonable range: '$($Configuration.endDate)'. Please use dates within 10 years past to 5 years future.")
            }
        }
        catch {
            $Result.AddError("[endDate] Invalid date format: '$($Configuration.endDate)'. Please ensure the date is valid (e.g., 2025-09-30)")
        }
    }

    # Validate date range logic
    if ($StartDateValid -and $EndDateValid) {
        $StartDate = [DateTime]::ParseExact($Configuration.startDate, 'yyyy-MM-dd', $null)
        $EndDate = [DateTime]::ParseExact($Configuration.endDate, 'yyyy-MM-dd', $null)

        if ($StartDate -gt $EndDate) {
            $Result.AddError("[dateRange] Start date must be before or equal to end date. Start: '$($Configuration.startDate)', End: '$($Configuration.endDate)'")
        }
    }

    # Validate optional appRegistration (for application / attendance enrichment scenarios)
    if ($Configuration.PSObject.Properties.Name -contains 'appRegistration' -and $null -ne $Configuration.appRegistration) {
        $app = $Configuration.appRegistration
        $guidPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
        if (-not $app.tenantId -or $app.tenantId -notmatch $guidPattern) {
            $Result.AddError('[appRegistration.tenantId] Must be a valid GUID tenant id')
        }
        if (-not $app.clientId -or $app.clientId -notmatch $guidPattern) {
            $Result.AddError('[appRegistration.clientId] Must be a valid GUID application (client) id')
        }
        # clientSecret may be literal or indirection: __ENV:VAR or __FILE:path
        if (-not $app.clientSecret) {
            $Result.AddError('[appRegistration.clientSecret] Client secret (or indirection placeholder) is required')
        }
        if ($app.policyName -and ($app.policyName.Length -lt 3)) {
            $Result.AddError('[appRegistration.policyName] If provided, policyName must be at least 3 characters')
        }
    }

    # Validate output path
    if ([string]::IsNullOrWhiteSpace($Configuration.outputPath)) {
        $Result.AddError("[outputPath] Output path cannot be empty. Please specify a directory path (e.g., './reports/' or 'C:\Reports\')")
    }
    elseif ($CheckFileSystem) {
        try {
            # Check for invalid path characters
            $InvalidChars = [IO.Path]::GetInvalidPathChars()
            $HasInvalidChars = $false
            foreach ($char in $InvalidChars) {
                if ($Configuration.outputPath.Contains($char)) {
                    $HasInvalidChars = $true
                    break
                }
            }

            if ($HasInvalidChars) {
                $Result.AddError("[outputPath] Output path contains invalid path characters: '$($Configuration.outputPath)'. Please use valid directory path format.")
            }
        }
        catch {
            $Result.AddError("[outputPath] Invalid output path: '$($Configuration.outputPath)'. Error: $($_.Exception.Message)")
        }
    }

    Write-Verbose "Configuration validation completed. Valid: $($Result.IsValid), Errors: $($Result.Errors.Count)"
    return $Result
}

<#
.SYNOPSIS
    Creates a structured configuration error object.

.DESCRIPTION
    Helper function to create standardized error objects for configuration validation.

.PARAMETER Field
    The configuration field that has an error.

.PARAMETER Message
    The error message describing the issue.

.PARAMETER Suggestion
    A helpful suggestion for resolving the error.

.EXAMPLE
    $Error = New-ConfigurationError -Field "meetingRooms[0]" -Message "Invalid GUID" -Suggestion "Use format: 198e50b8-4666-4efc-b8bd-87415c2b6020"

.OUTPUTS
    ConfigurationError object with structured error information.
#>
function New-ConfigurationError {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Field,

        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter(Mandatory = $false)]
        [string]$Suggestion = ""
    )

    return [ConfigurationError]::new($Field, $Message, $Suggestion)
}

# Export public functions
Export-ModuleMember -Function @(
    'Read-ConfigurationFile',
    'Test-ConfigurationValid',
    'New-ConfigurationError'
)
