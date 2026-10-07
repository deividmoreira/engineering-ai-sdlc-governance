import { describe, expect, it } from "vitest";
import { containsHtmlMarkup, stripHtmlToText } from "../../src/jira/htmlToText";

describe("containsHtmlMarkup", () => {
  it("detects a real opening tag", () => {
    expect(containsHtmlMarkup("<p>ola</p>")).toBe(true);
  });

  it("does not flag plain text with loose angle brackets", () => {
    expect(containsHtmlMarkup("if x < y > z entao ok")).toBe(false);
  });

  it("does not flag plain text without any angle bracket", () => {
    expect(containsHtmlMarkup("texto simples sem marcacao")).toBe(false);
  });
});

describe("stripHtmlToText", () => {
  it("strips the exact payload observed no ambiente real (fiserv-core-jira)", () => {
    const html = '<p dir="auto">Implemtar o comando Jira issue no CLI do One FIserv AI Flow</p>\r\n';
    expect(stripHtmlToText(html)).toBe("Implemtar o comando Jira issue no CLI do One FIserv AI Flow");
  });

  it("converts paragraphs and lists preserving line breaks", () => {
    const html =
      "<p>Primeiro paragrafo.</p><ul><li>Item um</li><li>Item dois</li></ul>" +
      "<p>Segundo <strong>paragrafo</strong> com &amp; entidade.</p>";

    expect(stripHtmlToText(html)).toBe(
      "Primeiro paragrafo.\n- Item um\n- Item dois\n\nSegundo paragrafo com & entidade."
    );
  });

  it("converts <br> to a line break", () => {
    expect(stripHtmlToText("linha um<br>linha dois")).toBe("linha um\nlinha dois");
  });

  it("decodes numeric and hex html entities", () => {
    expect(stripHtmlToText("<p>caf&#233; com &#x2764;</p>")).toBe("café com \u2764");
  });

  it("strips script/style content entirely", () => {
    expect(stripHtmlToText("<p>ok</p><script>alert(1)</script><style>.x{color:red}</style>")).toBe("ok");
  });

  it("returns null when the html has no visible text", () => {
    expect(stripHtmlToText("<p></p><br>")).toBeNull();
  });

  it("collapses multiple blank lines into a single separator", () => {
    expect(stripHtmlToText("<p>a</p><p></p><p></p><p>b</p>")).toBe("a\n\nb");
  });
});
