---
name: multi-ai-orchestrator
description: Coordinate Copilot, Kilo, and Gemini through the Windows Multi-AI Workstation for explicit multi-agent consultation, research, review, or Council runs. Use when the user asks Codex to gather and reconcile independent AI opinions.
---

# Multi-AI Orchestrator

Use Codex for source inspection, synthesis, decisions, and execution. Consult an external AI only when the user asks for multi-agent input or the current task explicitly uses this workflow.

## Route and run

1. Identify the decision, evidence, and allowed providers. Use UNKNOWN if there is no basis for a classification. Only PUBLIC and SYNTHETIC may be sent. Do not downgrade a classification or switch providers to evade a denial. If appropriate, formulate a genuinely synthetic question separately and verify findings locally.
2. Locate the checkout containing both bridge scripts. Otherwise use the [Windows installation reference](references/local-workstation.md). Confirm provider eligibility independently of data classification.
3. Use PowerShell 7. For one agent run Invoke-WorkstationAgent.ps1 with -Provider, -Mode, -DataClassification PUBLIC or SYNTHETIC as justified, and -Task. For Council, run Invoke-WorkstationCouncil.ps1 with -Providers, -Mode, the same -DataClassification and -Task. Leave UNKNOWN when uncertain and keep the task local.

Use `CONSULT` to compare options, `RESEARCH` to summarize supplied material, and `AUDIT` for evidence-based review. Council sends the same input independently to each selected provider. Use `Test-Workstation.ps1 -IncludeAntigravity` when troubleshooting an unverified connection.

## Verify and hand off

- Read Council's `Results`, reconcile disagreements, and verify the important claims against actual sources. Separate existing behavior, untested cases, and proposed changes. Keep read-only requests read-only.
- Use Results from the invocation for eligible replies. New JSONL journals contain decision metadata and status only. They do not retain Reply or Prompt. Share the TaskId for tracing and use Read-WorkstationJournal.ps1 to check the journal locally. Treat historical journals as potentially containing private text.
