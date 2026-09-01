import { afterEach, describe, expect, it } from "vitest";
import { renderBanner } from "../src/cli/banner";

const originalIsTTY = process.stdout.isTTY;
const originalNoColor = process.env.NO_COLOR;

afterEach(() => {
  Object.defineProperty(process.stdout, "isTTY", { value: originalIsTTY, configurable: true });
  if (originalNoColor === undefined) {
    delete process.env.NO_COLOR;
  } else {
    process.env.NO_COLOR = originalNoColor;
  }
});

describe("renderBanner", () => {
  it("includes the CLI name suffix and the SDD tagline", () => {
    const banner = renderBanner();

    expect(banner).toContain("AI CLI");
    expect(banner).toContain("SDD - Spec Driven Development Toolkit");
  });

  it("renders plain text without ANSI escape codes when not a TTY", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: false, configurable: true });

    const banner = renderBanner();

    expect(banner).not.toContain("\x1b[");
  });

  it("renders plain text without ANSI escape codes when NO_COLOR is set", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    process.env.NO_COLOR = "1";

    const banner = renderBanner();

    expect(banner).not.toContain("\x1b[");
  });

  it("mixes Fiserv orange and blue ANSI truecolor codes when colors are enabled", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    delete process.env.NO_COLOR;

    const banner = renderBanner();

    expect(banner).toContain("\x1b[38;2;255;102;0m"); // Fiserv Brand Orange
    expect(banner).toContain("\x1b[38;2;46;139;201m"); // Fiserv Blue 500
  });
});
