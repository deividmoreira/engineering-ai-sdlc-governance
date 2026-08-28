import { describe, expect, it } from "vitest";
import { isNewerVersion } from "../src/update/semver";

describe("isNewerVersion", () => {
  it("detects a newer major version", () => {
    expect(isNewerVersion("1.6.0", "2.0.0")).toBe(true);
  });

  it("detects a newer minor version", () => {
    expect(isNewerVersion("1.6.0", "1.7.0")).toBe(true);
  });

  it("detects a newer patch version", () => {
    expect(isNewerVersion("1.6.0", "1.6.1")).toBe(true);
  });

  it("returns false for an equal version", () => {
    expect(isNewerVersion("1.6.0", "1.6.0")).toBe(false);
  });

  it("returns false when latest is older", () => {
    expect(isNewerVersion("1.6.0", "1.5.9")).toBe(false);
  });

  it("returns false for malformed current version", () => {
    expect(isNewerVersion("not-a-version", "1.6.0")).toBe(false);
  });

  it("returns false for malformed latest version", () => {
    expect(isNewerVersion("1.6.0", "not-a-version")).toBe(false);
  });
});
