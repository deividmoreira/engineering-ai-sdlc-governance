import { describe, expect, it } from "vitest";
import { resolveSelection } from "../src/presets/resolveSelection";
import type { AssetsManifest } from "../src/manifest/types";

const manifest: AssetsManifest = {
  version: "1.0.0",
  assetGroups: {
    agents: ["agents"],
    skills: ["skills"],
    hooks: ["hooks"],
    prompts: ["prompts"]
  },
  presets: {
    cucumber: [
      "agents/fiserv-cucumber-automator.agent.md",
      "skills/cucumber-step-implementor"
    ]
  }
};

describe("resolveSelection", () => {
  it("resolve assets from cucumber preset", () => {
    const result = resolveSelection({
      manifest,
      presets: ["cucumber"],
      includes: [],
      excludes: []
    });

    expect(result.errors).toEqual([]);
    expect(result.selectedAssets).toEqual([
      "agents/fiserv-cucumber-automator.agent.md",
      "skills/cucumber-step-implementor"
    ]);
  });

  it("applies include and exclude with deduplication", () => {
    const result = resolveSelection({
      manifest,
      presets: ["cucumber"],
      includes: ["skills/cucumber-step-implementor", "hooks"],
      excludes: ["skills/cucumber-step-implementor"]
    });

    expect(result.errors).toEqual([]);
    expect(result.selectedAssets).toEqual([
      "agents/fiserv-cucumber-automator.agent.md",
      "hooks"
    ]);
  });

  it("returns error for unknown preset", () => {
    const result = resolveSelection({
      manifest,
      presets: ["nao-existe"],
      includes: [],
      excludes: []
    });

    expect(result.selectedAssets).toEqual([]);
    expect(result.errors).toEqual(["Preset inexistente: nao-existe"]);
  });
});
