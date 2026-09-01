import { afterEach, describe, expect, it, vi } from "vitest";
import { Spinner } from "../src/cli/spinner";

const originalIsTTY = process.stdout.isTTY;
const originalNoColor = process.env.NO_COLOR;
const originalCi = process.env.CI;

function setTTY(value: boolean): void {
  Object.defineProperty(process.stdout, "isTTY", { value, configurable: true });
}

afterEach(() => {
  setTTY(originalIsTTY as boolean);
  if (originalNoColor === undefined) {
    delete process.env.NO_COLOR;
  } else {
    process.env.NO_COLOR = originalNoColor;
  }
  if (originalCi === undefined) {
    delete process.env.CI;
  } else {
    process.env.CI = originalCi;
  }
  vi.restoreAllMocks();
  vi.useRealTimers();
});

describe("Spinner", () => {
  it("writes nothing in silent (--json) mode", () => {
    setTTY(true);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(true);
    spinner.start("Copiando");
    spinner.succeed("Feito");

    expect(writeSpy).not.toHaveBeenCalled();
  });

  it("writes one static line per update in plain mode (non-TTY)", () => {
    setTTY(false);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(false);
    spinner.start("Copiando assets");
    spinner.update("Ainda copiando");
    spinner.succeed("Concluido");

    const calls = writeSpy.mock.calls.map((call) => String(call[0]));
    expect(calls).toEqual(["Copiando assets...\n", "Ainda copiando...\n", "✓ Concluido\n"]);
  });

  it("animates frames, hides/restores the cursor, and clears the line on stop in rich mode (TTY)", () => {
    vi.useFakeTimers();
    setTTY(true);
    delete process.env.NO_COLOR;
    delete process.env.CI;
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(false);
    spinner.start("Copiando assets");

    expect(writeSpy.mock.calls[0][0]).toBe("\x1b[?25l");
    expect(String(writeSpy.mock.calls[1][0])).toContain("Copiando assets");

    vi.advanceTimersByTime(80);
    expect(writeSpy.mock.calls.length).toBeGreaterThan(2);

    spinner.succeed("Concluido");
    const lastCalls = writeSpy.mock.calls.slice(-3).map((call) => String(call[0]));
    expect(lastCalls).toContain("\x1b[?25h");
    expect(lastCalls.some((call) => call.includes("✓ Concluido"))).toBe(true);
  });

  it("writes the failure symbol when fail() is used", () => {
    setTTY(false);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(false);
    spinner.start("Instalando");
    spinner.fail("Erro na instalacao");

    const calls = writeSpy.mock.calls.map((call) => String(call[0]));
    expect(calls).toEqual(["Instalando...\n", "✗ Erro na instalacao\n"]);
  });

  it("stop() without a message writes nothing besides cursor cleanup", () => {
    vi.useFakeTimers();
    setTTY(true);
    delete process.env.NO_COLOR;
    delete process.env.CI;
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(false);
    spinner.start("Copiando");
    writeSpy.mockClear();
    spinner.stop();

    const calls = writeSpy.mock.calls.map((call) => String(call[0]));
    expect(calls).toEqual(["\r\x1b[K", "\x1b[?25h"]);
  });

  it("update() is a no-op when the spinner is not running", () => {
    setTTY(false);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(false);
    const result = spinner.update("Ignorado");

    expect(result).toBe(spinner);
    expect(writeSpy).not.toHaveBeenCalled();
  });

  it("update() re-renders the current frame when running in rich mode (TTY)", () => {
    vi.useFakeTimers();
    setTTY(true);
    delete process.env.NO_COLOR;
    delete process.env.CI;
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(false);
    spinner.start("Copiando");
    writeSpy.mockClear();

    spinner.update("Quase la");

    expect(writeSpy).toHaveBeenCalledTimes(1);
    expect(String(writeSpy.mock.calls[0][0])).toContain("Quase la");
  });

  it("succeed() without an explicit message falls back to the last text set via start()", () => {
    vi.useFakeTimers();
    setTTY(true);
    delete process.env.NO_COLOR;
    delete process.env.CI;
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(false);
    spinner.start("Copiando assets");
    writeSpy.mockClear();
    spinner.succeed();

    const calls = writeSpy.mock.calls.map((call) => String(call[0]));
    expect(calls.some((call) => call.includes("✓ Copiando assets"))).toBe(true);
  });

  it("stop() without a message in plain mode writes nothing after the initial start line", () => {
    setTTY(false);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const spinner = new Spinner(false);
    spinner.start("Copiando");
    writeSpy.mockClear();
    spinner.stop();

    expect(writeSpy).not.toHaveBeenCalled();
  });

  it("the SIGINT handler stops active spinners, restores the cursor, and exits the process", async () => {
    vi.resetModules();
    setTTY(true);
    delete process.env.NO_COLOR;
    delete process.env.CI;
    const onceSpy = vi.spyOn(process, "once");
    const exitSpy = vi.spyOn(process, "exit").mockImplementation(() => undefined as never);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const { Spinner: FreshSpinner } = await import("../src/cli/spinner");
    const spinner = new FreshSpinner(false);
    spinner.start("Copiando");

    const sigintCall = onceSpy.mock.calls.find((call) => call[0] === "SIGINT");
    expect(sigintCall).toBeDefined();
    const handler = sigintCall?.[1] as () => void;

    writeSpy.mockClear();
    handler();

    const calls = writeSpy.mock.calls.map((call) => String(call[0]));
    expect(calls.filter((call) => call === "\x1b[?25h").length).toBeGreaterThanOrEqual(1);
    expect(exitSpy).toHaveBeenCalledWith(130);
  });
});
