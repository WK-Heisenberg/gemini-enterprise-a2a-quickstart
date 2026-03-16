#!/bin/bash
set -e

# Colors
GREEN='\033[0;32m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${BLUE}======================================================${NC}"
echo -e "${GREEN}        Gemini Enterprise A2A Agent Setup CLI${NC}"
echo -e "${YELLOW}          (Type 'q' at any prompt to quit)${NC}"
echo -e "${BLUE}======================================================${NC}"
echo ""

# Ensure gcloud is authenticated
if ! gcloud auth print-access-token &> /dev/null; then
    echo -e "${RED}Error: You are not authenticated with Google Cloud.${NC}"
    echo "Please run: gcloud auth login"
    exit 1
fi

ACCESS_TOKEN=$(gcloud auth print-access-token)

# --- Environment Setup ---
echo -e "${CYAN}--- Step 1: Environment Configuration ---${NC}"
if [ -f ".env" ]; then
    set -a
    source .env
    set +a
    echo "Loaded existing .env file."
else
    echo "No .env file found. Let's create one."
fi

# Activate virtual environment if it exists
if [ -d "venv" ]; then
    echo -e "${CYAN}Activating virtual environment...${NC}"
    source venv/bin/activate
fi

save_env() {
    local var_name=$1
    local val=${!var_name}
    if [ ! -f ".env" ]; then touch .env; fi
    grep -v "^${var_name}=" .env > .env.tmp 2>/dev/null || true
    echo "${var_name}=${val}" >> .env.tmp
    mv .env.tmp .env
}

prompt_env() {
    local var_name=$1
    local prompt_text=$2
    local current_val=${!var_name}

    # Mask sensitive values (like API keys or secrets) for display
    local display_val="$current_val"
    if [[ "$var_name" == *"KEY"* ]] || [[ "$var_name" == *"SECRET"* ]] || [[ "$var_name" == *"TOKEN"* ]]; then
        if [ ! -z "$current_val" ]; then
            if [ ${#current_val} -gt 8 ]; then
                display_val="${current_val:0:4}****${current_val: -4}"
            else
                display_val="********"
            fi
        fi
    fi

    if [ -z "$current_val" ]; then
        read -p "$prompt_text: " input_val
        if [[ "$input_val" =~ ^[Qq]$ ]]; then echo -e "${YELLOW}Exiting CLI.${NC}"; exit 0; fi
        export $var_name="$input_val"
    else
        read -p "$prompt_text [$display_val]: " input_val
        if [[ "$input_val" =~ ^[Qq]$ ]]; then echo -e "${YELLOW}Exiting CLI.${NC}"; exit 0; fi
        if [ ! -z "$input_val" ]; then
            export $var_name="$input_val"
        else
            export $var_name="$current_val"
        fi
    fi
    save_env "$var_name"
}
if [ "$1" == "teardown" ] || [ "$1" == "--teardown" ] || [ "$1" == "-d" ] || [ "$1" == "4" ]; then
    PATH_CHOICE="4"
fi

if [ "$PATH_CHOICE" == "4" ] && [ ! -z "$PROJECT_ID" ] && [ ! -z "$LOCATION" ]; then
    echo -e "${YELLOW}Teardown mode initiated. Using existing environment configuration.${NC}\n"
else
    prompt_env "PROJECT_ID" "Enter your Google Cloud Project ID"
    if [ -z "$PROJECT_NUMBER" ] && [ ! -z "$PROJECT_ID" ]; then
        PROJECT_NUMBER=$(gcloud projects describe $PROJECT_ID --format="value(projectNumber)" 2>/dev/null || echo "")
    fi
    prompt_env "PROJECT_NUMBER" "Enter your Google Cloud Project Number"
    prompt_env "LOCATION" "Enter your Vertex AI Location (e.g., global, us-central1)"
    prompt_env "ENGINE_ID" "Enter your Vertex AI Agent Engine App ID"
    prompt_env "GEMINI_API_KEY" "Enter your Gemini API Key (Required for LLM Routing)"

    echo -e "${GREEN}Environment configured.${NC}\n"
fi

# --- Main Menu ---
if [ -z "$PATH_CHOICE" ]; then
    echo -e "${CYAN}--- Step 2: Choose Your Agent Path ---${NC}"
    echo "1) Simple Custom Agent (Scaffold/Deploy Deterministic Webhook)"
    echo "2) Complex Custom Agent (Scaffold/Deploy Intelligent ADK Router)"
    echo "3) Register an Existing External Agent (AWS, Azure, On-Prem)"
    echo "4) Teardown / Delete All Infrastructure"
    echo "5) Scaffold & Deploy Both Simple and Complex Agents"
    echo "q) Quit / Exit"
    read -p "Select an option (1-5, q): " PATH_CHOICE
    echo ""
    
    if [[ "$PATH_CHOICE" =~ ^[Qq]$ ]]; then
        echo -e "${YELLOW}Exiting CLI.${NC}"
        exit 0
    fi
fi

if [ "$PATH_CHOICE" == "4" ]; then
    echo -e "${RED}--- WARNING: INFRASTRUCTURE TEARDOWN ---${NC}"
    echo "The following resources will be permanently deleted:"
    echo " 1. Cloud Run Services:"
    echo "      - gemini-basic-echo (us-central1)"
    echo "      - gemini-advanced-multi (us-central1)"
    echo " 2. Service Account:"
    echo "      - a2a-agent-invoker@${PROJECT_ID}.iam.gserviceaccount.com"
    
    # Query agents beforehand to list them
    AGENT_LIST_URL="https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/projects/${PROJECT_NUMBER}/locations/${LOCATION}/collections/default_collection/engines/${ENGINE_ID}/assistants/default_assistant/agents"
    EXISTING_AGENTS=$(curl -s -X GET -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "${AGENT_LIST_URL}")

    MATCHING_AGENT_DISPLAY_NAMES=$(python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    agents = data.get('agents', [])
    matches = [a.get('displayName', 'Unknown') for a in agents if a.get('displayName') in ['Enterprise Multi-Tool Support Agent', 'Enterprise Basic Echo Agent', 'CLI Registered A2A Agent', 'Mock External Agent']]
    print('\n'.join(matches))
except Exception:
    pass
" <<< "$EXISTING_AGENTS")

    MATCHING_AGENT_NAMES=$(python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    agents = data.get('agents', [])
    matches = [a['name'] for a in agents if a.get('displayName') in ['Enterprise Multi-Tool Support Agent', 'Enterprise Basic Echo Agent', 'CLI Registered A2A Agent', 'Mock External Agent']]
    print('\n'.join(matches))
except Exception:
    pass
" <<< "$EXISTING_AGENTS")

    if [ ! -z "$MATCHING_AGENT_DISPLAY_NAMES" ]; then
        echo " 3. Registered Agents in Gemini Enterprise:"
        while IFS= read -r line; do
            echo "      - $line"
        done <<< "$MATCHING_AGENT_DISPLAY_NAMES"
    else
        echo " 3. Registered Agents in Gemini Enterprise: (None found)"
    fi

    if [ ! -z "$AUTH_RESOURCE_NAME" ]; then
        echo " 4. Vertex AI Auth Resource:"
        echo "      - $AUTH_RESOURCE_NAME"
    fi

    echo ""
    read -p "Are you sure you want to delete these resources? (y/N): " CONFIRM_1
    if [[ "$CONFIRM_1" =~ ^[Qq]$ ]]; then echo -e "${YELLOW}Exiting CLI.${NC}"; exit 0; fi
    if [[ ! "$CONFIRM_1" =~ ^[Yy]$ ]]; then
        echo "Teardown aborted."
        exit 0
    fi

    echo -e "\n${YELLOW}--- Beginning Full Architecture Teardown ---${NC}"

    # 1. Cloud Run
    echo -e "${CYAN}[1/4] Deleting Cloud Run Services...${NC}"
    # Silence gcloud component update notifications and configuration output
    export CLOUDSDK_COMPONENT_MANAGER_DISABLE_UPDATE_CHECK=true
    gcloud config set project $PROJECT_ID --quiet >/dev/null 2>&1
    gcloud run services delete gemini-basic-echo --region us-central1 --quiet 2>/dev/null || echo "  - Service gemini-basic-echo not found."
    gcloud run services delete gemini-advanced-multi --region us-central1 --quiet 2>/dev/null || echo "  - Service gemini-advanced-multi not found."    
    echo -e "${GREEN}  ✓ Cloud Run services processed.${NC}"

    # 2. Service Account
    echo -e "${CYAN}[2/4] Deleting IAM Service Account...${NC}"
    gcloud iam service-accounts delete "a2a-agent-invoker@${PROJECT_ID}.iam.gserviceaccount.com" --quiet 2>/dev/null || echo "  - Service account not found."
    echo -e "${GREEN}  ✓ IAM cleanup complete.${NC}"

    # 3. Gemini Enterprise Agents
    echo -e "${CYAN}[3/4] Deleting registered agents from Gemini Enterprise...${NC}"
    if [ ! -z "$MATCHING_AGENT_NAMES" ]; then
        for agent_name in $MATCHING_AGENT_NAMES; do
            AGENT_ID_SHORT=$(basename $agent_name)
            echo -e "${YELLOW}  - Deleting Agent ID: $AGENT_ID_SHORT...${NC}"
            curl -s -X DELETE -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/${agent_name}" > /dev/null || true
        done
        echo -e "${GREEN}  ✓ Gemini Enterprise agents cleaned up.${NC}"
    else
        echo -e "${GREEN}  ✓ No matching agents found in Gemini Enterprise.${NC}"
    fi
    sed -i.bak '/^AGENT_RESOURCE_NAME=/d' .env 2>/dev/null && rm -f .env.bak 2>/dev/null
    
    # 4. Auth Resource
    if [ ! -z "$AUTH_RESOURCE_NAME" ]; then
        echo -e "${CYAN}[4/4] Deleting Vertex AI Auth Resource...${NC}"
        curl -s -X DELETE -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/${AUTH_RESOURCE_NAME}" > /dev/null || echo "Failed to delete auth resource."
        sed -i.bak '/^AUTH_RESOURCE_NAME=/d' .env && rm -f .env.bak
        echo -e "${GREEN}  ✓ Auth Resource deleted.${NC}"
    else
        echo -e "${CYAN}[4/4] Skipping Auth Resource deletion (none found).${NC}"
    fi
    
    echo -e "\n${GREEN}Teardown complete. Exiting.${NC}"
    exit 0
fi

# --- Scaffolding ---
if [ "$PATH_CHOICE" == "5" ]; then
    DEPLOY_PATHS="1 2"
else
    DEPLOY_PATHS="$PATH_CHOICE"
fi

for CURRENT_PATH in $DEPLOY_PATHS; do

if [ "$CURRENT_PATH" == "1" ]; then
    SERVICE_NAME="gemini-basic-echo"
    
    SKIP_SCAFFOLD="false"
    if [ -f "main.py" ] || [ -f "agent-card.json" ]; then
        if [ "$PATH_CHOICE" == "5" ]; then
            echo -e "\n${YELLOW}⚠️  Deploying both agents. Automatically overwriting with Basic Agent scaffolding.${NC}"
            SKIP_SCAFFOLD="false"
        else
            echo -e "\n${YELLOW}⚠️  Existing custom files (main.py or agent-card.json) found.${NC}"
            echo -en "${CYAN}Do you want to overwrite them with the default Basic Agent scaffolding? (y/N): ${NC}"
            read OVERWRITE_CHOICE
            if [[ "$OVERWRITE_CHOICE" =~ ^[Qq]$ ]]; then echo -e "${YELLOW}Exiting CLI.${NC}"; exit 0; fi
            if [[ ! "$OVERWRITE_CHOICE" =~ ^[Yy]$ ]]; then
                SKIP_SCAFFOLD="true"
            fi
        fi
    fi

    if [ "$SKIP_SCAFFOLD" == "false" ]; then
        echo "Generating basic echo agent from templates..."
        cp templates/basic_agent/agent-card.json .
        cp templates/basic_agent/main.py .
        cp templates/basic_agent/requirements.txt .
        echo -e "${GREEN}Basic agent files generated.${NC}"
        SCAFFOLD_PERFORMED="true"
    else
        echo -e "${GREEN}Using existing files for deployment.${NC}"
        SCAFFOLD_PERFORMED="false"
    fi
elif [ "$CURRENT_PATH" == "2" ]; then
    SERVICE_NAME="gemini-advanced-multi"
    
    SKIP_SCAFFOLD="false"
    if [ -f "main.py" ] || [ -f "agent-card.json" ]; then
        if [ "$PATH_CHOICE" == "5" ]; then
            echo -e "\n${YELLOW}⚠️  Deploying both agents. Automatically overwriting with Advanced Agent scaffolding.${NC}"
            SKIP_SCAFFOLD="false"
        else
            echo -e "\n${YELLOW}⚠️  Existing custom files (main.py or agent-card.json) found.${NC}"
            echo -en "${CYAN}Do you want to overwrite them with the default Advanced Agent scaffolding? (y/N): ${NC}"
            read OVERWRITE_CHOICE
            if [[ "$OVERWRITE_CHOICE" =~ ^[Qq]$ ]]; then echo -e "${YELLOW}Exiting CLI.${NC}"; exit 0; fi
            if [[ ! "$OVERWRITE_CHOICE" =~ ^[Yy]$ ]]; then
                SKIP_SCAFFOLD="true"
            fi
        fi
    fi

    if [ "$SKIP_SCAFFOLD" == "false" ]; then
        echo "Generating advanced multi-tool agent from templates..."
        cp templates/advanced_agent/agent-card.json .
        cp templates/advanced_agent/main.py .
        cp templates/advanced_agent/requirements.txt .
        echo -e "${GREEN}Advanced agent files generated.${NC}"
        SCAFFOLD_PERFORMED="true"
    else
        echo -e "${GREEN}Using existing files for deployment.${NC}"
        SCAFFOLD_PERFORMED="false"
    fi

elif [ "$CURRENT_PATH" == "3" ]; then
    echo -e "${YELLOW}Ensure you have your agent-card.json ready in this directory.${NC}"
else
    echo "Invalid choice. Exiting."
    exit 1
fi

if [ "$PATH_CHOICE" != "5" ] && [ "$SCAFFOLD_PERFORMED" == "true" ] && { [ "$CURRENT_PATH" == "1" ] || [ "$CURRENT_PATH" == "2" ]; }; then
    echo -e "\n${CYAN}Code scaffolding complete. You can modify main.py and agent-card.json now if you wish.${NC}"
    echo -en "${YELLOW}Do you want to proceed with deploying to Cloud Run and registering the agent? (Y/n): ${NC}"
    read PROCEED_DEPLOY
    if [[ "$PROCEED_DEPLOY" =~ ^[Qq]$ ]]; then echo -e "${YELLOW}Exiting CLI.${NC}"; exit 0; fi
    if [[ "$PROCEED_DEPLOY" =~ ^[Nn]$ ]]; then
        echo -e "${GREEN}Deployment skipped. You can run this script again later to deploy your custom agent.${NC}"
        exit 0
    fi
fi

echo ""

# --- Deployment & Security Setup ---
echo -e "${CYAN}--- Step 3: Deployment & Security Strategy ---${NC}"

if [ "$CURRENT_PATH" == "1" ] || [ "$CURRENT_PATH" == "2" ]; then
    echo -e "${YELLOW}Deploying to Google Cloud Run (Private & Secure)...${NC}"
    # Silence gcloud component update notifications and configuration output
    export CLOUDSDK_COMPONENT_MANAGER_DISABLE_UPDATE_CHECK=true
    gcloud config set project $PROJECT_ID --quiet >/dev/null 2>&1

    if gcloud run services describe ${SERVICE_NAME} --region us-central1 &>/dev/null; then
        if [ "$PATH_CHOICE" == "5" ]; then
            echo -e "\n${YELLOW}⚠️  Existing Cloud Run service '${SERVICE_NAME}' found. Redeploying over it...${NC}"
            DELETE_CHOICE="n"
        else
            echo -e "\n${YELLOW}⚠️  Existing Cloud Run service '${SERVICE_NAME}' found.${NC}"
            echo -en "${CYAN}Do you want to delete it before redeploying? (y/N): ${NC}"
            read DELETE_CHOICE
            if [[ "$DELETE_CHOICE" =~ ^[Qq]$ ]]; then echo -e "${YELLOW}Exiting CLI.${NC}"; exit 0; fi
        fi
        if [[ "$DELETE_CHOICE" =~ ^[Yy]$ ]]; then
            echo -e "\n${YELLOW}--- Cleaning Up Existing Architecture ---${NC}"
            
            # 1. Cloud Run
            echo -e "${CYAN}[1/2] Deleting Cloud Run Service: ${SERVICE_NAME}...${NC}"
            gcloud run services delete ${SERVICE_NAME} --region us-central1 --quiet
            echo -e "${GREEN}  ✓ Cloud Run service deleted.${NC}"
            
            # 2. Registered Agents
            echo -e "${CYAN}[2/2] Searching for registered agents in Gemini Enterprise...${NC}"
            AGENT_LIST_URL="https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/projects/${PROJECT_NUMBER}/locations/${LOCATION}/collections/default_collection/engines/${ENGINE_ID}/assistants/default_assistant/agents"
            EXISTING_AGENTS=$(curl -s -X GET -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "${AGENT_LIST_URL}")

            MATCHING_AGENT_NAMES=$(python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    agents = data.get('agents', [])
    matches = [a['name'] for a in agents if a.get('displayName') in ['Enterprise Multi-Tool Support Agent', 'Enterprise Basic Echo Agent', 'CLI Registered A2A Agent', 'Mock External Agent']]
    print('\n'.join(matches))
except Exception:
    pass
" <<< "$EXISTING_AGENTS")

            if [ ! -z "$MATCHING_AGENT_NAMES" ]; then
                for agent_name in $MATCHING_AGENT_NAMES; do
                    AGENT_ID_SHORT=$(basename $agent_name)
                    echo -e "${YELLOW}  - Deleting Agent ID: $AGENT_ID_SHORT...${NC}"
                    curl -s -X DELETE -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/${agent_name}" > /dev/null || true
                done
                echo -e "${GREEN}  ✓ Gemini Enterprise agents cleaned up.${NC}"
            else
                echo -e "${GREEN}  ✓ No matching agents found in Gemini Enterprise.${NC}"
            fi
            sed -i.bak '/^AGENT_RESOURCE_NAME=/d' .env 2>/dev/null && rm -f .env.bak 2>/dev/null
            echo ""
        fi
    fi

    # Secure Deployment: NO --allow-unauthenticated flag
    if [ "$CURRENT_PATH" == "2" ] && [ ! -z "$GEMINI_API_KEY" ]; then
        gcloud run deploy ${SERVICE_NAME} --source . --region us-central1 --no-allow-unauthenticated --quiet --set-env-vars="GEMINI_API_KEY=${GEMINI_API_KEY}"
    else
        gcloud run deploy ${SERVICE_NAME} --source . --region us-central1 --no-allow-unauthenticated --quiet
    fi
    AGENT_BASE_URL=$(gcloud run services describe ${SERVICE_NAME} --region us-central1 --format 'value(status.url)')
    save_env "AGENT_BASE_URL"
    echo -e "${GREEN}Deployed successfully! URL: $AGENT_BASE_URL${NC}"

    # Identity Management: A2A Agent invokes Cloud Run using the Vertex AI Service Agents
    SA_EMAIL_DISCOVERY="service-${PROJECT_NUMBER}@gcp-sa-discoveryengine.iam.gserviceaccount.com"
    SA_EMAIL_AIPLATFORM="service-${PROJECT_NUMBER}@gcp-sa-aiplatform.iam.gserviceaccount.com"
    SA_EMAIL_AIPLATFORM_RE="service-${PROJECT_NUMBER}@gcp-sa-aiplatform-re.iam.gserviceaccount.com"
    SA_EMAIL_DIALOGFLOW="service-${PROJECT_NUMBER}@gcp-sa-dialogflow.iam.gserviceaccount.com"

    # Ensure the Dialogflow Service Agent exists before granting it permissions
    gcloud beta services identity create --service=dialogflow.googleapis.com --project $PROJECT_ID --quiet > /dev/null 2>&1 || true

    echo -e "${YELLOW}Granting Vertex AI Service Agents 'run.invoker' permission on Cloud Run...${NC}"
    gcloud run services add-iam-policy-binding ${SERVICE_NAME} \
        --region us-central1 \
        --member="serviceAccount:${SA_EMAIL_DISCOVERY}" \
        --role="roles/run.invoker" \
        --quiet > /dev/null 2>&1 || true

    gcloud run services add-iam-policy-binding ${SERVICE_NAME} \
        --region us-central1 \
        --member="serviceAccount:${SA_EMAIL_AIPLATFORM}" \
        --role="roles/run.invoker" \
        --quiet > /dev/null 2>&1 || true

    gcloud run services add-iam-policy-binding ${SERVICE_NAME} \
        --region us-central1 \
        --member="serviceAccount:${SA_EMAIL_AIPLATFORM_RE}" \
        --role="roles/run.invoker" \
        --quiet > /dev/null 2>&1 || true

    gcloud run services add-iam-policy-binding ${SERVICE_NAME} \
        --region us-central1 \
        --member="serviceAccount:${SA_EMAIL_DIALOGFLOW}" \
        --role="roles/run.invoker" \
        --quiet > /dev/null 2>&1 || true

    NEEDS_IAM_WAIT="true"

    # For Service Account (OIDC) auth, the Agent does not need an explicit
    # Authorization Resource in Vertex AI API (it uses the default Service Agent).
    AUTH_PAYLOAD=""

else
    # EXTERNAL AGENT
    prompt_env "AGENT_BASE_URL" "Enter the base URL of your external agent (e.g., https://api.mycompany.com)"
    echo "How is your external agent secured?"
    echo "1) OIDC / Google Service Account"
    echo "2) Third-Party OAuth 2.0 (Okta, Azure AD, etc.)"
    read -p "Select auth type (1-2): " AUTH_CHOICE
    if [[ "$AUTH_CHOICE" =~ ^[Qq]$ ]]; then echo -e "${YELLOW}Exiting CLI.${NC}"; exit 0; fi
    
    if [ "$AUTH_CHOICE" == "1" ]; then
        prompt_env "SA_EMAIL" "Enter the Google Service Account Email to use"
        AUTH_PAYLOAD=""
    elif [ "$AUTH_CHOICE" == "2" ]; then
        prompt_env "OAUTH_CLIENT_ID" "Enter your OAuth Client ID"
        prompt_env "OAUTH_CLIENT_SECRET" "Enter your OAuth Client Secret"
        prompt_env "OAUTH_TOKEN_URI" "Enter your Identity Provider Token URI"
        
        AUTH_PAYLOAD=$(cat <<EOF
{
  "displayName": "A2A External OAuth 2.0 Auth",
  "serverSideOauth2": {
    "clientId": "${OAUTH_CLIENT_ID}",
    "clientSecret": "${OAUTH_CLIENT_SECRET}",
    "tokenUri": "${OAUTH_TOKEN_URI}"
  }
}
EOF
)
    else
        echo "Invalid choice. Exiting."
        exit 1
    fi
fi

echo ""

# --- OAuth & Registration ---
echo -e "${CYAN}--- Step 4: Agent Registration ---${NC}"

# Parse the display name we will use to find any existing agents to delete
DISPLAY_NAME=$(python3 -c "import sys, json
try:
    with open('agent-card.json', 'r') as f:
        print(json.load(f).get('displayName', 'CLI Registered A2A Agent'))
except Exception:
    print('CLI Registered A2A Agent')
")

echo -e "${YELLOW}Searching for existing agents named '$DISPLAY_NAME'...${NC}"
AGENT_LIST_URL="https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/projects/${PROJECT_NUMBER}/locations/${LOCATION}/collections/default_collection/engines/${ENGINE_ID}/assistants/default_assistant/agents"
EXISTING_AGENTS=$(curl -s -X GET -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "${AGENT_LIST_URL}")

# Extract and delete any agents that match the display name
MATCHING_AGENT_NAMES=$(python3 -c "
import sys, json
try:
    data = json.load(sys.stdin)
    agents = data.get('agents', [])
    matches = [a['name'] for a in agents if a.get('displayName') == '${DISPLAY_NAME}']
    print('\n'.join(matches))
except Exception:
    pass
" <<< "$EXISTING_AGENTS")

if [ ! -z "$MATCHING_AGENT_NAMES" ]; then
    echo -e "${YELLOW}Cleaning up previously created Agent(s) from Gemini Enterprise...${NC}"
    for agent_name in $MATCHING_AGENT_NAMES; do
        curl -s -X DELETE -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/${agent_name}" > /dev/null || true
    done
fi

if [ ! -z "$AUTH_RESOURCE_NAME" ]; then
    echo -e "${YELLOW}Cleaning up previously created Auth Resource...${NC}"
    curl -s -X DELETE -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/${AUTH_RESOURCE_NAME}" > /dev/null || true
fi

if [ -n "$AUTH_PAYLOAD" ]; then
    echo "Creating Authorization Resource in Vertex AI..."
    AUTH_API_ENDPOINT="https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/projects/${PROJECT_NUMBER}/locations/${LOCATION}/authorizations?authorizationId=cli-auth-$(date +%s)"

    AUTH_RESPONSE=$(curl -s -X POST -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" -H "Content-Type: application/json" -d "${AUTH_PAYLOAD}" "${AUTH_API_ENDPOINT}")
    AUTH_RESOURCE_NAME=$(python3 -c "import sys, json; print(json.load(sys.stdin).get('name', ''))" <<< "$AUTH_RESPONSE" 2>/dev/null || echo "")

    if [ -z "$AUTH_RESOURCE_NAME" ]; then
        echo -e "${RED}Failed to create Auth Resource. API Response:${NC}"
        echo "$AUTH_RESPONSE"
        echo -e "${RED}Registration aborted.${NC}"
        exit 1
    fi
    echo -e "${GREEN}Auth Resource created: $AUTH_RESOURCE_NAME${NC}"
else
    AUTH_RESOURCE_NAME=""
    echo -e "${GREEN}Skipping Auth Resource creation (not required for OIDC via Service Account).${NC}"
fi

echo "Registering Agent on Vertex AI Agent Engine..."
AGENT_API_ENDPOINT="https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/projects/${PROJECT_NUMBER}/locations/${LOCATION}/collections/default_collection/engines/${ENGINE_ID}/assistants/default_assistant/agents"

# Inject URL and OIDC Authentication into agent card
if [ -z "$AUTH_PAYLOAD" ]; then
    IS_OIDC="True"
else
    IS_OIDC="False"
fi

AGENT_CARD_JSON=$(python3 -c "
import json, os
try:
    with open('agent-card.json', 'r') as f: card = json.load(f)
    agent_url = os.environ.get('AGENT_BASE_URL', '$AGENT_BASE_URL')
    card['url'] = agent_url
    
    # For A2A Agents on private Cloud Run, inject OpenAPI 3.0 OIDC authentication requirements
    if $IS_OIDC:
        card['securitySchemes'] = {
            'google_oidc': {
                'type': 'openIdConnect',
                'openIdConnectUrl': 'https://accounts.google.com/.well-known/openid-configuration'
            }
        }
        card['security'] = [{'google_oidc': []}]
    print(json.dumps(card))
except Exception as e:
    print('{}')
")

if [ "$AGENT_CARD_JSON" == "{}" ]; then
     echo -e "${RED}Failed to read agent-card.json. Ensure it exists in this directory.${NC}"
     exit 1
fi

AGENT_CARD_JSON_ESCAPED=$(python3 -c "import json, sys; print(json.dumps(sys.stdin.read()))" <<< "$AGENT_CARD_JSON")
DESCRIPTION=$(python3 -c "import sys, json; d=json.loads(sys.stdin.read()); print(d.get('description', 'An A2A Agent automatically provisioned via the Gemini Enterprise CLI.'))" <<< "$AGENT_CARD_JSON")

if [ -n "$AUTH_RESOURCE_NAME" ]; then
    AGENT_PAYLOAD=$(cat <<EOF
{
  "displayName": "${DISPLAY_NAME}",
  "description": "${DESCRIPTION}",
  "a2aAgentDefinition": {
    "jsonAgentCard": ${AGENT_CARD_JSON_ESCAPED}
  },
  "authorizationConfig": {
    "agentAuthorization": "${AUTH_RESOURCE_NAME}"
  }
}
EOF
)
else
    AGENT_PAYLOAD=$(cat <<EOF
{
  "displayName": "${DISPLAY_NAME}",
  "description": "${DESCRIPTION}",
  "a2aAgentDefinition": {
    "jsonAgentCard": ${AGENT_CARD_JSON_ESCAPED}
  }
}
EOF
)
fi

AGENT_RESPONSE=$(curl -s -X POST -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" -H "Content-Type: application/json" -d "${AGENT_PAYLOAD}" "${AGENT_API_ENDPOINT}")

if echo "$AGENT_RESPONSE" | grep -q '"name":'; then
    AGENT_RESOURCE_NAME=$(python3 -c "import sys, json; print(json.load(sys.stdin).get('name', ''))" <<< "$AGENT_RESPONSE" 2>/dev/null || echo "")
    save_env "AUTH_RESOURCE_NAME"
    save_env "AGENT_RESOURCE_NAME"
    echo -e "${GREEN}======================================================${NC}"
    echo -e "${GREEN} 🎉 Agent Successfully Registered with Gemini Enterprise!${NC}"
    echo -e "${GREEN}======================================================${NC}"
else
    echo -e "${RED}Registration failed. API Response:${NC}"
    echo "$AGENT_RESPONSE"
    echo -e "${YELLOW}Rolling back Auth Resource...${NC}"
    curl -s -X DELETE -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "X-Goog-User-Project: ${PROJECT_ID}" "https://${LOCATION}-discoveryengine.googleapis.com/v1alpha/${AUTH_RESOURCE_NAME}"
    exit 1
fi

done

if [ "$NEEDS_IAM_WAIT" == "true" ]; then
    CURRENT_TIME=$(date +"%H:%M:%S")
    echo -e "\n${YELLOW}NOTE [$CURRENT_TIME]: IAM policies (for secure A2A access) may take ~60 seconds to propagate globally.${NC}"
    echo -e "${CYAN}Waiting for architecture to stabilize...${NC}"
    
    # 60-second countdown timer
    secs=60
    while [ $secs -gt 0 ]; do
       echo -ne "  ⏳ $secs seconds remaining... \033[0K\r"
       sleep 1
       : $((secs--))
    done
    echo -e "\n${GREEN}  ✓ IAM Propagation window complete.${NC}\n"
    echo -e "${YELLOW}All agents are now fully active and ready to test in Gemini Enterprise!${NC}\n"
fi
