# PG-02 — Coordinator Chat
**Ban Thiết kế · v0.3 · 07/12/2026 · DES-004-R02**

Chat-centric interaction within Dark Professional Control Center. Owner speaks to Coordinator, not to a hardwired provider; actual sender/role at message time remains immutable. Normal questions are not automatically execution tasks. No new API/DB/CLI mode is authorized by this document.

## Layout and responsive
```
Desktop wide:   [Sidebar 234] [ Header: Project / Team / Conversation / source ] [Inspector]
                              [ Thread: message → brief → evidence          ] [Task/team/quota]
                              [ Composer + options + send                    ] [collapsible]
Tablet:         [Sidebar 234] [ Header / Thread / Composer ]   (Inspector drawer)
Mobile ≤650:    [Brand + horizontal navigation]
                [Project / Team / Chat history] [Details action]
                [Thread, cards wrap; code scroll inside]
                [Composer above soft keyboard] (Inspector drawer)
```
Desktop >1000 uses shared shell; inspector suggested 300–360px only if viewport ≥1440 and thread remains ≥600px, otherwise drawer. At 651–1000 keep sidebar as baseline; ≤650 full-width Chat. ConversationList opened via header/drawer; do not add persistent fourth column. Composer sticky within layout with safe-area/keyboard clearance; no whole-page horizontal overflow. Scroll thread independently, preserve reading position, show “Tin nhắn mới” jump action instead of forcing scroll. Reflow at 320px and zoom 200%; restore focus on closing drawers.

## Components and intents (logical only)
| Component | Input / state | User intent / guard |
|---|---|---|
| ChatHeader / ProjectSwitcher | selected ProjectRef, WorkspaceRef, TeamRef/version, conversation, demo/live, freshness | switch project/conversation; preserve draft per scope; no implicit task change |
| ConversationList | project-scoped refs, titles, time, pending/empty | open/new conversation if supported; no fake persistence |
| MessageThread / MessageBubble | messageRef, senderRole, agentRef, model if known, timestamp, type, content/source | inspect source; sanitize Markdown; no raw HTML/secret; preserve historical identity |
| ChatComposer | draft, project/workspace/teamVersion, mode preference, classification, capability, pending | send question or propose task; no duplicate submit; attach only if supported/classification valid |
| TaskBriefCard / RouteDecisionCard | TaskId if assigned, brief, scope, expected result, route reasons, role assignments | inspect/propose edit; routing advisory ≠ authorization |
| PreflightDecision / ApprovalCard | evidence, decision, scope/expiry, task/runRef | request evidence; approve/reject/change within authority; no bypass ASK/SKIP |
| TaskStatusCard / TaskTimeline | runRef, TaskId, evidence, execution/validation/acceptance | inspect run; cancel only by capability, wait for confirmation |
| ResultPanel / VerifyGateCard | artifacts, checks, run/commit, source, validation, acceptance | inspect authorized artifact, request changes, submit review; Owner acceptance separate |
| TaskInspector | selected task, historical team snapshot, AccountRef buckets, events, capability | open details; read-only by default; no raw log by default |

## Composer / interactions
- Default simple textarea + Send. Advanced options reveal routing preference AUTO / FAST / CONSULT / RESEARCH / AUDIT / COUNCIL; AUTO is advisory UI preference, NOT a Core CLI mode. Map only to verified Core capabilities. Default classification is explicitly selected/confirmed; synthetic for demo, real scope per policy. Extra spend 0 USD; no paid fallback. Attachment button only when supported, show filename/classification/size, no silent transfer.
- Enter sends only per chosen convention; Shift+Enter newline; do not send during IME composition. Label accessible; disabled/pending with explanation. Draft keyed by project/conversation; preserve on reconnect/switch, no auto retry or duplicate run. Persistent draft/history requires verified storage contract; local demo only otherwise.
- Distinguish ordinary messages, Task Brief, routing advice, preflight, approval, execution status, result/evidence. Coordinator summary shown by default; agent-specific output expandable when source and permissions permit. No pretend AI thoughts or unverified progress.
- Flow: message → clarify/propose brief → scope/preflight → owner approval as required → execute via supported Core/Worker → review/verify → handoff → Owner acceptance. ASK/SKIP never trigger run; old approval does not cover changed scope/expired evidence. Local-only deterministic tool route may be proposed when appropriate. Cancellation shows requested/pending until confirmed. Separate execution, validation and acceptance. Partial Council outcomes retained.
- Distinguish demo, live, stale snapshot, unknown, unsupported, disconnected. Demo all synthetic and visibly labeled, no real provider calls; no live badges or fake successful runtime. No private data for Kilo Free. No raw private prompts or paths in shared journals.

## Logical relations and capability gaps
Project → Conversation (many); Conversation → Message and Task (many); Task → Run (many); Run → authorized artifact/evidence. Project selects team; task snapshots team and workspace. Messages preserve sender identity and times. These are UI concepts, not prescribed DB schema. See UI-CORE-MAPPING.md. A/F/G status inherited: consultation/Council/Executor/journal/preflight documented, but Chat persistence, streaming, idempotent remote submit, worker heartbeat, generalized cancellation/preview and authorization are gaps until new Core evidence.

## Rules CHAT-01..14
| ID | Rule |
|---|---|
| CHAT-01 | One unified chat control surface |
| CHAT-02 | Explicit project/context at all actionable points |
| CHAT-03 | Coordinator role flexible; actual historic sender preserved |
| CHAT-04 | Distinguish message, task, run and event |
| CHAT-05 | Collapse technical logs; reveal evidence on request |
| CHAT-06 | Approval in context only with capability/permission |
| CHAT-07 | Preserve draft, no automatic resend |
| CHAT-08 | No forced scroll while reading older content |
| CHAT-09 | Execution ≠ validation ≠ acceptance |
| CHAT-10 | No fake success or live data |
| CHAT-11 | Evidence/source available where authorized |
| CHAT-12 | Isolate project conversations, drafts and tasks |
| CHAT-13 | No automatic retry or paid fallback |
| CHAT-14 | Responsive, keyboard and accessibility |

## Priority
P0 design: header, scope, thread, composer, brief/status, approvals/result, inspector. P1: multiple saved conversations, search, attachments/preview subject to capabilities. Streaming and direct Worker control only after contract; no voice research now. Implementation first slice after Owner task: synthetic Chat & AppShell, tests and screenshots; no live provider. Use `fixtures/demo-chat.json` and `fixtures/scenarios.json`; all examples NOT TESTED. Chat acceptance cases in DESIGN-QA.md. Resources: Blueprint Chat blueprint/API by installed version; IBM Carbon conversational patterns and Microsoft HAX as design references only (no additional dependencies).
