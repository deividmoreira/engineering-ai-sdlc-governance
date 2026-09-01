import { afterEach, describe, expect, it } from "vitest";
import { renderPanel } from "../src/cli/helpPanels";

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

function forceNoColor(): void {
  Object.defineProperty(process.stdout, "isTTY", { value: false, configurable: true });
}

describe("renderPanel", () => {
  it("renders a closed box with matching top/bottom border widths", () => {
    forceNoColor();

    const panel = renderPanel("Comandos", [
      { label: "init", description: "Instala assets" },
      { label: "help", description: "Exibe ajuda" }
    ]);
    const lines = panel.split("\n");

    expect(lines[0].length).toBe(lines[lines.length - 1].length);
    expect(lines[0].startsWith("╭─ Comandos")).toBe(true);
    expect(lines[lines.length - 1].startsWith("╰")).toBe(true);
  });

  it("keeps every content line the same visual width as the borders", () => {
    forceNoColor();

    const panel = renderPanel("Opcoes", [
      { label: "--help", description: "Exibe ajuda" },
      { label: "--dry-run", description: "Simula sem copiar" }
    ]);
    const lines = panel.split("\n");
    const expectedWidth = lines[0].length;

    for (const line of lines) {
      expect(line.length).toBe(expectedWidth);
    }
  });

  it("word-wraps long descriptions onto continuation lines with a blank label", () => {
    forceNoColor();

    const panel = renderPanel("Opcoes", [
      {
        label: "--yes",
        description: "Responde sim para confirmacoes de conflito ou confirma o update automaticamente"
      }
    ]);
    const lines = panel.split("\n");

    // topo + pelo menos 2 linhas de conteudo (descricao quebrada) + rodape
    expect(lines.length).toBeGreaterThanOrEqual(4);
    expect(panel).toContain("--yes");
    expect(panel).toContain("Responde sim para confirmacoes de conflito");
  });

  it("applies Fiserv orange/blue ANSI colors when color is enabled", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    delete process.env.NO_COLOR;

    const panel = renderPanel("Comandos", [{ label: "init", description: "Instala assets" }]);

    expect(panel).toContain("\x1b[38;2;255;102;0m"); // borda/titulo em Fiserv Orange
    expect(panel).toContain("\x1b[38;2;46;139;201m"); // label em Fiserv Blue 500
  });
});
