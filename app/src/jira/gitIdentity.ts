import { spawnSync } from "node:child_process";
import path from "node:path";

export interface GitIdentity {
  repo: string;
  worktree: string;
  branch: string;
}

function runGit(args: string[], cwd: string): string | null {
  const result = spawnSync("git", args, { cwd, encoding: "utf8" });
  if (result.status !== 0 || !result.stdout) {
    return null;
  }
  return result.stdout.trim();
}

// Fail-open: fora de um repo git, retorna identidade estavel baseada no cwd (sem exigir git).
export function resolveGitIdentity(cwd: string = process.cwd()): GitIdentity {
  const worktree = runGit(["rev-parse", "--show-toplevel"], cwd);

  if (!worktree) {
    return { repo: "no-repo", worktree: path.resolve(cwd), branch: "no-branch" };
  }

  const branch = runGit(["rev-parse", "--abbrev-ref", "HEAD"], cwd) ?? "HEAD";
  const repo = path.basename(worktree);

  return { repo, worktree, branch: branch === "HEAD" ? "detached" : branch };
}
