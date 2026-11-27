import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { ensureGitattributesBlock, GITATTRIBUTES_RELATIVE_PATH } from "../src/gitattributes/managedBlock";

const tempRoots: string[] = [];

async function createTempRoot(): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), "gitattributes-block-"));
  tempRoots.push(directory);
  return directory;
}

afterEach(async () => {
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("ensureGitattributesBlock", () => {
  it("cria o arquivo e o bloco quando .gitattributes nao existe", async () => {
    const targetRoot = await createTempRoot();

    const result = await ensureGitattributesBlock(targetRoot);

    expect(result.status).toBe("created");
    const content = await readFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), "utf8");
    expect(content).toContain("# >>> 1flow-sdlc");
    expect(content).toContain(".github/hooks/** text=auto eol=lf");
    expect(content).toContain("docs/reports/dod/*.json text eol=lf");
  });

  it("anexa o bloco preservando o conteudo existente do usuario", async () => {
    const targetRoot = await createTempRoot();
    const userContent = "*.png binary\n*.pdf binary\n";
    await writeFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), userContent, "utf8");

    const result = await ensureGitattributesBlock(targetRoot);

    expect(result.status).toBe("created");
    const content = await readFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), "utf8");
    expect(content).toContain(userContent.trim());
    expect(content).toContain("# >>> 1flow-sdlc");
    expect(content.indexOf("*.pdf binary")).toBeLessThan(content.indexOf("# >>> 1flow-sdlc"));
  });

  it("e idempotente: segunda execucao retorna 'unchanged' sem reescrever", async () => {
    const targetRoot = await createTempRoot();
    await ensureGitattributesBlock(targetRoot);
    const firstContent = await readFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), "utf8");

    const second = await ensureGitattributesBlock(targetRoot);

    expect(second.status).toBe("unchanged");
    const secondContent = await readFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), "utf8");
    expect(secondContent).toBe(firstContent);
  });

  it("repara um bloco desatualizado (marcadores presentes, conteudo antigo) sem tocar o resto do arquivo", async () => {
    const targetRoot = await createTempRoot();
    const outdated = [
      "*.png binary",
      "# >>> 1flow-sdlc (gerenciado pelo 1flow-sdlc — nao editar entre os marcadores) >>>",
      ".github/hooks/** text=auto eol=lf",
      "# <<< 1flow-sdlc <<<",
      "*.pdf binary"
    ].join("\n");
    await writeFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), outdated, "utf8");

    const result = await ensureGitattributesBlock(targetRoot);

    expect(result.status).toBe("updated");
    const content = await readFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), "utf8");
    expect(content).toContain("*.png binary");
    expect(content).toContain("*.pdf binary");
    expect(content).toContain("docs/reports/dod/*.json text eol=lf");
  });

  it("checkOnly nunca escreve, apenas diagnostica (missing/outdated/unchanged)", async () => {
    const targetRoot = await createTempRoot();

    const missing = await ensureGitattributesBlock(targetRoot, { checkOnly: true });
    expect(missing.status).toBe("missing");
    const content = await readFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), "utf8").catch(() => null);
    expect(content).toBeNull();

    await ensureGitattributesBlock(targetRoot);
    const unchanged = await ensureGitattributesBlock(targetRoot, { checkOnly: true });
    expect(unchanged.status).toBe("unchanged");
  });

  it("grava sempre em UTF-8 sem BOM", async () => {
    const targetRoot = await createTempRoot();

    await ensureGitattributesBlock(targetRoot);

    const buffer = await readFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH));
    const hasBom = buffer.length >= 3 && buffer[0] === 0xef && buffer[1] === 0xbb && buffer[2] === 0xbf;
    expect(hasBom).toBe(false);
  });

  it("preserva conteudo do usuario com CRLF fora dos marcadores", async () => {
    const targetRoot = await createTempRoot();
    const userContentCrlf = "*.png binary\r\n*.pdf binary\r\n";
    await writeFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), userContentCrlf, "utf8");

    await ensureGitattributesBlock(targetRoot);

    const content = await readFile(path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH), "utf8");
    expect(content).toContain("*.png binary\r\n*.pdf binary\r\n");
  });

  it("retorna status 'error' quando o diretorio alvo nao existe e a escrita falha", async () => {
    const targetRoot = path.join(os.tmpdir(), "gitattributes-block-inexistente-" + Date.now());

    const result = await ensureGitattributesBlock(targetRoot);

    expect(result.status).toBe("error");
    expect(result.detail).toBeDefined();
  });
});
