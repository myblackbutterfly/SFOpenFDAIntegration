# Healthcare CRM & AI Microservices Integration — CRM Connector (`SFOpenFDAIntegration`)

Salesforce integration for openFDA recall polling, normalization, alerting, and downstream AI triage orchestration. Part of the two-repository **Healthcare CRM & AI Microservices Integration** architecture, paired with [`openfda-ai-triage-microservice`](https://github.com/myblackbutterfly/openfda-ai-triage-microservice).

## Why This Architecture Exists (and Where It Stops)

Salesforce is effective for operational state tracking, rule-based routing, and notifications, but it is not suited for bulk analytical warehousing or multi-model LLM triage. This design keeps CRM workflows focused on ingestion, external-ID upserts, and escalation while delegating AI evaluation and immutable audit logging to external microservices and AWS storage.

```mermaid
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

    subgraph AI["AI Microservices & AWS Boundary"]
        TRIAGE["openfda-ai-triage-microservice<br/>(FastAPI / Uvicorn / Pydantic)"]
        S3[("Amazon S3<br/>(Partitioned Audit Logs)")]
    end

    subgraph Downstream["Downstream Analytics"]
        DW[("Analytical Warehouse / BI<br/>(Incremental Extract)")]
    end

    FDA <-->|HTTPS / JSON| NC
    NC --> APEX
    APEX -->|Upsert by External ID| OBJ
    OBJ --> FLOW
    FLOW -->|Matches Criteria| ALERT
    FLOW -.->|Async Triage| TRIAGE
    TRIAGE --> S3
    OBJ -.->|SystemModstamp / CDC| DW
```

## Core Design Decisions

* **Overlapping Polling Without Redundancy:** Records are upserted against deterministic FDA identifiers (`Event_ID__c` and `Legacy_Report_ID__c`), allowing overlapping schedules without duplicating active cases.
* **Defensive Parsing & Governor Control:** `FDA_RecallFetchAction` isolates endpoint configuration from callout execution and guards against null/empty collections or malformed upstream payloads.
* **Declarative Routing & Fault Paths:** Notification rules reside in Flow with explicit fault paths for diagnostics rather than silent drops.
* **Scoped Security:** Object, field, and Lightning app access are grouped in `openFDA_Admin` instead of mutating standard profiles.

## Architecture Diagrams (`FIG_01`–`FIG_05`)

Diagrams live in `docs/diagrams/` and are referenced from the companion microservice repository via raw GitHub URLs:

* [`docs/diagrams/FIG_01_Python_Microservice_Component_Architecture.jpg`](docs/diagrams/FIG_01_Python_Microservice_Component_Architecture.jpg) — Python microservice internal component & library architecture
* [`docs/diagrams/FIG_02_End_to_End_Integration_Sequence.jpg`](docs/diagrams/FIG_02_End_to_End_Integration_Sequence.jpg) — End-to-end integration sequence across API boundaries
* [`docs/diagrams/FIG_03_Clinical_Recall_State_Machine.jpg`](docs/diagrams/FIG_03_Clinical_Recall_State_Machine.jpg) — Clinical recall triage & alert state machine
* [`docs/diagrams/FIG_04_Hybrid_Cloud_Deployment_Topology.jpg`](docs/diagrams/FIG_04_Hybrid_Cloud_Deployment_Topology.jpg) — Hybrid cloud deployment topology
* [`docs/diagrams/FIG_05_Salesforce_and_Cloud_ETL_Map.jpg`](docs/diagrams/FIG_05_Salesforce_and_Cloud_ETL_Map.jpg) — Salesforce and cloud ETL map



force-app/main/default/
├── applications/
│   └── openFDA_Enforcement.app-meta.xml        # Lightning application definition
├── classes/
│   ├── FDA_RecallFetchAction.cls               # Invocable Apex REST callout and JSON parser
│   └── FDA_RecallFetchActionTest.cls           # Unit tests using HttpCalloutMock
├── flows/
│   └── ...                                     # Scheduled polling and alert notification Flows
├── objects/
│   ├── FDA_Recall__c/                          # Primary recall object and fields
│   └── FDA_Cosmetics_Incident__c/              # Cosmetics incident object and fields
└── permissionsets/
    └── openFDA_Admin.permissionset-meta.xml    # Object, field, and application permissions
docs/
└── diagrams/
    └── README.md                               # Figure index (FIG_01–FIG_05)
```

## Testing and Verification

`FDA_RecallFetchActionTest` uses `HttpCalloutMock` for deterministic verification without live network calls:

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
```
