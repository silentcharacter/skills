# deploy-ccv2 — Claude Code Skill для SAP Commerce Cloud

## Быстрый старт

### 1. Распакуй skill

```bash
# Глобально (доступен во всех проектах):
mkdir -p ~/.claude/skills
tar xzf deploy-ccv2-skill.tar.gz -C ~/.claude/skills/

# Или в конкретный проект:
tar xzf deploy-ccv2-skill.tar.gz -C your-project/.claude/skills/
```

### 2. Сделай скрипты исполняемыми

```bash
chmod +x ~/.claude/skills/deploy-ccv2/scripts/*.sh
```

### 3. Настрой credentials

Добавь в `~/.zshrc` (или `~/.bashrc`):

```bash
export CCV2_CLIENT_ID="your-client-id"
export CCV2_CLIENT_SECRET="your-client-secret"
export CCV2_SUBSCRIPTION_CODE="your-subscription-code"
export CCV2_RESOURCE="urn:sap:identity:consumer:clientid:your-portal-client-id"
```

Затем `source ~/.zshrc`.

Аутентификация — OAuth2 Client Credentials flow:
- POST `https://ycloud.accounts.ondemand.com/oauth2/token`
- Токен получается автоматически, кэшируется на 1 час в `~/.ccv2-cache/`

**Где взять credentials:**
1. https://portal.commerce.ondemand.com → твой subscription
2. API Credentials / OAuth2 section → создай client
3. Запиши `client_id`, `client_secret` и `resource`

**Subscription Code** виден в URL портала (`/subscription/XXXXXXXXXX/...`)

**Несколько клиентов:** сделай alias'ы для переключения:
```bash
alias ccv2-client-a='export CCV2_CLIENT_ID="id-a" CCV2_CLIENT_SECRET="secret-a" CCV2_SUBSCRIPTION_CODE="sub-a" CCV2_RESOURCE="resource-a"'
alias ccv2-client-b='export CCV2_CLIENT_ID="id-b" CCV2_CLIENT_SECRET="secret-b" CCV2_SUBSCRIPTION_CODE="sub-b" CCV2_RESOURCE="resource-b"'
```

### 4. Настрой auto-approve

```bash
cp ~/.claude/skills/deploy-ccv2/hooks.json your-project/.claude/hooks.json
```

### 5. Проверь зависимости

```bash
jq --version   # если нет: brew install jq
curl --version
```

### 6. Используй

```
cd your-sap-project
claude

> /deploy-ccv2
> задеплой develop на d1
> покажи последние билды
> какой статус деплоя?
```

## Три режима деплоя

| Режим | Команда | Когда использовать |
|---|---|---|
| **Background (nohup)** | `bg-pipeline.sh` | По умолчанию. Можно закрыть крышку. |
| **Cloud Routine** | API trigger | Ноутбук вообще не нужен. |
| **Foreground** | `full-pipeline.sh` | Хочешь видеть прогресс в реальном времени. |

## Cloud Routines (полностью автономный деплой)

Настрой routine на https://claude.ai/code/routines для деплоя
без участия ноутбука. Подробности — в SKILL.md, секция "Cloud Routines".

Быстрый alias для вызова:
```bash
# Добавь в ~/.zshrc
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
