// Fiserv Brand & semantic palette (ver .github/instructions/design-system-standards.md)
export type RgbColor = readonly [number, number, number];

export const FISERV_ORANGE: RgbColor = [255, 102, 0]; // Brand Orange #FF6600
export const FISERV_BLUE_500: RgbColor = [46, 139, 201]; // Blue 500 #2E8BC9
export const FISERV_BLUE_700: RgbColor = [37, 111, 161]; // Blue 700 #256FA1
export const FISERV_BLUE_800: RgbColor = [43, 86, 129]; // Blue 800 #2B5681
export const FISERV_GREEN: RgbColor = [61, 204, 123]; // Green 600 #3DCC7B
export const FISERV_RED: RgbColor = [254, 90, 89]; // Red 600 #FE5A59
export const FISERV_YELLOW: RgbColor = [252, 196, 15]; // Yellow 600 #FCC40F

export const RESET = "\x1b[0m";
export const BOLD = "\x1b[1m";
export const DIM = "\x1b[2m";
export const ITALIC = "\x1b[3m";

export function colorize(text: string, [r, g, b]: RgbColor, ...styles: string[]): string {
  return `${styles.join("")}\x1b[38;2;${r};${g};${b}m${text}${RESET}`;
}

export function isColorEnabled(): boolean {
  return process.stdout.isTTY === true && !process.env.NO_COLOR;
}

// Remove caracteres de controle (inclui ESC) de conteudo que pode se originar de
// nomes de arquivo/paths do filesystem (input externo), evitando injecao de sequencias
// ANSI/OSC ao renderizar paineis (spoofing de saida no terminal do operador).
const CONTROL_CHARS = /[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/g;

export function sanitizeForTerminal(text: string): string {
  return text.replace(CONTROL_CHARS, "");
}

export type OutputMode = "rich" | "plain" | "silent";

/**
 * Decide o modo de saida visual para animacoes (spinner/step tracker):
 * 'silent' em modo --json (nunca poluir stdout parseavel), 'plain' fora de TTY
 * interativo/CI/NO_COLOR (append-only, sem redesenho), 'rich' caso contrario.
 */
export function resolveOutputMode(jsonMode: boolean): OutputMode {
  if (jsonMode) {
    return "silent";
  }
  if (process.env.NO_COLOR || process.env.CI || process.stdout.isTTY !== true) {
    return "plain";
  }
  return "rich";
}
