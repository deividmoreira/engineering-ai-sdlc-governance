import { BOLD, FISERV_BLUE_500, FISERV_ORANGE, colorize, isColorEnabled } from "./banner";

export interface PanelRow {
  label: string;
  description: string;
}

const LABEL_GAP = 4;
const MAX_CONTENT_WIDTH = 68; // total da linha (bordas + padding) fica <= 74 colunas

function wordWrap(text: string, width: number): string[] {
  if (width <= 0 || text.length <= width) {
    return [text];
  }

  const words = text.split(" ");
  const lines: string[] = [];
  let current = "";

  for (const word of words) {
    const candidate = current.length > 0 ? `${current} ${word}` : word;
    if (candidate.length > width && current.length > 0) {
      lines.push(current);
      current = word;
    } else {
      current = candidate;
    }
  }
  if (current.length > 0) {
    lines.push(current);
  }
  return lines;
}

/** Desenha um painel com bordas Unicode (estilo Typer/Rich) para um titulo e suas linhas. */
export function renderPanel(title: string, rows: PanelRow[]): string {
  const useColor = isColorEnabled();
  const labelWidth = Math.max(...rows.map((row) => row.label.length));
  const descriptionWidth = Math.max(MAX_CONTENT_WIDTH - labelWidth - LABEL_GAP, 20);

  const idealWidth = Math.max(
    ...rows.map((row) => labelWidth + LABEL_GAP + Math.min(row.description.length, descriptionWidth)),
    title.length + 4
  );
  const contentWidth = Math.min(idealWidth, MAX_CONTENT_WIDTH);
  const interiorWidth = contentWidth + 2;

  const titleText = useColor ? colorize(title, FISERV_ORANGE, BOLD) : title;
  const borderColor = (text: string) => (useColor ? colorize(text, FISERV_ORANGE) : text);

  const topFill = interiorWidth - title.length - 3;
  const topBorder = `${borderColor("╭─")} ${titleText} ${borderColor("─".repeat(Math.max(topFill, 1)))}${borderColor("╮")}`;
  const bottomBorder = `${borderColor("╰")}${borderColor("─".repeat(interiorWidth))}${borderColor("╯")}`;

  const contentLines = rows.flatMap((row) => {
    const label = row.label.padEnd(labelWidth);
    const blankLabel = " ".repeat(labelWidth);
    const descriptionLines = wordWrap(row.description, contentWidth - labelWidth - LABEL_GAP);

    return descriptionLines.map((descriptionLine, index) => {
      const rowLabel = index === 0 ? label : blankLabel;
      const coloredLabel = useColor ? colorize(rowLabel, FISERV_BLUE_500) : rowLabel;
      const plainContent = `${rowLabel}${" ".repeat(LABEL_GAP)}${descriptionLine}`.padEnd(contentWidth);
      const rest = plainContent.slice(rowLabel.length);
      return `${borderColor("│")} ${coloredLabel}${rest} ${borderColor("│")}`;
    });
  });

  return [topBorder, ...contentLines, bottomBorder].join("\n");
}
