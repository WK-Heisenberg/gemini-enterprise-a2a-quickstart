# 🗺️ Architecture Diagrams & Decision Matrices

This document provides visual workflows and decision matrices to help you understand the Gemini Enterprise A2A framework, how requests flow through the system, and how to choose the right hosting and authentication patterns for your custom agents.

## 🌊 1. A2A Request Workflow

The following sequence diagram illustrates the end-to-end flow of a user request from the Gemini Enterprise UI to a custom agent, highlighting the differences between a "Simple" (deterministic) agent and a "Complex" (LLM-powered) agent.

```mermaid
sequenceDiagram
    actor User
    participant GE as Gemini Enterprise UI<br/>(Orchestrator)
    participant Auth as Security Layer<br/>(OIDC / OAuth 2.0)
    participant API as FastAPI Web Server
    participant ADK as Google ADK
    participant Tools as Custom Python Functions
    participant LLM as Internal LLM<br/>(gemini-2.5-flash)

    User->>GE: "Check my flight status for UA123"
    note over GE: Orchestrator checks registered<br/>Agent Cards for matching skills
    GE->>Auth: Sends A2A JSON-RPC payload
    Auth-->>Auth: Validate Identity (OIDC/OAuth)
    Auth->>API: Forwards authorized payload
    API->>API: Parse JSON-RPC, extract text/session
    
    API->>ADK: Route to ADK Runner (`message/send` or `execute`)
    
    alt Simple Agent (Deterministic)
        note over ADK, Tools: Direct execution pattern (No internal LLM)
        ADK->>Tools: Execute Python function directly
        Tools-->>ADK: Return raw result (e.g., JSON)
    else Complex Agent (Intelligent Router)
        note over ADK, LLM: Reasoning & multi-tool pattern
        ADK->>LLM: Send user text + System Instructions + Tool Schemas
        LLM-->>ADK: "I need to call a tool: check_flight_status"
        ADK->>Tools: Intercept & execute Python function
        Tools-->>ADK: Return raw result
        ADK->>LLM: Feed tool result back to LLM
        LLM-->>ADK: Generate final conversational response
    end
    
    ADK-->>API: Return final response payload
    API-->>GE: Return standardized A2A JSON-RPC response
    GE-->>User: Display agent response in chat
```

---

## ☁️ 2. Hosting Options Decision Matrix

When building an agent, you must decide where its code and infrastructure will live. The CLI tool supports both native and external patterns.

| Feature / Criteria | Native Cloud Run (CLI Track 1) | External / Third-Party (CLI Track 2) |
| :--- | :--- | :--- |
| **Ideal For** | Quick prototyping, enterprise deployments entirely within the same GCP project. | ISVs, AWS, Azure, On-Premise, or Cross-Project GCP deployments. |
| **CLI Options** | Option 1 (Simple) or Option 2 (Complex) | Option 3 (Register Existing External Agent) |
| **Infrastructure** | Handled automatically by the CLI (builds Docker container, deploys to Cloud Run). | You must build, host, and secure the infrastructure yourself. |
| **Network Access** | Deployed privately (no unauthenticated public internet access). | Must be accessible over the internet by Gemini Enterprise (Agent Engine). |
| **Agent Card** | Scaffolds automatically; you just edit the local file. | You must host or manually provide an `agent-card.json`. |
| **Pros** | Fastest setup; fully automated IAM and container deployment; zero networking headaches. | Complete control over infrastructure, language (Node, Java, etc.), and scaling. |
| **Cons** | Restricted to Python (via ADK) and GCP Cloud Run in the current project. | Requires manual DevOps, security configuration, and endpoint management. |

---

## 🔐 3. Authentication & Security Patterns

Securing the connection between Gemini Enterprise and your agent is critical. The right choice depends heavily on your hosting strategy and identity provider. 

### Authentication Decision Guide

Use the flowchart below to determine the correct authentication method for your agent.

```mermaid
flowchart TD
    Start["Where is your agent hosted?"] --> Q1{"In the same Google Cloud<br/>Project as Gemini Enterprise (Agent Engine)?"}
    
    Q1 -- Yes --> Native["Deploy via CLI to Cloud Run"]
    Native --> Auth1["Native Agent Engine OIDC<br/>(Automatic IAM via CLI)"]
    
    Q1 -- No --> Q2{"Are you hosting on GCP<br/>in a DIFFERENT Project?"}
    
    Q2 -- Yes --> Q3{"Can you grant IAM roles<br/>in the destination project?"}
    Q3 -- Yes --> Auth2["Custom OIDC / Service Account<br/>(Grant 'roles/run.invoker' manually)"]
    Q3 -- No --> Q4{"Are you using an external<br/>Identity Provider?"}
    
    Q2 -- No (AWS, Azure, On-Prem) --> Q4
    
    Q4 -- Yes (Okta, Azure AD, Ping, Auth0) --> Auth3["Third-Party OAuth 2.0<br/>(Client ID / Secret)"]
    Q4 -- No (Custom Webhook / API Gateway) --> Auth4["Custom OIDC / Service Account<br/>(Validate Google JWT signatures manually)"]
    
    classDef native fill:#d4edda,stroke:#28a745,stroke-width:2px,color:#000;
    classDef external fill:#fff3cd,stroke:#ffc107,stroke-width:2px,color:#000;
    classDef oauth fill:#cce5ff,stroke:#007bff,stroke-width:2px,color:#000;
    
    class Auth1 native;
    class Auth2 external;
    class Auth4 external;
    class Auth3 oauth;
```

### Authentication Comparison Matrix

| Authentication Scheme | When to Use It | How it Works | CLI Configuration |
| :--- | :--- | :--- | :--- |
| **Native Agent Engine OIDC (Google IAM)** | You are deploying natively to **Cloud Run in the same GCP project** as Gemini Enterprise (Agent Engine). | Agent Engine uses its default Service Agent (e.g., `discoveryengine` service account) to generate a secure OIDC token. Cloud Run inherently validates this. | **Automatic.** The CLI (Options 1/2) grants `roles/run.invoker` to the Agent Engine service agent automatically. |
| **Custom OIDC / Service Account** | You are hosting a custom webhook that validates standard Google OIDC tokens, or deploying to **Cloud Run in a different GCP project**. | Gemini generates an OIDC token signed by a Google Service Account. Your external gateway must decode and validate the JWT signature. | **Option 3 -> Auth Option 1.** *Note: For cross-project Cloud Run, you must manually grant the `roles/run.invoker` IAM binding in the destination project.* |
| **Third-Party OAuth 2.0** | You are exposing an endpoint protected by an external Identity Provider (e.g., **Okta, Azure AD, Auth0, Ping**). | Gemini authenticates against your IDP using Client Credentials (Client ID/Secret) to fetch an access token, which it attaches to the A2A payload. | **Option 3 -> Auth Option 2.** The CLI will prompt you for the Client ID, Secret, and Token URI to configure an Agent Engine Auth Resource. |

### High-Level Authentication Flows

The following diagram illustrates the fundamental differences between the Google-native OIDC flow and a standard Third-Party OAuth 2.0 flow.

```mermaid
sequenceDiagram
    participant GE as Gemini Enterprise<br/>(Agent Engine)
    participant IDP as Identity Provider<br/>(Google IAM or 3rd Party)
    participant Agent as Custom Agent<br/>(Cloud Run or External Gateway)

    note over GE, Agent: Scenario A: Native OIDC / Google IAM (Cloud Run)
    GE->>IDP: Request OIDC Token via Default Service Agent
    IDP-->>GE: Return signed JWT (OIDC Token)
    GE->>Agent: Send A2A Request + Header: Authorization: Bearer <JWT>
    Agent->>Agent: Cloud Run internal proxy verifies Google signature natively
    Agent-->>GE: 200 OK + JSON-RPC Response

    note over GE, Agent: Scenario B: Third-Party OAuth 2.0 (Okta, Azure AD)
    GE->>IDP: Send Client ID & Client Secret (Client Credentials Grant)
    IDP-->>GE: Return Access Token
    GE->>Agent: Send A2A Request + Header: Authorization: Bearer <Access Token>
    Agent->>Agent: External Gateway validates Access Token with IDP
    Agent-->>GE: 200 OK + JSON-RPC Response
```

## 🤖 4. Agent Type Decision Matrix

Choosing whether to build a Simple or Complex agent impacts development time, cost, and user experience.

| Feature | Simple Agent ("Dumb Webhook") | Complex Agent ("Intelligent Sub-Agent") |
| :--- | :--- | :--- |
| **CLI Template** | Option 1 | Option 2 |
| **Internal Brain** | None (Direct Execution) | LLM (e.g., `gemini-2.5-flash`) |
| **Cost Profile** | Extremely low (compute only) | Higher (compute + LLM token usage per turn) |
| **Latency** | Sub-second | Slower (requires LLM generation time) |
| **Conversational Ability** | None. Expects perfect inputs and returns raw outputs. | High. Can ask clarifying questions and format outputs conversationally. |
| **Best Used For** | Fast database lookups, deterministic math, simple triggers, wrapping strict REST APIs. | Multi-step workflows, internal support bots, synthesizing data from multiple APIs. |

---

## 🧠 5. Reasoning Engine vs. A2A Framework

Use this matrix to decide between using the Google-native Reasoning Engine (managed runtime) and the A2A Framework (custom hosting).

| Feature | Reasoning Engine (Native) | A2A Framework (This Repo) |
| :--- | :--- | :--- |
| **Logic Location** | Runs *inside* Google's managed sandbox. | Runs *on your infrastructure* (Cloud Run, AWS, etc.). |
| **Flexibility** | Restricted to libraries/environments provided in the sandbox. | **Unlimited.** Use any OS library, Python version, or driver. |
| **Portability** | Hard-coded to Vertex AI. | **High.** Move to any cloud or on-prem without code changes. |
| **Network** | Shared Google network (requires VPC-SC for private data). | **Private.** Can sit inside your VPC for direct SQL/DB access. |
| **Security** | OIDC managed by Google. | Supports **Third-Party OAuth 2.0** (Okta, Azure AD, etc.). |
| **Ideal For** | Quick, internal Google Cloud-native agents. | Production-grade agents requiring custom security or private data. |
