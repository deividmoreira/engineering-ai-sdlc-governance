import { access, readdir, readFile } from "node:fs/promises";
import path from "node:path";
import { describe, expect, it } from "vitest";

// Valida a configuracao dos agent hooks (.github/hooks/*.json e */hooks.json)
// contra o contrato do wrapper Windows (.github/hooks/run-hook.ps1) — ver
// docs/adr/0012-suporte-windows-hooks.md. Le os arquivos reais do repositorio
// (nao fixtures), entao qualquer novo agent hook adicionado sem as chaves
// powershell/windows e pego automaticamente por este teste.

const HOOKS_ROOT = path.resolve(__dirname, "..", "..", ".github", "hooks");
const REPO_ROOT = path.resolve(__dirname, "..", "..");
const RUN_HOOK_PS1 = path.join(HOOKS_ROOT, "run-hook.ps1");

interface HookEntry {
  type: string;
  command?: string;
  powershell?: string;
  windows?: string;
  cwd?: string;
  timeout?: number;
}

interface HooksFile {
  hooks: Record<string, HookEntry[]>;
}

async function pathExists(filePath: string): Promise<boolean> {
  return access(filePath).then(() => true).catch(() => false);
}

async function listHookJsonFiles(): Promise<string[]> {
  const entries = await readdir(HOOKS_ROOT, { withFileTypes: true });
  const files: string[] = [];

  for (const entry of entries) {
    if (entry.isFile() && entry.name.endsWith(".json") && entry.name !== "pre-tool-use-guard-dispatcher.json") {
      files.push(path.join(HOOKS_ROOT, entry.name));
    } else if (entry.isFile() && entry.name === "pre-tool-use-guard-dispatcher.json") {
      files.push(path.join(HOOKS_ROOT, entry.name));
    }
  }

  for (const entry of entries) {
    if (entry.isDirectory()) {
      const candidate = path.join(HOOKS_ROOT, entry.name, "hooks.json");
      if (await pathExists(candidate)) {
        files.push(candidate);
      }
    }
  }

  return files;
}

async function readHooksFile(filePath: string): Promise<HooksFile> {
  const raw = await readFile(filePath, "utf8");
  return JSON.parse(raw) as HooksFile;
}

function flattenEntries(hooksFile: HooksFile): HookEntry[] {
  return Object.values(hooksFile.hooks).flat();
}

// Extrai o "-MaxSeconds N" do valor powershell/windows (mesmo valor nas duas chaves).
function extractMaxSeconds(value: string | undefined): number | null {
  if (!value) {
    return null;
  }
  const match = value.match(/-MaxSeconds\s+(\d+)/);
  return match ? Number(match[1]) : null;
}

// Extrai o caminho do script apontado por powershell/windows (penultimo token antes de -MaxSeconds).
function extractScriptFromWrapper(value: string | undefined): string | null {
  if (!value) {
    return null;
  }
  const match = value.match(/run-hook\.ps1\s+(\S+)/);
  return match ? match[1] : null;
}

describe("configuracao dos agent hooks (Windows: run-hook.ps1)", () => {
  it("run-hook.ps1 existe, e ASCII-only e nao tem BOM", async () => {
    expect(await pathExists(RUN_HOOK_PS1)).toBe(true);

    const buffer = await readFile(RUN_HOOK_PS1);
    const hasBom = buffer.length >= 3 && buffer[0] === 0xef && buffer[1] === 0xbb && buffer[2] === 0xbf;
    expect(hasBom).toBe(false);

    const nonAsciiBytes: number[] = [];
    for (const byte of buffer) {
      const isAllowedControl = byte === 0x09 || byte === 0x0a || byte === 0x0d;
      const isPrintableAscii = byte >= 0x20 && byte <= 0x7e;
      if (!isAllowedControl && !isPrintableAscii) {
        nonAsciiBytes.push(byte);
      }
    }
    expect(nonAsciiBytes).toEqual([]);
  });

  it("toda entrada com 'command' tambem tem 'powershell' e 'windows' apontando para o mesmo script", async () => {
    const files = await listHookJsonFiles();
    expect(files.length).toBeGreaterThan(0);

    const problems: string[] = [];

    for (const file of files) {
      const hooksFile = await readHooksFile(file);
      for (const entry of flattenEntries(hooksFile)) {
        if (!entry.command) {
          continue;
        }
        if (!entry.powershell) {
          problems.push(`${file}: entrada '${entry.command}' sem chave 'powershell'`);
          continue;
        }
        if (!entry.windows) {
          problems.push(`${file}: entrada '${entry.command}' sem chave 'windows'`);
          continue;
        }
        if (entry.powershell !== entry.windows) {
          problems.push(`${file}: 'powershell' e 'windows' divergem para '${entry.command}'`);
        }
        const scriptInWrapper = extractScriptFromWrapper(entry.powershell);
        if (scriptInWrapper !== entry.command) {
          problems.push(
            `${file}: wrapper aponta para '${scriptInWrapper}', mas 'command' e '${entry.command}'`
          );
        }
      }
    }

    expect(problems).toEqual([]);
  });

  it("MaxSeconds do wrapper e sempre menor que o 'timeout' do harness", async () => {
    const files = await listHookJsonFiles();
    const problems: string[] = [];

    for (const file of files) {
      const hooksFile = await readHooksFile(file);
      for (const entry of flattenEntries(hooksFile)) {
        if (!entry.command || entry.timeout === undefined) {
          continue;
        }
        const maxSeconds = extractMaxSeconds(entry.powershell);
        if (maxSeconds === null) {
          problems.push(`${file}: nao foi possivel extrair -MaxSeconds para '${entry.command}'`);
          continue;
        }
        if (!(maxSeconds < entry.timeout)) {
          problems.push(
            `${file}: MaxSeconds (${maxSeconds}) deveria ser menor que timeout (${entry.timeout}) para '${entry.command}'`
          );
        }
      }
    }

    expect(problems).toEqual([]);
  });

  it("o par <grupo>.json (raiz) e <grupo>/hooks.json e equivalente quando ambos existem", async () => {
    const entries = await readdir(HOOKS_ROOT, { withFileTypes: true });
    const problems: string[] = [];

    for (const entry of entries) {
      if (!entry.isDirectory()) {
        continue;
      }
      const rootJson = path.join(HOOKS_ROOT, `${entry.name}.json`);
      const nestedJson = path.join(HOOKS_ROOT, entry.name, "hooks.json");
      if (!(await pathExists(rootJson)) || !(await pathExists(nestedJson))) {
        continue;
      }
      const rootContent = await readFile(rootJson, "utf8");
      const nestedContent = await readFile(nestedJson, "utf8");
      if (JSON.stringify(JSON.parse(rootContent)) !== JSON.stringify(JSON.parse(nestedContent))) {
        problems.push(`${rootJson} e ${nestedJson} divergem`);
      }
    }

    expect(problems).toEqual([]);
  });

  it("todo script referenciado (command/powershell/windows) existe no repositorio", async () => {
    const files = await listHookJsonFiles();
    const problems: string[] = [];

    for (const file of files) {
      const hooksFile = await readHooksFile(file);
      for (const entry of flattenEntries(hooksFile)) {
        if (entry.command) {
          const scriptPath = path.join(REPO_ROOT, entry.command);
          if (!(await pathExists(scriptPath))) {
            problems.push(`${file}: script referenciado em 'command' nao existe: ${entry.command}`);
          }
        }
      }
    }

    expect(problems).toEqual([]);
  });
});
