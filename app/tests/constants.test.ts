import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { DEFAULT_REGISTRY_URL, REGISTRY_ENV_VAR, resolveRegistryUrl } from "../src/update/constants";

describe("resolveRegistryUrl", () => {
  const originalEnvValue = process.env[REGISTRY_ENV_VAR];

  beforeEach(() => {
    delete process.env[REGISTRY_ENV_VAR];
  });

  afterEach(() => {
    if (originalEnvValue === undefined) {
      delete process.env[REGISTRY_ENV_VAR];
    } else {
      process.env[REGISTRY_ENV_VAR] = originalEnvValue;
    }
  });

  it("prefers the explicit flag value over everything else", () => {
    process.env[REGISTRY_ENV_VAR] = "https://env.example.com/";
    expect(resolveRegistryUrl("https://flag.example.com/")).toBe("https://flag.example.com/");
  });

  it("falls back to the environment variable when no flag is given", () => {
    process.env[REGISTRY_ENV_VAR] = "https://env.example.com/";
    expect(resolveRegistryUrl(undefined)).toBe("https://env.example.com/");
  });

  it("falls back to the default registry url when nothing else is set", () => {
    expect(resolveRegistryUrl(undefined)).toBe(DEFAULT_REGISTRY_URL);
  });

  it("ignores a blank flag value", () => {
    expect(resolveRegistryUrl("   ")).toBe(DEFAULT_REGISTRY_URL);
  });
});
