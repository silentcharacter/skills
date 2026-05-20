#!/usr/bin/env bash
# common.sh — shared functions for CCv2 API interaction
set -euo pipefail

# --- Configuration ---
CCV2_API_URL="${CCV2_API_URL:-https://portalapi.commerce.ondemand.com/v2/subscriptions}"
CCV2_SUBSCRIPTION_CODE="${CCV2_SUBSCRIPTION_CODE:?ERROR: CCV2_SUBSCRIPTION_CODE is not set}"
CCV2_CLIENT_ID="${CCV2_CLIENT_ID:?ERROR: CCV2_CLIENT_ID is not set}"
CCV2_CLIENT_SECRET="${CCV2_CLIENT_SECRET:?ERROR: CCV2_CLIENT_SECRET is not set}"
CCV2_OAUTH_URL="${CCV2_OAUTH_URL:-https://ycloud.accounts.ondemand.com/oauth2/token}"
CCV2_RESOURCE="${CCV2_RESOURCE:?ERROR: CCV2_RESOURCE is not set (e.g. urn:sap:identity:consumer:clientid:<your-portal-client-id>)}"

BASE_URL="${CCV2_API_URL}/${CCV2_SUBSCRIPTION_CODE}"

# --- Token cache ---
TOKEN_CACHE_DIR="${HOME}/.ccv2-cache"
TOKEN_CACHE_FILE="${TOKEN_CACHE_DIR}/access_token"
TOKEN_EXPIRY_FILE="${TOKEN_CACHE_DIR}/token_expiry"
TOKEN_REFRESH_MARGIN=300  # refresh 5 min before expiry

get_access_token() {
    mkdir -p "$TOKEN_CACHE_DIR"

    # Check cached token
    if [[ -f "$TOKEN_CACHE_FILE" && -f "$TOKEN_EXPIRY_FILE" ]]; then
        local cached_expiry
        cached_expiry=$(cat "$TOKEN_EXPIRY_FILE")
        local now
        now=$(date +%s)
        if [[ $now -lt $((cached_expiry - TOKEN_REFRESH_MARGIN)) ]]; then
            cat "$TOKEN_CACHE_FILE"
            return 0
        fi
    fi

    # Request new token via OAuth2 Client Credentials
    local response
    response=$(curl -s -w "\n%{http_code}" -X POST "$CCV2_OAUTH_URL" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        -d "client_id=${CCV2_CLIENT_ID}" \
        -d "client_secret=${CCV2_CLIENT_SECRET}" \
        -d "grant_type=client_credentials" \
        -d "resource=${CCV2_RESOURCE}")

    local http_code
    http_code=$(echo "$response" | tail -1)
    local body
    body=$(echo "$response" | sed '$d')

    if [[ "$http_code" -ge 400 ]]; then
        echo "ERROR: OAuth2 token request failed (HTTP $http_code)" >&2
        echo "$body" | jq -r '.error_description // .error // .' 2>/dev/null >&2 || echo "$body" >&2
        return 1
    fi

    local access_token
    access_token=$(echo "$body" | jq -r '.access_token // empty')
    local expires_in
    expires_in=$(echo "$body" | jq -r '.expires_in // 3600')

    if [[ -z "$access_token" ]]; then
        echo "ERROR: No access_token in OAuth2 response" >&2
        echo "$body" >&2
        return 1
    fi

    # Cache token
    echo "$access_token" > "$TOKEN_CACHE_FILE"
    echo $(( $(date +%s) + expires_in )) > "$TOKEN_EXPIRY_FILE"
    chmod 600 "$TOKEN_CACHE_FILE" "$TOKEN_EXPIRY_FILE"

    echo "$access_token"
}

# --- Helpers ---

ccv2_request() {
    local method="$1"
    local endpoint="$2"
    local data="${3:-}"

    local token
    token=$(get_access_token) || return 1

    local url="${BASE_URL}${endpoint}"

    local curl_args=(
        -s --compressed -w "\n%{http_code}"
        -X "$method"
        -H "x-approuter-authorization: Bearer ${token}"
        -H "Content-Type: application/json"
        -H "Accept: application/json"
    )

    if [[ -n "$data" ]]; then
        curl_args+=(-d "$data")
    fi

    local response
    response=$(curl "${curl_args[@]}" "$url")

    local http_code
    http_code=$(echo "$response" | tail -1)
    local body
    body=$(echo "$response" | sed '$d')

    if [[ "$http_code" -ge 400 ]]; then
        echo "ERROR: HTTP $http_code from $method $endpoint" >&2
        echo "$body" | jq -r '.message // .error // .' 2>/dev/null >&2 || echo "$body" >&2
        return 1
    fi

    echo "$body"
}

format_timestamp() {
    local ts="$1"
    if [[ -n "$ts" && "$ts" != "null" ]]; then
        date -d "$ts" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "$ts"
    else
        echo "—"
    fi
}

check_jq() {
    if ! command -v jq &>/dev/null; then
        echo "ERROR: jq is required but not installed. Install it with:" >&2
        echo "  brew install jq  (macOS)" >&2
        echo "  apt install jq   (Ubuntu/Debian)" >&2
        exit 1
    fi
}

check_jq
