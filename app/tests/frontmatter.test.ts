import { describe, expect, it } from "vitest";
import { parseFrontmatter, validateRequiredFields } from "../src/validation/frontmatter";

describe("parseFrontmatter", () => {
  it("parses simple key: value pairs", () => {
    const content = ["---", "name: foo", "description: bar baz", "---", "", "# Body"].join("\n");

    const result = parseFrontmatter(content);

    expect(result).not.toBeNull();
    expect(result?.data.name).toBe("foo");
    expect(result?.data.description).toBe("bar baz");
    expect(result?.body).toContain("# Body");
  });

  it("strips surrounding quotes from values", () => {
    const content = ['---', 'description: "quoted value"', '---', ''].join("\n");

    const result = parseFrontmatter(content);

    expect(result?.data.description).toBe("quoted value");
  });

  it("returns null when there is no frontmatter block", () => {
    expect(parseFrontmatter("# just a heading, no frontmatter")).toBeNull();
  });

  it("ignores lines without a colon", () => {
    const content = ["---", "name: foo", "not a valid line", "---", ""].join("\n");

    const result = parseFrontmatter(content);

    expect(result?.data.name).toBe("foo");
  });
});

describe("validateRequiredFields", () => {
  it("passes when all required fields are present and non-empty", () => {
    const content = ["---", "name: foo", "description: bar", "---", ""].join("\n");

    const result = validateRequiredFields(content, ["name", "description"]);

    expect(result).toEqual({ valid: true, missingFields: [] });
  });

  it("reports missing fields", () => {
    const content = ["---", "name: foo", "---", ""].join("\n");

    const result = validateRequiredFields(content, ["name", "description"]);

    expect(result.valid).toBe(false);
    expect(result.missingFields).toEqual(["description"]);
  });

  it("reports empty-string fields as missing", () => {
    const content = ["---", "name: foo", "description:    ", "---", ""].join("\n");

    const result = validateRequiredFields(content, ["name", "description"]);

    expect(result.valid).toBe(false);
    expect(result.missingFields).toEqual(["description"]);
  });

  it("treats a missing frontmatter block as invalid", () => {
    const result = validateRequiredFields("no frontmatter here", ["name"]);

    expect(result.valid).toBe(false);
    expect(result.missingFields).toHaveLength(1);
  });
});
