import { describe, expect, it } from "vitest";
import { getHelpText, parseCliArgs } from "../src/cli/args";

describe("cli args", () => {
  it("passes metrics options to the independent worker", () => {
    const args = parseCliArgs(["metrics", "watch", "--interval", "3"]);
    expect(args.command).toBe("metrics");
    expect(args.metricsArgs).toEqual(["watch", "--interval", "3"]);
    expect(getHelpText()).toContain("metrics");
  });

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

  it("marks targetRootProvided only when --target is explicitly passed", () => {
    const withoutTarget = parseCliArgs(["update"]);
    const withTarget = parseCliArgs(["update", "--target", "../meu-repo"]);

    expect(withoutTarget.targetRootProvided).toBe(false);
    expect(withTarget.targetRootProvided).toBe(true);
    expect(withTarget.targetRoot).toBe("../meu-repo");
  });

  it("parses doctor --fix", () => {
    const parsed = parseCliArgs(["doctor", "--fix"]);

    expect(parsed.command).toBe("doctor");
    expect(parsed.fix).toBe(true);
  });

  it("defaults fix to false", () => {
    const parsed = parseCliArgs(["doctor"]);

    expect(parsed.fix).toBe(false);
  });

  it("rejects --fix outside of doctor", () => {
    expect(() => parseCliArgs(["init", "--fix"])).toThrow("--fix e valido apenas para doctor.");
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

  it("parses jira issue with a key", () => {
    const parsed = parseCliArgs(["jira", "issue", "PROJ-123"]);

    expect(parsed.command).toBe("jira");
    expect(parsed.jiraSubcommand).toBe("issue");
    expect(parsed.jiraKey).toBe("PROJ-123");
  });

  it("parses jira issue with --json", () => {
    const parsed = parseCliArgs(["jira", "issue", "PROJ-123", "--json"]);

    expect(parsed.json).toBe(true);
    expect(parsed.jiraKey).toBe("PROJ-123");
  });

  it("rejects jira without a subcommand", () => {
    expect(() => parseCliArgs(["jira"])).toThrow(/Subcomando obrigatorio para jira/);
  });

  it("rejects an unknown jira subcommand", () => {
    expect(() => parseCliArgs(["jira", "epic", "PROJ-123"])).toThrow(/Subcomando invalido para jira/);
  });

  it("rejects jira issue without a key", () => {
    expect(() => parseCliArgs(["jira", "issue"])).toThrow(/jira issue requer <jira-id>/);
  });

  it("rejects jira issue when the key looks like a flag", () => {
    expect(() => parseCliArgs(["jira", "issue", "--json"])).toThrow(/jira issue requer <jira-id>/);
  });

  it("parses jira issue with --refresh", () => {
    const parsed = parseCliArgs(["jira", "issue", "PROJ-123", "--refresh"]);
    expect(parsed.jiraRefresh).toBe(true);
  });

  it("defaults jiraRefresh to false", () => {
    const parsed = parseCliArgs(["jira", "issue", "PROJ-123"]);
    expect(parsed.jiraRefresh).toBe(false);
  });

  it("parses jira issue with --max-age", () => {
    const parsed = parseCliArgs(["jira", "issue", "PROJ-123", "--max-age", "120"]);
    expect(parsed.jiraMaxAgeSeconds).toBe(120);
  });

  it("rejects --max-age with a negative value", () => {
    expect(() => parseCliArgs(["jira", "issue", "PROJ-123", "--max-age", "-1"])).toThrow(
      /--max-age deve ser um inteiro nao negativo/
    );
  });

  it("rejects --max-age with a non-integer value", () => {
    expect(() => parseCliArgs(["jira", "issue", "PROJ-123", "--max-age", "1.5"])).toThrow(
      /--max-age deve ser um inteiro nao negativo/
    );
  });

  it("rejects --refresh outside of jira issue", () => {
    expect(() => parseCliArgs(["init", "--refresh"])).toThrow(/valido apenas para jira issue/);
  });

  it("rejects --max-age outside of jira issue or update --check", () => {
    expect(() => parseCliArgs(["doctor", "--max-age", "60"])).toThrow(
      /valido apenas para jira issue ou update --check/
    );
  });

  it("parses update --check with --max-age", () => {
    const parsed = parseCliArgs(["update", "--check", "--max-age", "86400"]);

    expect(parsed.command).toBe("update");
    expect(parsed.checkOnly).toBe(true);
    expect(parsed.updateMaxAgeSeconds).toBe(86400);
  });

  it("rejects --max-age in update without --check", () => {
    expect(() => parseCliArgs(["update", "--max-age", "60"])).toThrow(
      /valido somente com --check/
    );
  });

  it("rejects --max-age combined with update --yes", () => {
    expect(() => parseCliArgs(["update", "--check", "--max-age", "60", "--yes"])).toThrow(
      /valido somente com --check/
    );
  });

  it("rejects --max-age combined with update --target", () => {
    expect(() =>
      parseCliArgs(["update", "--check", "--max-age", "60", "--target", "../meu-repo"])
    ).toThrow(/valido somente com --check/);
  });
});
