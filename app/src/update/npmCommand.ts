import { existsSync } from "node:fs";
import path from "node:path";

export type NpmInvocation =
  | { file: string; args: string[]; shell: boolean }
  | { error: "UNSAFE_ARGS" };

export interface ResolveNpmInvocationOptions {
  platform?: NodeJS.Platform;
  execPath?: string;
  /** Injetavel para testes — por padrao, fs existsSync. */
  exists?: (filePath: string) => boolean;
}

// Allowlist estrita para o fallback com shell (so usada no Windows quando o npm-cli.js
// nao e localizado): bloqueia qualquer caractere com significado especial para cmd.exe
// (&, |, ^, <, >, ", %, parenteses, espaco), mitigando injecao de comando.
const SAFE_ARG_PATTERN = /^[A-Za-z0-9:/._~@=+-]+$/;

// Centraliza "como invocar o npm" por plataforma.
//
// No Windows, "npm" nao e um executavel — e um script "npm.cmd" (ou "npm.ps1"), que o
// Node nao consegue rodar com shell:false (ENOENT). Chamar com shell:true e argumentos em
// array tambem e inseguro/instavel: a partir do Node >= 20.12.2 (correcao da CVE-2024-27980),
// child_process com shell:true no Windows escapa path.sep de forma a quebrar a resolucao de
// "npm.cmd" em alguns ambientes.
//
// Estrategia primaria (qualquer plataforma, inclusive Windows): invocar o mesmo executavel
// Node que ja esta rodando (process.execPath) diretamente contra o npm-cli.js do pacote npm
// vendorizado junto ao Node — sem shell, sem risco de injecao. Cobre o instalador oficial do
// Node, nvm-windows, Volta e fnm (todos colocam node_modules/npm ao lado do node.exe).
//
// So cai para "npm.cmd" + shell:true quando o npm-cli.js nao e encontrado (instalacao
// atipica) — e somente apos validar que nenhum argumento contem caractere perigoso para o
// shell do Windows (ver SAFE_ARG_PATTERN). Argumento reprovado nunca chega a ser executado.
export function resolveNpmInvocation(args: string[], options: ResolveNpmInvocationOptions = {}): NpmInvocation {
  const platform = options.platform ?? process.platform;
  const execPath = options.execPath ?? process.execPath;
  const exists = options.exists ?? existsSync;

  if (platform !== "win32") {
    return { file: "npm", args, shell: false };
  }

  // path.win32 (nao o "node:path" generico) garante construcao correta do caminho com
  // separador "\" mesmo quando este codigo roda em testes/CI no macOS/Linux — o modulo
  // "node:path" generico usa a semantica do SO hospedeiro, nao da plataforma simulada.
  const npmCliPath = path.win32.join(
    path.win32.dirname(execPath),
    "node_modules",
    "npm",
    "bin",
    "npm-cli.js"
  );
  if (exists(npmCliPath)) {
    return { file: execPath, args: [npmCliPath, ...args], shell: false };
  }

  const hasUnsafeArg = args.some((arg) => !SAFE_ARG_PATTERN.test(arg));
  if (hasUnsafeArg) {
    return { error: "UNSAFE_ARGS" };
  }

  return { file: "npm.cmd", args, shell: true };
}
