---
name: deploy-ccv2
description: >
  Manage SAP Commerce Cloud (CCv2) builds and deployments.
  Use when asked to build, deploy, check build/deployment status,
  list builds, list deployments, or interact with CCv2 Cloud Portal API.
disable-model-invocation: true
---

# SAP Commerce Cloud (CCv2) Deployment Skill

## Output Rules

When displaying script output to the user, always render ALL columns returned by the script.
Do not drop or omit columns (e.g. Name, Preview) when reformatting TSV output into a table.

Automates builds and deployments to SAP Commerce Cloud v2 via the Cloud Portal REST API.

## Prerequisites

Set these environment variables before using:

- `CCV2_CLIENT_ID` — OAuth2 client ID from SAP Cloud Portal
- `CCV2_CLIENT_SECRET` — OAuth2 client secret from SAP Cloud Portal
- `CCV2_SUBSCRIPTION_CODE` — your CCv2 subscription code
- `CCV2_RESOURCE` — OAuth2 resource identifier (e.g. `urn:sap:identity:consumer:clientid:<portal-client-id>`)
- `CCV2_OAUTH_URL` — (optional) defaults to `https://ycloud.accounts.ondemand.com/oauth2/token`
- `CCV2_API_URL` — (optional) defaults to `https://portalapi.commerce.ondemand.com/v2/subscriptions`

Authentication uses OAuth2 Client Credentials flow. The skill automatically requests
and caches access tokens (valid 1 hour, refreshed 5 minutes before expiry).
Token cache is stored in `~/.ccv2-cache/` with 600 permissions.

## Available Scripts

All scripts are in this skill's `scripts/` directory. Run them with `bash`.

### 1. List Builds

```bash
bash scripts/list-builds.sh [--limit N]
```

Shows recent builds with their codes, statuses, branches, and timestamps.

### 2. Create Build

```bash
bash scripts/create-build.sh --branch <branch-name> [--name <build-name>]
```

Triggers a new build from the specified git branch. If `--name` is omitted, generates a name from branch + timestamp.

### 3. Get Build Status

```bash
bash scripts/get-build.sh --code <build-code>
```

Returns detailed build info including status (BUILDING, SUCCESS, FAIL).

### 4. Wait for Build

```bash
bash scripts/wait-for-build.sh --code <build-code> [--timeout 3600] [--interval 30]
```

Polls build status until completion or timeout. Default timeout: 60 minutes, poll interval: 30 seconds.

### 5. List Deployments

```bash
bash scripts/list-deployments.sh [--environment <env-code>]
```

Shows deployments, optionally filtered by environment (d1, s1, p1, etc.).

### 6. Deploy Build

```bash
bash scripts/deploy.sh --code <build-code> --environment <env-code> --mode <db-mode> [--strategy <strategy>]
```

Parameters:
- `--code` — build code to deploy
- `--environment` — target environment code (d1, s1, p1, etc.)
- `--mode` — database update mode: `NONE`, `UPDATE`, `INITIALIZE`
- `--strategy` — deployment strategy: `ROLLING_UPDATE` (default) or `RECREATE`

### 7. Get Deployment Status

```bash
bash scripts/get-deployment.sh --code <deployment-code>
```

### 8. Full Pipeline: Build → Wait → Deploy (foreground)

```bash
bash scripts/full-pipeline.sh --branch <branch> --environment <env-code> --mode <db-mode>
```

Creates a build, waits for completion, then deploys. Runs in foreground — requires terminal to stay open.

### 9. Background Pipeline: Build → Wait → Deploy (survives lid close)

```bash
bash scripts/bg-pipeline.sh --branch <branch> --environment <env-code> --mode <db-mode>
```

Same as full-pipeline but runs in background via `nohup`. The user can close the laptop lid,
the process freezes while macOS sleeps, and resumes automatically when the lid is opened.
All output goes to a log file in `~/.ccv2-logs/`.

**This is the PREFERRED method for local deployments.** Always use this unless the user
explicitly asks for foreground execution.

### 10. Check Background Pipeline Status

```bash
bash scripts/check-pipeline.sh
```

Shows whether the latest background pipeline is still running or finished, and its result.
Use this when the user asks "what's the status of my deploy?" or "did the build finish?"

## Safety Rules

### Auto-deploy (NO confirmation needed):
- **Development environments (d1, d2, ...)** with `UPDATE` or `NONE` mode
- Use `bg-pipeline.sh` for single-command build+deploy without interruptions

### Confirmation REQUIRED:
- **Staging (s1, s2)** — ask user to confirm before deploying
- **INITIALIZE mode on ANY environment** — warn about data loss, ask to confirm

### Blocked (do not attempt, even if user asks):
- **Production (p1, p2, or any p* environment)** — deployments are blocked. Tell the user to use the SAP Cloud Portal UI instead. The scripts will also hard-block this.

### General:
- Log all operations for audit trail
- On failure, show the error and suggest checking the Cloud Portal UI
- If the user doesn't specify a db mode, ask which mode to use before proceeding: `NONE` (no DB changes), `UPDATE` (migrate schema), `INITIALIZE` (wipe + reinitialize — destructive!)
- If the user doesn't specify a branch, ask which branch to use

## Hooks Setup

Copy `hooks.json` to your project's `.claude/` directory to auto-approve
script execution without manual confirmation in Claude Code:

```bash
cp hooks.json your-project/.claude/hooks.json
```

## Cloud Routines (recommended for unattended deployments)

Instead of running bg-pipeline.sh locally, you can set up a Claude Code Routine
that runs entirely on Anthropic's cloud infrastructure. Your laptop doesn't need
to be open at all.

### Setting up a CCv2 Deploy Routine

1. Go to https://claude.ai/code/routines → New Routine

2. Configure:
   - **Name:** `CCv2 Deploy`
   - **Prompt:**
     ```
     You are a deployment assistant for SAP Commerce Cloud (CCv2).
     Use the deploy-ccv2 skill scripts in the repository.

     When triggered, parse the input message for:
     - branch name (required)
     - environment code (required, e.g. d1, s1, p1)
     - database update mode (default: UPDATE)

     Then execute the full pipeline:
     1. Run scripts/create-build.sh with the branch
     2. Run scripts/wait-for-build.sh to poll until complete
     3. If build succeeds, run scripts/deploy.sh to the target environment
     4. Report the final result with build code, deploy code, and status

     For production (p1/p2) or INITIALIZE mode, include a warning in
     your response but proceed — the human approved by triggering the routine.

     Required env vars: CCV2_CLIENT_ID, CCV2_CLIENT_SECRET, CCV2_SUBSCRIPTION_CODE, CCV2_RESOURCE
     ```
   - **Repository:** your SAP Commerce git repo (must contain this skill in `.claude/skills/deploy-ccv2/`)
   - **Environment variables:** add `CCV2_CLIENT_ID`, `CCV2_CLIENT_SECRET`, `CCV2_SUBSCRIPTION_CODE`, `CCV2_RESOURCE`
   - **Trigger:** API (and optionally Schedule for nightly builds)

3. After creation, copy the routine's bearer token and endpoint URL.

### Triggering a deploy via API

```bash
curl -X POST https://claude.ai/code/routines/{routine-id}/fire \
  -H "Authorization: Bearer {routine-token}" \
  -H "Content-Type: application/json" \
  -d '{"message": "Deploy branch develop to d1 with UPDATE mode"}'
```

Returns a session URL where you can follow progress at claude.ai/code.

### Triggering from Azure DevOps Pipeline

Add a step to your azure-pipelines.yml:

```yaml
- script: |
    curl -s -X POST https://claude.ai/code/routines/$(ROUTINE_ID)/fire \
      -H "Authorization: Bearer $(ROUTINE_TOKEN)" \
      -H "Content-Type: application/json" \
      -d "{\"message\": \"Deploy branch $(Build.SourceBranchName) to d1 with UPDATE mode\"}"
  displayName: 'Trigger CCv2 Deploy via Claude Routine'
  env:
    ROUTINE_ID: $(CCV2_ROUTINE_ID)
    ROUTINE_TOKEN: $(CCV2_ROUTINE_TOKEN)
```

Store `CCV2_ROUTINE_ID` and `CCV2_ROUTINE_TOKEN` as pipeline secrets.

### Triggering from a shell alias

Add to `~/.zshrc` for quick deploys:

```bash
ccv2-deploy() {
  local branch="${1:?Usage: ccv2-deploy <branch> <env> [mode]}"
  local env="${2:?Usage: ccv2-deploy <branch> <env> [mode]}"
  local mode="${3:-UPDATE}"
  curl -s -X POST "https://claude.ai/code/routines/${CCV2_ROUTINE_ID}/fire" \
    -H "Authorization: Bearer ${CCV2_ROUTINE_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{\"message\": \"Deploy branch ${branch} to ${env} with ${mode} mode\"}" \
    | jq -r '.session_url // .url // .'
}
# Usage: ccv2-deploy develop d1
# Usage: ccv2-deploy release/2.1 s1 INITIALIZE
```

### Limits (research preview, April 2026)

- 15 routine runs per day per account
- Minimum schedule interval: 1 hour
- API triggers: no rate limit beyond daily cap
- Branch pushes restricted to `claude/` prefix by default

## Typical Workflows

### Quick deploy to dev (PREFERRED — background, safe to close lid)
User says: "deploy current branch to d1" or "задеплой develop на d1"
→ Run `bg-pipeline.sh --branch <current> --environment d1 --mode UPDATE`
  Returns immediately with log file path. Build + deploy happen in background.

### Cloud deploy (fully unattended, laptop not needed)
User says: "deploy develop to d1 through routine"
→ Trigger the CCv2 Deploy routine via API. Follow progress at claude.ai/code.

### Quick deploy to dev (foreground, must keep terminal open)
User says: "deploy to d1 and wait" or "deploy to d1 in foreground"
→ Run `full-pipeline.sh --branch <current> --environment d1 --mode UPDATE`

### Check deploy status
User says: "what's the status of my deploy?" or "did the build finish?"
→ `check-pipeline.sh` — shows running/finished status and result

### Check what's running on an environment
User says: "what's deployed on s1?"
→ `list-deployments.sh --environment s1`

### Deploy to staging (with confirmation)
User says: "deploy develop to s1"
→ Show what will happen → ask user to confirm → `bg-pipeline.sh`

### Rebuild and redeploy with initialize
User says: "rebuild develop and deploy to d1 with initialize"
→ Warn about INITIALIZE and data loss → confirm → `bg-pipeline.sh --mode INITIALIZE`

### Just build, deploy later
User says: "just build the develop branch"
→ `create-build.sh --branch develop` — returns build code, no deploy

### Deploy existing build
User says: "deploy build 12345 to d1"
→ `deploy.sh --code 12345 --environment d1 --mode UPDATE`
