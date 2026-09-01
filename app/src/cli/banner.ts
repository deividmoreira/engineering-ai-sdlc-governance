// Fiserv Brand palette (ver .github/instructions/design-system-standards.md)
export type RgbColor = readonly [number, number, number];

export const FISERV_ORANGE: RgbColor = [255, 102, 0]; // Brand Orange #FF6600
export const FISERV_BLUE_500: RgbColor = [46, 139, 201]; // Blue 500 #2E8BC9
const FISERV_BLUE_700: RgbColor = [37, 111, 161]; // Blue 700 #256FA1
const FISERV_BLUE_800: RgbColor = [43, 86, 129]; // Blue 800 #2B5681

const RESET = "\x1b[0m";
export const BOLD = "\x1b[1m";
const DIM = "\x1b[2m";
const ITALIC = "\x1b[3m";

const BANNER_ART = [
  " ██████╗ ███╗   ██╗███████╗███████╗██╗███████╗███████╗██████╗ ██╗   ██╗",
  "██╔═══██╗████╗  ██║██╔════╝██╔════╝██║██╔════╝██╔════╝██╔══██╗██║   ██║",
  "██║   ██║██╔██╗ ██║█████╗  █████╗  ██║███████╗█████╗  ██████╔╝██║   ██║",
  "██║   ██║██║╚██╗██║██╔══╝  ██╔══╝  ██║╚════██║██╔══╝  ██╔══██╗╚██╗ ██╔╝",
  "╚██████╔╝██║ ╚████║███████╗██║     ██║███████║███████╗██║  ██║ ╚████╔╝",
  " ╚═════╝ ╚═╝  ╚═══╝╚══════╝╚═╝     ╚═╝╚══════╝╚══════╝╚═╝  ╚═╝  ╚═══╝ "
];

// Mescla laranja (marca) no topo com azul (FIDS) no rodape, linha a linha
const BANNER_LINE_COLORS: readonly RgbColor[] = [
  FISERV_ORANGE,
  FISERV_ORANGE,
  FISERV_BLUE_500,
  FISERV_BLUE_500,
  FISERV_BLUE_700,
  FISERV_BLUE_800
];

const CLI_NAME_SUFFIX = "AI CLI";
const TAGLINE = "SDD - Spec Driven Development Toolkit";

export function colorize(text: string, [r, g, b]: RgbColor, ...styles: string[]): string {
  return `${styles.join("")}\x1b[38;2;${r};${g};${b}m${text}${RESET}`;
}

export function isColorEnabled(): boolean {
  return process.stdout.isTTY === true && !process.env.NO_COLOR;
}

/** Renderiza o banner "OneFiserv AI CLI" colorido (arte ASCII + nome + subtitulo). */
export function renderBanner(): string {
  const useColor = isColorEnabled();

  const artLines = BANNER_ART.map((line, index) => {
    const color = BANNER_LINE_COLORS[index % BANNER_LINE_COLORS.length];
    return useColor ? colorize(line, color) : line;
  });

  const suffixLine = useColor ? colorize(CLI_NAME_SUFFIX, FISERV_ORANGE, BOLD) : CLI_NAME_SUFFIX;
  const taglineLine = useColor ? colorize(TAGLINE, FISERV_BLUE_500, DIM, ITALIC) : TAGLINE;

  return [...artLines, suffixLine, taglineLine, ""].join("\n");
}
