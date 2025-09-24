# Configuration Module Tests
# Following TDD approach - comprehensive tests before implementation

BeforeAll {
    # Import the module under test (will be created)
    $ModulePath = Join-Path $PSScriptRoot ".." "src" "modules" "Configuration.psm1"

    # Test data paths
    $ValidConfigPath = Join-Path $PSScriptRoot "fixtures" "valid-config.json"
    $EmptyRoomsConfigPath = Join-Path $PSScriptRoot "fixtures" "empty-rooms-config.json"
    $InvalidGuidConfigPath = Join-Path $PSScriptRoot "fixtures" "invalid-guid-config.json"
    $InvalidDatesConfigPath = Join-Path $PSScriptRoot "fixtures" "invalid-dates-config.json"
    $MissingFieldsConfigPath = Join-Path $PSScriptRoot "fixtures" "missing-required-fields-config.json"
    $InvalidDateRangeConfigPath = Join-Path $PSScriptRoot "fixtures" "invalid-date-range-config.json"
    $MalformedJsonConfigPath = Join-Path $PSScriptRoot "fixtures" "malformed-json-config.json"
    $NonExistentConfigPath = Join-Path $PSScriptRoot "fixtures" "non-existent-config.json"

    # Schema path
    $SchemaPath = Join-Path $PSScriptRoot ".." "src" "schema" "configuration-schema.json"
}

Describe "Configuration Module" {

    Context "Module Loading" {
        It "Should import the Configuration module without errors" {
            { Import-Module $ModulePath -Force } | Should -Not -Throw
        }

        It "Should export expected functions" {
            $Module = Get-Module -Name "Configuration"
            $Module.ExportedFunctions.Keys | Should -Contain "Read-ConfigurationFile"
            $Module.ExportedFunctions.Keys | Should -Contain "Test-ConfigurationValid"
            $Module.ExportedFunctions.Keys | Should -Contain "New-ConfigurationError"
        }
    }

    Context "JSON Schema Validation" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should validate a valid configuration against schema" {
            $ValidConfig = Get-Content $ValidConfigPath -Raw
            Test-Json -Json $ValidConfig -SchemaFile $SchemaPath | Should -Be $true
        }

        It "Should reject configuration with empty meeting rooms array" {
            $EmptyRoomsConfig = Get-Content $EmptyRoomsConfigPath -Raw
            Test-Json -Json $EmptyRoomsConfig -SchemaFile $SchemaPath | Should -Be $false
        }

        It "Should reject configuration with invalid GUID format" {
            $InvalidGuidConfig = Get-Content $InvalidGuidConfigPath -Raw
            Test-Json -Json $InvalidGuidConfig -SchemaFile $SchemaPath | Should -Be $false
        }

        It "Should reject configuration with missing required fields" {
            $MissingFieldsConfig = Get-Content $MissingFieldsConfigPath -Raw
            Test-Json -Json $MissingFieldsConfig -SchemaFile $SchemaPath | Should -Be $false
        }
    }

    Context "Configuration File Reading" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should successfully read valid configuration file" {
            $Config = Read-ConfigurationFile -Path $ValidConfigPath
            $Config | Should -Not -BeNullOrEmpty
            $Config.meetingRooms | Should -HaveCount 3
            $Config.startDate | Should -Be "2025-09-01"
            $Config.endDate | Should -Be "2025-09-30"
            $Config.outputPath | Should -Be "./reports/"
        }

        It "Should throw meaningful error for non-existent file" {
            { Read-ConfigurationFile -Path $NonExistentConfigPath } | Should -Throw "*file not found*"
        }

        It "Should throw meaningful error for malformed JSON" {
            { Read-ConfigurationFile -Path $MalformedJsonConfigPath } | Should -Throw "*invalid JSON*"
        }

        It "Should return parsed configuration object with correct property types" {
            $Config = Read-ConfigurationFile -Path $ValidConfigPath
            $Config.meetingRooms.GetType().BaseType.Name | Should -Be "Array"
            $Config.startDate | Should -BeOfType [System.String]
            $Config.endDate | Should -BeOfType [System.String]
            $Config.outputPath | Should -BeOfType [System.String]
        }
    }

    Context "Configuration Validation Logic" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should validate a correct configuration object" {
            $Config = Read-ConfigurationFile -Path $ValidConfigPath
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.IsValid | Should -Be $true
            $ValidationResult.Errors | Should -HaveCount 0
        }

        It "Should detect invalid GUID format in meeting rooms" {
            $Config = Read-ConfigurationFile -Path $InvalidGuidConfigPath
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.IsValid | Should -Be $false
            $ValidationResult.Errors | Where-Object { $_ -like "*invalid GUID format*" } | Should -Not -BeNullOrEmpty
        }

        It "Should detect invalid date format" {
            $Config = Read-ConfigurationFile -Path $InvalidDatesConfigPath
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.IsValid | Should -Be $false
            $ValidationResult.Errors | Where-Object { $_ -like "*invalid date format*" } | Should -Not -BeNullOrEmpty
        }

        It "Should detect date range logic errors (startDate > endDate)" {
            $Config = Read-ConfigurationFile -Path $InvalidDateRangeConfigPath
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.IsValid | Should -Be $false
            $ValidationResult.Errors | Where-Object { $_ -like "*start date must be before or equal to end date*" } | Should -Not -BeNullOrEmpty
        }

        It "Should detect empty meeting rooms array" {
            $Config = Read-ConfigurationFile -Path $EmptyRoomsConfigPath
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.IsValid | Should -Be $false
            $ValidationResult.Errors | Where-Object { $_ -like "*at least one meeting room*" } | Should -Not -BeNullOrEmpty
        }

        It "Should validate date bounds (not too far in past or future)" {
            # Test configuration with dates outside reasonable bounds
            $Config = @{
                meetingRooms = @("198e50b8-4666-4efc-b8bd-87415c2b6020")
                startDate = "1900-01-01"  # Too far in past
                endDate = "2100-12-31"    # Too far in future
                outputPath = "./reports/"
            }
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.IsValid | Should -Be $false
            $ValidationResult.Errors | Where-Object { $_ -like "*date out of reasonable range*" } | Should -Not -BeNullOrEmpty
        }
    }

    Context "Error Handling and User Experience" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should provide specific field-level error messages" {
            $Config = Read-ConfigurationFile -Path $InvalidGuidConfigPath
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.Errors | Where-Object { $_ -like "*meetingRooms``[0``]*" } | Should -Not -BeNullOrEmpty
        }

        It "Should provide helpful suggestions for common errors" {
            $Config = Read-ConfigurationFile -Path $InvalidGuidConfigPath
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.Errors | Where-Object { $_ -like "*GUID format should be*" } | Should -Not -BeNullOrEmpty
        }

        It "Should aggregate multiple validation errors" {
            # Create config with multiple issues
            $Config = @{
                meetingRooms = @("invalid-guid", "")  # Invalid GUID and empty string
                startDate = "invalid-date"             # Invalid date format
                endDate = "2025-09-01"                # Valid date but creates invalid range
                outputPath = ""                       # Empty output path
            }
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.IsValid | Should -Be $false
            $ValidationResult.Errors.Count | Should -BeGreaterThan 3  # Multiple errors detected
        }

        It "Should create custom error objects with proper structure" {
            $Error = New-ConfigurationError -Field "meetingRooms[0]" -Message "Invalid GUID format" -Suggestion "Use format: 198e50b8-4666-4efc-b8bd-87415c2b6020"
            $Error.Field | Should -Be "meetingRooms[0]"
            $Error.Message | Should -Be "Invalid GUID format"
            $Error.Suggestion | Should -Be "Use format: 198e50b8-4666-4efc-b8bd-87415c2b6020"
        }
    }

    Context "Integration with File System" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should handle relative paths correctly" {
            $Config = Read-ConfigurationFile -Path $ValidConfigPath
            $Config.outputPath | Should -Be "./reports/"
        }

        It "Should validate output path accessibility" {
            # This test will verify the path can be created/accessed
            $Config = Read-ConfigurationFile -Path $ValidConfigPath
            $ValidationResult = Test-ConfigurationValid -Configuration $Config -CheckFileSystem
            # Should not fail on basic path validation
            $ValidationResult.IsValid | Should -Be $true
        }

        It "Should detect invalid output path characters" {
            $Config = @{
                meetingRooms = @("12345678-1234-1234-1234-123456789abc")
                startDate = "2025-09-01"
                endDate = "2025-09-30"
                outputPath = "C:\Invalid<>Path|Name"  # Invalid path characters
            }
            $ValidationResult = Test-ConfigurationValid -Configuration $Config -CheckFileSystem
            $ValidationResult.IsValid | Should -Be $false
            $ValidationResult.Errors | Where-Object { $_ -like "*invalid path characters*" } | Should -Not -BeNullOrEmpty
        }
    }

    Context "Performance and Edge Cases" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should handle large configuration files efficiently" {
            # Create configuration with many meeting rooms
            $LargeMeetingRoomsList = 1..100 | ForEach-Object {
                [System.Guid]::NewGuid().ToString()
            }
            $LargeConfig = @{
                meetingRooms = $LargeMeetingRoomsList
                startDate = "2025-09-01"
                endDate = "2025-09-30"
                outputPath = "./reports/"
            }

            # Should complete validation within reasonable time
            $StopWatch = [System.Diagnostics.Stopwatch]::StartNew()
            $ValidationResult = Test-ConfigurationValid -Configuration $LargeConfig
            $StopWatch.Stop()

            $ValidationResult.IsValid | Should -Be $true
            $StopWatch.ElapsedMilliseconds | Should -BeLessThan 5000  # Should complete within 5 seconds
        }

        It "Should handle duplicate meeting room IDs" {
            $Config = @{
                meetingRooms = @("12345678-1234-1234-1234-123456789abc", "12345678-1234-1234-1234-123456789abc")
                startDate = "2025-09-01"
                endDate = "2025-09-30"
                outputPath = "./reports/"
            }
            $ValidationResult = Test-ConfigurationValid -Configuration $Config
            $ValidationResult.IsValid | Should -Be $false
            $ValidationResult.Errors | Where-Object { $_ -like "*duplicate meeting room IDs*" } | Should -Not -BeNullOrEmpty
        }
    }
}
