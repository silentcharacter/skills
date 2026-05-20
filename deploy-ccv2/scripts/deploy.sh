#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

BUILD_CODE=""
ENVIRONMENT=""
DB_MODE=""
STRATEGY="ROLLING_UPDATE"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --code)        BUILD_CODE="$2"; shift 2 ;;
        --environment) ENVIRONMENT="$2"; shift 2 ;;
        --mode)        DB_MODE="$2"; shift 2 ;;
        --strategy)    STRATEGY="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

if [[ -z "$BUILD_CODE" || -z "$ENVIRONMENT" || -z "$DB_MODE" ]]; then
    echo "ERROR: --code, --environment, and --mode are required" >&2
    echo "Usage: deploy.sh --code <build-code> --environment <env> --mode <NONE|UPDATE|INITIALIZE> [--strategy <ROLLING_UPDATE|RECREATE>]" >&2
    exit 1
fi

case "$DB_MODE" in
    NONE|UPDATE|INITIALIZE) ;;
    *) echo "ERROR: Invalid --mode '$DB_MODE'. Must be NONE, UPDATE, or INITIALIZE" >&2; exit 1 ;;
esac

ENV_UPPER=$(echo "$ENVIRONMENT" | tr '[:lower:]' '[:upper:]')
if [[ "$ENV_UPPER" =~ ^P[0-9]$ ]]; then
    echo "ERROR: Deployments to production ($ENVIRONMENT) are blocked by this skill." >&2
    echo "Use the SAP Cloud Portal UI to deploy to production." >&2
    exit 1
fi

if [[ "$DB_MODE" == "INITIALIZE" ]]; then
    echo "WARNING: INITIALIZE mode will WIPE ALL DATA in $ENVIRONMENT!"
fi

payload=$(jq -n \
    --arg buildCode "$BUILD_CODE" --arg envCode "$ENVIRONMENT" \
    --arg dbMode "$DB_MODE" --arg strategy "$STRATEGY" \
    '{ buildCode: $buildCode, environmentCode: $envCode,
       databaseUpdateMode: $dbMode, strategy: $strategy }')

echo "Deploying build $BUILD_CODE to $ENVIRONMENT (mode: $DB_MODE, strategy: $STRATEGY)..."
response=$(ccv2_request POST "/deployments" "$payload")
DEPLOY_CODE=$(echo "$response" | jq -r '.code // empty')

if [[ -n "$DEPLOY_CODE" ]]; then
    echo "Deployment created successfully!"
    echo "  Deployment Code: $DEPLOY_CODE"
    echo "  Build:           $BUILD_CODE"
    echo "  Environment:     $ENVIRONMENT"
    echo "  DB Mode:         $DB_MODE"
    echo "  Status:          $(echo "$response" | jq -r '.status // "UNKNOWN"')"
else
    echo "Deployment response:"
    echo "$response" | jq . 2>/dev/null || echo "$response"
fi
