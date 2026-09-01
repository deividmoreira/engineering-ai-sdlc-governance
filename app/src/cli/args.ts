import type { ConflictPolicy } from "../copy/copyEngine";
import { renderPanel, type PanelRow } from "./helpPanels";

export interface CliArgs {
  command: "init" | "help" | "update" | "doctor" | "check";
  presets: string[];
  includes: string[];
  excludes: string[];
  targetRoot: string;
  dryRun: boolean;
  yes: boolean;
  listPresets: boolean;
  manifestPath?: string;
  conflictPolicy: ConflictPolicy;
  help: boolean;
  checkOnly: boolean;
  registryUrl?: string;
  json: boolean;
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
  let command: "init" | "help" | "update" | "doctor" | "check" = "init";
  let pointer = 0;

  if (argv[0] && !argv[0].startsWith("-")) {
    if (
      argv[0] !== "init" &&
      argv[0] !== "help" &&
      argv[0] !== "update" &&
      argv[0] !== "doctor" &&
      argv[0] !== "check"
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
    dryRun: false,
    yes: false,
    listPresets: false,
    conflictPolicy: "ask",
    help: false,
    checkOnly: false,
    json: false
  };

  for (let i = pointer; i < argv.length; i += 1) {
    const token = argv[i];

    if (token === "--help" || token === "-h") {
      args.help = true;
      continue;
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
      i += 1;
      continue;
    }

    if (token === "--manifest") {
      args.manifestPath = readOptionValue(argv, i, token);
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

    throw new Error(`Flag nao reconhecida: ${token}`);
  }

  if (command === "help") {
    args.help = true;
  }

  return args;
}

const COMMAND_ROWS: PanelRow[] = [
  { label: "init", description: "Instala assets .github no repositorio alvo (comando padrao)" },
  { label: "help", description: "Exibe ajuda e caminhos dos arquivos de documentacao" },
  { label: "update", description: "Verifica e atualiza o pacote onefiserv-ai-flow via npm" },
  { label: "doctor", description: "Valida os assets .github ja instalados no repositorio alvo" },
  { label: "check", description: "Valida pre-requisitos antes de instalar" }
];

const OPTION_ROWS: PanelRow[] = [
  { label: "--all", description: "Atalho para --preset all (todos os diretorios .github)" },
  { label: "--preset <nome[,nome]>", description: "Seleciona preset(s)" },
  { label: "--cucumber", description: "Atalho para --preset cucumber" },
  { label: "--include <path[,path]>", description: "Inclui assets adicionais" },
  { label: "--exclude <path[,path]>", description: "Exclui assets da selecao final" },
  { label: "--target <pasta>", description: "Pasta do repositorio alvo (default: cwd)" },
  { label: "--manifest <arquivo>", description: "Usa manifesto customizado" },
  { label: "--on-conflict <policy>", description: "ask | overwrite | skip | abort (default: ask)" },
  { label: "--dry-run", description: "Simula sem copiar" },
  { label: "--yes", description: "Responde sim para confirmacoes de conflito ou confirma o update" },
  { label: "--list-presets", description: "Lista presets disponiveis" },
  { label: "--check", description: "Apenas verifica se ha versao nova (usado com update)" },
  { label: "--registry <url>", description: "Sobrescreve o registry usado para verificar/instalar" },
  { label: "--json", description: "Saida em JSON (init, update, doctor, check)" },
  { label: "--help", description: "Exibe ajuda" }
];

export function getHelpText(version: string): string {
  return [
    `onefiserv-ai-flow v${version}`,
    "",
    "Uso:",
    "  onefiserv-ai-flow init [opcoes]",
    "  onefiserv-ai-flow help [opcoes]",
    "  onefiserv-ai-flow update [opcoes]",
    "  onefiserv-ai-flow doctor [opcoes]",
    "  onefiserv-ai-flow check [opcoes]",
    "  onefiserv-ai-flow --help",
    "",
    renderPanel("Comandos", COMMAND_ROWS),
    "",
    renderPanel("Opcoes", OPTION_ROWS),
    "",
    "Comando de ajuda:",
    "  help                           Exibe ajuda e os caminhos dos arquivos .md de documentacao no filesystem",
    "",
    "Comando de atualizacao:",
    "  update                         Verifica e atualiza o pacote onefiserv-ai-flow via npm",
    "  update --check                 Apenas informa se ha versao nova, sem instalar",
    "  update --yes                   Executa a atualizacao via 'npm install -g' automaticamente",
    "",
    "Comando de diagnostico:",
    "  doctor                         Valida os assets .github ja instalados no repositorio alvo",
    "",
    "Comando de pre-requisitos:",
    "  check                          Valida Node.js, permissao de escrita e manifesto antes de instalar",
    "",
    "Exemplos:",
    "  onefiserv-ai-flow init                           Instala todos os diretorios de .github",
    "  onefiserv-ai-flow init --all                     Instala todos os diretorios de .github",
    "  onefiserv-ai-flow init --cucumber --target ../meu-repo",
    "  onefiserv-ai-flow init --preset cucumber --include hooks --dry-run",
    "  onefiserv-ai-flow init --preset cucumber --exclude prompts --on-conflict overwrite",
    "  onefiserv-ai-flow help                           Exibe caminhos locais da documentacao",
    "  onefiserv-ai-flow help --preset cucumber         Exibe caminho da doc do preset cucumber",
    "  onefiserv-ai-flow update --check                 Verifica se ha versao nova",
    "  onefiserv-ai-flow update --yes                   Atualiza para a ultima versao",
    "  onefiserv-ai-flow doctor --target ../meu-repo     Valida os assets instalados em outro repo",
    "  onefiserv-ai-flow check --target ../meu-repo      Valida pre-requisitos antes de instalar"
  ].join("\n");
}
