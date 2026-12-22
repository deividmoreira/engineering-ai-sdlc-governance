import type { ConflictPolicy } from "../copy/copyEngine";
import { renderPanel, type PanelRow } from "./helpPanels";

export interface CliArgs {
  command: "init" | "help" | "update" | "doctor" | "jira" | "context-budget" | "metrics" | "eval";
  presets: string[];
  includes: string[];
  excludes: string[];
  targetRoot: string;
  /** true quando --target foi informado explicitamente (distingue update global de update --target <repo>). */
  targetRootProvided: boolean;
  dryRun: boolean;
  yes: boolean;
  listPresets: boolean;
  manifestPath?: string;
  contextSourcePath?: string;
  conflictPolicy: ConflictPolicy;
  help: boolean;
  checkOnly: boolean;
  /** doctor: tenta instalar/reparar os hooks de Git em vez de apenas verifica-los. */
  fix: boolean;
  registryUrl?: string;
  json: boolean;
  metricsArgs?: string[];
  jiraSubcommand?: "issue";
  jiraKey?: string;
  jiraRefresh: boolean;
  jiraMaxAgeSeconds?: number;
  evalAgent?: string;
  evalResponses?: string;
  evalBaseline?: string;
  /** update --check: idade maxima aceitavel (em segundos) do cache de versao antes de forcar rede. */
  updateMaxAgeSeconds?: number;
}

function splitCommaValues(value: string): string[] {
  return value
    .split(",")
    .map((item) => item.trim())
    .filter((item) => item.length > 0);
}

function readOptionValue(argv: string[], index: number, option: string): string {
  const value = argv[index + 1];
  if (!value || value.startsWith("--")) {
    throw new Error(`Flag ${option} requer um valor.`);
  }
  return value;
}

export function parseCliArgs(argv: string[]): CliArgs {
  let command: CliArgs["command"] = "init";
  let pointer = 0;

  if (argv[0] && !argv[0].startsWith("-")) {
    if (
      argv[0] !== "init" &&
      argv[0] !== "help" &&
      argv[0] !== "update" &&
      argv[0] !== "doctor" &&
      argv[0] !== "jira" &&
      argv[0] !== "metrics" &&
      argv[0] !== "context-budget" &&
      argv[0] !== "eval"
    ) {
      throw new Error(`Comando invalido: ${argv[0]}`);
    }
    command = argv[0];
    pointer = 1;
  }

  const args: CliArgs = {
    command,
    presets: [],
    includes: [],
    excludes: [],
    targetRoot: process.cwd(),
    targetRootProvided: false,
    dryRun: false,
    yes: false,
    listPresets: false,
    conflictPolicy: "ask",
    help: false,
    checkOnly: false,
    fix: false,
    json: false,
    jiraRefresh: false
  };

  if (command === "metrics") {
    args.metricsArgs = argv.slice(pointer);
    return args;
  }

  if (command === "jira") {
    const subcommand = argv[pointer];
    if (!subcommand || subcommand.startsWith("-")) {
      throw new Error("Subcomando obrigatorio para jira. Uso: jira issue <jira-id>");
    }
    if (subcommand !== "issue") {
      throw new Error(`Subcomando invalido para jira: ${subcommand}`);
    }
    args.jiraSubcommand = "issue";
    pointer += 1;

    const jiraKeyToken = argv[pointer];
    if (!jiraKeyToken || jiraKeyToken.startsWith("-")) {
      throw new Error("jira issue requer <jira-id>, por exemplo: jira issue PROJ-123");
    }
    args.jiraKey = jiraKeyToken;
    pointer += 1;
  }

  for (let i = pointer; i < argv.length; i += 1) {
    const token = argv[i];

    if (token === "--help" || token === "-h") {
      args.help = true;
      continue;
    }

    if (command === "eval" && !["--agent", "--responses", "--baseline", "--json"].includes(token)) {
      throw new Error(`Opção inválida para eval: ${token}. Consulte eval --help.`);
    }

    if (token === "--dry-run") {
      args.dryRun = true;
      continue;
    }

    if (token === "--yes") {
      args.yes = true;
      continue;
    }

    if (token === "--list-presets") {
      args.listPresets = true;
      continue;
    }

    if (token === "--check") {
      args.checkOnly = true;
      continue;
    }

    if (token === "--registry") {
      args.registryUrl = readOptionValue(argv, i, token);
      i += 1;
      continue;
    }

    if (token === "--json") {
      args.json = true;
      continue;
    }

    if (command === "eval" && token === "--agent") {
      args.evalAgent = readOptionValue(argv, i, token);
      i += 1;
      continue;
    }

    if (command === "eval" && token === "--responses") {
      args.evalResponses = readOptionValue(argv, i, token);
      i += 1;
      continue;
    }

    if (command === "eval" && token === "--baseline") {
      args.evalBaseline = readOptionValue(argv, i, token);
      i += 1;
      continue;
    }

    if (token === "--cucumber") {
      args.presets.push("cucumber");
      continue;
    }

    if (token === "--all") {
      args.presets.push("all");
      continue;
    }

    if (token === "--preset") {
      const value = readOptionValue(argv, i, token);
      args.presets.push(...splitCommaValues(value));
      i += 1;
      continue;
    }

    if (token === "--include") {
      const value = readOptionValue(argv, i, token);
      args.includes.push(...splitCommaValues(value));
      i += 1;
      continue;
    }

    if (token === "--exclude") {
      const value = readOptionValue(argv, i, token);
      args.excludes.push(...splitCommaValues(value));
      i += 1;
      continue;
    }

    if (token === "--target") {
      args.targetRoot = readOptionValue(argv, i, token);
      args.targetRootProvided = true;
      i += 1;
      continue;
    }

    if (token === "--fix") {
      args.fix = true;
      continue;
    }

    if (token === "--manifest") {
      args.manifestPath = readOptionValue(argv, i, token);
      i += 1;
      continue;
    }

    if (token === "--source" && command === "context-budget") {
      args.contextSourcePath = readOptionValue(argv, i, token);
      i += 1;
      continue;
    }

    if (token === "--on-conflict") {
      const value = readOptionValue(argv, i, token);
      if (value !== "ask" && value !== "overwrite" && value !== "skip" && value !== "abort") {
        throw new Error("--on-conflict deve ser: ask | overwrite | skip | abort");
      }
      args.conflictPolicy = value;
      i += 1;
      continue;
    }

    if (token === "--refresh") {
      args.jiraRefresh = true;
      continue;
    }

    if (token === "--max-age") {
      const value = readOptionValue(argv, i, token);
      const parsedSeconds = Number(value);
      if (!Number.isInteger(parsedSeconds) || parsedSeconds < 0) {
        throw new Error("--max-age deve ser um inteiro nao negativo (segundos).");
      }
      if (command === "jira") {
        args.jiraMaxAgeSeconds = parsedSeconds;
      } else {
        args.updateMaxAgeSeconds = parsedSeconds;
      }
      i += 1;
      continue;
    }

    throw new Error(`Flag nao reconhecida: ${token}`);
  }

  if (command === "help") {
    args.help = true;
  }

  if (command !== "jira" && args.jiraRefresh) {
    throw new Error("--refresh e valido apenas para jira issue.");
  }

  if (args.updateMaxAgeSeconds !== undefined) {
    if (command !== "update") {
      throw new Error("--max-age e valido apenas para jira issue ou update --check.");
    }
    if (!args.checkOnly || args.yes || args.targetRootProvided) {
      throw new Error("--max-age em update e valido somente com --check (nao combine com --yes ou --target).");
    }
  }

  if (command !== "doctor" && args.fix) {
    throw new Error("--fix e valido apenas para doctor.");
  }

  return args;
}

const COMMAND_ROWS: PanelRow[] = [
  { label: "init", description: "Instala assets .github no repositorio alvo (comando padrao)" },
  { label: "help", description: "Exibe ajuda e caminhos dos arquivos de documentacao" },
  { label: "update", description: "Verifica e atualiza o pacote onefiserv-ai-flow via npm" },
  { label: "metrics", description: "Coleta SQLite e envio ao painel (metrics --help)" },
  { label: "doctor", description: "Valida pre-requisitos de ambiente e os assets .github ja instalados no repositorio alvo" },
  { label: "jira issue <jira-id>", description: "Consulta somente a issue informada no fiserv-core-jira (task ou feature)" },
  { label: "context-budget", description: "Mede em bytes os assets de contexto de cada preset, sem instalar" },
  { label: "eval", description: "Testa decisões de agentes em cenários com gabarito e compara versões" }
];

const OPTION_ROWS: PanelRow[] = [
  { label: "--all", description: "Atalho para --preset all (todos os diretorios .github)" },
  { label: "--preset <nome[,nome]>", description: "Seleciona preset(s)" },
  { label: "--cucumber", description: "Atalho para --preset cucumber" },
  { label: "--include <path[,path]>", description: "Inclui assets adicionais" },
  { label: "--exclude <path[,path]>", description: "Exclui assets da selecao final" },
  { label: "--target <pasta>", description: "Pasta do repositorio alvo (default: cwd); em 'update', ativa reconciliacao local dos hooks" },
  { label: "--manifest <arquivo>", description: "Usa manifesto customizado" },
  { label: "--on-conflict <policy>", description: "ask | overwrite | skip | abort (default: ask)" },
  { label: "--dry-run", description: "Simula sem copiar" },
  { label: "--yes", description: "Responde sim para confirmacoes de conflito ou confirma o update" },
  { label: "--list-presets", description: "Lista presets disponiveis" },
  { label: "--check", description: "Apenas verifica (usado com update, inclusive update --target)" },
  { label: "--fix", description: "doctor: instala/repara os hooks de Git de telemetria em vez de so verificar" },
  { label: "--registry <url>", description: "Sobrescreve o registry usado para verificar/instalar" },
  { label: "--json", description: "Saida em JSON (init, update, doctor, jira issue, context-budget, eval)" },
  { label: "--source <.github>", description: "context-budget: mede assets de outra revisao (use seu --manifest)" },
  { label: "--agent <nome>", description: "eval: seleciona o agente para gerar cenários de teste" },
  { label: "--responses <arquivo>", description: "eval: avalia as respostas do agente em JSON" },
  { label: "--baseline <arquivo>", description: "eval: compara com as respostas da versão anterior" },
  { label: "--refresh", description: "jira issue: ignora cache fresco e forca consulta ao fiserv-core-jira" },
  {
    label: "--max-age <segundos>",
    description: "jira issue e update --check: idade maxima aceitavel do cache antes de forcar rede"
  },
  { label: "--help", description: "Exibe ajuda" }
];

export function getHelpText(): string {
  return [
    "Uso:",
    "  1flow-sdlc <comando> [opcoes]",
    "",
    renderPanel("Comandos", COMMAND_ROWS),
    "",
    renderPanel("Opcoes", OPTION_ROWS)
  ].join("\n");
}
