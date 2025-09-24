# Product Mission
> Last Updated: September 22, 2025
> Version: 1.0.0

## Pitch
Meeting Room Analytics Tool is a PowerShell-based analytics solution that helps Entra administrators collect comprehensive meeting room utilization data for management teams by providing automated JSON-based reports from Microsoft Graph API.

## Users

### Primary Customers
- **Entra Administrators**: IT professionals responsible for managing Microsoft 365 environments and providing data insights to management

### User Personas
**Enterprise IT Administrator** (25-45)
- **Role:** Entra/Azure AD Administrator
- **Context:** Manages organizational Microsoft 365 environment and responds to management requests for workspace analytics
- **Pain Points:** 
  - Manual data collection from multiple meeting rooms is time-consuming
  - Lack of standardized reporting for meeting room utilization
  - Difficulty aggregating attendance and invitation response data
  - Management requests for space optimization data without existing tools
- **Goals:** 
  - Efficiently generate accurate meeting room analytics reports
  - Provide consistent, reliable data to management teams
  - Automate repetitive data collection tasks
  - Support data-driven facility management decisions

## The Problem

### Manual Meeting Room Data Collection
Organizations need meeting room utilization data for space optimization and cost management decisions, but collecting this information manually across multiple calendars is extremely time-intensive and error-prone. Without automated tools, administrators spend hours gathering basic metrics like attendance rates, meeting frequency, and room utilization patterns.

**Our Solution:** Automated PowerShell script that leverages Microsoft Graph API to extract comprehensive meeting metadata, attendance data, and utilization metrics from specified meeting room calendars, outputting standardized JSON reports for immediate analysis.

### Inconsistent Reporting Standards
Management teams require consistent, comparable data across different meeting rooms and time periods, but manual collection leads to inconsistent reporting formats and missing data points. This makes it difficult to identify trends or make informed decisions about space allocation.

**Our Solution:** Standardized JSON output format with configurable parameters for meeting rooms and date ranges, ensuring consistent data structure and completeness across all reports.

### Limited Analytics Visibility
Traditional calendar views don't provide the analytical depth needed for facility management decisions, such as invitation response patterns, actual attendance vs. planned attendance, or meeting duration trends.

**Our Solution:** Comprehensive metadata extraction including invitee counts grouped by response status, actual attendee counts for Teams meetings, and detailed timing information to support advanced analytics and decision-making.

## Differentiators

### Entra-Native Authentication
Unlike third-party analytics tools that require additional licenses or complex setup, we leverage existing Azure CLI authentication and current user credentials. This results in immediate deployment capability within existing Entra environments without additional security reviews or license costs.

### On-Demand Execution Model
Unlike subscription-based analytics platforms that require ongoing costs and setup, we provide a lightweight PowerShell solution that runs when needed. This results in zero recurring costs and complete control over data collection timing and scope.

### Graph API Direct Integration
Unlike solutions that rely on third-party connectors or limited APIs, we directly utilize Microsoft Graph API's full meeting analytics capabilities. This results in comprehensive data access including Teams meeting attendance and real-time invitation response tracking.

## Key Features

### Core Analytics Features
- **Meeting Metadata Extraction:** Automatically collect date, time, duration, and scheduling information from specified meeting room calendars
- **Invitee Response Tracking:** Group and count invitation responses by status (accepted, declined, tentative, no response) for comprehensive attendance planning insights
- **Teams Attendance Monitoring:** Extract actual attendee counts from Teams meetings when available to compare planned vs. actual attendance
- **Configurable Date Ranges:** Specify custom date ranges for historical analysis or real-time reporting needs

### Configuration & Output Features
- **JSON Configuration System:** Simple JSON file to specify target meeting rooms (Entra object IDs) and date ranges for consistent, repeatable reporting
- **Standardized JSON Output:** Structured JSON export format optimized for integration with business intelligence tools and further data analysis
- **On-Demand Execution:** PowerShell script execution model allowing administrators to generate reports exactly when needed without ongoing system overhead

### Integration Features
- **Azure CLI Authentication:** Seamless integration with existing Entra environments using current user credentials through Azure CLI
- **Microsoft Graph API Integration:** Direct API access for comprehensive meeting data without third-party dependencies
- **PowerShell 7+ Compatibility:** Modern PowerShell support with optional C# module integration for enhanced performance and functionality
