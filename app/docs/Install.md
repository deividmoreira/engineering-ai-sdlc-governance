# Install Plan

## Objetivo

Criar um pacote Node.js para distribuir e instalar, de forma controlada, o conteúdo da pasta `.github` deste repositório em outros projetos.

O pacote deve permitir que o usuário selecione, na instalação ou em um passo explícito do fluxo, quais assets serão copiados para o repositório alvo: `agents`, `skills`, `hooks` e `prompts`.

## Contexto atual

Hoje o repositório já possui um fluxo de sincronização baseado em script Bash em `scripts/sync-to-template.sh`, que copia diretórios inteiros para um template. Esse comportamento é útil como referência, mas é amplo demais para o novo caso de uso, que exige seleção granular por preset.

O novo instalador Node.js deve complementar esse fluxo com:

- seleção por preset, como `--cucumber`
- suporte a inclusão e exclusão explícitas de assets
- preservação da estrutura original da pasta `.github`
- validação antes de sobrescrever arquivos existentes

## Problema a resolver

O usuário quer instalar esse setup em um outro projeto via npm e copiar apenas os assets necessários para o contexto daquele projeto.

Exemplo prático:

- `--cucumber` deve copiar somente:
  - `.github/agents/fiserv-cucumber-automator.agent.md`
  - `.github/skills/cucumber-step-implementor/`

O mesmo mecanismo deve permitir futuros presets, sem precisar reescrever a lógica principal.

## Proposta de solução

Implementar um pacote Node.js com um comando de instalação/scaffold que leia um manifesto de assets e execute a cópia seletiva para o projeto de destino.

### Componentes do pacote

- CLI Node.js em TypeScript
- manifesto de seleção de assets por preset
- motor de cópia com suporte a dry-run e confirmação
- validação de segurança para evitar sobrescrita acidental
- testes automatizados para os principais presets

### Modelo de execução recomendado

O fluxo deve ser previsível e explícito. A recomendação principal é separar:

1. instalação do pacote via npm
2. execução do comando de scaffold com preset ou filtro

Exemplo conceitual:

- `npm install meupacote`
- `npx meupacote init --preset cucumber`

Se for necessário suportar um fluxo mais automático, isso deve ser tratado como etapa adicional e controlada por flag, nunca como cópia silenciosa e irreversível.

## Contrato de seleção

O instalador deve aceitar três formas de seleção:

### 1. Preset

Exemplo:

- `--cucumber`

Esse preset deve mapear para um conjunto fixo e rastreável de assets.

### 2. Inclusão explícita

Exemplo:

- `--include agents/fiserv-cucumber-automator.agent.md`
- `--include skills/cucumber-step-implementor`

### 3. Exclusão explícita

Exemplo:

- `--exclude hooks`
- `--exclude prompts`

## Regras de mapeamento

O plano deve seguir estas regras:

- o preset é a unidade principal de consumo
- o manifesto de assets é a fonte de verdade para a seleção
- a estrutura copiada deve preservar o caminho relativo original dentro de `.github`
- o mesmo asset não deve ser copiado duas vezes
- se houver conflito com arquivo já existente no destino, o instalador deve pedir confirmação ou usar política explícita de overwrite

### Exemplo inicial de preset

| Preset | Assets incluídos |
|--------|------------------|
| `cucumber` | `.github/agents/fiserv-cucumber-automator.agent.md`, `.github/skills/cucumber-step-implementor/` |

## Arquitetura proposta

### Estrutura interna

- `src/cli/` para comandos e parsing de argumentos
- `src/manifest/` para leitura do manifesto de presets
- `src/copy/` para resolução, cópia e conflitos
- `src/presets/` para definição dos presets disponíveis
- `src/reporting/` para logs e resumo final

### Responsabilidades

- CLI: interpretar flags e validar entradas
- Manifesto: declarar quais assets pertencem a cada preset
- Copiador: mover arquivos e diretórios com preservação de estrutura
- Validador: impedir sobrescrita não intencional e caminhos inválidos

## Estratégia de dados

Os assets devem ser organizados por tipo e expostos em um manifesto versionado, por exemplo em JSON ou YAML.

O manifesto deve conter, no mínimo:

- lista de agents
- lista de skills
- lista de hooks
- lista de prompts
- presets compostos por essas listas

Isso evita lógica hardcoded no CLI e facilita ampliar a cobertura no futuro.

## Fluxo de instalação proposto

1. O usuário executa a instalação do pacote no repositório alvo.
2. O usuário executa o comando de scaffold ou passa o preset definido.
3. O CLI resolve o preset e monta a lista final de assets.
4. O CLI valida se os caminhos existem dentro do pacote.
5. O CLI copia apenas os assets selecionados para o repositório do usuário.
6. O CLI gera um resumo do que foi instalado, do que foi ignorado e do que ficou pendente.

## Considerações para npm

Como `npm install` sozinho não é um contrato confiável para passar seleção granular, o plano deve prever uma interface explícita de execução do instalador.

Opções aceitáveis:

- comando CLI após a instalação
- `npm exec` / `npx` com preset informado
- variável de ambiente para automação em pipeline

O importante é que a seleção de assets fique declarativa e auditável.

## Validações obrigatórias

### Validações funcionais

- copiar somente os assets do preset informado
- preservar estrutura de diretórios
- suportar seleção manual por include/exclude
- gerar saída clara com o que foi instalado

### Validações técnicas

- executar em uma pasta temporária de teste
- cobrir casos de arquivo único e diretório inteiro
- cobrir conflito de arquivo existente
- cobrir preset inexistente
- cobrir caminho inválido ou asset ausente

## Critérios de aceite

- O pacote pode ser instalado via npm sem etapas manuais complexas.
- O fluxo suporta pelo menos um preset funcional, como `cucumber`.
- O preset `cucumber` instala apenas o agente e a skill definidos no manifesto.
- O usuário consegue executar uma instalação seletiva sem copiar a árvore inteira da `.github`.
- O instalador informa claramente o que foi copiado e o que foi ignorado.
- Existe proteção contra sobrescrita acidental de arquivos do projeto destino.

## Riscos e mitigação

- Risco: o usuário esperar que `npm install` faça tudo sozinho.
  - Mitigação: documentar claramente o fluxo recomendado e manter um comando explícito de scaffold.

- Risco: sobrescrita de arquivos já existentes no projeto alvo.
  - Mitigação: adicionar dry-run, confirmação e política de overwrite controlada.

- Risco: presets crescerem sem governança.
  - Mitigação: centralizar a definição em manifesto versionado e revisar novos presets como conteúdo governado.

- Risco: mistura de assets demais em um preset.
  - Mitigação: manter presets pequenos e orientados a caso de uso.

## Fases de implementação

### Fase 1: Fundação

- criar o pacote Node.js em TypeScript
- definir a interface da CLI
- criar o manifesto inicial de assets
- implementar o preset `cucumber`

### Fase 2: Motor de cópia

- resolver paths relativos ao pacote
- copiar arquivos e diretórios seletivamente
- proteger contra sobrescrita não desejada
- suportar dry-run

### Fase 3: Qualidade

- testes unitários do manifesto e do resolvedor de presets
- testes de integração em workspace temporário
- validação de compatibilidade com o layout real da `.github`

### Fase 4: Documentação

- atualizar o README principal com o fluxo de instalação
- documentar presets disponíveis
- registrar exemplos de uso para cada preset

## Entregáveis esperados

- pacote Node.js publicado para consumo por outros usuários
- comando de instalação/scaffold com preset
- manifesto versionado de assets e presets
- documentação de uso em `Install.md` e no `README.md`

## Próximo passo sugerido

Implementar o pacote com o preset `cucumber` como prova de conceito e validar o fluxo em um repositório de teste antes de expandir para outros presets.