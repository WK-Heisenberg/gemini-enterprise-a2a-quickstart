# 🤖 Gemini Enterprise: ISV Partner A2A Agent Integration Framework

Welcome to the unified framework for integrating external services with **Gemini Enterprise** using the **Agent-to-Agent (A2A)** architecture.

This repository provides a **fully automated, interactive CLI** designed for Independent Software Vendors (ISVs) and developers to rapidly scaffold, deploy, and securely register intelligent agents.

---

## 🎯 What This Repository Does

Building a secure, enterprise-grade agent requires more than just writing Python code. It involves provisioning infrastructure, configuring Identity and Access Management (IAM), adhering to strict JSON-RPC networking protocols, and managing API registrations.

**This framework automates the entire DevOps lifecycle:**
- **🪄 Scaffolding:** Instantly generates boilerplate FastAPI and Google Agent Development Kit (ADK) code.
- **🔐 Secure Hosting:** Containerizes and deploys your agent to a private, secure Google Cloud Run service.
- **🛡️ IAM Provisioning:** Automatically configures OpenID Connect (OIDC) permissions so Vertex AI can securely invoke your agent without exposing it to the public internet.
- **🔗 Automated Registration:** Dynamically updates your `agent-card.json` and registers your new agent with the Gemini Enterprise API in seconds.
- **🧹 Lifecycle Management:** Provides a clean "Teardown" mechanism to sweep and delete Cloud Run services and orphaned agent registrations.

---

## 📂 Repository Layout

*   **`gemini_agent_cli.sh`**: The main entry point. Run this bash script to start the interactive CLI.
*   **`/docs/`**: Detailed [Architecture Diagrams](docs/architecture-diagrams.md), Tutorials, and Guides.
*   **`.env.example`**: Template for your local configuration.
*   **`/templates/`**: Factory default agent code for Simple and Complex paths.

---

## 💻 Local Development & Testing

You don't need to deploy to the cloud to test your agent logic. This framework is designed for a fast local developer experience.

### 1. Run the Server Locally
Ensure you have Python 3.11+ installed, then:
```bash
# Create and activate venv
python3 -m venv venv
source venv/bin/activate

# Install dependencies
pip install -r requirements.txt

# Start the server (Option 2/Complex Agent requires a GEMINI_API_KEY)
export GEMINI_API_KEY="your-key-here"
uvicorn main:app --reload
```

### 2. Test the A2A Protocol via cURL
Once your local server is running, you can mock an incoming request from Gemini Enterprise (Agent Engine) using `curl`. This allows you to debug your Python tools and LLM routing without leaving your terminal.

```bash
curl -X POST http://127.0.0.1:8000/ \
  -H "Content-Type: application/json" \
  -d @docs/sample_a2a_request.json
```

---

## 🚀 Cloud Deployment Quick Start

The entire workflow is managed through our interactive command-line tool.

### 1. Prerequisites
*   A Google Cloud Project with the **Vertex AI Search and Conversation API** enabled.
*   The `gcloud` CLI installed and authenticated (`gcloud auth login`).
*   An existing **Vertex AI Agent Engine App** (Make sure you have your `ENGINE_ID` ready).

### 2. Launch the CLI
Simply execute the master script and follow the on-screen prompts:

```bash
chmod +x gemini_agent_cli.sh
./gemini_agent_cli.sh
```

### 3. Choose Your Path
The CLI will guide you through options to deploy:

*   **Path 1: Simple Custom Agent**: For fast, deterministic programmatic actions (the webhook pattern).
*   **Path 2: Complex Custom Agent**: For intelligent, multi-tool ADK routers powered by an LLM.
*   **Path 3: External Agents**: To securely register third-party agents hosted on AWS, Azure, or On-Premise environments.
*   **Path 5: Both Agents**: Automatically scaffold and deploy both Simple and Complex agents for demo purposes.

---

## 📖 Detailed Documentation

Ready to start writing your own custom Python tools or want to understand the underlying architecture? Explore our detailed guides:

1.  **[Architecture & Design Guide](docs/architecture-and-design-guide.md)**: A deep dive into the 3-layer architecture (Orchestrator, Web Server, ADK Brain), core terminology, and the DevOps automation logic.
2.  **[Custom Agent Development Tutorial](docs/custom-agent-development-tutorial.md)**: Step-by-step instructions on coding your own Simple and Complex agents, writing custom ADK tools, and registering external agents hosted outside of Google Cloud.
3.  **[Gemini Agent CLI Guide](docs/gemini-agent-cli-guide.md)**: A comprehensive reference for all options available in the deployment script, including testing procedures and handling cross-project setups.

---

## 🧪 Testing Your Integrated Agent

Once your agent is deployed via the CLI:
1.  Go to the **Vertex AI Agent Engine** console in Google Cloud.
2.  Select your App and open the **Test Interface** (the chat window).
3.  Try a prompt (e.g., *"Check inventory for item 12345"*) to trigger your agent.
4.  View live execution logs in the **Cloud Run Log Explorer** to verify the backend tool-loop in action.
