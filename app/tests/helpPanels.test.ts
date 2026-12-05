import { afterEach, describe, expect, it } from "vitest";
import { renderKeyValuePanel, renderListPanel, renderPanel, renderStatusPanel, renderTextPanel } from "../src/cli/helpPanels";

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

  it("hard-cuts a single token longer than the available width instead of overflowing the box", () => {
    forceNoColor();

    const longToken = "a".repeat(120);
    const panel = renderPanel("Opcoes", [{ label: "--x", description: longToken }]);
    const lines = panel.split("\n");
    const expectedWidth = lines[0].length;

    for (const line of lines) {
      expect(line.length).toBe(expectedWidth);
    }
    expect(panel).toContain(longToken.slice(0, 10));
  });

  it("strips ANSI/control sequences from label and description (untrusted filesystem input)", () => {
    forceNoColor();

    const maliciousLabel = "init\x1b[2J";
    const maliciousDescription = "skill\x1b]8;;http://evil\x07clique\x1b]8;;\x07";
    const panel = renderPanel("Comandos", [{ label: maliciousLabel, description: maliciousDescription }]);

    expect(panel).not.toContain("\x1b");
    expect(panel).not.toContain("\x07");
  });
});

describe("renderStatusPanel", () => {
  it("renders a closed box with a symbol per status (ok/fail/warn)", () => {
    forceNoColor();

    const panel = renderStatusPanel("Check", [
      { label: "Node.js >= 18", detail: "Versao detectada: v18.19.0", status: "ok" },
      { label: "Pasta alvo gravavel", detail: "Sem permissao de escrita", status: "fail" },
      { label: "Aviso", detail: "algo merece atencao", status: "warn" }
    ]);
    const lines = panel.split("\n");
    const expectedWidth = lines[0].length;

    for (const line of lines) {
      expect(line.length).toBe(expectedWidth);
    }
    expect(panel).toContain("✓");
    expect(panel).toContain("✗");
    expect(panel).toContain("!");
  });

  it("omits the separator when detail is empty", () => {
    forceNoColor();

    const panel = renderStatusPanel("Check", [{ label: "Item", detail: "", status: "ok" }]);

    expect(panel).not.toContain(" - ");
  });

  it("applies Fiserv green/red ANSI colors per status when color is enabled", () => {
    Object.defineProperty(process.stdout, "isTTY", { value: true, configurable: true });
    delete process.env.NO_COLOR;

    const panel = renderStatusPanel("Check", [
      { label: "ok-item", detail: "tudo certo", status: "ok" },
      { label: "fail-item", detail: "quebrado", status: "fail" }
    ]);

    expect(panel).toContain("\x1b[38;2;61;204;123m"); // Fiserv Green
    expect(panel).toContain("\x1b[38;2;254;90;89m"); // Fiserv Red
  });

  it("strips ANSI/control sequences from label and detail (untrusted filesystem input, ex.: doctor)", () => {
    forceNoColor();

    const maliciousLabel = "skill\x1b[8mhidden";
    const maliciousDetail = "path\x1b]8;;http://evil\x07clique\x1b]8;;\x07";
    const panel = renderStatusPanel("Assets", [{ label: maliciousLabel, detail: maliciousDetail, status: "fail" }]);

    expect(panel).not.toContain("\x1b");
    expect(panel).not.toContain("\x07");
  });
});

describe("renderKeyValuePanel", () => {
  it("renders a closed box with key: value pairs", () => {
    forceNoColor();

    const panel = renderKeyValuePanel("Resumo", [
      { key: "Destino", value: "/repo" },
      { key: "Arquivos copiados", value: "47" }
    ]);
    const lines = panel.split("\n");
    const expectedWidth = lines[0].length;

    for (const line of lines) {
      expect(line.length).toBe(expectedWidth);
    }
    expect(panel).toContain("Destino");
    expect(panel).toContain(": /repo");
  });
});

describe("renderListPanel", () => {
  it("renders a closed box with bullet items", () => {
    forceNoColor();

    const panel = renderListPanel("Presets", ["cucumber", "all"]);
    const lines = panel.split("\n");
    const expectedWidth = lines[0].length;

    for (const line of lines) {
      expect(line.length).toBe(expectedWidth);
    }
    expect(panel).toContain("• cucumber");
  });

  it("renders a placeholder line when the item list is empty", () => {
    forceNoColor();

    const panel = renderListPanel("Presets", []);

    expect(panel).toContain("nenhum item");
  });

  it("word-wraps a long item onto indented continuation lines", () => {
    forceNoColor();

    const longItem = "Este e um item de lista muito longo que precisa quebrar em mais de uma linha dentro da caixa";
    const panel = renderListPanel("Presets", [longItem]);
    const lines = panel.split("\n");
    const expectedWidth = lines[0].length;

    for (const line of lines) {
      expect(line.length).toBe(expectedWidth);
    }

    const contentLines = lines.slice(1, -1);
    expect(contentLines.length).toBeGreaterThan(1);
    expect(contentLines[0]).toContain("• Este e um item");
    expect(contentLines[1].trimEnd().startsWith("│  ")).toBe(true);
  });

  it("strips ANSI/control sequences from list items (untrusted filesystem input, ex.: summary de arquivos copiados)", () => {
    forceNoColor();

    const maliciousPath = ".github/skills/evil\x1b[2J\x1b[?25l-skill";
    const panel = renderListPanel("Copiados", [maliciousPath]);

    expect(panel).not.toContain("\x1b");
  });
});

describe("renderTextPanel", () => {
  it("renders free-form multi-line text preserving the original line breaks", () => {
    forceNoColor();

    const panel = renderTextPanel(
      "Atualizacao disponivel",
      "Versao 2.0.0 disponivel\nExecute: npm update\nVeja o changelog para detalhes"
    );
    const lines = panel.split("\n");
    const expectedWidth = lines[0].length;

    for (const line of lines) {
      expect(line.length).toBe(expectedWidth);
    }

    const versionLineIndex = lines.findIndex((line) => line.includes("Versao 2.0.0 disponivel"));
    const executeLineIndex = lines.findIndex((line) => line.includes("Execute: npm update"));
    const changelogLineIndex = lines.findIndex((line) => line.includes("Veja o changelog para detalhes"));

    expect(versionLineIndex).toBeGreaterThan(-1);
    expect(executeLineIndex).toBe(versionLineIndex + 1);
    expect(changelogLineIndex).toBe(executeLineIndex + 1);
  });
});
