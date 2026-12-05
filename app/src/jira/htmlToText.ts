const BLOCK_CLOSE_TAGS = /<\/(p|div|li|h[1-6]|blockquote|tr|table|ul|ol|pre)>/gi;
const BREAK_TAGS = /<br\s*\/?>/gi;
const LIST_ITEM_OPEN_TAGS = /<li[^>]*>/gi;
const COMMENT_OR_SCRIPT_STYLE = /<!--[\s\S]*?-->|<(script|style)[\s\S]*?<\/\1>/gi;
const ANY_TAG = /<[^>]+>/g;

const NAMED_ENTITIES: Record<string, string> = {
  amp: "&",
  lt: "<",
  gt: ">",
  quot: '"',
  apos: "'",
  nbsp: " "
};

function decodeEntities(text: string): string {
  return text.replace(/&(#x?[0-9a-fA-F]+|[a-zA-Z]+);/g, (match, entity: string) => {
    if (entity[0] === "#") {
      const codePoint =
        entity[1] === "x" || entity[1] === "X" ? parseInt(entity.slice(2), 16) : parseInt(entity.slice(1), 10);
      return Number.isFinite(codePoint) ? String.fromCodePoint(codePoint) : match;
    }
    return NAMED_ENTITIES[entity] ?? match;
  });
}

// Heuristica conservadora: so trata como HTML se houver uma tag real (letra logo apos < ou </),
// evitando falso positivo em texto simples que contenha "<"/">" soltos (ex.: "if x < y").
export function containsHtmlMarkup(value: string): boolean {
  return /<\/?[a-zA-Z][\s\S]*?>/.test(value);
}

// Conversor HTML->texto minimalista, sem dependencia externa (CLI e zero-dependency, ver ADR-0002).
// Preserva quebras de paragrafo/lista como novas linhas; descarta toda marcacao/atributo.
export function stripHtmlToText(html: string): string | null {
  let text = html
    .replace(COMMENT_OR_SCRIPT_STYLE, "")
    .replace(LIST_ITEM_OPEN_TAGS, "- ")
    .replace(BREAK_TAGS, "\n")
    .replace(BLOCK_CLOSE_TAGS, "\n")
    .replace(ANY_TAG, "");

  text = decodeEntities(text).replace(/\r\n/g, "\n");

  const lines = text
    .split("\n")
    .map((line) => line.replace(/[ \t]+/g, " ").trim())
    .filter((line, index, all) => !(line.length === 0 && all[index - 1]?.length === 0));

  const result = lines.join("\n").trim();
  return result.length > 0 ? result : null;
}
