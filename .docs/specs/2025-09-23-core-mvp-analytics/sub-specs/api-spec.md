# API Specification

This is the API specification for the spec detailed in @.docs/specs/2025-09-23-core-mvp-analytics/spec.md

> Created: September 23, 2025
> Version: 1.0.0

## Microsoft Graph API Integration

### Data Collection Strategy

**Two-Phase Approach:**
1. **Calendar Events Phase:** Extract meeting metadata and invitation responses from calendar events
   - Basic meeting information (date, time, subject, organizer)
   - Invitation response counts by status type
   - Online meeting indicators

2. **Teams Attendance Phase:** Extract actual attendance data for Teams meetings
   - Who actually joined the meeting
   - How long each participant stayed
   - Join/leave timestamps

**Important Distinctions:**
- **Invitation Responses:** Who was invited and their RSVP status (from calendar events)
- **Actual Attendance:** Who actually joined and participated (from Teams meeting reports)
- **Availability:** Calendar data is immediate; Teams attendance reports are only available after meeting completion

### Authentication Endpoints

**Authentication Flow**
- **Method:** OAuth 2.0 with Azure CLI Default Credentials
- **Token Endpoint:** Managed by Azure CLI (`az account get-access-token`)
- **Scopes Required:** 
  - `https://graph.microsoft.com/Calendars.Read` (for calendar events and invitation responses)
  - `https://graph.microsoft.com/User.Read` (for user profile information)
  - `https://graph.microsoft.com/OnlineMeetings.Read` (for Teams meeting metadata)
  - `https://graph.microsoft.com/OnlineMeetingArtifact.Read.All` (for Teams attendance reports - Application permission only)
- **Token Refresh:** Automatic via Azure CLI credential management

### Calendar API Endpoints

**Get Calendar Events**
- **Endpoint:** `GET /v1.0/users/{meeting-room-id}/calendar/events`
- **Parameters:**
  - `$filter`: `start/dateTime ge '{startDate}T00:00:00.000Z' and end/dateTime le '{endDate}T23:59:59.999Z'`
  - `$select`: `id,subject,start,end,organizer,location,attendees,onlineMeeting`
  - `$expand`: `attachments,extensions`
- **Response Format:** JSON array of event objects
- **Rate Limiting:** Microsoft Graph throttling limits apply

**Event Properties Mapping**
```json
{
  "id": "string",
  "subject": "string", 
  "start": {
    "dateTime": "2025-09-23T09:00:00.0000000",
    "timeZone": "UTC"
  },
  "end": {
    "dateTime": "2025-09-23T10:00:00.0000000", 
    "timeZone": "UTC"
  },
  "organizer": {
    "emailAddress": {
      "name": "string",
      "address": "string"
    }
  },
  "location": {
    "displayName": "string",
    "address": {
      "street": "string",
      "city": "string",
      "state": "string",
      "countryOrRegion": "string",
      "postalCode": "string"
    }
  },
  "attendees": [
    {
      "type": "required|optional|resource",
      "emailAddress": {
        "name": "string",
        "address": "string"
      },
      "status": {
        "response": "none|organizer|tentativelyAccepted|accepted|declined|notResponded",
        "time": "2025-09-23T10:00:00.000Z"
      }
    }
  ],
  "onlineMeeting": {
    "joinUrl": "string",
    "conferenceId": "string",
    "tollNumber": "string",
    "tollFreeNumbers": ["string"]
  },
  "isOnlineMeeting": true,
  "onlineMeetingProvider": "teamsForBusiness"
}
```

### Online Meetings API Integration

**Get Online Meeting Details**
- **Endpoint:** `GET /v1.0/users/{user-id}/onlineMeetings/{meeting-id}`
- **Conditional Usage:** Only when `onlineMeeting` property exists in calendar event
- **Response Properties:** Meeting metadata for Teams integration
- **Authentication:** Same as Calendar API
- **Required Permissions:** `OnlineMeetings.Read` or `OnlineMeetings.Read.All`

**Get Teams Meeting Attendance Reports**
- **Endpoint:** `GET /v1.0/users/{user-id}/onlineMeetings/{meeting-id}/attendanceReports`
- **Purpose:** Get actual attendee data for Teams meetings (who actually joined)
- **Response Properties:** Attendance records with join/leave times
- **Availability:** Only available after meeting completion
- **Required Permissions:** `OnlineMeetingArtifact.Read.All`

**Attendance Report Schema**
```json
{
  "id": "string",
  "totalParticipantCount": 12,
  "meetingStartDateTime": "2025-09-23T09:00:00.000Z",
  "meetingEndDateTime": "2025-09-23T10:00:00.000Z",
  "attendanceRecords": [
    {
      "identity": {
        "displayName": "John Doe",
        "id": "user-id"
      },
      "totalAttendanceInSeconds": 1800,
      "role": "presenter|attendee",
      "attendanceIntervals": [
        {
          "joinDateTime": "2025-09-23T09:00:00.000Z",
          "leaveDateTime": "2025-09-23T10:00:00.000Z"
        }
      ]
    }
  ]
}
```

## PowerShell Module Integration

### Microsoft.Graph PowerShell SDK

**Connection Establishment**
```powershell
Connect-MgGraph -Scopes "Calendars.Read", "User.Read", "OnlineMeetings.Read"
```

**Calendar Event Retrieval**
```powershell
Get-MgUserCalendarEvent -UserId $meetingRoomId -Filter $dateFilter -Property @('id','subject','start','end','organizer','location','attendees','onlineMeeting','isOnlineMeeting','onlineMeetingProvider')
```

**Teams Attendance Report Retrieval**
```powershell
# First get the online meeting ID from calendar event
$onlineMeetingId = $event.OnlineMeeting.Id

# Then get attendance reports (only available post-meeting)
Get-MgUserOnlineMeetingAttendanceReport -UserId $organizerId -OnlineMeetingId $onlineMeetingId
```

**Error Handling Patterns**
- **Authentication Errors:** `Microsoft.Graph.PowerShell.Authentication.AuthenticationException`
- **API Errors:** `Microsoft.Graph.PowerShell.Runtime.HttpResponseException`
- **Rate Limiting:** `TooManyRequests` status with retry-after headers

### Configuration Data Model

**JSON Configuration Schema**
```json
{
  "$schema": "http://json-schema.org/draft-07/schema#",
  "type": "object",
  "required": ["meetingRooms", "startDate", "endDate", "outputPath"],
  "properties": {
    "meetingRooms": {
      "type": "array",
      "items": {
        "type": "string",
        "pattern": "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
      },
      "minItems": 1
    },
    "startDate": {
      "type": "string",
      "pattern": "^\\d{4}-\\d{2}-\\d{2}$"
    },
    "endDate": {
      "type": "string", 
      "pattern": "^\\d{4}-\\d{2}-\\d{2}$"
    },
    "outputPath": {
      "type": "string",
      "minLength": 1
    }
  }
}
```

**Example Configuration**
```json
{
  "meetingRooms": [
    "12345678-1234-1234-1234-123456789abc",
    "87654321-4321-4321-4321-cba987654321"
  ],
  "startDate": "2025-09-01",
  "endDate": "2025-09-30", 
  "outputPath": "./reports/"
}
```

## Output Data Model

### JSON Report Schema

**Report Structure**
```json
{
  "metadata": {
    "generatedAt": "2025-09-23T15:30:00.000Z",
    "dateRange": {
      "start": "2025-09-01",
      "end": "2025-09-30"
    },
    "meetingRoomsAnalyzed": 2,
    "totalMeetingsFound": 45
  },
  "meetingRooms": [
    {
      "roomId": "12345678-1234-1234-1234-123456789abc",
      "roomName": "Conference Room A",
      "meetings": [
        {
          "id": "meeting-event-id",
          "subject": "Team Standup",
          "startTime": "2025-09-23T09:00:00.000Z",
          "endTime": "2025-09-23T09:30:00.000Z",
          "duration": 30,
          "organizer": {
            "name": "John Doe",
            "email": "john.doe@company.com"
          },
          "location": "Conference Room A",
          "invitationResponses": {
            "accepted": 8,
            "declined": 1,
            "tentativelyAccepted": 2,
            "notResponded": 1,
            "organizer": 1
          },
          "teamsAttendance": {
            "totalParticipants": 7,
            "actualAttendees": [
              {
                "name": "John Doe",
                "attendanceSeconds": 1800,
                "role": "presenter"
              }
            ]
          },
          "isOnlineMeeting": true
        }
      ]
    }
  ]
}
```

## Error Response Handling

### API Error Categories

**Authentication Errors**
- **Code:** `401 Unauthorized`
- **Action:** Redirect to Azure CLI authentication
- **User Message:** "Authentication failed. Please run 'az login' and try again."

**Permission Errors**
- **Code:** `403 Forbidden`
- **Action:** List required permissions
- **User Message:** "Insufficient permissions. Required scopes: Calendars.Read, User.Read, OnlineMeetings.Read"

**Resource Not Found**
- **Code:** `404 Not Found`
- **Action:** Validate meeting room ID format
- **User Message:** "Meeting room not found: {roomId}. Please verify the Entra object ID is correct."

**Rate Limiting**
- **Code:** `429 Too Many Requests`
- **Action:** Implement exponential backoff retry
- **User Message:** "API rate limit exceeded. Retrying in {seconds} seconds..."

### Configuration Error Handling

**Invalid JSON Format**
- **Detection:** JSON parsing exception
- **User Message:** "Configuration file contains invalid JSON. Please check syntax and try again."

**Missing Required Fields**
- **Detection:** Schema validation
- **User Message:** "Missing required field: {fieldName}. Please add this field to your configuration."

**Invalid Date Format**
- **Detection:** Date parsing validation
- **User Message:** "Invalid date format: {date}. Please use YYYY-MM-DD format."
