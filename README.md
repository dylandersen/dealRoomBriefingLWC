# Deal Room Briefing

A Lightning Web Component (LWC) for the **Opportunity record page** that generates AI-powered deal briefings using the Salesforce Models API. Drop it onto any Opportunity to instantly synthesize the full deal story from Events, Tasks, EmailMessages, and Contact Roles into a structured intelligence report.

## What it does

- **Generate Briefing** — Reads all related activity on the Opportunity and calls the Models API (Gemini Pro 2.5) to produce a structured deal dossier.
- **Regenerate** — Force a fresh analysis that overwrites the cached briefing.
- **Persistent cache** — Results are saved to a Long Text Area field (`Deal_Briefing__c`) on the Opportunity, so briefings persist across sessions and can be viewed offline.
- **Session cache** — Client-side `sessionStorage` with a 20-minute TTL avoids redundant server calls within a session.

## Briefing sections

| Section | Description |
|---|---|
| **Deal Stats** | Days to close, total touchpoints, primary channel, deal value, close date |
| **Key Contacts** | Names, titles, roles, and inferred sentiment from OpportunityContactRoles |
| **Deal Timeline** | Chronological milestones with date, type (meeting/email/task/call), and summary |
| **Narrative** | 2-3 paragraph story of how the deal progressed and what sealed it |
| **Objections & Resolutions** | Buyer concerns extracted from activity, paired with how they were resolved |
| **Commercial Terms** | Key deal terms inferred from opportunity data and email content |
| **Playbook** | 3-5 actionable recommendations for replicating this deal's success |

## Screenshot

> Add the component to an Opportunity record page via Lightning App Builder. Search for "Deal Room Briefing" in the component panel.

## Requirements

- Salesforce org with **Einstein Generative AI** / **Agentforce** enabled
- The `sfdc_ai__DefaultVertexAIGeminiPro25` model registered and active
- Access to the Opportunity, Event, Task, EmailMessage, and OpportunityContactRole objects
- The `AgentforceRGBIcon` static resource (included in this project)

## Project structure

```
dealRoomBriefingLWC/
├── force-app/main/default/
│   ├── classes/
│   │   ├── DealRoomBriefingController.cls          # Apex controller — SOQL + Models API
│   │   ├── DealRoomBriefingController.cls-meta.xml
│   │   ├── DealRoomBriefingResult.cls               # Structured result wrapper
│   │   └── DealRoomBriefingResult.cls-meta.xml
│   ├── lwc/
│   │   └── dealRoomBriefing/
│   │       ├── dealRoomBriefing.html                 # Template with all states
│   │       ├── dealRoomBriefing.js                   # Component logic + caching
│   │       ├── dealRoomBriefing.css                  # Timeline, stats, sections
│   │       └── dealRoomBriefing.js-meta.xml          # Targets Opportunity record page
│   ├── objects/
│   │   └── Opportunity/
│   │       └── fields/
│   │           └── Deal_Briefing__c.field-meta.xml   # Long Text Area (131K chars)
│   └── staticresources/
│       ├── AgentforceRGBIcon.png                     # Header icon
│       └── AgentforceRGBIcon.resource-meta.xml
├── sfdx-project.json
├── .gitignore
└── README.md
```

## Getting started

Clone the repository:

```bash
git clone <repo-url>
cd dealRoomBriefingLWC
```

Authenticate to your org:

```bash
sf org login web --alias my-org --set-default
```

## Deploy to your org

### Option 1: Salesforce CLI (recommended)

```bash
sf project deploy start --source-dir force-app --target-org my-org
```

### Option 2: VS Code with Salesforce Extensions

1. Open the project in VS Code with the Salesforce Extension Pack installed.
2. Right-click the `force-app` folder and select **Deploy Source to Org**.

### Option 3: Metadata API (for orgs with redirect issues)

If `sf project deploy start` fails with HTTP 405 errors:

```bash
sf project convert source --root-dir force-app --output-dir /tmp/dealBriefingDeploy
cd /tmp/dealBriefingDeploy && zip -r /tmp/dealBriefingDeploy.zip .
```

Then deploy the zip via the SOAP Metadata API using your preferred method.

## Post-deployment

1. **Field-Level Security** — Ensure the `Deal_Briefing__c` field is visible to the relevant profiles. For System Administrator, you may need to explicitly grant FLS if it doesn't auto-populate.

2. **Add to page layout** — Open Lightning App Builder on any Opportunity record page, drag the **Deal Room Briefing** component onto the page, and activate.

3. **Generate** — Navigate to a Closed Won opportunity with activity history (Events, Tasks, Emails) and click **Generate Briefing**.

## How it works

```
User clicks "Generate Briefing"
        │
        ▼
   LWC calls Apex: getBriefing(oppId)
        │
        ▼
   Controller checks Deal_Briefing__c field
        │
   ┌────┴────┐
   │ Cached? │──Yes──▶ Return cached JSON
   └────┬────┘
        │ No
        ▼
   Query all related activity:
   Events + Tasks + EmailMessages + ContactRoles
        │
        ▼
   Build prompt → call Models API (Gemini Pro 2.5)
        │
        ▼
   Parse structured JSON response
        │
        ▼
   Save JSON to Deal_Briefing__c field
        │
        ▼
   Return DealRoomBriefingResult to LWC
        │
        ▼
   LWC renders: Stats → Contacts → Timeline + Sections
```

## Customization

- **AI Model** — Change the model name in `DealRoomBriefingController.cls` line with `request.modelName` to use a different registered model.
- **Prompt** — Edit the `buildPrompt()` method in the controller to adjust the briefing structure or focus areas.
- **Cache TTL** — Adjust `CACHE_DURATION_MS` in `dealRoomBriefing.js` (default: 20 minutes).
- **Colors** — The component uses `#05A59A` (teal) as the primary accent. Edit `dealRoomBriefing.css` to match your brand.

## License

MIT
