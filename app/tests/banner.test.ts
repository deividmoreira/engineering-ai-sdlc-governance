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
    const banner = renderBanner("1.6.5");

    expect(banner).toContain("1Flow CLI - SDD Spec Driven Development Toolkit v1.6.5");
    expect(banner).not.toContain("onefiserv-ai-flow v1.6.5");
  });

  it("renders plain text without ANSI escape codes when not a TTY", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: false, configurable: true });

    const banner = renderBanner("1.6.5");

    expect(banner).not.toContain("\x1b[");
  });

  it("renders plain text without ANSI escape codes when NO_COLOR is set", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    process.env.NO_COLOR = "1";

    const banner = renderBanner("1.6.5");

    expect(banner).not.toContain("\x1b[");
  });

  it("uses mostly Fiserv orange with a single small touch of blue when colors are enabled", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    delete process.env.NO_COLOR;

    const banner = renderBanner("1.6.5");

    expect(banner).toContain("\x1b[38;2;255;102;0m"); // Fiserv Brand Orange (predominante)
    expect(banner).toContain("\x1b[38;2;43;86;129m"); // Fiserv Blue 800 (unico toque de azul)
  });
});
