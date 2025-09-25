# GraphAPI.Tests.ps1
# Test Suite for Microsoft Graph API Connection and Data Retrieval Module
# Tests calendar event retrieval, meeting metadata extraction, and API response parsing

#Requires -Version 7.2
#Requires -Modules @{ ModuleName = "Pester"; ModuleVersion = "5.3.0" }

BeforeAll {
    # Import required modules
    Import-Module Microsoft.Graph.Calendar -Force -ErrorAction SilentlyContinue
    Import-Module Microsoft.Graph.Users -Force -ErrorAction SilentlyContinue

    # Set module path
    $ModulePath = Join-Path $PSScriptRoot ".." "src" "modules" "GraphAPI.psm1"

    # Test meeting room IDs from configuration
    $script:TestMeetingRoomIds = @(
        "198e50b8-4666-4efc-b8bd-87415c2b6020",
        "9cdf4571-e7f2-4925-8b4c-f6d884a22342",
        "9d6ca463-96ef-4d4a-aee1-15ad9302f7d1"
    )

    # Test date ranges
    $script:TestStartDate = "2025-09-01"
    $script:TestEndDate = "2025-09-30"

    # Mock Graph API response data
    $script:MockCalendarEvent = @{
        Id = "AAMkAGE3ODJlNzMwLTExYTctNGJjYy05NzM0LTI5MjEyYzE2MDRkOQBGAAAAAAC9RxWOz_hzSpSbkBKhBNc4BwBD1q1Cs0q_S6-3UaOvt6dQAAAAAAENAABD1q1Cs0q_S6-3UaOvt6dQAAAKYrOdAAA="
        Subject = "Weekly Team Meeting"
        Start = @{
            DateTime = "2025-09-23T09:00:00.0000000"
            TimeZone = "UTC"
        }
        End = @{
            DateTime = "2025-09-23T10:00:00.0000000"
            TimeZone = "UTC"
        }
        Organizer = @{
            EmailAddress = @{
                Name = "John Doe"
                Address = "john.doe@company.com"
            }
        }
        Location = @{
            DisplayName = "Conference Room A"
            Address = @{
                Street = "123 Business Ave"
                City = "Seattle"
                State = "WA"
                CountryOrRegion = "US"
                PostalCode = "98101"
            }
        }
        Attendees = @(
            @{
                Type = "required"
                EmailAddress = @{
                    Name = "Jane Smith"
                    Address = "jane.smith@company.com"
                }
                Status = @{
                    Response = "accepted"
                    Time = "2025-09-20T15:30:00.000Z"
                }
            },
            @{
                Type = "required"
                EmailAddress = @{
                    Name = "Bob Johnson"
                    Address = "bob.johnson@company.com"
                }
                Status = @{
                    Response = "declined"
                    Time = "2025-09-20T16:45:00.000Z"
                }
            },
            @{
                Type = "optional"
                EmailAddress = @{
                    Name = "Alice Brown"
                    Address = "alice.brown@company.com"
                }
                Status = @{
                    Response = "tentativelyAccepted"
                    Time = "2025-09-21T08:15:00.000Z"
                }
            },
            @{
                Type = "required"
                EmailAddress = @{
                    Name = "Mike Wilson"
                    Address = "mike.wilson@company.com"
                }
                Status = @{
                    Response = "notResponded"
                    Time = $null
                }
            }
        )
        IsOnlineMeeting = $true
        OnlineMeetingProvider = "teamsForBusiness"
        OnlineMeeting = @{
            JoinUrl = "https://teams.microsoft.com/l/meetup-join/19%3ameeting_example"
            ConferenceId = "123456789"
            TollNumber = "+1-555-0123"
            TollFreeNumbers = @("+1-800-555-0123")
        }
    }

    # Mock multiple events response
    $script:MockCalendarEvents = @($script:MockCalendarEvent, @{
        Id = "BBMkAGE3ODJlNzMwLTExYTctNGJjYy05NzM0LTI5MjEyYzE2MDRkOQBGAAAAAAC9RxWOz_hzSpSbkBKhBNc4BwBD1q1Cs0q_S6-3UaOvt6dQAAAAAAENAABD1q1Cs0q_S6-3UaOvt6dQAAAKYrOeAAA="
        Subject = "Project Review"
        Start = @{
            DateTime = "2025-09-24T14:00:00.0000000"
            TimeZone = "UTC"
        }
        End = @{
            DateTime = "2025-09-24T15:30:00.0000000"
            TimeZone = "UTC"
        }
        Organizer = @{
            EmailAddress = @{
                Name = "Sarah Davis"
                Address = "sarah.davis@company.com"
            }
        }
        Location = @{
            DisplayName = "Conference Room B"
        }
        Attendees = @(
            @{
                Type = "required"
                EmailAddress = @{
                    Name = "Team Lead"
                    Address = "team.lead@company.com"
                }
                Status = @{
                    Response = "accepted"
                    Time = "2025-09-22T10:30:00.000Z"
                }
            }
        )
        IsOnlineMeeting = $false
        OnlineMeetingProvider = $null
        OnlineMeeting = $null
    })
}

Describe "GraphAPI Module" {
    Context "Module Loading" {
        It "Should load the GraphAPI module without errors" {
            { Import-Module $ModulePath -Force } | Should -Not -Throw
        }

        It "Should export required functions" {
            Import-Module $ModulePath -Force
            $ExportedFunctions = Get-Command -Module GraphAPI -CommandType Function
            $ExportedFunctions.Name | Should -Contain "Get-CalendarEvents"
            $ExportedFunctions.Name | Should -Contain "Get-MeetingMetadata"
            $ExportedFunctions.Name | Should -Contain "Get-AttendeeResponses"
            $ExportedFunctions.Name | Should -Contain "Test-GraphApiConnection"
            $ExportedFunctions.Name | Should -Contain "ConvertTo-MeetingData"
        }
    }

    Context "Graph API Connection" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should test Graph API connection successfully when authenticated" {
            Mock Get-MgContext {
                return @{
                    Account = "user@company.com"
                    AppName = "Microsoft Graph PowerShell"
                    TenantId = "12345678-1234-1234-1234-123456789abc"
                    Scopes = @("Calendars.Read", "User.Read")
                }
            } -ModuleName GraphAPI

            $Result = Test-GraphApiConnection
            $Result.IsConnected | Should -Be $true
            $Result.Account | Should -Be "user@company.com"
            $Result.TenantId | Should -Be "12345678-1234-1234-1234-123456789abc"
        }

        It "Should detect when not connected to Graph API" {
            Mock Get-MgContext { return $null } -ModuleName GraphAPI

            $Result = Test-GraphApiConnection
            $Result.IsConnected | Should -Be $false
            $Result.ErrorMessage | Should -Match "not connected"
        }

        It "Should validate required scopes are present" {
            Mock Get-MgContext {
                return @{
                    Account = "user@company.com"
                    AppName = "Microsoft Graph PowerShell"
                    TenantId = "12345678-1234-1234-1234-123456789abc"
                    Scopes = @("Calendars.Read", "User.Read")
                }
            } -ModuleName GraphAPI

            $Result = Test-GraphApiConnection -RequiredScopes @("Calendars.Read", "User.Read")
            $Result.IsConnected | Should -Be $true
            $Result.ScopesValid | Should -Be $true
        }

        It "Should detect missing required scopes" {
            Mock Get-MgContext {
                return @{
                    Account = "user@company.com"
                    AppName = "Microsoft Graph PowerShell"
                    TenantId = "12345678-1234-1234-1234-123456789abc"
                    Scopes = @("User.Read")
                }
            } -ModuleName GraphAPI

            $Result = Test-GraphApiConnection -RequiredScopes @("Calendars.Read", "User.Read")
            $Result.IsConnected | Should -Be $true
            $Result.ScopesValid | Should -Be $false
            $Result.MissingScopes | Should -Contain "Calendars.Read"
        }
    }

    Context "Calendar Event Retrieval" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should retrieve calendar events for a meeting room" {
            Mock Get-MgUserEvent {
                return $script:MockCalendarEvents
            } -ModuleName GraphAPI

            $Events = Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate
            $Events | Should -HaveCount 2
            $Events[0].Subject | Should -Be "Weekly Team Meeting"
            $Events[1].Subject | Should -Be "Project Review"
        }

        It "Should construct proper date filter for Graph API query" {
            Mock Get-MgUserEvent {
                param($UserId, $Filter, $Property)
                # Verify the filter parameter format
                $Filter | Should -Match "start/dateTime ge '2025-09-01T00:00:00\.000Z'"
                $Filter | Should -Match "end/dateTime le '2025-09-30T23:59:59\.999Z'"
                return $script:MockCalendarEvents
            } -ModuleName GraphAPI

            Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate
        }

        It "Should request specific properties to optimize API response" {
            Mock Get-MgUserEvent {
                param($UserId, $Filter, $Property)
                # Verify the property parameter includes required fields
                $Property | Should -Contain "id"
                $Property | Should -Contain "subject"
                $Property | Should -Contain "start"
                $Property | Should -Contain "end"
                $Property | Should -Contain "organizer"
                $Property | Should -Contain "attendees"
                $Property | Should -Contain "location"
                $Property | Should -Contain "onlineMeeting"
                $Property | Should -Contain "isOnlineMeeting"
                return $script:MockCalendarEvents
            } -ModuleName GraphAPI

            Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate
        }

        It "Should handle empty calendar response gracefully" {
            Mock Get-MgUserEvent { return @() } -ModuleName GraphAPI

            $Events = Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate
            $Events | Should -BeNullOrEmpty
        }

        It "Should handle Graph API errors with proper error reporting" {
            Mock Get-MgUserEvent {
                $Exception = [System.Exception]::new("Insufficient permissions to access the resource")
                $Exception.Data.Add("StatusCode", 403)
                throw $Exception
            } -ModuleName GraphAPI

            { Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate } | Should -Throw "*Insufficient permissions*"
        }
    }

    Context "Meeting Metadata Extraction" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should extract basic meeting properties correctly" {
            $Metadata = Get-MeetingMetadata -CalendarEvent $script:MockCalendarEvent

            $Metadata.Id | Should -Be $script:MockCalendarEvent.Id
            $Metadata.Subject | Should -Be "Weekly Team Meeting"
            $Metadata.StartTime | Should -Be "2025-09-23T09:00:00.0000000"
            $Metadata.EndTime | Should -Be "2025-09-23T10:00:00.0000000"
            $Metadata.Duration | Should -Be 60
            $Metadata.OrganizerName | Should -Be "John Doe"
            $Metadata.OrganizerEmail | Should -Be "john.doe@company.com"
        }

        It "Should calculate meeting duration correctly" {
            $Metadata = Get-MeetingMetadata -CalendarEvent $script:MockCalendarEvent
            $Metadata.Duration | Should -Be 60  # 1 hour in minutes

            # Test with different duration - create new mock object
            $LongMeeting = @{
                Id = $script:MockCalendarEvent.Id
                Subject = $script:MockCalendarEvent.Subject
                Start = $script:MockCalendarEvent.Start
                End = @{
                    DateTime = "2025-09-23T11:30:00.0000000"
                    TimeZone = "UTC"
                }
                Organizer = $script:MockCalendarEvent.Organizer
                Location = $script:MockCalendarEvent.Location
                Attendees = $script:MockCalendarEvent.Attendees
            }
            $LongMetadata = Get-MeetingMetadata -CalendarEvent $LongMeeting
            $LongMetadata.Duration | Should -Be 150  # 2.5 hours in minutes
        }

        It "Should handle missing or null meeting properties gracefully" {
            $IncompleteMeeting = @{
                Id = "test-id"
                Subject = $null
                Start = @{ DateTime = "2025-09-23T09:00:00.0000000" }
                End = @{ DateTime = "2025-09-23T10:00:00.0000000" }
                Organizer = $null
                Location = $null
                Attendees = @()
            }

            $Metadata = Get-MeetingMetadata -CalendarEvent $IncompleteMeeting
            $Metadata.Subject | Should -Be ""
            $Metadata.OrganizerName | Should -Be ""
            $Metadata.OrganizerEmail | Should -Be ""
            $Metadata.LocationName | Should -Be ""
        }

        It "Should extract location information correctly" {
            $Metadata = Get-MeetingMetadata -CalendarEvent $script:MockCalendarEvent
            $Metadata.LocationName | Should -Be "Conference Room A"
            $Metadata.LocationAddress | Should -Be "123 Business Ave, Seattle, WA 98101, US"
        }

        It "Should identify online meetings correctly" {
            $Metadata = Get-MeetingMetadata -CalendarEvent $script:MockCalendarEvent
            $Metadata.IsOnlineMeeting | Should -Be $true
            $Metadata.OnlineMeetingProvider | Should -Be "teamsForBusiness"
            $Metadata.JoinUrl | Should -Be "https://teams.microsoft.com/l/meetup-join/19%3ameeting_example"
        }
    }

    Context "Attendee Response Processing" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should count attendee responses by type correctly" {
            $Responses = Get-AttendeeResponses -CalendarEvent $script:MockCalendarEvent

            $Responses.Accepted | Should -Be 1
            $Responses.Declined | Should -Be 1
            $Responses.TentativelyAccepted | Should -Be 1
            $Responses.NotResponded | Should -Be 1
            $Responses.Organizer | Should -Be 1  # Organizer is counted separately
            $Responses.Total | Should -Be 5
        }

        It "Should categorize attendee types properly" {
            $Responses = Get-AttendeeResponses -CalendarEvent $script:MockCalendarEvent

            $Responses.RequiredAttendees | Should -Be 3  # John, Jane, Bob, Mike (excluding organizer)
            $Responses.OptionalAttendees | Should -Be 1  # Alice
        }

        It "Should handle events with no attendees" {
            $NoAttendeeEvent = @{
                Id = "test-no-attendees"
                Subject = "Solo Meeting"
                Attendees = @()
                Organizer = @{
                    EmailAddress = @{
                        Name = "Solo User"
                        Address = "solo@company.com"
                    }
                }
            }

            $Responses = Get-AttendeeResponses -CalendarEvent $NoAttendeeEvent
            $Responses.Total | Should -Be 1  # Just organizer
            $Responses.Organizer | Should -Be 1
            $Responses.Accepted | Should -Be 0
        }

        It "Should handle null or missing attendee status gracefully" {
            # Create a deep copy to avoid modifying the original mock
            $EventWithNullStatus = $script:MockCalendarEvent | ConvertTo-Json -Depth 10 | ConvertFrom-Json
            # Create a new attendee with null status instead of modifying existing one
            $NullStatusAttendee = @{
                Type = "required"
                EmailAddress = @{
                    Name = "Test User"
                    Address = "test.user@company.com"
                }
                Status = $null
            }
            $EventWithNullStatus.Attendees = @($EventWithNullStatus.Attendees) + $NullStatusAttendee

            $Responses = Get-AttendeeResponses -CalendarEvent $EventWithNullStatus
            $Responses.NotResponded | Should -Be 2  # Original not responded + null status
        }
    }

    Context "Data Conversion and Standardization" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should convert calendar event to standardized meeting data format" {
            $MeetingData = ConvertTo-MeetingData -CalendarEvent $script:MockCalendarEvent -MeetingRoomId $script:TestMeetingRoomIds[0]

            # Verify standardized structure
            $MeetingData.MeetingRoomId | Should -Be $script:TestMeetingRoomIds[0]
            $MeetingData.MeetingId | Should -Be $script:MockCalendarEvent.Id
            $MeetingData.Subject | Should -Be "Weekly Team Meeting"
            $MeetingData.StartTime | Should -Match "2025-09-23T09:00:00"
            $MeetingData.EndTime | Should -Be "2025-09-23T10:00:00.0000000"
            $MeetingData.DurationMinutes | Should -Be 60

            # Verify attendee response data
            $MeetingData.InvitationResponses | Should -Not -BeNullOrEmpty
            $MeetingData.InvitationResponses.Accepted | Should -Be 1
            $MeetingData.InvitationResponses.Total | Should -Be 5

            # Verify meeting properties
            $MeetingData.IsOnlineMeeting | Should -Be $true
            $MeetingData.Location | Should -Be "Conference Room A"
            $MeetingData.Organizer.Name | Should -Be "John Doe"
        }

        It "Should handle batch conversion of multiple events" {
            $AllMeetingData = ConvertTo-MeetingData -CalendarEvents $script:MockCalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0]

            $AllMeetingData | Should -HaveCount 2
            $AllMeetingData[0].Subject | Should -Be "Weekly Team Meeting"
            $AllMeetingData[1].Subject | Should -Be "Project Review"

            # Verify all have the same meeting room ID
            $AllMeetingData[0].MeetingRoomId | Should -Be $script:TestMeetingRoomIds[0]
            $AllMeetingData[1].MeetingRoomId | Should -Be $script:TestMeetingRoomIds[0]
        }
    }

    Context "Error Handling and Resilience" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should handle authentication errors gracefully" {
            Mock Get-MgUserEvent {
                throw [Microsoft.Graph.PowerShell.Authentication.AuthenticationException]::new("Authentication failed")
            } -ModuleName GraphAPI

            { Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate } | Should -Throw "*Authentication failed*"
        }

        It "Should handle rate limiting with proper error messages" {
            Mock Get-MgUserEvent {
                $Exception = [System.Exception]::new("TooManyRequests: Rate limit exceeded")
                $Exception.Data.Add("StatusCode", 429)
                throw $Exception
            } -ModuleName GraphAPI

            { Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate } | Should -Throw "*TooManyRequests*"
        }

        It "Should validate meeting room ID format" {
            $InvalidRoomId = "invalid-room-id"

            { Get-CalendarEvents -MeetingRoomId $InvalidRoomId -StartDate $script:TestStartDate -EndDate $script:TestEndDate } | Should -Throw "*invalid*room*id*"
        }

        It "Should validate date range parameters" {
            $InvalidStartDate = "2025-13-45"  # Invalid date

            { Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $InvalidStartDate -EndDate $script:TestEndDate } | Should -Throw "*invalid*date*"
        }

        It "Should handle malformed API responses" {
            Mock Get-MgUserEvent {
                return @{
                    Id = "test"
                    # Missing required properties
                }
            } -ModuleName GraphAPI

            $Events = Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate
            # Should not throw, but should handle gracefully
            $Events | Should -Not -BeNullOrEmpty
        }
    }

    Context "Performance and Optimization" {
        BeforeAll {
            Import-Module $ModulePath -Force
        }

        It "Should make minimal API calls for single meeting room" {
            $script:CallCount = 0
            Mock Get-MgUserEvent {
                $script:CallCount++
                return $script:MockCalendarEvents
            } -ModuleName GraphAPI

            Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate
            $script:CallCount | Should -Be 1
        }

        It "Should handle large result sets efficiently" {
            # Mock large dataset
            $LargeDataset = @()
            for ($i = 1; $i -le 100; $i++) {
                $MockEvent = $script:MockCalendarEvent.Clone()
                $MockEvent.Id = "large-event-$i"
                $MockEvent.Subject = "Meeting $i"
                $LargeDataset += $MockEvent
            }

            Mock Get-MgUserEvent { return $LargeDataset } -ModuleName GraphAPI

            $Events = Get-CalendarEvents -MeetingRoomId $script:TestMeetingRoomIds[0] -StartDate $script:TestStartDate -EndDate $script:TestEndDate
            $Events | Should -HaveCount 100
        }
    }
}
