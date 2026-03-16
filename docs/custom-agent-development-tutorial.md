# 🛠️ Comprehensive How-To Guide: Building & Deploying Custom A2A Agents

This guide provides detailed, step-by-step instructions on how to write custom code for your own Google Agent Development Kit (ADK) agents, and how to deploy and register them with Gemini Enterprise.

It covers two primary tracks:
1.  **☁️ Native Cloud Run Deployment:** Deploying custom code (both Simple and Complex agents) directly into your Google Cloud project using secure API Keys and OIDC.
2.  **🌍 External / Third-Party Registration:** Building your agent elsewhere (AWS, Azure, On-Prem, or a different GCP project) and securely registering that external URL with Gemini Enterprise via OAuth 2.0 or Service Account Identity.

---

## 📂 Where to Edit Your Code

When you use the CLI to scaffold an agent, it copies the boilerplate files into the **Root Directory** of this repository.

*   **Edit `main.py`** (in the root) to add your Python logic and tools.
*   **Edit `agent-card.json`** (in the root) to define your agent's metadata and skills.

The files inside the `/templates` folder should be left alone; they are only used as fresh backups for the CLI!

---

## 🛤️ Track 1: Native Cloud Run Deployment (Custom Code)

The fastest and most secure way to deploy an agent is to host it natively on Google Cloud Run within the same organization as your Vertex AI setup. 

To start, you will use the CLI to generate the "scaffolding" (the boilerplate web server) and then inject your custom Python logic.

### 1️⃣A. Building a Simple Custom Agent (Custom Echo / Text Processor)

A "Simple Custom Agent" is ideal when you don't need complex LLM reasoning or multi-tool routing. It simply takes the user's text, processes it (e.g., translates it, formats it, echoes it), and returns a result.

**Ideal For:** 
*   🗄️ **Database Queries:** Fetching records via SQL or Vector Search.
*   🌐 **API Wrappers:** Wrapping existing REST APIs (Weather, Finance, Jira).
*   ⚡ **Action Triggers:** Starting a CI/CD build or sending a Slack alert.
*   🧮 **Deterministic Logic:** Performing 100% accurate math or unit conversions.

**Step 1: Generate Scaffolding**
1. Run `./gemini_agent_cli.sh`
2. Select **Option 1 (Simple Custom Agent)**.
3. If this is your first time, the CLI will generate the boilerplate `main.py` and `agent-card.json`. When it asks if you want to proceed with deployment, type `n` to pause so you can edit the files.
*(💡 Tip: If you run the CLI again later, it will detect your custom files and ask if you want to overwrite them. Simply type `n` to keep your custom code and proceed straight to deployment!)*

**Step 2: Write Custom Logic (`main.py`)**
Open `main.py`. Find the `EchoTool` class and rewrite it to perform your custom logic. For example, a simple text uppercase tool:

```python
from google.adk.tools import BaseTool

class UppercaseTool(BaseTool):
    name: str = "uppercase_tool"
    description: str = "Converts user text to uppercase."

    def execute(self, input: str) -> dict:
        return {"output": input.upper()}

# Register your new tool
ADK_TOOLS = {
    "uppercase_tool": UppercaseTool(name="uppercase_tool", description="Converts user text to uppercase.")
}
```

**Step 3: Update the Agent Card (`agent-card.json`)**
Open `agent-card.json` and ensure the Gemini Orchestrator knows about your new tool name.

```json
  "skills": [
    {
      "id": "uppercase_task",
      "name": "uppercase_tool",
      "description": "Converts user text to uppercase.",
      "type": "function",
      "tags": ["text", "format"],
      "inputSchema": { "type": "object", "properties": { "input": { "type": "string" } }, "required": ["input"] }
    }
  ]
```

**Step 4: Deploy**
Run `./gemini_agent_cli.sh`, select **Option 1**, and let the script deploy your custom code to Cloud Run and register it.

---

### 1️⃣B. Building a Complex Custom Agent (Multi-Tool ADK)

A "Complex Custom Agent" uses an LLM as a "Brain" to read user intent, ask follow-up questions, and decide which of your custom Python functions (tools) to execute.

**Ideal For:**
*   💬 **Conversational Support:** Gathering missing info (IDs, emails) before calling a database.
*   📊 **Smart Synthesis:** Combining data from 3+ tools into one cohesive, friendly answer.
*   🧭 **Guided Workflows:** Guiding users through multi-step forms or troubleshooting steps.
*   🧑‍🏫 **SME Advisory:** Analyzing internal data and providing expert technical or business recommendations.

**Step 1: Generate Scaffolding**
1. Run `./gemini_agent_cli.sh`
2. Select **Option 2 (Complex Custom Agent)**.
3. If this is your first time, the CLI will generate the boilerplate files. When it asks if you want to proceed with deployment, type `n` to pause so you can edit them.
*(💡 Tip: If you run the CLI again later, it will detect your custom files and ask if you want to overwrite them. Type `n` to safely skip scaffolding and deploy your custom code.)*

**Step 2: Write Custom Python Tools (`main.py`)**
Open `main.py`. Delete the default `check_inventory` tools. Write your own standard Python functions. The ADK uses Python type hints (`str`, `int`) and docstrings to automatically tell the LLM how to use them.

*Example: An Airline Support Agent with 3 tools:*
```python
def check_flight_status(flight_number: str) -> dict:
    """Checks the status of a commercial flight.
    
    Args:
        flight_number: The alphanumeric flight code (e.g., UA123).
    """
    return {"status": "On Time", "gate": "B12", "departure": "10:00 AM"}

def calculate_baggage_fee(weight_lbs: int, class_type: str) -> dict:
    """Calculates the fee for checked baggage.
    
    Args:
        weight_lbs: The weight of the bag in pounds.
        class_type: The ticket class (e.g., economy, business).
    """
    fee = 0 if class_type.lower() == "business" else (50 if weight_lbs > 50 else 30)
    return {"fee_usd": fee}

def book_lounge_access(passenger_name: str) -> dict:
    """Books a pass for the airport VIP lounge."""
    return {"confirmation": "L-88921", "message": f"Lounge booked for {passenger_name}"}
```

**Step 3: Update the LLM Agent Brain (`main.py`)**
Register your functions and give the LLM custom instructions on how to behave.

```python
# Register the functions
ADK_TOOLS_LIST = [check_flight_status, calculate_baggage_fee, book_lounge_access]
ADK_TOOLS = {t.__name__: t for t in ADK_TOOLS_LIST}

# Configure the LLM
llm_agent = LlmAgent(
    name="airline_support_agent",
    model="gemini-2.5-flash",
    instruction="""You are an Airline Customer Support Agent.
You have tools to check flight status, calculate baggage fees, and book lounge access.
If you need more information (like a flight number) to run a tool, ask the user.
Provide helpful, conversational responses.""",
    tools=ADK_TOOLS_LIST
)
```

**Step 4: Update the Agent Card (`agent-card.json`)**
Gemini Enterprise must know these tools exist so it can route traffic to you. Update the `"skills"` array with JSON schemas matching your Python functions.

```json
  "skills": [
    {
      "id": "flight_status",
      "name": "check_flight_status",
      "description": "Checks the status of a flight.",
      "type": "function",
      "inputSchema": { 
          "type": "object", 
          "properties": { "flight_number": { "type": "string" } }, 
          "required": ["flight_number"] 
      }
    },
    {
      "id": "baggage_fee",
      "name": "calculate_baggage_fee",
      "description": "Calculates luggage pricing.",
      "type": "function",
      "inputSchema": { 
          "type": "object", 
          "properties": { 
              "weight_lbs": { "type": "integer" }, 
              "class_type": { "type": "string" } 
          }, 
          "required": ["weight_lbs", "class_type"] 
      }
    }
  ]
```

**Step 5: Deploy**
Run `./gemini_agent_cli.sh` and select **Option 2**. The CLI will containerize your custom Python code, deploy it to a secure Cloud Run service, set up IAM OIDC permissions, and register your new Airline Agent with Gemini Enterprise.

---

## 🛤️ Track 2: External / Third-Party Registration

If you are an ISV hosting your agent on **AWS, Azure, an On-Premise datacenter, or a different Google Cloud organization**, you cannot use the CLI's Cloud Run deployment option.

Instead, you build and host your agent on your own infrastructure, and use the CLI purely to **Securely Register** your external URL with Gemini Enterprise.

### 🌐 Preparing Your External Agent
1. **Understand the Protocol:** Your external server (whether built in Python, Node.js, or Java) must accept an HTTP `POST` request containing a JSON-RPC payload formatted to the **Agent-to-Agent (A2A)** specification.
2. **Host the Server:** Deploy your application to your chosen provider (e.g., AWS API Gateway + Lambda).
3. **Write an Agent Card:** You must manually write an `agent-card.json` file detailing your agent's name and skills. Save this file locally in the directory where you run this CLI.

### 🔐 Security Configurations & Testing

You must secure your external endpoint. Gemini Enterprise supports two methods for authenticating against external third-party URLs:
1. **Third-Party OAuth 2.0 (e.g., Okta, Azure AD, Auth0)**
2. **Google Service Account Identity (OIDC)**

For detailed instructions on how to use the CLI (Option 3) to register these security schemes, configure cross-project OIDC IAM permissions, and test your external agent registration, please refer to the **[Gemini Agent CLI Guide](gemini-agent-cli-guide.md)**.Once registered via Option 3, your external agent will immediately appear in the Vertex AI Agent Engine console. Open the Test Interface and send a prompt to verify that Vertex AI successfully traverses the internet, authenticates against your external gateway, and receives a valid JSON-RPC response from your infrastructure.