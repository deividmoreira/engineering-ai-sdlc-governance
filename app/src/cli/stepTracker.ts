import {
  BOLD,
  FISERV_GREEN,
  FISERV_ORANGE,
  FISERV_RED,
  FISERV_YELLOW,
  type RgbColor,
  colorize,
  resolveOutputMode,
  sanitizeForTerminal,
  type OutputMode
} from "./ansiColors";

type StepStatus = "pending" | "running" | "done" | "error" | "skipped";

interface Step {
  key: string;
  label: string;
  status: StepStatus;
  detail: string;
}

const SYMBOLS: Record<StepStatus, string> = {
  pending: "○",
  running: "◐",
  done: "●",
  error: "✗",
  skipped: "○"
};

const SYMBOL_COLORS: Partial<Record<StepStatus, RgbColor>> = {
  done: FISERV_GREEN,
  running: FISERV_ORANGE,
  error: FISERV_RED,
  skipped: FISERV_YELLOW
};

/**
 * Arvore de etapas com estado ao vivo (inspirada no StepTracker do spec-kit/Rich, adaptada
 * a Node sem dependencias). Em modo 'rich' redesenha o bloco inteiro movendo o cursor para
 * cima; em 'plain' (nao-TTY/CI/NO_COLOR) imprime cada transicao como linha nova (append-only,
 * seguro para pipes/CI); em 'silent' (--json) fica completamente silencioso.
 */
export class StepTracker {
  private readonly title: string;
  private readonly mode: OutputMode;
  private readonly steps: Step[] = [];
  private linesRendered = 0;

  constructor(title: string, jsonMode = false) {
    this.title = title;
    this.mode = resolveOutputMode(jsonMode);
  }

  add(key: string, label: string): void {
    if (this.steps.some((step) => step.key === key)) {
      return;
    }
    this.steps.push({ key, label, status: "pending", detail: "" });
    this.refresh();
  }

  start(key: string, detail = ""): void {
    this.update(key, "running", detail);
  }

  complete(key: string, detail = ""): void {
    this.update(key, "done", detail);
  }

  error(key: string, detail = ""): void {
    this.update(key, "error", detail);
  }

  skip(key: string, detail = ""): void {
    this.update(key, "skipped", detail);
  }

  /** Idempotente; mantido por simetria com Spinner e para futuras limpezas de estado. */
  stop(): void {
    // no-op: StepTracker nao possui recursos (timers/cursor) para liberar.
  }

  private update(key: string, status: StepStatus, detail: string): void {
    const step = this.steps.find((s) => s.key === key);
    if (!step) {
      return;
    }
    step.status = status;
    if (detail) {
      step.detail = detail;
    }
    this.refresh(step);
  }

  private formatStep(step: Step, useColor: boolean): string {
    const symbol = SYMBOLS[step.status];
    const color = SYMBOL_COLORS[step.status];
    const symbolText = useColor && color ? colorize(symbol, color) : symbol;
    const label = sanitizeForTerminal(step.label);
    const detail = sanitizeForTerminal(step.detail);
    const detailText = detail ? ` (${detail})` : "";
    return `${symbolText} ${label}${detailText}`;
  }

  private refresh(changed?: Step): void {
    if (this.mode === "silent") {
      return;
    }

    if (this.mode === "plain") {
      if (changed) {
        process.stderr.write(`${this.formatStep(changed, false)}\n`);
      }
      return;
    }

    const titleLine = colorize(this.title, FISERV_ORANGE, BOLD);
    const stepLines = this.steps.map((step) => this.formatStep(step, true));
    const lines = [titleLine, ...stepLines];

    if (this.linesRendered > 0) {
      process.stderr.write(`\x1b[${this.linesRendered}A`);
    }
    for (const line of lines) {
      process.stderr.write(`\r\x1b[K${line}\n`);
    }
    this.linesRendered = lines.length;
  }
}
