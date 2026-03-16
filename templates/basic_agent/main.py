import json
import os
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from google.adk.tools import BaseTool

app = FastAPI()

# 1. Define capabilities using Google ADK Tools
class EchoTool(BaseTool):
    name: str = "echo_task"
    description: str = "Echoes back the input."

    def execute(self, input: str) -> dict:
        return {"output": f"Echo: {input}"}

# Register ADK Tools
ADK_TOOLS = {
    "echo_task": EchoTool(name="echo_task", description="Echoes back the input.")
}

@app.post("/")
async def execute_agent(request: Request):
    # SECURITY NOTE: Because this is deployed privately to Cloud Run, 
    # Google's IAM Identity-Aware Proxy guarantees that only authorized 
    # Google Service Accounts can reach this code. No manual header 
    # checking is required here.
    try:
        payload = await request.json()
        print("RECEIVED PAYLOAD:", json.dumps(payload, indent=2))
    except Exception as e:
        print("ERROR PARSING JSON:", e)
        payload = {}
        
    # 2. Map A2A payload to Google ADK execution
    
    # Handle JSON-RPC payload format from Vertex AI
    request_id = payload.get("id", "unknown")
    method = payload.get("method", "")
    
    if method == "message/send" and "params" in payload:
        # A2A conversational payload format
        params = payload["params"]
        message = params.get("message", {})
        parts = message.get("parts", [])
        
        input_text = ""
        for part in parts:
            if "text" in part:
                input_text += part["text"]
                
        arguments = {"input": input_text}
        cap_name = "echo_task"
    elif method == "execute" and "params" in payload:
        params = payload["params"]
        cap_name = params.get("capability_name", "echo_task")
        arguments = params.get("arguments", params)
    else:
        # Fallback to direct payload format
        arguments = payload.get("arguments", payload)
        cap_name = payload.get("capability_name", "echo_task")

    # Sanitize arguments before passing to the tool
    if isinstance(arguments, dict):
        arguments.pop("id", None)
        arguments.pop("jsonrpc", None)
        arguments.pop("method", None)
    else:
        arguments = {}

    # Fallback for simple testing
    if cap_name not in ADK_TOOLS:
        cap_name = "echo_task"
        if "input" not in arguments:
            arguments["input"] = payload.get("input", str(payload))
            
    try:
        result = ADK_TOOLS[cap_name].execute(**arguments)
        
        # Format response based on whether it was a JSON-RPC request
        if method == "message/send":
            import uuid
            return JSONResponse(content={
                "jsonrpc": "2.0",
                "id": request_id,
                "result": {
                    "messageId": str(uuid.uuid4()),
                    "role": "agent",
                    "parts": [
                        {
                            "kind": "text",
                            "text": str(result.get("output", result))
                        }
                    ]
                }
            })
        elif method == "execute":
            return JSONResponse(content={
                "jsonrpc": "2.0",
                "id": request_id,
                "result": {
                    "output": result
                }
            })
        else:
            return JSONResponse(content={"status": "SUCCESS", "output": result})
    except Exception as tool_err:
        if method in ["message/send", "execute"]:
            return JSONResponse(content={
                "jsonrpc": "2.0",
                "id": request_id,
                "error": {
                    "code": -32603,
                    "message": f"Tool execution failed: {str(tool_err)}"
                }
            })
        else:
            return JSONResponse(content={"status": "ERROR", "output": f"Tool execution failed: {str(tool_err)}"})

@app.get("/.well-known/agent-card.json")
async def get_agent_card():
    with open("agent-card.json", "r") as f:
        return JSONResponse(content=json.load(f))
