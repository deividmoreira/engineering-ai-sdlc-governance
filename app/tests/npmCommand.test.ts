import { afterEach, describe, expect, it, vi } from "vitest";
import { resolveNpmInvocation } from "../src/update/npmCommand";

describe("resolveNpmInvocation", () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it("invokes 'npm' directly (no shell) on darwin", () => {
    const invocation = resolveNpmInvocation(["view", "pkg", "version"], {
      platform: "darwin",
      execPath: "/usr/local/bin/node",
      exists: () => false
    });

    expect(invocation).toEqual({ file: "npm", args: ["view", "pkg", "version"], shell: false });
  });

  it("invokes 'npm' directly (no shell) on linux", () => {
    const invocation = resolveNpmInvocation(["view", "pkg", "version"], {
      platform: "linux",
      execPath: "/usr/bin/node",
      exists: () => false
    });

    expect(invocation).toEqual({ file: "npm", args: ["view", "pkg", "version"], shell: false });
  });

  it("on win32, invokes node + npm-cli.js directly (no shell) when it is found next to node.exe", () => {
    const exists = vi.fn().mockReturnValue(true);

    const invocation = resolveNpmInvocation(["install", "-g", "pkg@1.0.0"], {
      platform: "win32",
      execPath: "C:\\Program Files\\nodejs\\node.exe",
      exists
    });

    expect(invocation).toEqual({
      file: "C:\\Program Files\\nodejs\\node.exe",
      args: ["C:\\Program Files\\nodejs\\node_modules\\npm\\bin\\npm-cli.js", "install", "-g", "pkg@1.0.0"],
      shell: false
    });
    expect(exists).toHaveBeenCalledWith("C:\\Program Files\\nodejs\\node_modules\\npm\\bin\\npm-cli.js");
  });

  it("on win32, falls back to npm.cmd + shell when npm-cli.js is not found and all args are safe", () => {
    const invocation = resolveNpmInvocation(["view", "pkg", "version", "--registry=https://registry.example.com/"], {
      platform: "win32",
      execPath: "C:\\nvm4w\\nodejs\\node.exe",
      exists: () => false
    });

    expect(invocation).toEqual({
      file: "npm.cmd",
      args: ["view", "pkg", "version", "--registry=https://registry.example.com/"],
      shell: true
    });
  });

  it("on win32 fallback, rejects with UNSAFE_ARGS when an argument contains a shell metacharacter", () => {
    const dangerousArgs = [
      "--registry=https://x/ & calc.exe",
      '--registry="quoted"',
      "--registry=a%PATH%b",
      "--registry=a|b",
      "--registry=a<b>c",
      "--registry=a(b)"
    ];

    for (const args of dangerousArgs.map((arg) => ["view", "pkg", "version", arg])) {
      const invocation = resolveNpmInvocation(args, {
        platform: "win32",
        execPath: "C:\\nodejs\\node.exe",
        exists: () => false
      });

      expect(invocation).toEqual({ error: "UNSAFE_ARGS" });
    }
  });

  it("uses process.platform/execPath/existsSync by default when no options are provided", () => {
    const invocation = resolveNpmInvocation(["--version"]);

    // Em CI/dev (macOS/Linux) isso resolve para a invocacao direta; o teste apenas garante
    // que a funcao nao lanca e retorna uma forma valida sem exigir mocks.
    expect("error" in invocation || "file" in invocation).toBe(true);
  });
});
