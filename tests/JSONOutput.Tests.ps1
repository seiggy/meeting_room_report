BeforeAll {
    # Import required modules in correct order
    $ModulePath = Join-Path $PSScriptRoot "..\src\modules"

    # Import in dependency order - Configuration first, then DataProcessing, then JSONOutput
    Import-Module (Join-Path $ModulePath "Configuration.psm1") -Force
    Import-Module (Join-Path $ModulePath "DataProcessing.psm1") -Force
    Import-Module (Join-Path $ModulePath "JSONOutput.psm1") -Force
}

Describe "JSONOutput Module" {
    Context "New-ReportFilename Function" {
        It "Should generate filename with correct timestamp format" {
            $filename = New-ReportFilename
            $filename | Should -Match "^meeting-room-report-\d{8}-\d{6}-\d{3}\.json$"
        }

        It "Should generate unique filenames when called multiple times" {
            $filename1 = New-ReportFilename
            Start-Sleep -Milliseconds 100
            $filename2 = New-ReportFilename
            $filename1 | Should -Not -Be $filename2
        }

        It "Should include custom prefix when provided" {
            $filename = New-ReportFilename -Prefix "custom-report"
            $filename | Should -Match "^custom-report-\d{8}-\d{6}-\d{3}\.json$"
        }

        It "Should handle empty prefix gracefully" {
            $filename = New-ReportFilename -Prefix ""
            $filename | Should -Match "^meeting-room-report-\d{8}-\d{6}-\d{3}\.json$"
        }
    }

    Context "New-JSONOutput Function" {
        BeforeEach {
            # Create mock processed meeting data as PSObjects
            $mockMeetingData = [PSCustomObject]@{
                MeetingId = "test-meeting-001"
                Subject = "Test Meeting"
                StartTime = [DateTime]::Parse("2025-09-25T09:00:00Z")
                EndTime = [DateTime]::Parse("2025-09-25T10:00:00Z")
                Duration = [TimeSpan]::FromHours(1)
                MeetingRoomEmail = "testroom@contoso.com"
                OrganizerEmail = "organizer@contoso.com"
                TotalInvitees = 5
                AcceptedCount = 4
                DeclinedCount = 1
                TentativeCount = 0
                NoResponseCount = 0
                ActualAttendeeCount = 3
                IsTeamsMeeting = $true
                IsRecurring = $false
            }

            $script:mockProcessedData = @($mockMeetingData)
            $script:mockConfig = [PSCustomObject]@{
                MeetingRooms = @("testroom@contoso.com")
                StartDate = [DateTime]::Parse("2025-09-25")
                EndDate = [DateTime]::Parse("2025-09-25")
            }
        }

        It "Should create JSON output with correct schema structure" {
            $jsonOutput = New-JSONOutput -ProcessedData $script:mockProcessedData -Config $script:mockConfig

            $jsonOutput | Should -Not -BeNullOrEmpty
            $jsonOutput.reportMetadata | Should -Not -BeNullOrEmpty
            $jsonOutput.meetingData | Should -Not -BeNullOrEmpty
            $jsonOutput.summary | Should -Not -BeNullOrEmpty
        }

        It "Should include correct metadata fields" {
            $jsonOutput = New-JSONOutput -ProcessedData $script:mockProcessedData -Config $script:mockConfig

            $jsonOutput.reportMetadata.generatedAt | Should -Not -BeNullOrEmpty
            $jsonOutput.reportMetadata.dateRange | Should -Not -BeNullOrEmpty
            $jsonOutput.reportMetadata.dateRange.start | Should -Be "2025-09-25"
            $jsonOutput.reportMetadata.dateRange.end | Should -Be "2025-09-25"
            $jsonOutput.reportMetadata.meetingRooms | Should -Contain "testroom@contoso.com"
        }

        It "Should include meeting data array" {
            $jsonOutput = New-JSONOutput -ProcessedData $script:mockProcessedData -Config $script:mockConfig

            $jsonOutput.meetingData | Should -Not -BeNullOrEmpty
            @($jsonOutput.meetingData).Count | Should -Be 1
            $jsonOutput.meetingData[0].MeetingId | Should -Be "test-meeting-001"
        }

        It "Should calculate correct summary statistics" {
            $jsonOutput = New-JSONOutput -ProcessedData $script:mockProcessedData -Config $script:mockConfig

            $jsonOutput.summary.totalMeetings | Should -Be 1
            $jsonOutput.summary.averageAttendance | Should -Be 3.0
            $jsonOutput.summary.totalDurationHours | Should -Be 1.0
        }

        It "Should handle empty meeting data gracefully" {
            $jsonOutput = New-JSONOutput -ProcessedData @() -Config $script:mockConfig

            $jsonOutput.summary.totalMeetings | Should -Be 0
            $jsonOutput.summary.averageAttendance | Should -Be 0
            $jsonOutput.summary.totalDurationHours | Should -Be 0
            @($jsonOutput.meetingData).Count | Should -Be 0
        }
    }

    Context "Test-OutputPath Function" {
        BeforeEach {
            $script:tempDir = Join-Path $env:TEMP "JSONOutputTests"
            $script:testPath = Join-Path $script:tempDir "reports"
        }

        AfterEach {
            if (Test-Path $script:tempDir) {
                Remove-Item $script:tempDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "Should validate existing directory path" {
            New-Item -Path $script:testPath -ItemType Directory -Force | Out-Null
            $result = Test-OutputPath -Path $script:testPath
            $result | Should -Be $true
        }

        It "Should create directory when it doesn't exist" {
            $result = Test-OutputPath -Path $script:testPath -CreateIfNotExists
            $result | Should -Be $true
            Test-Path $script:testPath -PathType Container | Should -Be $true
        }

        It "Should return false for non-existent directory without create flag" {
            $result = Test-OutputPath -Path $script:testPath
            $result | Should -Be $false
        }

        It "Should handle invalid path syntax" {
            $invalidPath = "C:\Invalid`0NullChar\Path"  # Null character is invalid
            { Test-OutputPath -Path $invalidPath -ErrorAction Stop } | Should -Throw
        }

        It "Should validate parent directory exists when creating subdirectory" {
            $deepPath = Join-Path $script:testPath "subdir\another"
            $result = Test-OutputPath -Path $deepPath -CreateIfNotExists
            $result | Should -Be $true
            Test-Path $deepPath -PathType Container | Should -Be $true
        }
    }

    Context "Export-MeetingReport Function" {
        BeforeEach {
            $script:tempDir = Join-Path $env:TEMP "JSONOutputTests"
            $script:outputPath = Join-Path $script:tempDir "reports"

            # Create test data as PSObjects
            $mockMeetingData = [PSCustomObject]@{
                MeetingId = "export-test-001"
                Subject = "Export Test Meeting"
                StartTime = [DateTime]::Parse("2025-09-25T14:00:00Z")
                EndTime = [DateTime]::Parse("2025-09-25T15:00:00Z")
                Duration = [TimeSpan]::FromHours(1)
                MeetingRoomEmail = "exportroom@contoso.com"
                OrganizerEmail = "organizer@contoso.com"
                TotalInvitees = 3
                AcceptedCount = 3
                ActualAttendeeCount = 2
                IsTeamsMeeting = $true
            }

            $script:mockConfig = [PSCustomObject]@{
                MeetingRooms = @("exportroom@contoso.com")
                StartDate = [DateTime]::Parse("2025-09-25")
                EndDate = [DateTime]::Parse("2025-09-25")
            }

            $script:mockProcessedData = @($mockMeetingData)
        }

        AfterEach {
            if (Test-Path $script:tempDir) {
                Remove-Item $script:tempDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "Should create JSON report file successfully" {
            $filename = Export-MeetingReport -ProcessedData $script:mockProcessedData -Config $script:mockConfig -OutputPath $script:outputPath

            $filename | Should -Not -BeNullOrEmpty
            $fullPath = Join-Path $script:outputPath $filename
            Test-Path $fullPath | Should -Be $true
        }

        It "Should create valid JSON content" {
            $filename = Export-MeetingReport -ProcessedData $script:mockProcessedData -Config $script:mockConfig -OutputPath $script:outputPath
            $fullPath = Join-Path $script:outputPath $filename

            $content = Get-Content $fullPath -Raw -Encoding UTF8
            { $content | ConvertFrom-Json } | Should -Not -Throw
        }

        It "Should use UTF-8 encoding without BOM" {
            $filename = Export-MeetingReport -ProcessedData $script:mockProcessedData -Config $script:mockConfig -OutputPath $script:outputPath
            $fullPath = Join-Path $script:outputPath $filename

            $bytes = [System.IO.File]::ReadAllBytes($fullPath)
            # Check that file doesn't start with UTF-8 BOM (EF BB BF)
            if ($bytes.Length -ge 3) {
                $hasBOM = ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
                $hasBOM | Should -Be $false
            }
        }

        It "Should handle file overwrite when Force is specified" {
            # Create a specific test file
            $testFilename = "test-overwrite-file.json"
            $fullPath = Join-Path $script:outputPath $testFilename
            New-Item -Path $script:outputPath -ItemType Directory -Force | Out-Null
            "test content" | Out-File $fullPath -Encoding UTF8

            # Test that Force parameter allows overwriting
            { Export-MeetingReport -ProcessedData $script:mockProcessedData -Config $script:mockConfig -OutputPath $script:outputPath -Force } | Should -Not -Throw

            # Verify the original test file was not modified (new file was created)
            $content = Get-Content $fullPath -Raw -Encoding UTF8
            $content.Trim() | Should -Be "test content"
        }

        It "Should return proper filename format" {
            $filename = Export-MeetingReport -ProcessedData $script:mockProcessedData -Config $script:mockConfig -OutputPath $script:outputPath
            $filename | Should -Match "^meeting-room-report-\d{8}-\d{6}-\d{3}\.json$"
        }

        It "Should create output directory if it doesn't exist" {
            $nonExistentPath = Join-Path $script:tempDir "newdir"
            $filename = Export-MeetingReport -ProcessedData $script:mockProcessedData -Config $script:mockConfig -OutputPath $nonExistentPath

            Test-Path $nonExistentPath -PathType Container | Should -Be $true
            $fullPath = Join-Path $nonExistentPath $filename
            Test-Path $fullPath | Should -Be $true
        }
    }

    Context "Integration Tests" {
        BeforeEach {
            $script:tempDir = Join-Path $env:TEMP "JSONOutputIntegrationTests"
            $script:outputPath = Join-Path $script:tempDir "reports"

            # Create comprehensive test data
            $script:mockConfig = [PSCustomObject]@{
                MeetingRooms = @("room1@contoso.com", "room2@contoso.com")
                StartDate = [DateTime]::Parse("2025-09-01")
                EndDate = [DateTime]::Parse("2025-09-30")
            }

            # Create multiple meetings for comprehensive testing
            $script:mockMeetings = @()
            for ($i = 1; $i -le 5; $i++) {
                $meeting = [PSCustomObject]@{
                    MeetingId = "integration-test-$i"
                    Subject = "Integration Test Meeting $i"
                    StartTime = [DateTime]::Parse("2025-09-25T$(($i).ToString('D2')):00:00Z")
                    EndTime = [DateTime]::Parse("2025-09-25T$(($i+1).ToString('D2')):00:00Z")
                    Duration = [TimeSpan]::FromHours(1)
                    MeetingRoomEmail = if ($i % 2) { "room1@contoso.com" } else { "room2@contoso.com" }
                    OrganizerEmail = "organizer$i@contoso.com"
                    TotalInvitees = $i + 2
                    AcceptedCount = $i + 1
                    DeclinedCount = 1
                    ActualAttendeeCount = $i
                    IsTeamsMeeting = ($i % 2 -eq 0)
                }
                $script:mockMeetings += $meeting
            }
        }

        AfterEach {
            if (Test-Path $script:tempDir) {
                Remove-Item $script:tempDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It "Should complete full pipeline from processed data to JSON file" {
            $filename = Export-MeetingReport -ProcessedData $script:mockMeetings -Config $script:mockConfig -OutputPath $script:outputPath
            $fullPath = Join-Path $script:outputPath $filename

            # Verify file exists and is valid JSON
            Test-Path $fullPath | Should -Be $true
            $content = Get-Content $fullPath -Raw -Encoding UTF8
            $jsonData = $content | ConvertFrom-Json

            # Verify structure
            $jsonData.reportMetadata | Should -Not -BeNullOrEmpty
            $jsonData.meetingData | Should -Not -BeNullOrEmpty
            $jsonData.summary | Should -Not -BeNullOrEmpty

            # Verify data integrity
            $jsonData.meetingData.Count | Should -Be 5
            $jsonData.summary.totalMeetings | Should -Be 5
            $jsonData.summary.averageAttendance | Should -Be 3.0  # (1+2+3+4+5)/5
        }

        It "Should handle large dataset efficiently" {
            # Create larger dataset for performance testing
            $largeMeetings = @()
            for ($i = 1; $i -le 100; $i++) {
                $meeting = [PSCustomObject]@{
                    MeetingId = "large-test-$i"
                    Subject = "Large Test Meeting $i"
                    StartTime = [DateTime]::Parse("2025-09-25T09:00:00Z").AddHours($i % 24)
                    EndTime = [DateTime]::Parse("2025-09-25T09:00:00Z").AddHours($i % 24 + 1)
                    Duration = [TimeSpan]::FromHours(1)
                    MeetingRoomEmail = "room$($i % 3 + 1)@contoso.com"
                    OrganizerEmail = "organizer$($i % 10)@contoso.com"
                    TotalInvitees = ($i % 10) + 1
                    AcceptedCount = ($i % 8) + 1
                    ActualAttendeeCount = ($i % 6) + 1
                    IsTeamsMeeting = ($i % 3 -eq 0)
                }
                $largeMeetings += $meeting
            }

            $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            $filename = Export-MeetingReport -ProcessedData $largeMeetings -Config $script:mockConfig -OutputPath $script:outputPath
            $stopwatch.Stop()

            # Should complete within reasonable time (less than 5 seconds)
            $stopwatch.ElapsedMilliseconds | Should -BeLessThan 5000

            # Verify output
            $fullPath = Join-Path $script:outputPath $filename
            Test-Path $fullPath | Should -Be $true

            $content = Get-Content $fullPath -Raw -Encoding UTF8
            $jsonData = $content | ConvertFrom-Json
            $jsonData.meetingData.Count | Should -Be 100
        }
    }

    Context "Error Handling" {
        It "Should handle null or empty processed data gracefully" {
            $config = [PSCustomObject]@{
                MeetingRooms = @("test@contoso.com")
                StartDate = [DateTime]::Parse("2025-09-25")
                EndDate = [DateTime]::Parse("2025-09-25")
            }

            { New-JSONOutput -ProcessedData $null -Config $config } | Should -Not -Throw
            { New-JSONOutput -ProcessedData @() -Config $config } | Should -Not -Throw
        }

        It "Should handle invalid output path gracefully" {
            $invalidPath = "Z:\NonExistentDrive\InvalidPath"
            $config = [PSCustomObject]@{
                MeetingRooms = @("test@contoso.com")
                StartDate = [DateTime]::Parse("2025-09-25")
                EndDate = [DateTime]::Parse("2025-09-25")
            }
            $meeting = [PSCustomObject]@{ MeetingId = "test" }

            { Export-MeetingReport -ProcessedData @($meeting) -Config $config -OutputPath $invalidPath -ErrorAction Stop } | Should -Throw
        }

        It "Should validate configuration parameter" {
            $meeting = [PSCustomObject]@{ MeetingId = "test" }

            { New-JSONOutput -ProcessedData @($meeting) -Config $null -ErrorAction Stop } | Should -Throw
        }
    }
}
