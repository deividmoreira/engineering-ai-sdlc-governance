import { FISERV_ORANGE, colorize, resolveOutputMode, sanitizeForTerminal, type OutputMode } from "./ansiColors";

const FRAMES = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"];
const FRAME_INTERVAL_MS = 80;
const HIDE_CURSOR = "\x1b[?25l";
const SHOW_CURSOR = "\x1b[?25h";
const CLEAR_LINE = "\r\x1b[K";

const activeSpinners = new Set<Spinner>();
let sigintHandlerRegistered = false;

// Garante que o cursor seja restaurado mesmo se o processo for interrompido (Ctrl+C)
// enquanto um spinner esta ativo — sem isso o terminal fica com o cursor invisivel.
function ensureSigintHandler(): void {
  if (sigintHandlerRegistered) {
    return;
  }
  sigintHandlerRegistered = true;
  process.once("SIGINT", () => {
    for (const spinner of activeSpinners) {
      spinner.stop();
    }
    process.stderr.write(SHOW_CURSOR);
    process.exit(130);
  });
}

/**
 * Spinner de linha unica em stderr (stdout fica livre para o resultado/--json).
 * Degrada para uma linha estatica por atualizacao em modo 'plain' (nao-TTY/CI/NO_COLOR)
 * e fica completamente silencioso em modo 'silent' (--json).
 */
export class Spinner {
  private readonly mode: OutputMode;
  private text: string;
  private frameIndex = 0;
  private timer: ReturnType<typeof setInterval> | null = null;
  private cursorHidden = false;
  private running = false;

  constructor(jsonMode = false) {
    this.mode = resolveOutputMode(jsonMode);
    this.text = "";
  }

  start(text: string): this {
    this.text = text;
    this.running = true;

    if (this.mode === "silent") {
      return this;
    }
    if (this.mode === "plain") {
      process.stderr.write(`${sanitizeForTerminal(text)}...\n`);
      return this;
    }

    activeSpinners.add(this);
    ensureSigintHandler();
    process.stderr.write(HIDE_CURSOR);
    this.cursorHidden = true;
    this.render();
    this.timer = setInterval(() => {
      this.frameIndex = (this.frameIndex + 1) % FRAMES.length;
      this.render();
    }, FRAME_INTERVAL_MS);
    this.timer.unref?.();
    return this;
  }

  update(text: string): this {
    this.text = text;
    if (!this.running) {
      return this;
    }
    if (this.mode === "plain") {
      process.stderr.write(`${sanitizeForTerminal(text)}...\n`);
    } else if (this.mode === "rich") {
      this.render();
    }
    return this;
  }

  succeed(text?: string): void {
    this.finish(text ?? this.text, "✓");
  }

  fail(text?: string): void {
    this.finish(text ?? this.text, "✗");
  }

  stop(text?: string): void {
    this.finish(text, "");
  }

  private render(): void {
    const frame = colorize(FRAMES[this.frameIndex], FISERV_ORANGE);
    process.stderr.write(`${CLEAR_LINE}${frame} ${sanitizeForTerminal(this.text)}...`);
  }

  private finish(text: string | undefined, symbol: string): void {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
    activeSpinners.delete(this);
    this.running = false;

    if (this.mode === "silent") {
      return;
    }
    if (this.mode === "plain") {
      if (text) {
        process.stderr.write(`${symbol ? `${symbol} ` : ""}${sanitizeForTerminal(text)}\n`);
      }
      return;
    }

    process.stderr.write(CLEAR_LINE);
    if (this.cursorHidden) {
      process.stderr.write(SHOW_CURSOR);
      this.cursorHidden = false;
    }
    if (text) {
      process.stderr.write(`${symbol ? `${symbol} ` : ""}${sanitizeForTerminal(text)}\n`);
    }
  }
}
