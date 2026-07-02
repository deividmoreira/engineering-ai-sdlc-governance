const fs = require("node:fs/promises");
const path = require("node:path");

async function removeIfExists(targetPath) {
  await fs.rm(targetPath, { recursive: true, force: true });
}

async function copyDir(source, target) {
  await fs.mkdir(path.dirname(target), { recursive: true });
  await fs.cp(source, target, { recursive: true });
}

async function run() {
  const appRoot = path.resolve(__dirname, "..");
  const repoRoot = path.resolve(appRoot, "..");
  const sourceGithub = path.join(repoRoot, ".github");
  const targetGithub = path.join(appRoot, ".github");

  await removeIfExists(targetGithub);
  await copyDir(sourceGithub, targetGithub);

  process.stdout.write(`Prepared package assets at: ${targetGithub}\n`);
}

run().catch((error) => {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`Failed to prepare package assets: ${message}\n`);
  process.exitCode = 1;
});
