import { describe, expect, it, vi } from "vitest";
import { resolveBash } from "../src/hooks/resolveBash";

describe("resolveBash", () => {
  it("retorna 'bash' (identidade) e isNative=true fora do Windows, sem consultar fileExists/runCommand", async () => {
    const fileExists = vi.fn();
    const runCommand = vi.fn();

    const result = await resolveBash({ platform: "darwin", fileExists, runCommand });

    expect(result).toEqual({ bashPath: "bash", isNative: true });
    expect(fileExists).not.toHaveBeenCalled();
    expect(runCommand).not.toHaveBeenCalled();
  });

  it("no Windows, usa HOOK_BASH quando definido e o arquivo existe (sem consultar 'where'/registro)", async () => {
    const fileExists = vi.fn(async (p: string) => p === "C:\\custom\\bash.exe");
    const runCommand = vi.fn();

    const result = await resolveBash({
      platform: "win32",
      env: { HOOK_BASH: "C:\\custom\\bash.exe" },
      fileExists,
      runCommand
    });

    expect(result).toEqual({ bashPath: "C:\\custom\\bash.exe", isNative: false });
    expect(runCommand).not.toHaveBeenCalled();
  });

  it("no Windows, resolve via 'where git.exe' subindo ate 3 niveis para localizar bin\\bash.exe", async () => {
    const gitExePath = "C:\\Program Files\\Git\\cmd\\git.exe";
    const expectedBash = "C:\\Program Files\\Git\\bin\\bash.exe";

    const fileExists = vi.fn(async (p: string) => p === expectedBash);
    const runCommand = vi.fn(async (command: string, args: string[]) => {
      if (command === "where" && args[0] === "git.exe") {
        return { stdout: `${gitExePath}\r\n` };
      }
      throw new Error("comando nao mockado: " + command);
    });

    const result = await resolveBash({ platform: "win32", env: {}, fileExists, runCommand });

    expect(result.bashPath).toBe(expectedBash);
    expect(result.isNative).toBe(false);
  });

  it("no Windows, exclui candidatos dentro de System32 (bash do WSL) e segue para o proximo candidato", async () => {
    const wslBash = "C:\\Windows\\System32\\bash.exe";
    const realBash = "C:\\Program Files\\Git\\bin\\bash.exe";

    const fileExists = vi.fn(async (p: string) => p === wslBash || p === realBash);
    const runCommand = vi.fn(async () => {
      throw new Error("git.exe nao encontrado");
    });

    const result = await resolveBash({
      platform: "win32",
      env: { HOOK_BASH: wslBash, ProgramFiles: "C:\\Program Files" },
      fileExists,
      runCommand
    });

    expect(result.bashPath).toBe(realBash);
    expect(result.bashPath).not.toContain("System32");
  });

  it("no Windows, retorna bashPath=null quando nenhum candidato existe", async () => {
    const fileExists = vi.fn(async () => false);
    const runCommand = vi.fn(async () => {
      throw new Error("nao encontrado");
    });

    const result = await resolveBash({ platform: "win32", env: {}, fileExists, runCommand });

    expect(result).toEqual({ bashPath: null, isNative: false });
  });

  it("no Windows, tenta o caminho via registro do GitForWindows quando 'where git.exe' falha", async () => {
    const registryBash = "D:\\Git\\bin\\bash.exe";
    const fileExists = vi.fn(async (p: string) => p === registryBash);
    const runCommand = vi.fn(async (command: string, args: string[]) => {
      if (command === "where") {
        throw new Error("git.exe nao encontrado no PATH");
      }
      if (command === "reg" && args[1] === "HKLM\\SOFTWARE\\GitForWindows") {
        return { stdout: "    InstallPath    REG_SZ    D:\\Git\r\n" };
      }
      throw new Error("comando nao mockado: " + command);
    });

    const result = await resolveBash({ platform: "win32", env: {}, fileExists, runCommand });

    expect(result.bashPath).toBe(registryBash);
  });

  it("no Windows, usa %LOCALAPPDATA%\\Programs\\Git\\bin\\bash.exe como ultimo recurso", async () => {
    const fallbackBash = "C:\\Users\\dev\\AppData\\Local\\Programs\\Git\\bin\\bash.exe";
    const fileExists = vi.fn(async (p: string) => p === fallbackBash);
    const runCommand = vi.fn(async () => {
      throw new Error("nao encontrado");
    });

    const result = await resolveBash({
      platform: "win32",
      env: { LOCALAPPDATA: "C:\\Users\\dev\\AppData\\Local" },
      fileExists,
      runCommand
    });

    expect(result.bashPath).toBe(fallbackBash);
  });
});
