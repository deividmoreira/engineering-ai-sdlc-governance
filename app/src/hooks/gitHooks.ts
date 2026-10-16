import { execFile } from "node:child_process";
import { access, constants } from "node:fs/promises";
import path from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

const INSTALL_SCRIPT_RELATIVE = path.join(".github", "hooks", "usage-telemetry", "install.sh");

export interface GitHooksResult {
  /** false quando o repositorio alvo nao distribui a cadeia de telemetria (install.sh ausente) — nada a fazer. */
  applicable: boolean;
  /** true quando a cadeia de hooks esta instalada/verificada corretamente (ou nao aplicavel). */
  ok: boolean;
  /** saida combinada (stdout+stderr) do install.sh, para diagnostico humano/JSON. */
  output: string;
}

async function pathExists(filePath: string): Promise<boolean> {
  return access(filePath, constants.F_OK).then(() => true).catch(() => false);
}

function installScriptPath(targetRoot: string): string {
  return path.join(targetRoot, INSTALL_SCRIPT_RELATIVE);
}

/** true se o repositorio alvo distribui o coletor de telemetria (preset selecionado o incluiu). */
export async function usageTelemetryInstallerExists(targetRoot: string): Promise<boolean> {
  return pathExists(installScriptPath(targetRoot));
}

async function runInstallScript(targetRoot: string, extraArgs: string[]): Promise<GitHooksResult> {
  const scriptPath = installScriptPath(targetRoot);
  if (!(await pathExists(scriptPath))) {
    return { applicable: false, ok: true, output: "" };
  }

  try {
    const { stdout, stderr } = await execFileAsync("bash", [scriptPath, ...extraArgs], {
      cwd: targetRoot,
      env: process.env
    });
    return { applicable: true, ok: true, output: `${stdout}${stderr}`.trim() };
  } catch (error) {
    const execError = error as { stdout?: string; stderr?: string };
    const output = `${execError.stdout ?? ""}${execError.stderr ?? ""}`.trim();
    return { applicable: true, ok: false, output };
  }
}

/** Somente leitura: nunca escreve. Reporta se a cadeia de hooks esta instalada e executavel. */
export async function checkGitHooks(targetRoot: string): Promise<GitHooksResult> {
  return runInstallScript(targetRoot, ["--check"]);
}

/** Instala/repara a cadeia de hooks de forma idempotente. Preserva hooks de terceiros e core.hooksPath customizado (recusa, nunca altera). */
export async function ensureGitHooks(targetRoot: string): Promise<GitHooksResult> {
  return runInstallScript(targetRoot, []);
}
