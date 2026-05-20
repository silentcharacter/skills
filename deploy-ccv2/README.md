# deploy-ccv2 — Claude Code Skill for SAP Commerce Cloud

## Quick start

### 1. Install the skill

```bash
# Globally (available in all projects):
mkdir -p ~/.claude/skills
tar xzf deploy-ccv2-skill.tar.gz -C ~/.claude/skills/

# Or in a specific project:
tar xzf deploy-ccv2-skill.tar.gz -C your-project/.claude/skills/
```

### 2. Make scripts executable

```bash
chmod +x ~/.claude/skills/deploy-ccv2/scripts/*.sh
```

### 3. Configure credentials

Add to `~/.zshrc` (or `~/.bashrc`):

```bash
export CCV2_CLIENT_ID="your-client-id"
export CCV2_CLIENT_SECRET="your-client-secret"
export CCV2_SUBSCRIPTION_CODE="your-subscription-code"
export CCV2_RESOURCE="urn:sap:identity:application:provider:name:cp-dependency"
```

Then run `source ~/.zshrc`.

Authentication uses the OAuth2 Client Credentials flow:
- POST `https://ycloud.accounts.ondemand.com/oauth2/token`
- The token is obtained automatically and cached for 1 hour in `~/.ccv2-cache/`

**Where to get credentials:**
1. https://portal.commerce.ondemand.com → your subscription
2. API Credentials / OAuth2 section → create a client
3. Save `client_id`, `client_secret`, and `resource`

**Subscription Code** appears in the portal URL (`/subscription/XXXXXXXXXX/...`)

**Multiple clients:** use aliases to switch:
```bash
alias ccv2-client-a='export CCV2_CLIENT_ID="id-a" CCV2_CLIENT_SECRET="secret-a" CCV2_SUBSCRIPTION_CODE="sub-a" CCV2_RESOURCE="resource-a"'
alias ccv2-client-b='export CCV2_CLIENT_ID="id-b" CCV2_CLIENT_SECRET="secret-b" CCV2_SUBSCRIPTION_CODE="sub-b" CCV2_RESOURCE="resource-b"'
```

### 4. Configure auto-approve

```bash
cp ~/.claude/skills/deploy-ccv2/hooks.json your-project/.claude/hooks.json
```

### 5. Check dependencies

```bash
jq --version   # if missing: brew install jq
curl --version
```

### 6. Use it

```
cd your-sap-project
claude

> /deploy-ccv2
> deploy develop to d1
> show the latest builds
> what's the deployment status?
```

### 7. Screenshots

Deploy `develop` to `d1` (background pipeline, NONE mode):

![Deploy develop to d1 — pipeline started](./screenshots/Screenshot%202026-05-13%20at%2018.01.31.png)

Build succeeded, deployment in progress:

![Build succeeded — deploying to d1](./screenshots/Screenshot%202026-05-13%20at%2018.01.40.png)

Deployment finished:

![Deployment complete on d1](./screenshots/Screenshot%202026-05-13%20at%2018.19.19.png)

Pipeline log (`tail -f` on `~/.ccv2-logs/...`):

![Pipeline log — build through DEPLOYED](./screenshots/Screenshot%202026-05-13%20at%2018.38.58.png)

Query which branch is deployed on an environment:

![What branch is deployed on s2?](./screenshots/Screenshot%202026-05-20%20at%2018.23.18.png)

## Three deployment modes

| Mode | Command | When to use |
|---|---|---|
| **Background (nohup)** | `bg-pipeline.sh` | Default. You can close the laptop lid. |
| **Cloud Routine** | API trigger | Laptop not needed at all. |
| **Foreground** | `full-pipeline.sh` | When you want to see progress in real time. |

## Cloud Routines (fully autonomous deploy)

Set up a routine at https://claude.ai/code/routines for deploys
without your laptop. Details are in SKILL.md, section "Cloud Routines".

Quick alias to trigger it:
```bash
# Add to ~/.zshrc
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
# ccv2-deploy develop d1
# ccv2-deploy release/2.1 s1 INITIALIZE
```
