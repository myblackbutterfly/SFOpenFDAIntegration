# **SFOpenFDAIntegration**

Salesforce Integration for FDA Recall Polling and Alerting

SFOpenFDAIntegration is a Salesforce integration that polls openFDA enforcement feeds for drugs, medical devices, food, and cosmetics. It normalizes the JSON responses into custom Salesforce records and drives automated alerts when incoming recalls match subscriber criteria, with error handling built into both Apex and Flow.

# **Why This Architecture Exists (and Where It Stops)**

Salesforce is a strong platform for operational state tracking, rule-based routing, and user notifications. It is the wrong tool for bulk reporting or historical data warehousing.

Trying to force multi-year analytical queries or dimensional reporting inside Salesforce runs directly into governor limits on CPU time, heap size, and SOQL joins. This design draws a deliberate boundary: keep Salesforce focused on active recall triage and immediate workflow escalation, and push historical trend analysis downstream to an analytical database via incremental extracts (though this project has a few trend reports and categorical ratios (age-groups for incidents, …) for reference.

```
flowchart LR
    subgraph External["External Regulatory Data"]
        FDA["openFDA REST APIs<br/>(Food, Drug, Device, Cosmetics)"]
    end

    subgraph Security["Trust and Authentication"]
        NC["Named Credentials /<br/>Remote Site Settings"]
    end

    subgraph Core["Salesforce Operational Layer"]
        APEX["FDA_RecallFetchAction<br/>(REST Callout and JSON Parsing)"]
        OBJ[("FDA_Recall__c and<br/>FDA_Cosmetics_Incident__c<br/>(External-ID Upsert)")]
        FLOW["Scheduled and Record-Triggered Flows<br/>(Routing and Fault Paths)"]
        ALERT["Targeted Alerts and<br/>Case or Task Escalation"]
    end

    subgraph Downstream["Downstream Analytics (Boundary)"]
        DW[("Analytical Warehouse / BI<br/>(Incremental Extract)")]
    end

    FDA <-->|HTTPS / JSON| NC
|---|APEX
    APEX -->|Upsert by External ID| OBJ
    OBJ --> FLOW
    FLOW -->|Matches Criteria| ALERT
    OBJ -.->|SystemModstamp / CDC| DW
```

# **Core Design Decisions**

* **Overlapping Polling schedule without redundancy via External IDs:** Recall records are upserted against deterministic FDA event and report identifiers (`Event_ID__c` and `Legacy_Report_ID__c`). Scheduled jobs can re-run overlapping query windows without creating duplicate records or clobbering active case work.  
* **Defensive Parsing and Governor-Limit Control:** `FDA_RecallFetchAction` isolates endpoint configuration from callout execution and checks for null or empty collections before processing. Partial or malformed upstream payloads fail cleanly instead of throwing unhandled exceptions mid-batch.  
* **Declarative Routing with Explicit Fault Paths:** Notification rules and email alerts live in Salesforce Flow so administrators can adjust criteria without touching Apex. Dedicated fault paths catch runtime errors and route diagnostics for review rather than dropping failures silently.  
* **Scoped Security:** Access to custom objects, fields, and the `openFDA Enforcements` Lightning application is grouped into a single permission set (`openFDA_Admin`) instead of modifying standard profiles.

# **Repository Structure**

t  
force-app/main/default/  
├── applications/  
│   └── openFDA\_Enforcement.app-meta.xml        \# Lightning application definition  
├── classes/  
│   ├── FDA\_RecallFetchAction.cls               \# Invocable Apex REST callout and JSON parser  
│   └── FDA\_RecallFetchActionTest.cls           \# Unit tests using HttpCalloutMock  
├── flows/  
│   └── ...                                     \# Scheduled polling and alert notification Flows  
├── objects/  
│   ├── FDA\_Recall\_\_c/                          \# Primary recall object and fields  
│   └── FDA\_Cosmetics\_Incident\_\_c/              \# Cosmetics incident object and fields  
└── permissionsets/  
└── openFDA\_Admin.permissionset-meta.xml    \# Object, field, and application permissions

````

## Testing and Verification

`FDA_RecallFetchActionTest` uses `HttpCalloutMock` to verify callout and parsing behavior deterministically without live network calls:

* **200 OK (Valid Payload):** Confirms JSON deserialization, field mapping, and external-ID upsert behavior.
* **200 OK (Empty Result Set):** Confirms clean execution when no new recalls are returned.
* **4xx / 5xx Error Responses:** Confirms error capture and fault-path handling.

### Deployment (Salesforce CLI)

```bash
# Log in to the target Developer Edition or Sandbox org
sf org login web --alias openfda-dev

# Deploy metadata to the org
sf project deploy start --source-dir force-app --target-org openfda-dev

# Assign the permission set
sf org assign permset --name openFDA_Admin --target-org openfda-dev

# Run Apex unit tests
sf apex run test --class-names FDA_RecallFetchActionTest --result-format human --target-org openfda-dev
````

