import { describe, expect, it } from "vitest";
import { getHelpText, parseCliArgs } from "../src/cli/args";

describe("cli args", () => {
  it("marks help when --help is provided", () => {
    const parsed = parseCliArgs(["--help"]);

    expect(parsed.help).toBe(true);
    expect(parsed.command).toBe("init");
  });

  it("shows package version in help text", () => {
    const helpText = getHelpText("1.2.0");

    expect(helpText).toContain("onefiserv-ai-flow v1.2.0");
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
});
