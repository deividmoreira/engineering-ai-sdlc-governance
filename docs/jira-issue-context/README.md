# Contexto Jira sob demanda (`1flow-sdlc jira issue`)

## Propósito

O comando `1flow-sdlc jira issue <jira-id>` consulta, sob demanda, **somente a issue explicitamente solicitada** (task ou feature) no serviço `fiserv-core-jira`, alimentando o fluxo `fiserv-plan -> fiserv-implementation -> fiserv-dod` com contexto atualizado sem exigir um novo commit do arquivo de contexto de task versionado (`docs/contexts/task/`). Nenhuma busca de hierarquia (pais, filhos, épicos, comentários, anexos) é realizada — o escopo é sempre a issue única informada.

Esta página documenta a **funcionalidade do CLI**; nunca replica conteúdo de uma issue Jira real.

## Como funciona

```mermaid
flowchart TD
    A["1flow-sdlc jira issue PROJ-123"] --> B{"Chave no formato\nPROJETO-NUMERO?"}
    B -- não --> ERR1["exit != 0\n[validation] mensagem"]
    B -- sim --> C{"Cache local dentro\ndo TTL efetivo e\nsem --refresh?"}
    C -- sim --> D["source: cache\nfreshness: fresh\nrevalidated: false"]
    C -- não --> E["Consulta fiserv-core-jira\nPOST /api/jira/issues/search"]
    E -- sucesso --> F["source: live\nfreshness: fresh\nrevalidated: true\nAtualiza cache local"]
    E -- falha de rede/\ncircuito aberto --> G{"Cache existente\ndentro do teto\nde 24h?"}
    G -- sim --> H["source: cache\nfreshness: stale\nrevalidated: true"]
    G -- não --> ERR2["exit != 0\n[unavailable] mensagem"]
```

### Fluxo de decisão cache vs. rede

1. **Validação da chave**: formato público `PROJETO-NUMERO` (ex.: `PROJ-123`). ID numérico interno é rejeitado com erro `[validation]` explícito — nunca resolvido silenciosamente.
2. **Cache fresco suprime a rede** (ADR-0007): se existe entrada de cache local para `baseUrl + repo + worktree + branch + issue` dentro do TTL efetivo, o comando retorna imediatamente `source: "cache"`, `freshness: "fresh"`, `revalidated: false` — sem contatar o serviço.
3. **`--refresh`** ignora qualquer cache fresco e força a consulta de rede. Deve ser usado no **início de cada etapa** do fluxo SDLC (`fiserv-plan`, `fiserv-implementation`, `fiserv-dod`); chamadas subsequentes dentro da mesma etapa podem omitir a flag.
4. **`--max-age <segundos>`** sobrescreve o TTL padrão apenas para esta chamada (`--max-age 0` equivale a `--refresh`).
5. **Falha de rede ou circuito aberto**: o cache local serve como contingência (`source: "cache"`, `freshness: "stale"`, `revalidated: true` — a execução tentou rede, mas o resultado veio do cache), desde que a entrada não exceda o teto de 24h (`JIRA_CACHE_MAX_STALE_AGE_MS`). Além desse teto, o comando falha com erro `[unavailable]` em vez de servir dado potencialmente muito antigo.
6. **Circuit breaker** persistente por `baseUrl` evita martelar um `fiserv-core-jira` indisponível: abre após falhas consecutivas (threshold) e permanece em cooldown antes de tentar novamente (half-open).
7. **Limpeza best-effort** do cache local a cada invocação: remove entradas além do teto de idade (24h) e mantém no máximo 200 entradas, priorizando as mais recentes.

### Resiliência

| Mecanismo | Parâmetro | Valor padrão |
|---|---|---|
| Timeout de requisição | `JIRA_REQUEST_TIMEOUT_MS` | 10.000 ms |
| Tentativas máximas | `JIRA_MAX_ATTEMPTS` | 2 (apenas falha de transporte/429/502/503/504; a consulta é somente leitura) |
| TTL de cache fresco | `JIRA_CACHE_TTL_MS` | 15 min |
| Teto de idade para fallback de contingência | `JIRA_CACHE_MAX_STALE_AGE_MS` | 24 h |
| Máximo de entradas de cache retidas | `JIRA_CACHE_MAX_ENTRIES` | 200 |
| Threshold do circuit breaker | `JIRA_BREAKER_FAILURE_THRESHOLD` | 3 falhas consecutivas |
| Cooldown do circuit breaker | `JIRA_BREAKER_COOLDOWN_MS` | 60 s |

Nenhum desses parâmetros é configurável via variável de ambiente nesta versão — são constantes internas do módulo `app/src/jira/config.ts`, documentadas aqui para referência operacional.

### Confiança TLS (CA corporativa embutida)

O `fiserv-core-jira` roda em OpenShift `*.fiserv.one`, com certificado emitido pela PKI interna (**First Data Root CA** → **First Data Issuing CA 01**), que não está no bundle de CAs públicas do Node.js. O Node também não lê o Keychain do macOS nem o store do Windows. Para que o desenvolvedor não precise configurar nada, este client (e qualquer outro client HTTP do CLI, ver abaixo) usa um transporte `node:https` com trust store **escopado só às próprias requisições**, nunca alterando o TLS global do processo:

| Origem | Observação |
|---|---|
| CAs públicas do Node (`tls.rootCertificates`) | Sempre |
| CA corporativa embutida (`FISERV_CORPORATE_ROOT_CAS` em `app/src/utils/corporateTlsTransport.ts`) | Certificado público, válido até 2038-11-05, fingerprint SHA-256 documentado no código |
| `NODE_EXTRA_CA_CERTS` (ex.: Zscaler) | Reincluído explicitamente, porque um `ca` explícito substitui o store padrão. Arquivo ausente/ilegível é ignorado (fail-open) |
| Store do sistema operacional (`tls.getCACertificates("system")`) | Somente em versões do Node que expõem a API; ignorado se indisponível |

A validação de certificado continua **sempre ativa** — não existe opção para desabilitá-la. Se a PKI do serviço mudar novamente, o erro `[unavailable]` informa o código TLS (ex.: `UNABLE_TO_GET_ISSUER_CERT_LOCALLY`). Como contorno, aponte `NODE_EXTRA_CA_CERTS` para um bundle PEM com a nova CA e atualize `FISERV_CORPORATE_ROOT_CAS` em uma nova versão do CLI.

**Módulo compartilhado (`app/src/utils/corporateTlsTransport.ts`)**: a CA corporativa, o trust store e o transporte HTTP(S) não são exclusivos do Jira — qualquer client HTTP novo do CLI deve importar `buildCorporateTrustStore`/`createCorporateTransport` em vez de reimplementar a lógica de confiança TLS. O cliente do registry npm (`app/src/update/registryClient.ts`) já reaproveita esse módulo: usa o `fetch` global normalmente e, só se a falha for de confiança TLS (`isTlsTrustError`), tenta novamente uma vez com o transporte corporativo antes de cair no fallback `npm view`.

## Configuração (variáveis de ambiente)

Nunca via argumento de linha de comando — apenas via ambiente:

| Variável | Obrigatória | Descrição |
|---|---|---|
| `ONEFISERV_AI_FLOW_JIRA_BASE_URL` | Não | URL base do serviço `fiserv-core-jira` (incluindo context-path, ex.: `https://jira.onefiserv.net/fiserv-core-jira`). Se ausente ou vazia, o CLI usa o padrão embutido `https://appdeveng-cat-app.apps.hbosxpftsm0001.fiserv.one/fiserv-core-jira` (ambiente CAT). Deve usar HTTPS; HTTP só é aceito para `localhost`/`127.0.0.1`/`::1` em desenvolvimento — o padrão embutido já respeita essa regra |
| `ONEFISERV_AI_FLOW_JIRA_TOKEN` | Não | Credencial somente-leitura, se o serviço exigir. Nunca logada, nunca aceita via argv |

Precedência: variável de ambiente definida e não vazia > padrão embutido (`JIRA_DEFAULT_BASE_URL` em `app/src/jira/config.ts`). Defina a variável para apontar para outro ambiente (produção, staging ou um serviço local):

**Transparência do default (ADR-0008)**: o mesmo valor padrão vale para qualquer ambiente de uso do CLI — não há detecção automática de dev/CAT/produção. Toda vez que o padrão é usado (variável ausente/vazia), o envelope de resposta inclui um aviso explícito em `warnings` (visível em texto e `--json`), nomeando a variável e a URL efetivamente usada — nunca um uso silencioso.

```bash
export ONEFISERV_AI_FLOW_JIRA_BASE_URL="https://jira.onefiserv.net/fiserv-core-jira"
export ONEFISERV_AI_FLOW_JIRA_TOKEN="<credencial-somente-leitura>"   # opcional
```

## Uso

```bash
# Saída textual legível
npx 1flow-sdlc jira issue PROJ-123

# Saída JSON (consumo por agentes/automação)
npx 1flow-sdlc jira issue PROJ-123 --json

# Início de etapa do fluxo SDLC: força revalidação contra o Jira
npx 1flow-sdlc jira issue PROJ-123 --refresh --json

# Janela de frescor customizada para esta chamada
npx 1flow-sdlc jira issue PROJ-123 --max-age 300 --json
```

## Formato do envelope de resposta

```jsonc
{
  "source": "live",            // "live" | "cache"
  "requestedKey": "PROJ-123",
  "issue": {
    "key": "PROJ-123",
    "fields": {
      "summary": "...",
      "description": "...",
      "status": "...",
      "issueType": "...",
      "updated": "2026-09-23T10:00:00.000Z"
    }
  },
  "fetchedAt": "2026-09-23T10:00:05.123Z",
  "freshness": "fresh",        // "fresh" | "stale"
  "contentHash": "sha256:...",
  "warnings": [],
  "ageSeconds": 0,
  "revalidated": true          // false só quando cache fresco suprimiu a chamada de rede
}
```

Campos de `fields` podem vir `null` quando ausentes na issue — nunca são inferidos ou preenchidos com valor fictício.

`summary`/`description` frequentemente vêm renderizados em HTML pelo Jira upstream. O CLI detecta marcação HTML real (heurística conservadora, sem falso positivo em texto simples com `<`/`>` soltos) e converte para texto plano uma única vez, no ponto de normalização (`app/src/jira/htmlToText.ts` + `normalize.ts`), preservando quebras de parágrafo/lista como novas linhas. O envelope de resposta nunca expõe marcação HTML bruta — os agentes consumidores sempre recebem texto simples.

### Códigos de erro (`JiraErrorCode`)

Erros terminam o comando com exit code diferente de zero e mensagem `[código] mensagem` em `stderr`:

| Código | Situação |
|---|---|
| `config` | Variável de ambiente ausente/inválida |
| `validation` | Chave fora do formato `PROJETO-NUMERO` |
| `auth` | Falha de autenticação/autorização no serviço |
| `not_found` | Issue não encontrada — inclui HTTP 404 e HTTP 400 (observado em ambiente real: o Jira upstream rejeita a JQL com 400 quando a chave não resolve, em vez de devolver lista vazia; o CLI trata isso como issue inexistente, nunca como falha transiente de serviço) |
| `contract` | Resposta fora do contrato esperado (chave divergente, múltiplos resultados, schema inválido) |
| `unavailable` | Rede indisponível/circuito aberto e sem cache dentro do teto de contingência |

## Como os agentes SDLC usam isso

- `fiserv-plan`, `fiserv-implementation` e `fiserv-dod` consultam `1flow-sdlc jira issue <chave> --refresh --json` **no início de cada etapa**, forçando revalidação. Chamadas subsequentes dentro da mesma etapa podem aceitar cache fresco (sem `--refresh`).
- A precedência de contexto (chave Jira explícita > contexto de arquivo versionado > fallback legado) está documentada em `.github/skills/task-context-discovery/SKILL.md`, seção "Precedência com contexto Jira sob demanda".
- Mudança de `contentHash` entre uma consulta anterior aprovada e uma nova consulta é reportada como **potencial drift** de escopo para o usuário/agente decidir realinhar o plano — nunca aplicada automaticamente.
- Agentes podem registrar metadados da última consulta (chave, `fetchedAt`, `contentHash`, `source`) em `/memories/session/` para decidir quando usar `--refresh` — nunca o conteúdo da issue. O CLI não escreve nessa memória.
- O campo `revalidated` deve sempre ser verificado antes de um gate aprovar contra critérios do Jira: `false` indica que a execução não tentou contato de rede.

## Limites de escopo (o que este comando NÃO faz)

- Não busca hierarquia (pais, filhos, épicos, tasks relacionadas), comentários ou anexos
- Não escreve no Jira (somente leitura)
- Não substitui o arquivo de contexto de task versionado — ele permanece como fallback explícito
- Não persiste payload bruto (reporters, assignees, campos não normalizados) no cache local

## Referências

- [ADR-0006 — Contexto Jira sob demanda via `1flow-sdlc jira issue`](../adr/0006-contexto-jira-sob-demanda-no-cli.md)
- [ADR-0007 — Frescor de cache por TTL no contexto Jira sob demanda](../adr/0007-frescor-cache-jira-sob-demanda.md)
- [ADR-0008 — URL padrão para o serviço `fiserv-core-jira` em `jira issue`](../adr/0008-url-padrao-fiserv-core-jira.md)
- [Install-doc.md — seção "Contexto Jira sob demanda"](../../app/docs/Install-doc.md#contexto-jira-sob-demanda-jira-issue)
- [docs/agents/README.md — seção "Contexto Jira sob demanda"](../agents/README.md#contexto-jira-sob-demanda-1flow-sdlc-jira-issue)
- `.github/skills/task-context-discovery/SKILL.md` — precedência e política de frescor por etapa
- `app/src/jira/` — implementação (`types`, `keyValidation`, `config`, `normalize`, `client`, `circuitBreaker`, `cache`, `gitIdentity`, `getIssueContext`, `format`, `driftCheck`)
