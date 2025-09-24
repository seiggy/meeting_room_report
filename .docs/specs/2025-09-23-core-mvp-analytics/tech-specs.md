# Technical Specification

This is the technical specification for the spec detailed in @.docs/specs/2025-09-23-core-mvp-analytics/spec.md

> Created: September 23, 2025
> Version: 1.0.0

## Technical Requirements

### Authentication Requirements
- Leverage Azure CLI default credentials for Microsoft Graph API authentication
- Support Microsoft Graph API scopes: `Calendars.Read`, `User.Read`, `OnlineMeetings.Read`
- Implement token validation and automatic refresh using Azure CLI infrastructure
- Graceful handling of authentication failures with clear error messages

### Configuration Management
- JSON configuration file schema validation with required fields: meetingRooms (array), startDate (YYYY-MM-DD), endDate (YYYY-MM-DD), outputPath (string)
- Configuration file path acceptance via command line parameter or default location (./config.json)
- Validation of Entra object ID format for meeting rooms
- Date range validation ensuring startDate <= endDate and reasonable bounds

### Data Extraction Requirements
- Microsoft Graph Calendar API integration for meeting metadata retrieval
- Support for recurring meeting series expansion within date range
- Meeting property extraction: id, subject, start, end, organizer, location, attendees with response status
- Online meeting data correlation when Teams meetings are attached
- Batch processing optimization for multiple meeting rooms and large date ranges

### Output Generation Requirements
- JSON output file generation with timestamp naming: `report-{yyyyMMddHHmmss}.json`
- Structured JSON schema with meeting room grouping and consistent property naming
- UTF-8 encoding with proper JSON formatting and validation
- Output file path creation if directory doesn't exist

### Error Handling Requirements
- Authentication error detection and user-friendly messaging
- Configuration validation with specific field-level error reporting
- Microsoft Graph API error handling with retry logic for transient failures
- Generic error logging with timestamp and context information

## Approach Options

**Option A: Direct Microsoft Graph REST API Calls**
- Pros: Complete control over API interactions, minimal dependencies, direct HTTP handling
- Cons: Complex authentication management, manual JSON parsing, extensive error handling required

**Option B: Microsoft.Graph PowerShell SDK** (Selected)
- Pros: Simplified authentication integration, built-in error handling, typed PowerShell objects, automatic paging
- Cons: Additional module dependency, potential version compatibility concerns

**Option C: Azure CLI with Graph Extensions**
- Pros: Consistent with authentication approach, command-line simplicity
- Cons: Limited programmatic control, JSON parsing overhead, restricted query capabilities

**Rationale:** Selected Microsoft.Graph PowerShell SDK because it provides the optimal balance of functionality and development efficiency. The SDK handles authentication seamlessly with Azure CLI, provides robust error handling, and offers strongly-typed PowerShell objects that reduce development complexity while maintaining full Graph API capabilities.

## Architecture Diagrams

### Authentication Flow
```mermaid
sequenceDiagram
    participant User as Entra Admin
    participant PS as PowerShell Script
    participant CLI as Azure CLI
    participant Graph as Microsoft Graph API
    
    User->>PS: Execute script with config
    PS->>CLI: Request default credentials
    CLI->>PS: Return access token
    PS->>Graph: Authenticate with token
    Graph->>PS: Return authentication context
    PS->>User: Ready for data extraction
```

### Data Processing Pipeline
```mermaid
flowchart TD
    A[Load Configuration] --> B{Validate Config}
    B -->|Invalid| C[Error: Config Issues]
    B -->|Valid| D[Authenticate with Graph API]
    D --> E{Auth Success?}
    E -->|No| F[Error: Authentication Failed]
    E -->|Yes| G[Process Meeting Rooms]
    G --> H[Extract Calendar Events]
    H --> I[Filter by Date Range]
    I --> J[Extract Meeting Metadata]
    J --> K[Collect Attendee Responses]
    K --> L[Generate JSON Report]
    L --> M[Save Timestamped File]
    M --> N[Complete]
```

### System Architecture
```mermaid
graph TB
    subgraph "Local Environment"
        A[PowerShell 7+ Runtime]
        B[Azure CLI]
        C[Configuration JSON]
        D[Output Directory]
    end
    
    subgraph "PowerShell Modules"
        E[Microsoft.Graph SDK]
        F[Az.Accounts]
        G[Core Script Module]
    end
    
    subgraph "Microsoft Cloud"
        H[Microsoft Graph API]
        I[Entra ID]
        J[Exchange Online]
        K[Teams Service]
    end
    
    A --> E
    A --> F
    A --> G
    B --> I
    E --> H
    H --> J
    H --> K
    G --> C
    G --> D
```

## External Dependencies

### PowerShell Modules
- **Microsoft.Graph** (v2.0+) - Microsoft Graph PowerShell SDK for API connectivity and authentication
  - **Justification:** Provides comprehensive Graph API access with built-in authentication and error handling
  - **Sub-modules:** Microsoft.Graph.Authentication, Microsoft.Graph.Calendar, Microsoft.Graph.CloudCommunications

- **Az.Accounts** (v2.12+) - Azure PowerShell authentication module
  - **Justification:** Required for Azure CLI credential integration and token management
  - **Integration:** Seamless integration with Microsoft.Graph authentication pipeline

### System Dependencies
- **Azure CLI** (v2.50+) - Command-line authentication and credential management
  - **Justification:** Provides secure, enterprise-grade authentication without additional credential storage
  - **Requirements:** Must be installed and authenticated (`az login`) prior to script execution

- **PowerShell 7+** - Modern PowerShell runtime environment
  - **Justification:** Required for cross-platform compatibility and modern PowerShell features
  - **Minimum Version:** PowerShell 7.2 for optimal Microsoft.Graph SDK compatibility

### Development Dependencies
- **Pester** (v5.3+) - PowerShell testing framework
  - **Justification:** Industry standard for PowerShell unit and integration testing
  - **Usage:** Test configuration validation, authentication flows, and data extraction logic

- **PSScriptAnalyzer** (v1.21+) - PowerShell code analysis and linting
  - **Justification:** Ensures code quality and PowerShell best practices compliance
  - **Integration:** Automated code quality checks during development
