"use strict";

const routes = new Map([
  ["FAST", ["Codex"]],
  ["CONSULT", ["GitHub Copilot"]],
  ["RESEARCH", ["GitHub Copilot"]],
  ["AUDIT", ["GitHub Copilot"]],
  ["COUNCIL", ["GitHub Copilot", "Kilo Auto Free", "Gemini qua Antigravity"]]
]);

function routeTask(mode) {
  const agents = routes.get(mode);
  if (!agents) throw new Error("Chế độ tác vụ không hợp lệ.");
  return [...agents];
}

function validateJsonLines(input) {
  const lines = input.trim().split(/\r?\n/);
  let taskId;
  const agents = new Set();
  for (const [index, line] of lines.entries()) {
    try {
      const record = JSON.parse(line);
      if (!record || record.schemaVersion !== 1 ||
          typeof record.taskId !== "string" || !record.taskId.trim() ||
          typeof record.agent !== "string" || !record.agent.trim() ||
          !["PASS", "FAIL"].includes(record.status)) {
        throw new Error("Bản ghi thiếu trường hợp lệ.");
      }
      taskId ??= record.taskId;
      if (record.taskId !== taskId || agents.has(record.agent)) {
        throw new Error("Mã tác vụ khác nhau hoặc agent bị lặp.");
      }
      agents.add(record.agent);
    } catch (error) {
      return { valid: false, line: index + 1, reason: error.message };
    }
  }
  return { valid: true, count: lines.length, taskId };
}

function summarizeResults(results) {
  const succeeded = results.filter(({ status }) => status === "PASS");
  return {
    succeeded,
    failed: results.filter(({ status }) => status === "FAIL"),
    status: succeeded.length === results.length ? "PASS" : "FAIL"
  };
}

const placeholder = "Chọn một tác vụ để xem kết quả tại đây.";
const output = document.querySelector("#output");
const mode = document.querySelector("#mode");
const buttons = [...document.querySelectorAll("[data-test]")];
const sampleResults = routeTask("COUNCIL").map((agent) => ({ agent, status: "PASS" }));

const demos = {
  route() {
    const agents = routeTask(mode.value);
    return [
      `[PASS] Đã xác định luồng ${mode.value}`,
      ...agents.map((agent) => `  → ${agent}`),
      mode.value === "FAST" ? "Codex thực hiện trực tiếp." : "Codex tiếp nhận và đối chiếu phản hồi."
    ].join("\n");
  },
  validate() {
    const sampleLog = sampleResults.map((result) =>
      JSON.stringify({ schemaVersion: 1, taskId: "demo-001", ...result })
    ).join("\n");
    const correct = validateJsonLines(sampleLog);
    const broken = validateJsonLines(`${sampleLog}\n{"agent":`);
    return [
      `[${correct.valid ? "PASS" : "FAIL"}] Nhật ký demo-001: ${correct.count ?? 0} bản ghi hợp lệ.`,
      `[${broken.valid ? "FAIL" : "PASS"}] Phát hiện JSON không hợp lệ ở dòng ${broken.line ?? "?"}.`
    ].join("\n");
  },
  failure() {
    const results = sampleResults.map((result) => result.agent === "Kilo Auto Free"
      ? { ...result, status: "FAIL" }
      : result);
    const summary = summarizeResults(results);
    return [
      `[${summary.status}] Council mô phỏng: ${summary.succeeded.length}/${results.length} agent thành công.`,
      `  Giữ kết quả: ${summary.succeeded.map(({ agent }) => agent).join(", ")}.`,
      `  Ghi nhận lỗi: ${summary.failed.map(({ agent }) => agent).join(", ")}.`
    ].join("\n");
  }
};

for (const button of buttons) {
  button.setAttribute("aria-pressed", "false");
  button.addEventListener("click", () => {
    output.textContent = demos[button.dataset.test]();
    buttons.forEach((control) => control.setAttribute("aria-pressed", String(control === button)));
  });
}

mode.addEventListener("change", () => {
  if (buttons[0].getAttribute("aria-pressed") === "true") {
    output.textContent = demos.route();
  }
});

document.querySelector("#clear").addEventListener("click", () => {
  output.textContent = placeholder;
  buttons.forEach((button) => button.setAttribute("aria-pressed", "false"));
});
