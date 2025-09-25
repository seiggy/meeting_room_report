# Meeting Room Analytics Tool

> Lightweight PowerShell-based analytics for Microsoft 365 meeting room utilization and (optionally) Microsoft Teams meeting attendance.

## ✨ Features
- Calendar event harvesting for specified meeting room mailboxes (GUID or SMTP address)
- Invitation response breakdown (accepted / declined / tentative / no response)
- Optional Teams attendance enrichment (actual attendee counts from attendance reports)
- Standardized JSON report output for downstream BI ingestion
- Modular architecture (Authentication, Graph API, Data Processing, JSON Output)

## 🚀 Quick Start
```powershell
# Clone
git clone <your-repo-url>
cd meeting_room_report

# (Optional) Run prerequisite check
./Verify-Prerequisites.ps1 -InstallMissing

# Configure rooms & date range (edit config.json)
notepad .\config.json

# Run (calendar metadata only)
./Get-MeetingRoomReport.ps1

# Run including Teams attendance (delegated scopes)
./Get-MeetingRoomReport.ps1 -IncludeAttendance -Verbose

# Use communications endpoint (requires application perms OnlineMeetings.Read.All + OnlineMeetingArtifact.Read.All)
./Get-MeetingRoomReport.ps1 -IncludeAttendance -UseCommunicationsEndpoint
```

## 🧩 Configuration (config.json)
```json
{
  "meetingRooms": ["room1@tenant.onmicrosoft.com"],
  "startDate": "2025-09-01",
  "endDate": "2025-09-30",
  "outputPath": "./reports/"
}
```
Meeting room identifiers may be GUIDs or SMTP addresses (SMTP recommended).

## 🔐 Authentication Modes
| Mode | Default Scenarios | Scopes Needed (Delegated) |
|------|------------------|----------------------------|
| Azure CLI Token + Interactive Fallback | Calendar metadata only | Calendars.Read, Calendars.Read.Shared, User.Read |
| Delegated + Attendance | Include `-IncludeAttendance` | + OnlineMeetings.Read, OnlineMeetingArtifact.Read |
| Application (Client Credential) + Communications Endpoint | `-IncludeAttendance -UseCommunicationsEndpoint` | OnlineMeetings.Read.All, OnlineMeetingArtifact.Read.All, Calendars.Read, Calendars.Read.Shared (as needed) |

> NOTE: Current module primarily supports delegated auth; application mode path assumes you connect externally (future enhancement: integrated client credential helper).

## 📊 Teams Attendance Enablement
To retrieve actual Teams meeting attendance (attendanceReports / attendanceRecords), you must:

### 1. Register / Identify the Azure AD App
Ensure the app registration includes (Application *or* Delegated as appropriate):
- OnlineMeetings.Read / OnlineMeetings.Read.All
- OnlineMeetingArtifact.Read / OnlineMeetingArtifact.Read.All (for attendanceReports & attendanceRecords)
- Calendars.Read / Calendars.Read.Shared (if also pulling calendar metadata under application model)

### 2. Grant Admin Consent
In Entra ID (Azure AD) Portal > App Registrations > API Permissions > Grant admin consent.

### 3. (Delegated Path) Sign In
Run the script with `-IncludeAttendance` and consent when prompted.

### 4. (Application Path) Create Teams Application Access Policy
Install the Teams PowerShell Module (run elevated if needed):
```powershell
Install-Module MicrosoftTeams -Scope CurrentUser -Force
Import-Module MicrosoftTeams
```
Connect with a Teams/tenant admin:
```powershell
Connect-MicrosoftTeams
```
Create a policy tying your App Registration (replace APP_ID):
```powershell
New-CsApplicationAccessPolicy -Identity "graphReport" -AppIds "APP_ID" -Description "Powershell CLI to generate a report on meetings"
```
Grant globally (or scope to specific users instead of -Global https://learn.microsoft.com/en-us/powershell/module/microsoftteams/grant-csapplicationaccesspolicy?view=teams-ps):
```powershell
Grant-CsApplicationAccessPolicy -PolicyName graphReport -Global
```
This allows the application to access online meeting artifacts (attendance) across the tenant per policy rules.

### 5. (Application Path) Connect via Client Credential (Manual Step for Now)
Use Microsoft Graph PowerShell or MSAL to obtain a token before execution, or extend `Authentication.psm1` (planned enhancement) to support:
```powershell
Connect-MgGraph -TenantId <TENANT_ID> -ClientId <APP_ID> -ClientSecret <SECRET> -Scopes OnlineMeetings.Read.All,OnlineMeetingArtifact.Read.All
```
Then run the report with communications endpoint:
```powershell
./Get-MeetingRoomReport.ps1 -IncludeAttendance -UseCommunicationsEndpoint
```

## 🛠 Attendance Enrichment Logic
When `-IncludeAttendance` is specified:
1. Calendar events are gathered per room (calendarView endpoint).
2. Teams meetings (IsOnlineMeeting + Provider = teamsForBusiness) with a JoinUrl are resolved to OnlineMeeting objects either:
   - Under the user context (/users/{id}/onlineMeetings?filter=JoinWebUrl eq ...), OR
   - Via communications endpoint (/communications/onlineMeetings) when `-UseCommunicationsEndpoint`.
3. Attendance reports are expanded (`$expand=attendanceRecords`) and record count stored as `ActualAttendeeCount`.
4. JSON summary uses ActualAttendeeCount for averageAttendance metric.

## 🧾 Output Structure (Excerpt)
```json
{
  "reportMetadata": { "generatedAt": "2025-09-25T12:50:00Z", "dateRange": {"start":"2025-09-01","end":"2025-09-30"}, "meetingRooms": ["room1@tenant.onmicrosoft.com"] },
  "meetingData": [
    {
      "MeetingRoomId": "room1@tenant.onmicrosoft.com",
      "MeetingId": "AAMk...=",
      "Subject": "Weekly Ops Sync",
      "StartTime": "2025-09-10T16:00:00Z",
      "EndTime": "2025-09-10T16:30:00Z",
      "DurationMinutes": 30,
      "InvitationResponses": {"Accepted":4,"Declined":0,"TentativelyAccepted":1,"NotResponded":2,"Organizer":1,"Total":8},
      "IsOnlineMeeting": true,
      "OnlineMeetingDetails": {"Provider":"teamsForBusiness","JoinUrl":"https://teams.microsoft.com/l/...","OnlineMeetingId":"MCMx...","AttendanceRecordCount":5},
      "ActualAttendeeCount": 5
    }
  ],
  "summary": {"totalMeetings": 12, "averageAttendance": 5.2, "totalDurationHours": 7.0}
}
```

## 📦 Reports
Generated under the configured `outputPath` (default `./reports`). Filenames: `meeting-room-report-YYYYMMDD-HHMMSS-fff.json`.

## 🧪 Troubleshooting Attendance
| Symptom | Cause | Action |
|---------|-------|--------|
| 0 ActualAttendeeCount | No attendance report yet (Teams publishes post-meeting) | Re-run later |
| OnlineMeeting lookup fails | Organizer not the room & using user-context | Use `-UseCommunicationsEndpoint` |
| 403 errors on attendanceReports | Missing OnlineMeetingArtifact.* permission | Add permission + admin consent |
| Empty report | Incorrect date range or no events | Narrow date range |

Run with verbose for deeper traces:
```powershell
./Get-MeetingRoomReport.ps1 -IncludeAttendance -Verbose
```

## 🔐 Security Notes
- Delegated path: user’s delegated permissions only.
- Application path: ensure least-privilege – restrict via application access policy where possible.
- No data leaves local environment; only HTTPS calls to Graph.

## 🗺 Roadmap (Attendance-Related)
- Integrated client credential flow helper
- Parallelized attendance retrieval
- Caching of OnlineMeeting resolution
- Optional export of detailed attendanceRecords

## 📄 Additional Docs
See `INSTALL.md` for full prerequisite and environment setup.

---
**Next Step:** Add valid room SMTP addresses & run the tool. Enable attendance once base calendar pipeline validated.
