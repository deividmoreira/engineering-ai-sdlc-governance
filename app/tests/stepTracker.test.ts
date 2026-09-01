import { afterEach, describe, expect, it, vi } from "vitest";
import { StepTracker } from "../src/cli/stepTracker";

const originalIsTTY = process.stdout.isTTY;

function setTTY(value: boolean): void {
  Object.defineProperty(process.stdout, "isTTY", { value, configurable: true });
}

afterEach(() => {
  setTTY(originalIsTTY as boolean);
  delete process.env.NO_COLOR;
  delete process.env.CI;
  vi.restoreAllMocks();
});

describe("StepTracker", () => {
  it("writes nothing in silent (--json) mode", () => {
    setTTY(true);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const tracker = new StepTracker("Init", true);
    tracker.add("a", "Passo A");
    tracker.start("a");
    tracker.complete("a");

    expect(writeSpy).not.toHaveBeenCalled();
  });

  it("appends one line per transition in plain mode (non-TTY), without redrawing", () => {
    setTTY(false);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const tracker = new StepTracker("Init", false);
    tracker.add("a", "Passo A"); // apenas registra, sem output em modo plain
    tracker.start("a", "iniciando");
    tracker.complete("a", "ok");

    const calls = writeSpy.mock.calls.map((call) => String(call[0]));
    expect(calls).toEqual(["◐ Passo A (iniciando)\n", "● Passo A (ok)\n"]);
  });

  it("redraws the whole block moving the cursor up in rich mode (TTY)", () => {
    setTTY(true);
    delete process.env.NO_COLOR;
    delete process.env.CI;
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const tracker = new StepTracker("Init", false);

    tracker.add("a", "Passo A");
    expect(writeSpy.mock.calls.length).toBeGreaterThan(0);

    writeSpy.mockClear();
    tracker.start("a");

    // segunda renderizacao deve mover o cursor para cima (2 linhas: titulo + 1 passo) antes de redesenhar
    expect(writeSpy.mock.calls[0][0]).toBe("\x1b[2A");
  });

  it("ignores update calls for unknown step keys", () => {
    setTTY(false);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const tracker = new StepTracker("Init", false);
    tracker.start("nao-existe");

    expect(writeSpy).not.toHaveBeenCalled();
  });

  it("does not duplicate a step added twice with the same key", () => {
    setTTY(false);
    const tracker = new StepTracker("Init", false);

    tracker.add("a", "Passo A");
    tracker.add("a", "Passo A duplicado");
    tracker.start("a");
    tracker.complete("a", "ok");

    expect(() => tracker.stop()).not.toThrow();
  });

  it("marks a step as skipped and renders the skipped symbol with detail", () => {
    setTTY(false);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const tracker = new StepTracker("Init", false);
    tracker.add("a", "Passo A");
    tracker.skip("a", "nao aplicavel");

    const calls = writeSpy.mock.calls.map((call) => String(call[0]));
    expect(calls).toEqual(["○ Passo A (nao aplicavel)\n"]);
  });

  it("marks a step as errored and renders the error symbol with detail", () => {
    setTTY(false);
    const writeSpy = vi.spyOn(process.stderr, "write").mockImplementation(() => true);

    const tracker = new StepTracker("Init", false);
    tracker.add("a", "Passo A");
    tracker.error("a", "falhou");

    const calls = writeSpy.mock.calls.map((call) => String(call[0]));
    expect(calls).toEqual(["✗ Passo A (falhou)\n"]);
  });

  it("stop() is idempotent and safe to call multiple times in sequence", () => {
    setTTY(false);
    const tracker = new StepTracker("Init", false);
    tracker.add("a", "Passo A");
    tracker.start("a");

    expect(() => {
      tracker.stop();
      tracker.stop();
    }).not.toThrow();
  });
});
