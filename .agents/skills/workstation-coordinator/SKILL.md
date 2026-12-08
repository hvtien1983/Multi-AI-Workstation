---
name: workstation-coordinator
description: >-
  Runbook for Google Antigravity acting as Main Coordinator of Multi-AI-Workstation.
  Use when triaging tasks (Fast-track vs Full-flow), writing compact task briefs for
  Codex CLI via Invoke-WorkstationExecutor.ps1, consulting external providers via
  Invoke-WorkstationCouncil.ps1 on PUBLIC/SYNTHETIC inputs, or executing the Verify Gate.
---

# Workstation Coordinator Runbook

Follow this procedure when coordinating tasks across `Multi-AI-Workstation` or target repositories such as `BusinessHub`.

## Step 1: Triage (Fast-track vs Full-flow)

- **Fast-track:** Small, localized bug fix, doc/config tweak, or straightforward utility/test.
  1. Read only the relevant files yourself (or delegate narrow read-only lookup to `research` / `flash` subagent).
  2. Implement directly or via subagent, then run Step 4 (Verify Gate).
- **Full-flow:** New feature, cross-layer refactor, database migration, auth/security boundary, or multi-file design change.
  1. Survey target repo structure, build/test state, and `git status` first.
  2. Write a compact `task_brief` (in Markdown or scratch) containing only:
     - **Goal** (1-3 sentences)
     - **TargetRepo & Branch/Worktree**
     - **In-Scope Files** (exact paths)
     - **Out-of-Scope / Non-Goals**
     - **Constraints** (stack, conventions, security rules)
     - **Verification Command & Acceptance Criteria**
  3. Optionally run Step 2 (Public/Synthetic Advisory) if design trade-offs need independent review.
  4. Dispatch execution according to the Role Matrix (Step 3 for Codex complex code, or subagent for routine parts).
  5. Run Step 4 (Verify Gate).

## Step 2: Public/Synthetic Advisory Channel (Optional)

Use `Invoke-WorkstationAgent.ps1` or `Invoke-WorkstationCouncil.ps1` ONLY for `PUBLIC` or `SYNTHETIC` questions (never real source code, secrets, or local file paths):

1. Obtain Owner-confirmed cost evidence in `-PreflightPath` (0 USD additional spend policy).
2. Abstract the problem into a self-contained `SYNTHETIC` or `PUBLIC` prompt. Keep length limits out of `-Task` and pass `-OutputConstraints @{ TargetWords = ...; MaxWords = ... }`.
3. Run via PowerShell 7:
   ```powershell
   pwsh -NoProfile -File ./Invoke-WorkstationCouncil.ps1 -Mode CONSULT -Providers Copilot,Kilo -PreflightPath .workstation/reports/provider-preflight.local.json -DataClassification SYNTHETIC -OutputConstraints @{ TargetWords = 150; MaxWords = 200 } -Task 'Compare options for...'
   ```
4. Reconcile results yourself and verify against actual target repo code before acting.

## Step 3: Internal Code Executor Channel (Codex CLI)

Use `Invoke-WorkstationExecutor.ps1` ONLY when the task requires complex coding (core logic, difficult migration, multi-file refactor) and AFTER narrowing context in a `task_brief`:

1. Verify `OPENAI_API_KEY` / `CODEX_API_KEY` are not forcing paid API billing (the executor blocks API-key overrides by default).
2. Use `-Sandbox read-only` for dry analysis/patch planning, or `-Sandbox workspace-write` (optionally with `-Worktree` on a clean Git repo) for implementation:
   ```powershell
   pwsh -NoProfile -File ./Invoke-WorkstationExecutor.ps1 -TargetDirectory 'd:\HVTIEN\DEV\VibeCoding\Projects\BusinessHub' -TaskBriefPath './path/to/task-brief.md' -Sandbox read-only -TimeoutSeconds 300
   ```
3. To cancel a running Executor task from another PowerShell 7 window on the same PC, use its stderr `TaskId`:
   ```powershell
   pwsh -NoProfile -File ./Stop-WorkstationCouncil.ps1 -TaskId '<GUID>'
   ```
4. Read the returned `Reply`, inspect the target repo diff (`git status`, `git diff`), and treat Codex output as an implementation proposal until it passes Step 4.

## Step 4: Verify Gate & Owner Report

1. Inspect `git status` and `git diff` in the target repo (use `git -c safe.directory=<repo>` if ownership differs).
2. Run build and tests **after the final edit**. For `Multi-AI-Workstation`, run:
   - `tests/Test-LoggingIntegrity.ps1`
   - `tests/Test-TimeoutCancellation.ps1`
   - `tests/Test-JournalSecurity.ps1`
   - `tests/Test-WorkstationHandoff.ps1`
   - `tests/Test-WorkstationExecutor.ps1`
3. If a Council or Executor task ran, verify its metadata-only JSONL journal via `Read-WorkstationJournal.ps1`.
4. Report to the Project Owner with observed evidence, file paths, exit codes, and any remaining unverified items. For official Drive handoffs, use `Invoke-WorkstationHandoff.ps1` only when explicitly given a single `TaskId`.
