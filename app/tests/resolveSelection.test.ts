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

describe("resolveSelection dependency closure", () => {
  const manifestWithDependencies: AssetsManifest = {
    version: "1.0.0",
    assetGroups: {
      hooks: ["hooks"]
    },
    dependencies: {
      "hooks/dod-gate": ["hooks/dod-gate.json"]
    },
    presets: {
      "backend-java": ["hooks/dod-gate"]
    }
  };

  it("pulls in a hook's root registry json automatically, even though the preset only lists the folder", () => {
    const result = resolveSelection({
      manifest: manifestWithDependencies,
      presets: ["backend-java"],
      includes: [],
      excludes: []
    });

    expect(result.errors).toEqual([]);
    expect(result.selectedAssets).toEqual(["hooks/dod-gate", "hooks/dod-gate.json"]);
  });

  it("keeps a dependency asset and reports a conflict instead of silently dropping it when excluded", () => {
    const result = resolveSelection({
      manifest: manifestWithDependencies,
      presets: ["backend-java"],
      includes: [],
      excludes: ["hooks/dod-gate.json"]
    });

    // O asset permanece selecionado (nao e removido silenciosamente)...
    expect(result.selectedAssets).toContain("hooks/dod-gate.json");
    // ...e o conflito e reportado explicitamente.
    expect(result.errors).toEqual([
      "Exclusao conflitante: 'hooks/dod-gate.json' e dependencia obrigatoria de 'hooks/dod-gate' e nao foi removida. Exclua tambem o(s) asset(s) dependente(s) se a intencao e remove-lo."
    ]);
  });

  it("removes both the dependency and its dependent when both are explicitly excluded", () => {
    const result = resolveSelection({
      manifest: manifestWithDependencies,
      presets: ["backend-java"],
      includes: [],
      excludes: ["hooks/dod-gate.json", "hooks/dod-gate"]
    });

    expect(result.selectedAssets).toEqual([]);
    expect(result.errors).toEqual([]);
  });

  it("detects a dependency cycle without crashing and reports it as an error", () => {
    const cyclicManifest: AssetsManifest = {
      version: "1.0.0",
      assetGroups: {},
      dependencies: {
        "hooks/a": ["hooks/b"],
        "hooks/b": ["hooks/a"]
      },
      presets: {
        cyclic: ["hooks/a"]
      }
    };

    const result = resolveSelection({
      manifest: cyclicManifest,
      presets: ["cyclic"],
      includes: [],
      excludes: []
    });

    expect(result.selectedAssets).toEqual(["hooks/a", "hooks/b"]);
    expect(result.errors).toEqual(["Ciclo de dependencias detectado: hooks/a -> hooks/b -> hooks/a"]);
  });

  it("resolves a non-cyclic transitive chain three levels deep (A depends on B depends on C)", () => {
    const chainManifest: AssetsManifest = {
      version: "1.0.0",
      assetGroups: {},
      dependencies: {
        "hooks/a": ["hooks/b"],
        "hooks/b": ["hooks/c"]
      },
      presets: {
        chained: ["hooks/a"]
      }
    };

    const result = resolveSelection({
      manifest: chainManifest,
      presets: ["chained"],
      includes: [],
      excludes: []
    });

    expect(result.errors).toEqual([]);
    expect(result.selectedAssets).toEqual(["hooks/a", "hooks/b", "hooks/c"]);
  });

  it("does not leak a dependency declared for an asset that no preset ever selects", () => {
    const unrelatedDependencyManifest: AssetsManifest = {
      version: "1.0.0",
      assetGroups: {},
      dependencies: {
        "hooks/never-selected": ["hooks/orphan-would-be-dependency"]
      },
      presets: {
        unrelated: ["hooks/dod-gate"]
      }
    };

    const result = resolveSelection({
      manifest: unrelatedDependencyManifest,
      presets: ["unrelated"],
      includes: [],
      excludes: []
    });

    expect(result.errors).toEqual([]);
    expect(result.selectedAssets).toEqual(["hooks/dod-gate"]);
    expect(result.selectedAssets).not.toContain("hooks/orphan-would-be-dependency");
  });
});
