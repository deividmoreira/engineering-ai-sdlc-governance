import { spawnSync } from "node:child_process";
import { resolveNpmInvocation } from "./npmCommand";

function parseNpmViewOutput(stdout: string): string | null {
  const trimmed = stdout.trim();
  if (!trimmed) {
    return null;
  }

  try {
    const parsed: unknown = JSON.parse(trimmed);
    if (typeof parsed === "string" && parsed.trim().length > 0) {
      return parsed.trim();
    }
  } catch {
    // npm pode retornar texto simples (nao-JSON) em alguns proxies/registries.
  }

  const firstLine = trimmed.split(/\r?\n/)[0]?.trim();
  return firstLine && firstLine.length > 0 ? firstLine : null;
}

// Fallback quando a consulta HTTP direta falha (ex: registry privado exige autenticacao).
// Delega ao 'npm view', que usa o .npmrc/token ja configurado pelo usuario — nunca lemos
// nem manipulamos credenciais diretamente. Fail-open: qualquer erro retorna null.
export function fetchLatestVersionViaNpmView(
  packageName: string,
  registryUrl: string,
  timeoutMs: number
): string | null {
  const args = ["view", packageName, "version", "--json", `--registry=${registryUrl}`];

  const invocation = resolveNpmInvocation(args);
  if ("error" in invocation) {
    return null;
  }

  let result;
  try {
    result = spawnSync(invocation.file, invocation.args, {
      encoding: "utf-8",
      timeout: timeoutMs,
      shell: invocation.shell
    });
  } catch {
    return null;
  }

  if (!result || result.error || result.status !== 0 || !result.stdout) {
    return null;
  }

  return parseNpmViewOutput(result.stdout);
}
