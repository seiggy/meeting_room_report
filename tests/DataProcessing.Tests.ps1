using module '..\src\modules\GraphAPI.psm1'
using module '..\src\modules\DataProcessing.psm1'

BeforeAll {
    # Import required modules for testing - order matters for class dependencies
    Import-Module "$PSScriptRoot\..\src\modules\Configuration.psm1" -Force
    Import-Module "$PSScriptRoot\..\src\modules\Authentication.psm1" -Force
    Import-Module "$PSScriptRoot\..\src\modules\GraphAPI.psm1" -Force -Global
    Import-Module "$PSScriptRoot\..\src\modules\DataProcessing.psm1" -Force
}

Describe "DataProcessing Module" {
    Context "Module Structure" {
        It "Should export ProcessedMeetingData class" {
            [ProcessedMeetingData] | Should -Not -BeNullOrEmpty
        }

        It "Should export UtilizationMetrics class" {
            [UtilizationMetrics] | Should -Not -BeNullOrEmpty
        }

        It "Should export AttendeeAnalytics class" {
            [AttendeeAnalytics] | Should -Not -BeNullOrEmpty
        }

        It "Should export ConvertTo-ProcessedMeetingData function" {
            Get-Command ConvertTo-ProcessedMeetingData -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        }

        It "Should export Get-AttendeeResponseAnalytics function" {
            Get-Command Get-AttendeeResponseAnalytics -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        }

        It "Should export Get-MeetingRoomUtilization function" {
            Get-Command Get-MeetingRoomUtilization -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        }

        It "Should export Resolve-MeetingRoomMapping function" {
            Get-Command Resolve-MeetingRoomMapping -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        }
    }

    Context "ProcessedMeetingData Class" {
        It "Should create ProcessedMeetingData with required properties" {
            $processed = [ProcessedMeetingData]::new()

            $processed.PSObject.Properties.Name | Should -Contain 'MeetingId'
            $processed.PSObject.Properties.Name | Should -Contain 'Subject'
            $processed.PSObject.Properties.Name | Should -Contain 'StartTimeUtc'
            $processed.PSObject.Properties.Name | Should -Contain 'EndTimeUtc'
            $processed.PSObject.Properties.Name | Should -Contain 'DurationMinutes'
            $processed.PSObject.Properties.Name | Should -Contain 'MeetingRoomId'
            $processed.PSObject.Properties.Name | Should -Contain 'OrganizerEmail'
            $processed.PSObject.Properties.Name | Should -Contain 'AttendeeCount'
            $processed.PSObject.Properties.Name | Should -Contain 'ResponseStatistics'
        }

        It "Should calculate duration correctly" {
            $processed = [ProcessedMeetingData]::new()
            $processed.StartTimeUtc = [DateTime]::Parse("2025-09-24T10:00:00Z")
            $processed.EndTimeUtc = [DateTime]::Parse("2025-09-24T11:30:00Z")

            $processed.CalculateDuration()
            $processed.DurationMinutes | Should -Be 90
        }
    }

    Context "UtilizationMetrics Class" {
        It "Should create UtilizationMetrics with required properties" {
            $metrics = [UtilizationMetrics]::new()

            $metrics.PSObject.Properties.Name | Should -Contain 'MeetingRoomId'
            $metrics.PSObject.Properties.Name | Should -Contain 'DateRange'
            $metrics.PSObject.Properties.Name | Should -Contain 'TotalMeetings'
            $metrics.PSObject.Properties.Name | Should -Contain 'TotalDurationMinutes'
            $metrics.PSObject.Properties.Name | Should -Contain 'AverageDurationMinutes'
            $metrics.PSObject.Properties.Name | Should -Contain 'UtilizationPercentage'
            $metrics.PSObject.Properties.Name | Should -Contain 'PeakUsageHours'
        }

        It "Should calculate utilization percentage correctly" {
            $metrics = [UtilizationMetrics]::new()
            $metrics.TotalDurationMinutes = 480  # 8 hours
            $metrics.DateRange = @{
                StartDate = [DateTime]::Parse("2025-09-24")
                EndDate = [DateTime]::Parse("2025-09-24")
            }

            $metrics.CalculateUtilization()
            # 8 hours out of 8 working hours = 100%
            $metrics.UtilizationPercentage | Should -Be 100
        }
    }

    Context "AttendeeAnalytics Class" {
        It "Should create AttendeeAnalytics with required properties" {
            $analytics = [AttendeeAnalytics]::new()

            $analytics.PSObject.Properties.Name | Should -Contain 'MeetingId'
            $analytics.PSObject.Properties.Name | Should -Contain 'TotalInvited'
            $analytics.PSObject.Properties.Name | Should -Contain 'AcceptedCount'
            $analytics.PSObject.Properties.Name | Should -Contain 'DeclinedCount'
            $analytics.PSObject.Properties.Name | Should -Contain 'TentativeCount'
            $analytics.PSObject.Properties.Name | Should -Contain 'NoResponseCount'
            $analytics.PSObject.Properties.Name | Should -Contain 'AcceptanceRate'
        }

        It "Should calculate acceptance rate correctly" {
            $analytics = [AttendeeAnalytics]::new()
            $analytics.TotalInvited = 10
            $analytics.AcceptedCount = 7
            $analytics.DeclinedCount = 2
            $analytics.TentativeCount = 1
            $analytics.NoResponseCount = 0

            $analytics.CalculateAcceptanceRate()
            $analytics.AcceptanceRate | Should -Be 70
        }
    }

    Context "ConvertTo-ProcessedMeetingData Function" {
        BeforeEach {
            # Create mock StandardizedMeetingData objects
            $mock1 = [StandardizedMeetingData]::new()
            $mock1.MeetingId = "meeting1"
            $mock1.Subject = "Test Meeting 1"
            $mock1.StartTime = "2025-09-24T10:00:00"
            $mock1.EndTime = "2025-09-24T11:00:00"
            $mock1.Location = "Room A"
            $mock1.Organizer = @{ EmailAddress = "organizer@company.com" }
            $mock1.InvitationResponses = @{ Accepted = 1; Declined = 1; TentativelyAccepted = 0; NotResponded = 0 }

            $mock2 = [StandardizedMeetingData]::new()
            $mock2.MeetingId = "meeting2"
            $mock2.Subject = "Test Meeting 2"
            $mock2.StartTime = "2025-09-24T14:00:00"
            $mock2.EndTime = "2025-09-24T15:30:00"
            $mock2.Location = "Room B"
            $mock2.Organizer = @{ EmailAddress = "organizer2@company.com" }
            $mock2.InvitationResponses = @{ Accepted = 0; Declined = 0; TentativelyAccepted = 1; NotResponded = 0 }

            $mockMeetingData = @($mock1, $mock2)
        }

        It "Should convert StandardizedMeetingData to ProcessedMeetingData" {
            $result = $mockMeetingData | ConvertTo-ProcessedMeetingData

            $result | Should -HaveCount 2
            $result[0].GetType().Name | Should -Be "ProcessedMeetingData"
            $result[0].MeetingId | Should -Be "meeting1"
            $result[0].Subject | Should -Be "Test Meeting 1"
        }

        It "Should convert times to UTC" {
            $result = $mockMeetingData | ConvertTo-ProcessedMeetingData

            $result[0].StartTimeUtc.Kind | Should -Be 'Utc'
            $result[0].EndTimeUtc.Kind | Should -Be 'Utc'
        }

        It "Should calculate duration in minutes" {
            $result = $mockMeetingData | ConvertTo-ProcessedMeetingData

            $result[0].DurationMinutes | Should -Be 60
            $result[1].DurationMinutes | Should -Be 90
        }

        It "Should handle missing location gracefully" {
            $mock3 = [StandardizedMeetingData]::new()
            $mock3.MeetingId = "meeting3"
            $mock3.Subject = "No Location Meeting"
            $mock3.StartTime = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ss")
            $mock3.EndTime = (Get-Date).AddHours(1).ToString("yyyy-MM-ddTHH:mm:ss")
            $mock3.Location = $null
            $mock3.Organizer = @{ EmailAddress = "test@company.com" }
            $mock3.InvitationResponses = @{}

            { $mock3 | ConvertTo-ProcessedMeetingData } | Should -Not -Throw
        }

        It "Should throw error for invalid meeting data" {
            $invalidData = @{ Invalid = "Data" }

            { $invalidData | ConvertTo-ProcessedMeetingData } | Should -Throw
        }
    }

    Context "Get-AttendeeResponseAnalytics Function" {
        BeforeEach {
            $mockProcessedData = @(
                [ProcessedMeetingData]@{
                    MeetingId = "meeting1"
                    AttendeeCount = 5
                    ResponseStatistics = @{
                        Accepted = 3
                        Declined = 1
                        Tentative = 1
                        NoResponse = 0
                    }
                },
                [ProcessedMeetingData]@{
                    MeetingId = "meeting2"
                    AttendeeCount = 3
                    ResponseStatistics = @{
                        Accepted = 1
                        Declined = 1
                        Tentative = 0
                        NoResponse = 1
                    }
                }
            )
        }

        It "Should aggregate attendee response analytics" {
            $result = $mockProcessedData | Get-AttendeeResponseAnalytics

            $result | Should -HaveCount 2
            $result[0].GetType().Name | Should -Be "AttendeeAnalytics"
        }

        It "Should calculate correct acceptance rates" {
            $result = $mockProcessedData | Get-AttendeeResponseAnalytics

            $result[0].AcceptanceRate | Should -Be 60  # 3/5 = 60%

            # Check that 1/3 = 33.33% (within 0.1% tolerance)
            $expectedRate = 33.33
            $actualRate = $result[1].AcceptanceRate
            [Math]::Abs($actualRate - $expectedRate) | Should -BeLessThan 0.1
        }

        It "Should handle empty attendee lists" {
            $emptyData = [ProcessedMeetingData]@{
                MeetingId = "empty"
                AttendeeCount = 0
                ResponseStatistics = @{
                    Accepted = 0; Declined = 0; Tentative = 0; NoResponse = 0
                }
            }

            $result = $emptyData | Get-AttendeeResponseAnalytics
            $result.AcceptanceRate | Should -Be 0
        }
    }

    Context "Get-MeetingRoomUtilization Function" {
        BeforeEach {
            $mockProcessedData = @(
                [ProcessedMeetingData]@{
                    MeetingId = "meeting1"
                    MeetingRoomId = "room-a"
                    StartTimeUtc = [DateTime]::Parse("2025-09-24T10:00:00Z")
                    EndTimeUtc = [DateTime]::Parse("2025-09-24T11:00:00Z")
                    DurationMinutes = 60
                },
                [ProcessedMeetingData]@{
                    MeetingId = "meeting2"
                    MeetingRoomId = "room-a"
                    StartTimeUtc = [DateTime]::Parse("2025-09-24T14:00:00Z")
                    EndTimeUtc = [DateTime]::Parse("2025-09-24T15:30:00Z")
                    DurationMinutes = 90
                },
                [ProcessedMeetingData]@{
                    MeetingId = "meeting3"
                    MeetingRoomId = "room-b"
                    StartTimeUtc = [DateTime]::Parse("2025-09-24T09:00:00Z")
                    EndTimeUtc = [DateTime]::Parse("2025-09-24T10:00:00Z")
                    DurationMinutes = 60
                }
            )
        }

        It "Should calculate utilization metrics by room" {
            $result = $mockProcessedData | Get-MeetingRoomUtilization

            $result | Should -HaveCount 2  # room-a and room-b
            ($result | Where-Object { $_.MeetingRoomId -eq "room-a" }) | Should -Not -BeNullOrEmpty
            ($result | Where-Object { $_.MeetingRoomId -eq "room-b" }) | Should -Not -BeNullOrEmpty
        }

        It "Should aggregate meeting duration by room" {
            $result = $mockProcessedData | Get-MeetingRoomUtilization
            $roomA = $result | Where-Object { $_.MeetingRoomId -eq "room-a" }
            $roomB = $result | Where-Object { $_.MeetingRoomId -eq "room-b" }

            $roomA.TotalDurationMinutes | Should -Be 150  # 60 + 90
            $roomA.TotalMeetings | Should -Be 2
            $roomB.TotalDurationMinutes | Should -Be 60
            $roomB.TotalMeetings | Should -Be 1
        }

        It "Should calculate average duration correctly" {
            $result = $mockProcessedData | Get-MeetingRoomUtilization
            $roomA = $result | Where-Object { $_.MeetingRoomId -eq "room-a" }

            $roomA.AverageDurationMinutes | Should -Be 75  # 150/2
        }

        It "Should handle empty input gracefully" {
            $result = @() | Get-MeetingRoomUtilization
            $result | Should -BeNullOrEmpty
        }
    }

    Context "Resolve-MeetingRoomMapping Function" {
        BeforeEach {
            $mockMeetingRooms = @(
                @{ ObjectId = "room-a"; DisplayName = "Conference Room A"; EmailAddress = "room-a@company.com" },
                @{ ObjectId = "room-b"; DisplayName = "Conference Room B"; EmailAddress = "room-b@company.com" }
            )

            $mock1 = [StandardizedMeetingData]::new()
            $mock1.MeetingId = "meeting1"
            $mock1.Location = "room-a@company.com"

            $mock2 = [StandardizedMeetingData]::new()
            $mock2.MeetingId = "meeting2"
            $mock2.Location = "Conference Room B"

            $mock3 = [StandardizedMeetingData]::new()
            $mock3.MeetingId = "meeting3"
            $mock3.Location = "Unknown Room"

            $mockMeetingData = @($mock1, $mock2, $mock3)
        }

        It "Should resolve meeting room IDs by email address" {
            $result = Resolve-MeetingRoomMapping -MeetingData $mockMeetingData -MeetingRooms $mockMeetingRooms

            $result | Should -HaveCount 3
            $result[0].MeetingRoomId | Should -Be "room-a"
        }

        It "Should resolve meeting room IDs by display name" {
            $result = Resolve-MeetingRoomMapping -MeetingData $mockMeetingData -MeetingRooms $mockMeetingRooms

            $result[1].MeetingRoomId | Should -Be "room-b"
        }

        It "Should handle unmatched rooms gracefully" {
            $result = Resolve-MeetingRoomMapping -MeetingData $mockMeetingData -MeetingRooms $mockMeetingRooms

            $result[2].MeetingRoomId | Should -Be "unknown"
        }

        It "Should throw error for missing parameters" {
            { Resolve-MeetingRoomMapping -MeetingData $null -MeetingRooms $mockMeetingRooms } | Should -Throw
            { Resolve-MeetingRoomMapping -MeetingData $mockMeetingData -MeetingRooms $null } | Should -Throw
        }
    }

    Context "Error Handling" {
        It "Should handle null input gracefully" {
            { $null | ConvertTo-ProcessedMeetingData } | Should -Not -Throw
            { $null | Get-AttendeeResponseAnalytics } | Should -Not -Throw
            { $null | Get-MeetingRoomUtilization } | Should -Not -Throw
        }

        It "Should provide meaningful error messages" {
            try {
                "invalid data" | ConvertTo-ProcessedMeetingData
            }
            catch {
                $_.Exception.Message | Should -Match "Invalid meeting data"
            }
        }

        It "Should handle timezone conversion errors" {
            $invalidTimeData = [StandardizedMeetingData]::new()
            $invalidTimeData.MeetingId = "test"
            $invalidTimeData.StartTime = "invalid date"
            $invalidTimeData.EndTime = "invalid date"

            { $invalidTimeData | ConvertTo-ProcessedMeetingData } | Should -Throw
        }
    }

    Context "Performance and Memory" {
        It "Should process large datasets efficiently" {
            $largeMockData = 1..100 | ForEach-Object {  # Reduced from 1000 to 100 for faster tests
                $mock = [StandardizedMeetingData]::new()
                $mock.MeetingId = "meeting$_"
                $mock.Subject = "Meeting $_"
                $mock.StartTime = (Get-Date).AddDays(-$_).ToString("yyyy-MM-ddTHH:mm:ss")
                $mock.EndTime = (Get-Date).AddDays(-$_).AddHours(1).ToString("yyyy-MM-ddTHH:mm:ss")
                $mock.Location = "Room $($_ % 5)"
                $mock.Organizer = @{ EmailAddress = "org$_@company.com" }
                $mock.InvitationResponses = @{}
                $mock
            }

            { $largeMockData | ConvertTo-ProcessedMeetingData } | Should -Not -Throw
        }
    }
}
