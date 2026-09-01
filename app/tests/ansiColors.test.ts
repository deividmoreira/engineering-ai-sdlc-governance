import { afterEach, describe, expect, it } from "vitest";
import { colorize, isColorEnabled, resolveOutputMode, sanitizeForTerminal } from "../src/cli/ansiColors";

const originalIsTTY = process.stdout.isTTY;
const originalNoColor = process.env.NO_COLOR;
const originalCi = process.env.CI;

afterEach(() => {
  Object.defineProperty(process.stdout, "isTTY", { value: originalIsTTY, configurable: true });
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
});

describe("colorize", () => {
  it("wraps text with a 24-bit ANSI escape sequence and resets at the end", () => {
    const result = colorize("hello", [255, 102, 0]);

    expect(result).toBe("\x1b[38;2;255;102;0mhello\x1b[0m");
  });

  it("prepends additional styles before the color code", () => {
    const result = colorize("hello", [255, 102, 0], "\x1b[1m");

    expect(result).toBe("\x1b[1m\x1b[38;2;255;102;0mhello\x1b[0m");
  });
});

describe("isColorEnabled", () => {
  it("returns false when not a TTY", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: false, configurable: true });

    expect(isColorEnabled()).toBe(false);
  });

  it("returns false when NO_COLOR is set even in a TTY", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    process.env.NO_COLOR = "1";

    expect(isColorEnabled()).toBe(false);
  });

  it("returns true in a TTY without NO_COLOR", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    delete process.env.NO_COLOR;

    expect(isColorEnabled()).toBe(true);
  });
});

describe("resolveOutputMode", () => {
  it("returns 'silent' when json mode is requested, regardless of TTY", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });

    expect(resolveOutputMode(true)).toBe("silent");
  });

  it("returns 'plain' when not a TTY", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: false, configurable: true });

    expect(resolveOutputMode(false)).toBe("plain");
  });

  it("returns 'plain' when CI env var is set even in a TTY", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    process.env.CI = "true";

    expect(resolveOutputMode(false)).toBe("plain");
  });

  it("returns 'plain' when NO_COLOR is set even in a TTY", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    process.env.NO_COLOR = "1";

    expect(resolveOutputMode(false)).toBe("plain");
  });

  it("returns 'rich' in an interactive TTY without CI/NO_COLOR", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    delete process.env.NO_COLOR;
    delete process.env.CI;

    expect(resolveOutputMode(false)).toBe("rich");
  });
});

describe("sanitizeForTerminal", () => {
  it("strips ESC and other control characters from untrusted input", () => {
    const malicious = "skill\x1b[2J\x1b[?25lhidden\x1b]8;;http://evil\x07clique\x1b]8;;\x07";

    const sanitized = sanitizeForTerminal(malicious);

    expect(sanitized).not.toContain("\x1b");
    expect(sanitized).not.toContain("\x07");
    expect(sanitized).toBe("skill[2J[?25lhidden]8;;http://evilclique]8;;");
  });

  it("preserves normal printable text unchanged", () => {
    expect(sanitizeForTerminal("app/.github/skills/my-skill")).toBe("app/.github/skills/my-skill");
  });
});
