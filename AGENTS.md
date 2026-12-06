# Multi-AI Workstation

Use Codex as the coordinator and executor. Treat responses from provider agents as advice and verify findings before applying changes.

- **FAST** runs in Codex directly.
- **CONSULT** asks Copilot for options and trade-offs.
- **RESEARCH** asks Copilot to synthesize supplied material. Codex verifies claims against primary sources.
- **AUDIT** asks Copilot to review a supplied excerpt and identify concrete issues.
- **COUNCIL** asks at least two verified providers independently for advice on the same public or synthetic task, then has Codex reconcile the results. Use `-Provider Antigravity` for Gemini when its included quota is available.

Run `Invoke-WorkstationAgent.ps1` with PowerShell 7. Copilot is the default. Select `-Provider Kilo` only for public or synthetic inputs because Kilo Auto Free may route to providers that retain prompts. Supply only the task text or excerpts needed for the review. Keep credentials and private project context out of this public repository. Use Copilot with paid overage disabled. Check a newly added provider with a synthetic prompt before routing project work to it.
