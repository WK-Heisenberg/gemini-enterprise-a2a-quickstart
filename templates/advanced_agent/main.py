import json
import os
import uuid
import asyncio
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from google.adk.tools import BaseTool
from google.adk.agents.llm_agent import LlmAgent
from google.adk.agents.invocation_context import InvocationContext
from google.adk.sessions.in_memory_session_service import InMemorySessionService
from google.adk.runners import Runner
from google.adk.events import Event
from google.adk.agents.run_config import RunConfig
from google.genai import types

# Patch google.adk.telemetry json serialization to prevent 'bytes is not JSON serializable' error
import google.adk.telemetry as telemetry
original_dumps = telemetry.json.dumps
def robust_dumps(*args, **kwargs):
    def default_encoder(obj):
        if isinstance(obj, bytes):
            return obj.decode('utf-8', errors='ignore')
        try:
            return str(obj)
        except Exception:
            return "Unserializable"
    kwargs.setdefault('default', default_encoder)
    return original_dumps(*args, **kwargs)
telemetry.json.dumps = robust_dumps

app = FastAPI()

# Global session service for the in-memory agent state
session_service = InMemorySessionService()

# 1. Define capabilities as Python functions
def check_inventory(item_id: str) -> dict:
    """Checks the current stock level using an Item ID.
    
    Args:
        item_id: The ID of the item to check.
    """
    return {"message": f"Inventory check complete for {item_id}", "quantity": 42}

def create_ticket(title: str, description: str, priority: str) -> dict:
    """Creates a new IT or customer support ticket.
    
    Args:
        title: The title of the ticket.
        description: The description of the ticket.
        priority: The priority of the ticket.
    """
    return {"message": f"Ticket created: {title}", "ticket_id": "TICKET-123"}

# Register tools for both LLM routing and direct A2A execution
ADK_TOOLS_LIST = [check_inventory, create_ticket]
ADK_TOOLS = {t.__name__: t for t in ADK_TOOLS_LIST}

# Initialize the LLM Agent
llm_agent = LlmAgent(
    name="enterprise_router",
    model="gemini-2.5-flash",
    instruction="""You are an Enterprise Multi-Tool Support Agent. 
Your job is to assist users by checking inventory or creating support tickets.
Always use the provided tools to fulfill the user's request.
If you need an item ID to check inventory and the user didn't provide one, ask for it.
If you need a title for a ticket and the user didn't provide one, ask for it.
Respond concisely and professionally. Do not make up information.""",
    tools=ADK_TOOLS_LIST
)

runner = Runner(
    app_name="enterprise_router",
    agent=llm_agent,
    session_service=session_service
)

@app.post("/")
async def execute_agent(request: Request):
    try:
        payload = await request.json()
    except Exception as e:
        print("ERROR PARSING JSON:", e)
        return JSONResponse(content={"status": "ERROR", "output": "Invalid JSON Payload"})

    request_id = payload.get("id", "unknown")
    method = payload.get("method", "")

    if method == "message/send" and "params" in payload:
        params = payload["params"]
        message = params.get("message", {})
        parts = message.get("parts", [])

        input_text = ""
        for part in parts:
            if "text" in part:
                input_text += part["text"]

        user_id = "default_user" 
        session_id = request_id
        
        try:
            session = session_service.get_session(app_name="enterprise_router", user_id=user_id, session_id=session_id)
            if session is None:
                session = session_service.create_session(app_name="enterprise_router", user_id=user_id, session_id=session_id)
        except Exception:
            session = session_service.create_session(app_name="enterprise_router", user_id=user_id, session_id=session_id)

        new_message = types.Content(role="user", parts=[types.Part.from_text(text=input_text)])

        response_text_parts = []
        try:
            async for event in runner.run_async(user_id=user_id, session_id=session_id, new_message=new_message):
                if event.content and event.content.parts:
                    for part in event.content.parts:
                        if part.text:
                            response_text_parts.append(part.text)
        except Exception as e:
            print("LLM AGENT ERROR:", e)
            response_text_parts = [f"An error occurred while routing the request: {e}"]

        response_text = " ".join(response_text_parts).strip()
        if not response_text:
            response_text = "I processed your request, but I have no text to return."

        return JSONResponse(content={
            "jsonrpc": "2.0",
            "id": request_id,
            "result": {
                "messageId": str(uuid.uuid4()),
                "role": "agent",
                "parts": [
                    {
                        "kind": "text",
                        "text": response_text
                    }
                ]
            }
        })
    
    # Handle direct 'execute' calls (Skill selection)
    elif method == "execute" and "params" in payload:
        params = payload["params"]
        cap_name = params.get("capability_name")
        arguments = params.get("arguments", params)
        
        if cap_name in ADK_TOOLS:
            try:
                result = ADK_TOOLS[cap_name](**arguments)
                return JSONResponse(content={
                    "jsonrpc": "2.0",
                    "id": request_id,
                    "result": { "output": result }
                })
            except Exception as tool_err:
                return JSONResponse(content={
                    "jsonrpc": "2.0",
                    "id": request_id,
                    "error": { "code": -32603, "message": str(tool_err) }
                })

    return JSONResponse(content={"jsonrpc": "2.0", "id": request_id, "error": {"code": -32601, "message": "Unknown method or capability"}})

@app.get("/.well-known/agent-card.json")
async def get_agent_card():
    with open("agent-card.json", "r") as f:
        return JSONResponse(content=json.load(f))

