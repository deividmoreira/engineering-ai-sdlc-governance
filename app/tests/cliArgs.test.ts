import { describe, expect, it } from "vitest";
import { getHelpText, parseCliArgs } from "../src/cli/args";

describe("cli args", () => {
  it("marks help when --help is provided", () => {
    const parsed = parseCliArgs(["--help"]);

    expect(parsed.help).toBe(true);
    expect(parsed.command).toBe("init");
  });

  it("shows concise usage guidance in help text", () => {
    const helpText = getHelpText();

    expect(helpText).not.toContain("onefiserv-ai-flow v1.2.0");
    expect(helpText).toContain("Uso:");
  });

  it("parses the update command with --check", () => {
    const parsed = parseCliArgs(["update", "--check"]);

    expect(parsed.command).toBe("update");
    expect(parsed.checkOnly).toBe(true);
    expect(parsed.registryUrl).toBeUndefined();
  });

  it("parses --registry with a custom url", () => {
    const parsed = parseCliArgs(["update", "--registry", "https://example.com/repo/", "--yes"]);

    expect(parsed.command).toBe("update");
    expect(parsed.registryUrl).toBe("https://example.com/repo/");
    expect(parsed.yes).toBe(true);
  });

  it("parses the doctor command with --manifest", () => {
    const parsed = parseCliArgs(["doctor", "--target", "../meu-repo", "--manifest", "custom-manifest.json"]);

    expect(parsed.command).toBe("doctor");
    expect(parsed.targetRoot).toBe("../meu-repo");
    expect(parsed.manifestPath).toBe("custom-manifest.json");
  });

  it("rejects an unknown command", () => {
    expect(() => parseCliArgs(["bogus"])).toThrow("Comando invalido: bogus");
  });

  it("parses --json", () => {
    const parsed = parseCliArgs(["init", "--json"]);

    expect(parsed.json).toBe(true);
  });

  it("defaults json to false", () => {
    const parsed = parseCliArgs(["init"]);

    expect(parsed.json).toBe(false);
  });
});
