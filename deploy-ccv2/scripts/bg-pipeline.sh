#!/usr/bin/env bash
# bg-pipeline.sh — Build → Wait → Deploy in background (survives lid close)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

BRANCH=""
ENVIRONMENT=""
DB_MODE="UPDATE"
STRATEGY="ROLLING_UPDATE"
BUILD_NAME=""
BUILD_TIMEOUT=7200
DEPLOY_TIMEOUT=3600
LOG_DIR="${HOME}/.ccv2-logs"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --branch)      BRANCH="$2"; shift 2 ;;
        --environment) ENVIRONMENT="$2"; shift 2 ;;
        --mode)        DB_MODE="$2"; shift 2 ;;
        --strategy)    STRATEGY="$2"; shift 2 ;;
        --name)        BUILD_NAME="$2"; shift 2 ;;
        --timeout)     BUILD_TIMEOUT="$2"; shift 2 ;;
        --deploy-timeout) DEPLOY_TIMEOUT="$2"; shift 2 ;;
        --background)  BACKGROUND=true; shift ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

if [[ -z "$BRANCH" || -z "$ENVIRONMENT" ]]; then
    echo "ERROR: --branch and --environment are required" >&2
    exit 1
fi

ENV_UPPER=$(echo "$ENVIRONMENT" | tr '[:lower:]' '[:upper:]')
if [[ "$ENV_UPPER" =~ ^P[0-9]$ ]]; then
    echo "ERROR: Deployments to production ($ENVIRONMENT) are blocked by this skill." >&2
    echo "Use the SAP Cloud Portal UI to deploy to production." >&2
    exit 1
fi

# --- If not already in background, relaunch with nohup ---
if [[ "${BACKGROUND:-}" != "true" ]]; then
    mkdir -p "$LOG_DIR"
    TIMESTAMP=$(date '+%Y%m%d-%H%M%S')
    SAFE_BRANCH=$(echo "$BRANCH" | sed 's/[^a-zA-Z0-9_-]/-/g' | head -c 30)
    LOG_FILE="${LOG_DIR}/pipeline-${SAFE_BRANCH}-${ENVIRONMENT}-${TIMESTAMP}.log"

    echo "Starting background pipeline..."
    echo "  Branch:      $BRANCH"
    echo "  Environment: $ENVIRONMENT"
    echo "  DB Mode:     $DB_MODE"
    echo "  Log file:    $LOG_FILE"
    echo ""
    echo "You can safely close the lid. Check progress anytime with:"
    echo "  tail -f $LOG_FILE"
    echo "  bash scripts/check-pipeline.sh"
    echo ""
    echo "Or ask Claude: \"what's the status of my deploy?\""

    nohup bash "$0" \
        --branch "$BRANCH" \
        --environment "$ENVIRONMENT" \
        --mode "$DB_MODE" \
        --strategy "$STRATEGY" \
        --timeout "$BUILD_TIMEOUT" \
        ${BUILD_NAME:+--name "$BUILD_NAME"} \
        --background \
        > "$LOG_FILE" 2>&1 &

    BG_PID=$!
    echo "$BG_PID" > "${LOG_DIR}/pipeline-latest.pid"
    echo "$LOG_FILE" > "${LOG_DIR}/pipeline-latest.log-path"
    echo "Background PID: $BG_PID"
    exit 0
fi

# --- Background execution starts here ---
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }

log "=========================================="
log " CCv2 Background Pipeline"
log "=========================================="
log " Branch:      $BRANCH"
log " Environment: $ENVIRONMENT"
log " DB Mode:     $DB_MODE"
log " Strategy:    $STRATEGY"
log "=========================================="

# Step 1: Create Build
log "[1/3] Creating build from branch '$BRANCH'..."
if [[ -z "$BUILD_NAME" ]]; then
    TIMESTAMP=$(date '+%Y%m%d-%H%M%S')
    SAFE_BRANCH=$(echo "$BRANCH" | sed 's/[^a-zA-Z0-9_-]/-/g' | head -c 40)
    BUILD_NAME="${SAFE_BRANCH}-${TIMESTAMP}"
fi

payload=$(jq -n --arg branch "$BRANCH" --arg name "$BUILD_NAME" \
    '{ branch: $branch, name: $name }')
create_response=$(ccv2_request POST "/builds" "$payload")
BUILD_CODE=$(echo "$create_response" | jq -r '.code // empty')

if [[ -z "$BUILD_CODE" ]]; then
    log "FAILED: Could not create build"
    log "$create_response"
    exit 1
fi
log "Build created: $BUILD_CODE ($BUILD_NAME)"

# Step 2: Wait for Build
log "[2/3] Waiting for build to complete..."
ELAPSED=0
INTERVAL=60
while [[ $ELAPSED -lt $BUILD_TIMEOUT ]]; do
    response=$(ccv2_request GET "/builds/${BUILD_CODE}")
    STATUS=$(echo "$response" | jq -r '.status // "UNKNOWN"')

    case "$STATUS" in
        SUCCESS)
            log "Build SUCCEEDED! Version: $(echo "$response" | jq -r '.buildVersion // "N/A"') (took ${ELAPSED}s)"
            break ;;
        FAIL|DELETED)
            log "Build FAILED with status: $STATUS"
            exit 1 ;;
        *)
            log "  Status: $STATUS (elapsed: ${ELAPSED}s)"
            sleep "$INTERVAL"
            ELAPSED=$((ELAPSED + INTERVAL)) ;;
    esac
done

if [[ "$STATUS" != "SUCCESS" ]]; then
    log "TIMEOUT: Build did not complete within ${BUILD_TIMEOUT}s"
    exit 2
fi

# Step 3: Deploy
log "[3/3] Deploying build $BUILD_CODE to $ENVIRONMENT..."
deploy_payload=$(jq -n \
    --arg buildCode "$BUILD_CODE" --arg envCode "$ENVIRONMENT" \
    --arg dbMode "$DB_MODE" --arg strategy "$STRATEGY" \
    '{ buildCode: $buildCode, environmentCode: $envCode,
       databaseUpdateMode: $dbMode, strategy: $strategy }')

deploy_response=$(ccv2_request POST "/deployments" "$deploy_payload")
DEPLOY_CODE=$(echo "$deploy_response" | jq -r '.code // empty')

if [[ -z "$DEPLOY_CODE" ]]; then
    log "FAILED: Deployment creation failed"
    log "$deploy_response"
    exit 1
fi

log "Deployment started: $DEPLOY_CODE — waiting for completion..."

# Step 4: Wait for Deployment
ELAPSED=0
INTERVAL=60
DEPLOY_STATUS="DEPLOYING"
while [[ $ELAPSED -lt $DEPLOY_TIMEOUT ]]; do
    dep_response=$(ccv2_request GET "/deployments/${DEPLOY_CODE}")
    DEPLOY_STATUS=$(echo "$dep_response" | jq -r '.status // "UNKNOWN"')

    case "$DEPLOY_STATUS" in
        DEPLOYED)
            log "Deployment SUCCEEDED! (took ${ELAPSED}s)"
            break ;;
        FAIL|FAILED)
            log "Deployment FAILED with status: $DEPLOY_STATUS"
            exit 1 ;;
        *)
            log "  Deploy status: $DEPLOY_STATUS (elapsed: ${ELAPSED}s)"
            sleep "$INTERVAL"
            ELAPSED=$((ELAPSED + INTERVAL)) ;;
    esac
done

if [[ "$DEPLOY_STATUS" != "DEPLOYED" ]]; then
    log "TIMEOUT: Deployment did not complete within ${DEPLOY_TIMEOUT}s"
    exit 2
fi

log "=========================================="
log " PIPELINE COMPLETE"
log "=========================================="
log " Build:      $BUILD_CODE"
log " Deploy:     $DEPLOY_CODE"
log " Env:        $ENVIRONMENT"
log " DB Mode:    $DB_MODE"
log " Status:     DEPLOYED"
log "=========================================="
