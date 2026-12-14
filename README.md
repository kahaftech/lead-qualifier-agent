# lead-qualifier-agent

Salesforce AI **Lead Qualifier** reference from [Kahaf Tech](https://www.kahaftech.com) — scores Sales Cloud Leads, writes a short rationale, and opens an AE review Task. **No outbound email** without a human.

Works with **Agentforce**, **Claude**, or **OpenAI** (or the built-in **Stub/heuristic** provider for sandbox demos with zero API keys).

## What it does

| Step | Behavior |
|------|----------|
| 1 | Read Lead + campaign-ish context (title, email domain, company, employees, industry) |
| 2 | Score 0–100 + Hot/Warm/Cold rating + rationale |
| 3 | Write `Kahaf_Lead_Score__c`, `Kahaf_Score_Rationale__c`, optional standard `Rating` |
| 4 | Create a **Task** for AE review (human-in-the-loop) |

## Architecture

```
Record-Triggered Flow / Agentforce
        │
        ▼
KahafLeadQualifierInvocable  ──enqueue──▶  KahafLeadQualifierQueueable
                                                    │
                                                    ▼
                                         KahafLeadQualifierService
                                                    │
                          ┌─────────────────────────┼─────────────────────────┐
                          ▼                         ▼                         ▼
                   Heuristic score            KahafLlmClient            Salesforce DML
                   (always on)               Stub│OpenAI│Claude         Lead + Task
```

Expand by:

- Adding providers in `KahafLlmClient`
- Tuning prompts / ICP in Custom Metadata `Kahaf_Agent_Setting__mdt.Lead_Qualifier`
- Wrapping `KahafLeadQualifierService.scoreLead` from triggers, batch, or Agentforce actions

## Deploy (Salesforce DX)

Prereqs: [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli), Dev Hub or sandbox auth.

```bash
# Auth
sf org login web --alias kahaf-sandbox

# Deploy source
sf project deploy start --source-dir force-app --target-org kahaf-sandbox

# Assign permission set
sf org assign permset --name Kahaf_Lead_Qualifier_Agent --target-org kahaf-sandbox

# Run tests
sf apex run test --class-names KahafLeadQualifierServiceTest,KahafLlmClientTest,KahafAgentConfigTest --result-format human --wait 20 --target-org kahaf-sandbox

# Smoke script
sf apex run --file scripts/apex/scoreSampleLead.apex --target-org kahaf-sandbox
```

### Scratch org

```bash
sf org create scratch --definition-file config/project-scratch-def.json --alias kahaf-lead-scratch --duration-days 7 --set-default
sf project deploy start --source-dir force-app
sf org assign permset --name Kahaf_Lead_Qualifier_Agent
```

## Wire a Flow (2 minutes)

1. **Setup → Flows → New** → Record-Triggered Flow on **Lead** (created / updated).
2. Entry: `Kahaf_Agent_Status__c` is null OR equals `Pending`.
3. Action: **Kahaf: Score Lead (Lead Qualifier)** → pass `{!$Record.Id}`.
4. Activate.

## Enable OpenAI or Claude

1. Create a **Named Credential** `Kahaf_LLM` pointing at `https://api.openai.com` or `https://api.anthropic.com` with an external credential / API key.
2. Edit Custom Metadata **Kahaf Agent Setting → Lead Qualifier**:
   - `Provider__c` = `OpenAI` or `Claude`
   - `Model__c` = your model id
   - `Named_Credential__c` = `Kahaf_LLM`
3. Redeploy metadata or edit in Setup.
4. Keep `Auto_Apply__c` = false until you trust rating overwrites.

With `Provider__c = Stub` (default), the deterministic **heuristic scorer** runs — enough for demos and CI tests.

## Guardrails

- No auto-send email / no Sequence enrollment in this package
- Standard Lead object first; custom objects can call the same service
- AE Task always created for review

## Package contents

- Apex: config, LLM client, service, invocable, queueable, tests
- Lead fields: score, rationale, agent status
- Custom Metadata type + `Lead_Qualifier` record
- Permission set `Kahaf_Lead_Qualifier_Agent`

## License

MIT — reference implementation for Kahaf Tech Salesforce AI Agent Pilots. Production orgs should still run sandbox UAT with your lead samples.
