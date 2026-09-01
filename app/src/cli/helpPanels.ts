import {
  BOLD,
  FISERV_BLUE_500,
  FISERV_GREEN,
  FISERV_ORANGE,
  FISERV_RED,
  FISERV_YELLOW,
  type RgbColor,
  colorize,
  isColorEnabled,
  sanitizeForTerminal
} from "./ansiColors";

export interface PanelRow {
  label: string;
  description: string;
}

export interface StatusRow {
  label: string;
  detail: string;
  status: "ok" | "fail" | "warn";
}

export interface KeyValueEntry {
  key: string;
  value: string;
}

interface BoxLine {
  plain: string;
  colored: string;
}

const LABEL_GAP = 4;
const MAX_CONTENT_WIDTH = 68; // total da linha (bordas + padding) fica <= 74 colunas

const STATUS_SYMBOLS: Record<StatusRow["status"], string> = {
  ok: "✓",
  fail: "✗",
  warn: "!"
};

const STATUS_COLORS: Record<StatusRow["status"], RgbColor> = {
  ok: FISERV_GREEN,
  fail: FISERV_RED,
  warn: FISERV_YELLOW
};

// Quebra 'text' em linhas de ate 'width' colunas; um token sem espacos maior que
// 'width' e cortado em pedacos (evita estourar a borda do painel, ex: paths longos).
function wordWrap(text: string, width: number): string[] {
  if (width <= 0 || text.length <= width) {
    return [text];
  }

  const words = text.split(" ");
  const lines: string[] = [];
  let current = "";

  for (const word of words) {
    let remaining = word;
    while (remaining.length > width) {
      if (current.length > 0) {
        lines.push(current);
        current = "";
      }
      lines.push(remaining.slice(0, width));
      remaining = remaining.slice(width);
    }

    const candidate = current.length > 0 ? `${current} ${remaining}` : remaining;
    if (candidate.length > width && current.length > 0) {
      lines.push(current);
      current = remaining;
    } else {
      current = candidate;
    }
  }
  if (current.length > 0) {
    lines.push(current);
  }
  return lines;
}

// Desenha a caixa (bordas Unicode estilo Typer/Rich) a partir de linhas ja
// construidas (plain = usada para calcular largura; colored = versao exibida).
function drawBox(title: string, lines: BoxLine[], useColor: boolean): string {
  const contentWidth = Math.max(title.length + 4, 20, ...lines.map((line) => line.plain.length));
  const interiorWidth = contentWidth + 2;

  const titleText = useColor ? colorize(title, FISERV_ORANGE, BOLD) : title;
  const borderColor = (text: string) => (useColor ? colorize(text, FISERV_ORANGE) : text);

  const topFill = interiorWidth - title.length - 3;
  const topBorder = `${borderColor("╭─")} ${titleText} ${borderColor("─".repeat(Math.max(topFill, 1)))}${borderColor("╮")}`;
  const bottomBorder = `${borderColor("╰")}${borderColor("─".repeat(interiorWidth))}${borderColor("╯")}`;

  const contentLines = lines.map(({ plain, colored }) => {
    const pad = " ".repeat(Math.max(contentWidth - plain.length, 0));
    const visible = useColor ? `${colored}${pad}` : `${plain}${pad}`;
    return `${borderColor("│")} ${visible} ${borderColor("│")}`;
  });

  return [topBorder, ...contentLines, bottomBorder].join("\n");
}

/** Desenha um painel com bordas Unicode (estilo Typer/Rich) para um titulo e suas linhas. */
export function renderPanel(title: string, rows: PanelRow[]): string {
  const useColor = isColorEnabled();
  const labelWidth = Math.max(...rows.map((row) => row.label.length));
  const descriptionWidth = Math.max(MAX_CONTENT_WIDTH - labelWidth - LABEL_GAP, 20);

  const lines: BoxLine[] = rows.flatMap((row) => {
    const label = sanitizeForTerminal(row.label).padEnd(labelWidth);
    const blankLabel = " ".repeat(labelWidth);
    const descriptionLines = wordWrap(sanitizeForTerminal(row.description), descriptionWidth);

    return descriptionLines.map((descriptionLine, index) => {
      const rowLabel = index === 0 ? label : blankLabel;
      const plain = `${rowLabel}${" ".repeat(LABEL_GAP)}${descriptionLine}`;
      const colored = `${colorize(rowLabel, FISERV_BLUE_500)}${" ".repeat(LABEL_GAP)}${descriptionLine}`;
      return { plain, colored };
    });
  });

  return drawBox(title, lines, useColor);
}

/** Painel de status: uma linha por item com simbolo ✓/✗/! colorido por estado (ok/fail/warn). */
export function renderStatusPanel(title: string, rows: StatusRow[]): string {
  const useColor = isColorEnabled();
  const labelWidth = Math.max(...rows.map((row) => row.label.length));
  const prefixWidth = labelWidth + 5; // simbolo + espaco + label + ' - '
  const descriptionWidth = Math.max(MAX_CONTENT_WIDTH - prefixWidth, 20);

  const lines: BoxLine[] = rows.flatMap((row) => {
    const symbol = STATUS_SYMBOLS[row.status];
    const color = STATUS_COLORS[row.status];
    const label = sanitizeForTerminal(row.label).padEnd(labelWidth);
    const indent = " ".repeat(prefixWidth);
    const detail = sanitizeForTerminal(row.detail);
    const hasDetail = detail.trim().length > 0;
    const detailLines = hasDetail ? wordWrap(detail, descriptionWidth) : [""];

    return detailLines.map((detailLine, index) => {
      if (index === 0) {
        const separator = hasDetail ? " - " : "";
        const plain = `${symbol} ${label}${separator}${detailLine}`;
        const colored = `${colorize(symbol, color)} ${colorize(label, FISERV_BLUE_500)}${separator}${detailLine}`;
        return { plain, colored };
      }
      const plain = `${indent}${detailLine}`;
      return { plain, colored: plain };
    });
  });

  return drawBox(title, lines, useColor);
}

/** Painel de metricas chave/valor (ex: contadores de arquivos copiados/ignorados). */
export function renderKeyValuePanel(title: string, entries: KeyValueEntry[]): string {
  const useColor = isColorEnabled();
  const keyWidth = Math.max(...entries.map((entry) => entry.key.length));
  const valueWidth = Math.max(MAX_CONTENT_WIDTH - keyWidth - 2, 20);

  const lines: BoxLine[] = entries.flatMap((entry) => {
    const key = sanitizeForTerminal(entry.key).padEnd(keyWidth);
    const indent = " ".repeat(keyWidth + 2);
    const value = sanitizeForTerminal(entry.value);
    const valueLines = value.length > 0 ? wordWrap(value, valueWidth) : [""];

    return valueLines.map((valueLine, index) => {
      if (index === 0) {
        const plain = `${key}: ${valueLine}`;
        const colored = `${colorize(key, FISERV_BLUE_500)}: ${valueLine}`;
        return { plain, colored };
      }
      const plain = `${indent}${valueLine}`;
      return { plain, colored: plain };
    });
  });

  return drawBox(title, lines, useColor);
}

/** Painel de lista simples com marcador '•' (ex: presets disponiveis, arquivos copiados). */
export function renderListPanel(title: string, items: string[]): string {
  const useColor = isColorEnabled();
  const width = MAX_CONTENT_WIDTH - 2;

  const lines: BoxLine[] = items.flatMap((item) => {
    const itemLines = wordWrap(sanitizeForTerminal(item), width);
    return itemLines.map((itemLine, index) => {
      if (index === 0) {
        const plain = `• ${itemLine}`;
        const colored = `${colorize("•", FISERV_ORANGE)} ${itemLine}`;
        return { plain, colored };
      }
      const plain = `  ${itemLine}`;
      return { plain, colored: plain };
    });
  });

  if (lines.length === 0) {
    lines.push({ plain: "(nenhum item)", colored: "(nenhum item)" });
  }

  return drawBox(title, lines, useColor);
}

/** Painel de texto livre (ex: mensagens de update): preserva as quebras de linha originais. */
export function renderTextPanel(title: string, text: string): string {
  const useColor = isColorEnabled();

  const lines: BoxLine[] = text.split("\n").flatMap((rawLine) => {
    const sanitizedLine = sanitizeForTerminal(rawLine);
    const wrapped = sanitizedLine.length > 0 ? wordWrap(sanitizedLine, MAX_CONTENT_WIDTH) : [""];
    return wrapped.map((line) => ({ plain: line, colored: line }));
  });

  return drawBox(title, lines, useColor);
}
