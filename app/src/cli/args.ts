import type { ConflictPolicy } from "../copy/copyEngine";

export interface CliArgs {
  command: "init" | "help" | "update";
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
  let command: "init" | "help" | "update" = "init";
  let pointer = 0;

  if (argv[0] && !argv[0].startsWith("-")) {
    if (argv[0] !== "init" && argv[0] !== "help" && argv[0] !== "update") {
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
    checkOnly: false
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

export function getHelpText(version: string): string {
  return [
    `onefiserv-ai-flow v${version}`,
    "",
    "Uso:",
    "  onefiserv-ai-flow init [opcoes]",
    "  onefiserv-ai-flow help [opcoes]",
    "  onefiserv-ai-flow update [opcoes]",
    "  onefiserv-ai-flow --help",
    "",
    "Opcoes:",
    "  --all                          Atalho para --preset all (todos os diretorios .github)",
    "  --preset <nome[,nome]>         Seleciona preset(s)",
    "  --cucumber                     Atalho para --preset cucumber",
    "  --include <path[,path]>        Inclui assets adicionais",
    "  --exclude <path[,path]>        Exclui assets da selecao final",
    "  --target <pasta>               Pasta do repositorio alvo (default: cwd)",
    "  --manifest <arquivo>           Usa manifesto customizado",
    "  --on-conflict <policy>         ask | overwrite | skip | abort (default: ask)",
    "  --dry-run                      Simula sem copiar",
    "  --yes                          Responde sim para confirmacoes de conflito ou confirma o update",
    "  --list-presets                 Lista presets disponiveis",
    "  --check                        Apenas verifica se ha versao nova (usado com update)",
    "  --registry <url>               Sobrescreve o registry usado para verificar/instalar",
    "  --help                         Exibe ajuda",
    "",
    "Comando de ajuda:",
    "  help                           Exibe ajuda e os caminhos dos arquivos .md de documentacao no filesystem",
    "",
    "Comando de atualizacao:",
    "  update                         Verifica e atualiza o pacote onefiserv-ai-flow via npm",
    "  update --check                 Apenas informa se ha versao nova, sem instalar",
    "  update --yes                   Executa a atualizacao via 'npm install -g' automaticamente",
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
    "  onefiserv-ai-flow update --yes                   Atualiza para a ultima versao"
  ].join("\n");
}
