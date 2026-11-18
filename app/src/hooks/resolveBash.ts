import { execFile } from "node:child_process";
import { access, constants } from "node:fs/promises";
import nodePath from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

// Todas as manipulacoes de caminho neste modulo sao de caminhos Windows
// (com barra invertida), independente do SO onde o processo roda (produção
// no Windows, mas tambem testes rodando em macOS/Linux) — por isso usa-se
// sempre path.win32, nunca o `path` dependente do SO host.
const path = nodePath.win32;

// Resolve o bash a ser usado para executar os scripts .sh do framework (ver
// docs/adr/0012-suporte-windows-hooks.md). Em macOS/Linux, bash sempre esta
// disponivel no PATH. No Windows, o CLI nunca deve usar o bash resolvido
// implicitamente pelo PATH — ele costuma ser o bash do WSL (em
// %SystemRoot%\System32), que enxerga um filesystem diferente do repositorio
// local. Esta funcao porta a logica de Find-GitBash de
// .github/hooks/run-hook.ps1 para o CLI (usada por app/src/hooks/gitHooks.ts
// ao invocar install.sh em um repositorio alvo no Windows).

export interface ResolveBashResult {
  /** Caminho/comando do bash a ser usado, ou null se nenhum candidato valido foi encontrado (apenas no Windows). */
  bashPath: string | null;
  /** true quando a plataforma nao e Windows (bash nativo do sistema, sempre valido). */
  isNative: boolean;
}

export interface ResolveBashDeps {
  /** Plataforma a considerar (default: process.platform). Injetavel para testes. */
  platform?: NodeJS.Platform;
  /** Variaveis de ambiente a considerar (default: process.env). Injetavel para testes. */
  env?: NodeJS.ProcessEnv;
  /** Verifica se um arquivo existe (default: fs/promises.access). Injetavel para testes. */
  fileExists?: (filePath: string) => Promise<boolean>;
  /** Executa um comando e retorna seu stdout (default: child_process.execFile). Injetavel para testes. */
  runCommand?: (command: string, args: string[]) => Promise<{ stdout: string }>;
}

async function defaultFileExists(filePath: string): Promise<boolean> {
  return access(filePath, constants.F_OK).then(() => true).catch(() => false);
}

async function defaultRunCommand(command: string, args: string[]): Promise<{ stdout: string }> {
  return execFileAsync(command, args, { windowsHide: true });
}

/** true se o caminho estiver dentro de System32 — indica o bash do WSL, que nunca deve ser usado. */
function isSystem32Path(candidate: string): boolean {
  return /[\\/]system32[\\/]/i.test(candidate);
}

async function candidatesFromGitExecutable(runCommand: ResolveBashDeps["runCommand"] & object): Promise<string[]> {
  try {
    const { stdout } = await runCommand("where", ["git.exe"]);
    const gitPath = stdout
      .split(/\r?\n/)
      .map((line) => line.trim())
      .find((line) => line.length > 0);
    if (!gitPath) {
      return [];
    }

    // <root>\cmd\git.exe, <root>\bin\git.exe ou <root>\mingw64\bin\git.exe —
    // sobe ate 3 niveis procurando "bin\bash.exe" em cada um (mesma
    // estrategia de .github/hooks/run-hook.ps1).
    const candidates: string[] = [];
    let dir = path.dirname(gitPath);
    for (let depth = 0; depth < 3; depth += 1) {
      candidates.push(path.join(dir, "bin", "bash.exe"));
      const parent = path.dirname(dir);
      if (parent === dir) {
        break;
      }
      dir = parent;
    }
    return candidates;
  } catch {
    return [];
  }
}

async function candidatesFromRegistry(runCommand: ResolveBashDeps["runCommand"] & object): Promise<string[]> {
  const hives = ["HKLM\\SOFTWARE\\GitForWindows", "HKCU\\SOFTWARE\\GitForWindows"];
  const candidates: string[] = [];

  for (const hive of hives) {
    try {
      const { stdout } = await runCommand("reg", ["query", hive, "/v", "InstallPath"]);
      const match = stdout.match(/InstallPath\s+REG_SZ\s+(.+)/i);
      if (match) {
        candidates.push(path.join(match[1].trim(), "bin", "bash.exe"));
      }
    } catch {
      // Hive ausente (Git for Windows nao instalado, ou instalado sem registrar chave) — segue.
    }
  }

  return candidates;
}

async function firstValidCandidate(
  candidates: string[],
  fileExists: (filePath: string) => Promise<boolean>
): Promise<string | null> {
  for (const candidate of candidates) {
    if (!candidate || isSystem32Path(candidate)) {
      continue;
    }
    if (await fileExists(candidate)) {
      return candidate;
    }
  }
  return null;
}

export async function resolveBash(deps: ResolveBashDeps = {}): Promise<ResolveBashResult> {
  const platform = deps.platform ?? process.platform;
  const env = deps.env ?? process.env;
  const fileExists = deps.fileExists ?? defaultFileExists;
  const runCommand = deps.runCommand ?? defaultRunCommand;

  if (platform !== "win32") {
    return { bashPath: "bash", isNative: true };
  }

  // Avaliação incremental (não busca tudo de uma vez): evita custos
  // desnecessários (processos "where"/"reg") assim que um candidato anterior
  // já resolve com sucesso.
  if (env.HOOK_BASH) {
    const fromOverride = await firstValidCandidate([env.HOOK_BASH], fileExists);
    if (fromOverride) {
      return { bashPath: fromOverride, isNative: false };
    }
  }

  const fromGit = await firstValidCandidate(await candidatesFromGitExecutable(runCommand), fileExists);
  if (fromGit) {
    return { bashPath: fromGit, isNative: false };
  }

  const fromRegistry = await firstValidCandidate(await candidatesFromRegistry(runCommand), fileExists);
  if (fromRegistry) {
    return { bashPath: fromRegistry, isNative: false };
  }

  const fallbackCandidates: string[] = [];
  if (env.ProgramFiles) {
    fallbackCandidates.push(path.join(env.ProgramFiles, "Git", "bin", "bash.exe"));
  }
  if (env.LOCALAPPDATA) {
    fallbackCandidates.push(path.join(env.LOCALAPPDATA, "Programs", "Git", "bin", "bash.exe"));
  }
  const fromFallback = await firstValidCandidate(fallbackCandidates, fileExists);
  if (fromFallback) {
    return { bashPath: fromFallback, isNative: false };
  }

  return { bashPath: null, isNative: false };
}
