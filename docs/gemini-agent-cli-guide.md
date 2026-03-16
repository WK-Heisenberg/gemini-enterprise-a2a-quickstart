# 🚀 Gemini Enterprise A2A Agent Setup CLI Guide

This guide provides a deep dive into the `gemini_agent_cli.sh` script—your automated command center for deploying and registering Agent-to-Agent (A2A) custom webhook services.

---

## 📋 Overview

The script is an interactive bash utility that automates the entire DevOps lifecycle for custom agents. It handles:
*   **🏗️ Scaffolding:** Generating boilerplate code from templates.
*   **☁️ Deployment:** Packaging containers and deploying to **Google Cloud Run**.
*   **🔗 Registration:** Registering your agent URL and skills with **Agent Engine**.
*   **🔐 Security:** Configuring IAM OIDC permissions and Third-Party OAuth resources.
*   **🧹 Teardown:** Cleaning up cloud resources to prevent orphaned costs.

---

## 🛠️ Interactive Menu Options

When you launch `./gemini_agent_cli.sh`, you are presented with the following high-level paths:

### 1️⃣ Option 1: Simple Custom Agent
**"The Deterministic Webhook"** — Ideal for fast, logic-based actions.
*   **Scaffolding:** Copies files from `templates/basic_agent/`.
*   **Deployment:** Deploys a Cloud Run service named `gemini-basic-echo`.
*   **Security:** Automatically grants `roles/run.invoker` to the Agent Engine service agent.
*   **Best For:** Database lookups, math, and wrapping simple REST APIs.

### 2️⃣ Option 2: Complex Custom Agent
**"The Intelligent ADK Router"** — Ideal for multi-turn conversations and tool reasoning.
*   **Scaffolding:** Copies files from `templates/advanced_agent/`.
*   **Deployment:** Deploys a Cloud Run service named `gemini-advanced-multi`.
*   **Environment:** Inject your `GEMINI_API_KEY` into the container for internal LLM routing.
*   **Best For:** Support bots, guided workflows, and multi-tool orchestration.

### 3️⃣ Option 3: Register an Existing External Agent
**"The Bring-Your-Own-Host Path"** — Use this for agents on AWS, Azure, or Cross-Project GCP.
*   **Requirements:** You must have an `agent-card.json` ready in your root directory.
*   **Auth Type A (OIDC):** Use for endpoints that validate Google Identity tokens.
    *   *Pro-Tip:* If using a different GCP Project, you must **manually** grant `run.invoker` to the source project's `discoveryengine` service agent.
*   **Auth Type B (OAuth 2.0):** Use for endpoints protected by **Okta, Azure AD, Auth0, etc.**
    *   The script will prompt for your Client ID, Secret, and Token URI to create a Vertex AI Auth Resource.

### 4️⃣ Option 4: Teardown / Delete All Infrastructure
**"The Clean Slate"** — A destructive command to wipe all CLI-created resources in the current project.
*   **Deletes:** Cloud Run services, IAM Service Accounts, and registered Agents.
*   **Vertex AI Cleanup:** Searches for and deletes associated Auth Resources and Agent Registry entries.
*   **Shortcut:** Run directly via `./gemini_agent_cli.sh teardown` or `-d`.

### 5️⃣ Option 5: Scaffold & Deploy Both Agents
**"The Demo Mode"** — Sequentially deploys both the Simple and Complex agents.
*   **Sequential Logic:** It deploys Option 1, then Option 2, ensuring both endpoints are live and registered side-by-side.
*   **Automatic Overwrites:** Uses the respective templates for each deployment automatically.

---

## 💡 Key Script Features

| Feature | Description |
| :--- | :--- |
| **Safe Overwrite** | If the script detects a `main.py` in your root, it will ask before overwriting it, protecting your custom code. |
| **IAM Propagation** | Includes a **90-second wait timer** after IAM changes to ensure Google Cloud's global permission state has synced before registration. |
| **API Key Injection** | Automatically detects your `.env` and passes the `GEMINI_API_KEY` to Cloud Run as an environment variable. |
| **Dynamic Discovery** | Uses `curl` and `python3` to search the Agent Engine API and find existing registrations for automated cleanup. |

---

## 🧪 Testing Your CLI Deployment

After any successful deployment (Options 1, 2, or 5):
1.  Verify the **Cloud Run** service is "Green" in the GCP Console.
2.  Open **Agent Engine** and find your agent in the "Agents" tab.
3.  Use the **Test Interface** to send a prompt.
4.  Check the **Logs** tab in Cloud Run to see the raw A2A JSON-RPC payloads arriving at your agent.
