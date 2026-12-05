const fs = require("node:fs/promises");
const path = require("node:path");

async function run() {
  const appRoot = path.resolve(__dirname, "..");
  const targetGithub = path.join(appRoot, ".github");

  await fs.rm(targetGithub, { recursive: true, force: true });
  process.stdout.write(`Cleaned package assets at: ${targetGithub}\n`);
}

run().catch((error) => {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`Failed to clean package assets: ${message}\n`);
  process.exitCode = 1;
});
