export interface FrontmatterParseResult {
  data: Record<string, unknown>;
  body: string;
}

const FRONTMATTER_PATTERN = /^---\r?\n([\s\S]*?)\r?\n---\r?\n?([\s\S]*)$/;

// Parser minimo de YAML-frontmatter: suporta apenas pares chave: valor de nivel 1
// (suficiente para os campos exigidos em .agent.md/SKILL.md). Nao suporta listas/objetos aninhados.
export function parseFrontmatter(content: string): FrontmatterParseResult | null {
  const match = FRONTMATTER_PATTERN.exec(content);
  if (!match) {
    return null;
  }

  const rawFrontmatter = match[1];
  const body = match[2] ?? "";
  const data: Record<string, unknown> = {};

  for (const line of rawFrontmatter.split(/\r?\n/)) {
    const separatorIndex = line.indexOf(":");
    if (separatorIndex === -1) {
      continue;
    }

    const key = line.slice(0, separatorIndex).trim();
    const value = line.slice(separatorIndex + 1).trim();
    if (key.length === 0) {
      continue;
    }

    data[key] = value.replace(/^["']|["']$/g, "");
  }

  return { data, body };
}

export interface FrontmatterValidationResult {
  valid: boolean;
  missingFields: string[];
}

export function validateRequiredFields(
  content: string,
  requiredFields: string[]
): FrontmatterValidationResult {
  const parsed = parseFrontmatter(content);
  if (!parsed) {
    return { valid: false, missingFields: ["(frontmatter ausente ou malformado)"] };
  }

  const missingFields = requiredFields.filter((field) => {
    const value = parsed.data[field];
    return typeof value !== "string" || value.trim().length === 0;
  });

  return { valid: missingFields.length === 0, missingFields };
}

export const AGENT_REQUIRED_FIELDS = ["name", "description"];
export const SKILL_REQUIRED_FIELDS = ["name", "description"];
