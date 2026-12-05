import {
  BOLD,
  FISERV_BLUE_800,
  FISERV_ORANGE,
  colorize,
  isColorEnabled,
  type RgbColor
} from "./ansiColors";

const BANNER_ART = [
  " ██████╗ ███╗   ██╗███████╗███████╗██╗███████╗███████╗██████╗ ██╗   ██╗",
  "██╔═══██╗████╗  ██║██╔════╝██╔════╝██║██╔════╝██╔════╝██╔══██╗██║   ██║",
  "██║   ██║██╔██╗ ██║█████╗  █████╗  ██║███████╗█████╗  ██████╔╝██║   ██║",
  "██║   ██║██║╚██╗██║██╔══╝  ██╔══╝  ██║╚════██║██╔══╝  ██╔══██╗╚██╗ ██╔╝",
  "╚██████╔╝██║ ╚████║███████╗██║     ██║███████║███████╗██║  ██║ ╚████╔╝",
  " ╚═════╝ ╚═╝  ╚═══╝╚══════╝╚═╝     ╚═╝╚══════╝╚══════╝╚═╝  ╚═╝  ╚═══╝ "
];

// Predominio laranja (marca), com um unico toque de azul (FIDS) na ultima linha
const BANNER_LINE_COLORS: readonly RgbColor[] = [
  FISERV_ORANGE,
  FISERV_ORANGE,
  FISERV_ORANGE,
  FISERV_ORANGE,
  FISERV_ORANGE,
  FISERV_BLUE_800
];

const BANNER_NAME = "1Flow CLI - SDD Spec Driven Development Toolkit";

/** Renderiza o banner "OneFiserv AI CLI" colorido (arte ASCII + nome + subtitulo). */
export function renderBanner(version: string): string {
  const useColor = isColorEnabled();

  const artLines = BANNER_ART.map((line, index) => {
    const color = BANNER_LINE_COLORS[index % BANNER_LINE_COLORS.length];
    return useColor ? colorize(line, color) : line;
  });

  const nameAndTagline = `${BANNER_NAME} v${version}`;
  const nameAndTaglineLine = useColor ? colorize(nameAndTagline, FISERV_ORANGE, BOLD) : nameAndTagline;

  return [...artLines, nameAndTaglineLine, ""].join("\n");
}

