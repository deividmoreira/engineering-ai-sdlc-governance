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
});
