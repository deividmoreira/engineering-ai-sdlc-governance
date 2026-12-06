#!/usr/bin/env node

const { spawnSync } = require("node:child_process");
const { createHash } = require("node:crypto");
const { createReadStream, realpathSync, statSync } = require("node:fs");
const path = require("node:path");

function git(root, ...args) {
  const result = spawnSync("git", args, { cwd: root, encoding: "utf8", windowsHide: true });
  return result.status === 0 ? result.stdout : null;
}

function hash(value) {
  return createHash("sha256").update(value).digest("hex");
}

function canonicalRemote(value) {
  if (!value) return null;
  if (value.includes("://")) {
    const url = new URL(value);
    if (!["https:", "http:", "ssh:", "git:"].includes(url.protocol) || !url.hostname) return null;
    const port = url.port === "22" && url.protocol === "ssh:" ? "" : url.port;
    return `${url.hostname.toLowerCase()}${port ? `:${port}` : ""}/${url.pathname.replace(/^\/+|\/+$/g, "").replace(/\.git$/, "")}`;
  }
  if (/^[a-z]:[\\/]/i.test(value)) return null;
  const scp = /^(?:[^@/\\:]+@)?(\[[^\]]+\]|[^:/\\\s]+):([^?#]+)$/.exec(value);
  return scp ? `${scp[1].toLowerCase()}/${scp[2].replace(/^\/+|\/+$/g, "").replace(/\.git$/, "")}` : null;
}

async function hashFile(root, file) {
  const pieces = file.split("/");
  if (file.includes("\\") || file.includes(":") || pieces.some((piece) => !piece || piece === "." || piece === ".." || piece.toLowerCase() === ".git") || path.isAbsolute(file)) {
    throw new Error("Use somente arquivos relativos à raiz Git, com separador '/'.");
  }
  const full = path.join(root, file);
  if (realpathSync(full) !== full || !statSync(full).isFile()) {
    throw new Error("Cada insumo deve ser um arquivo regular no worktree, sem links simbólicos.");
  }
  const digest = createHash("sha256");
  for await (const chunk of createReadStream(full)) digest.update(chunk);
  return digest.digest("hex");
}

async function main([rootArg, ...inputPaths]) {
  if (!rootArg) throw new Error("Uso: node checkpoint-evidence.cjs <raiz-do-repositorio> [arquivo-relativo ...]");
  const root = realpathSync(rootArg);
  const gitRoot = git(root, "rev-parse", "--show-toplevel")?.trim();
  const headRef = git(root, "symbolic-ref", "--quiet", "HEAD")?.trim();
  const head = git(root, "rev-parse", "--verify", "HEAD")?.trim();
  if (!gitRoot || realpathSync(gitRoot) !== root || !headRef?.startsWith("refs/heads/") || !head) {
    throw new Error("A raiz deve ser um worktree Git com branch e HEAD resolvidos.");
  }
  const branch = headRef.slice("refs/heads/".length);

  const remote = canonicalRemote(git(root, "remote", "get-url", "origin")?.trim());
  const commonDir = git(root, "rev-parse", "--path-format=absolute", "--git-common-dir")?.trim();
  if (!remote && !commonDir) throw new Error("Identidade do repositório indisponível.");
  const repositoryId = hash(remote ? `origin:${remote}` : `local:${realpathSync(commonDir)}`);
  const gitDir = git(root, "rev-parse", "--absolute-git-dir")?.trim();
  if (!gitDir) throw new Error("Identidade do worktree indisponível.");
  const gitDirStats = statSync(gitDir, { bigint: true });
  const worktreeId = hash(JSON.stringify([root, gitDir, String(gitDirStats.dev), String(gitDirStats.ino)]));

  const files = [...new Set(inputPaths)].sort();
  const contents = [];
  for (const file of files) contents.push([file, await hashFile(root, file)]);
  const index = files.length ? git(root, "--literal-pathspecs", "ls-files", "--stage", "-z", "--", ...files) : null;
  if (files.length && index === null) throw new Error("Não foi possível ler o estado do índice Git.");
  if (index?.split("\0").some((entry) => /^\d+ [0-9a-f]+ [123]\t/.test(entry))) {
    throw new Error("O índice Git contém insumos em conflito.");
  }
  if (headRef !== git(root, "symbolic-ref", "--quiet", "HEAD")?.trim() || head !== git(root, "rev-parse", "--verify", "HEAD")?.trim()) {
    throw new Error("A branch ou o HEAD mudou durante a coleta.");
  }

  process.stdout.write(`${JSON.stringify({ repositoryId, worktreeId, branch, head, inputsHash: files.length ? hash(JSON.stringify({ contents, index })) : null })}\n`);
}

main(process.argv.slice(2)).catch((error) => {
  process.stderr.write(`${error.code ? "Não foi possível ler a raiz ou um insumo." : error.message}\n`);
  process.exitCode = 1;
});
