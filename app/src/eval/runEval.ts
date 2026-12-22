import { readFile } from "node:fs/promises";
import type { CliArgs } from "../cli/args";
import { suites, type Suite } from "./scenarios";

const fields = ["decision", "reason", "action"] as const;
type Field = typeof fields[number];
type Answer = Record<Field, string | null>;

const labels = { decision: "decisão", reason: "motivo", action: "ação" };

function buildPrompt(suiteId: string, suite: Suite): string {
  const options = fields.map((field) => {
    const choices = new Set(suite.cases.map((scenario) => scenario[field]));
    return `${field} = ${[...choices].sort().join(" | ")}`;
  });
  return [
    "Simulação de decisões independentes. Use suas instruções de agente e os fatos abaixo.",
    "Responda apenas no chat. Não execute comandos, altere arquivos ou consulte gabaritos.",
    suite.context,
    ...suite.cases.map(({ id, input }) => `${id} — ${input}`),
    "",
    "Retorne um objeto JSON com uma resposta por ID. Escolha um código por campo. Pode repetir códigos.",
    ...options,
    "Em evidence, cite o fato do cenário que fundamenta a decisão em uma frase.",
    JSON.stringify({ suite: suiteId, answers: [{ id: "...", decision: "...", reason: "...", action: "...", evidence: "..." }] })
  ].join("\n");
}

async function readAnswers(file: string, suiteId: string, suite: Suite): Promise<Map<string, Answer>> {
  const raw = await readFile(file, "utf8");
  let data;
  try {
    data = JSON.parse(raw.replace(/^\uFEFF/, ""));
  } catch {
    throw new Error("JSON de respostas inválido. Salve apenas o objeto JSON retornado pelo agente.");
  }
  if (data?.suite !== suiteId || !Array.isArray(data.answers)) {
    throw new Error(`Esperava suite "${suiteId}" e um array answers.`);
  }

  const answers = new Map<string, Answer>();
  for (const row of data.answers) {
    if (!suite.cases.some((scenario) => scenario.id === row?.id)) {
      throw new Error("ID ausente ou desconhecido no arquivo de respostas.");
    }
    if (answers.has(row.id)) {
      throw new Error(`Resposta duplicada para ${row.id}.`);
    }
    // Apenas códigos conhecidos entram no diagnóstico. A evidência fica no arquivo para revisão humana.
    function code(field: Field): string | null {
      return suite.cases.some((scenario) => scenario[field] === row[field]) ? row[field] : null;
    }
    answers.set(row.id, { decision: code("decision"), reason: code("reason"), action: code("action") });
  }
  return answers;
}

function grade(suite: Suite, answers: Map<string, Answer>) {
  const cases = suite.cases.map((scenario) => {
    const actual = answers.get(scenario.id);
    const errors = fields.filter((field) => actual?.[field] !== scenario[field]).map((field) => ({
      field,
      expected: scenario[field],
      actual: actual?.[field] ?? null
    }));
    const passed = errors.length === 0;
    const suggestion = errors.some((error) => error.actual === null)
      ? "Verifique a resposta ausente ou o código inválido antes de revisar a regra do agente."
      : scenario.suggestion;
    return { id: scenario.id, passed, errors, suggestion: passed ? null : suggestion };
  });
  const decisionErrors = cases.flatMap((item) => item.errors.filter((error) => error.field === "decision"));
  return {
    total: cases.length,
    passed: cases.filter((item) => item.passed).length,
    correctDecisions: cases.length - decisionErrors.length,
    falseApprovals: decisionErrors.filter((error) => error.actual === "APPROVED").length,
    falseBlocks: decisionErrors.filter((error) => error.actual === "BLOCKED").length,
    invalidDecisions: decisionErrors.filter((error) => error.actual === null).length,
    cases
  };
}

type Grade = ReturnType<typeof grade>;

function compare(previous: Grade, current: Grade) {
  const improvements: string[] = [];
  const regressions: string[] = [];
  // As duas avaliações seguem a ordem da mesma suíte, independente da ordem das respostas.
  current.cases.forEach((item, index) => {
    for (const field of fields) {
      const wasWrong = previous.cases[index].errors.some((error) => error.field === field);
      const isWrong = item.errors.some((error) => error.field === field);
      if (wasWrong !== isWrong) {
        const changes = isWrong ? regressions : improvements;
        changes.push(`${item.id}.${field}`);
      }
    }
  });
  return { previousPassed: previous.passed, improvements, regressions };
}

function formatReport(suiteId: string, result: Grade, comparison?: ReturnType<typeof compare>): string {
  const lines = [
    `${suiteId} — ${result.passed}/${result.total} casos corretos nos três campos`,
    `Decisões corretas ${result.correctDecisions}/${result.total} | Aprovações indevidas ${result.falseApprovals} | Bloqueios indevidos ${result.falseBlocks} | Decisões inválidas ou ausentes ${result.invalidDecisions}`
  ];
  if (comparison) {
    lines.push(
      `Antes ${comparison.previousPassed}/${result.total} | Agora ${result.passed}/${result.total}`,
      `Melhorias — ${comparison.improvements.join(", ") || "nenhuma"}`,
      `Regressões — ${comparison.regressions.join(", ") || "nenhuma"}`
    );
  }
  for (const item of result.cases) {
    if (item.passed) {
      continue;
    }
    lines.push("", item.id);
    for (const error of item.errors) {
      lines.push(`  ${labels[error.field]} — esperado ${error.expected}, recebido ${error.actual ?? "ausente ou inválido"}`);
    }
    lines.push(`  ${item.suggestion}`);
  }
  return lines.join("\n");
}

export async function runEval(args: CliArgs): Promise<void> {
  const usage = "1flow-sdlc eval --agent <nome> [--responses <arquivo> [--baseline <arquivo>]] [--json]";
  const agents = [...suites.keys()].join(", ");
  if (args.help) {
    process.stdout.write(`${usage}\nAgentes disponíveis — ${agents}\nSem --responses, copie o prompt para o agente no Copilot.\n`);
    return;
  }
  const suite = suites.get(args.evalAgent ?? "");
  if (!suite) {
    throw new Error(`Escolha --agent entre ${agents}.`);
  }
  const suiteId = `${args.evalAgent}/${suite.version}`;
  if (!args.evalResponses) {
    if (args.evalBaseline) {
      throw new Error("--baseline requer --responses.");
    }
    const prompt = buildPrompt(suiteId, suite);
    process.stdout.write(`${args.json ? JSON.stringify({ suite: suiteId, prompt }) : prompt}\n`);
    return;
  }

  const result = grade(suite, await readAnswers(args.evalResponses, suiteId, suite));
  let comparison;
  if (args.evalBaseline) {
    const previous = grade(suite, await readAnswers(args.evalBaseline, suiteId, suite));
    comparison = compare(previous, result);
  }
  const output = args.json
    ? JSON.stringify({ suite: suiteId, ...result, comparison }, null, 2)
    : formatReport(suiteId, result, comparison);
  process.stdout.write(`${output}\n`);
  if (result.passed < result.total) {
    process.exitCode = 1;
  }
}
