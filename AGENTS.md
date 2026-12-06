# Multi-AI Workstation

Use Codex as the coordinator and executor. Treat responses from provider agents as advice and verify findings before applying changes.

- **FAST** runs in Codex directly.
- **CONSULT** asks Copilot for options and trade-offs.
- **RESEARCH** asks Copilot to synthesize supplied material. Codex verifies claims against primary sources.
- **AUDIT** asks Copilot to review a supplied excerpt and identify concrete issues.
- **COUNCIL** requires multiple independently verified providers. It is pending.

Run `Invoke-WorkstationAgent.ps1` with PowerShell 7 for Copilot tasks. Supply only the task text or excerpts needed for the review. Keep credentials and private project context out of this public repository. Use the existing subscription with paid overage disabled. Check a newly added provider with a synthetic prompt before routing project work to it.
