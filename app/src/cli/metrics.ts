import { spawn, spawnSync } from "node:child_process";
import path from "node:path";
import { resolveBash } from "../hooks/resolveBash";

export async function runMetrics(source: string, args: string[]): Promise<number> {
  const { bashPath } = await resolveBash();
  if (!bashPath) throw new Error("Instale o Bash ou o Git for Windows para coletar métricas.");
  const worker = path.join(source, "hooks", "usage-telemetry", "metrics.py");
  const candidates = process.platform === "win32"
    ? [["py", "-3"], ["python3"], ["python"]]
    : [["python3"], ["python"]];
  const interpreter = candidates.find(([cmd, ...flags]) =>
    spawnSync(cmd, [...flags, "-I", "-c", "import sqlite3, sys; sys.exit(sys.version_info < (3, 9))"],
      { stdio: "ignore", timeout: 5000 }).status === 0);
  if (!interpreter) throw new Error("Instale Python 3.9+ com sqlite3.");
  const [cmd, ...flags] = interpreter;
  return new Promise((resolve, reject) => {
    const child = spawn(cmd, [...flags, "-I", worker, ...(args.length ? args : ["--help"])], {
      stdio: "inherit", env: { ...process.env, ONEFLOW_BASH: bashPath }
    });
    const stop = () => child.kill("SIGTERM");
    process.once("SIGTERM", stop);
    child.once("error", reject);
    child.once("close", code => {
      process.off("SIGTERM", stop);
      resolve(code ?? 1);
    });
  });
}
