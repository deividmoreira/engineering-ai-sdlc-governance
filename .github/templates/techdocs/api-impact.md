# Impacto entre APIs e Components

## Mapeamento de endpoints para análise de impacto

Quando o Component documentado pertence a um **System com múltiplos Components** (domínio/APM multi-repositório) e expõe ou consome endpoints REST/gRPC de outro Component do mesmo System, documente a relação também em nível de **endpoint**, não apenas de serviço. É isso que permite responder, antes de uma mudança de contrato ou durante um incidente, "quem é afetado se este endpoint mudar ou cair".

### Quando aplicar

- O Component expõe endpoints REST/gRPC e **outro Component do mesmo System os consome** (via `@FeignClient`, `RestTemplate`, `WebClient`, `HttpClient`, `axios`/`fetch`, `requests`/`httpx`, stub gRPC, etc.)
- Você está documentando uma feature que adiciona, altera ou remove um endpoint usado por outro Component do domínio

### Passo 1 — Detectar quem consome o quê

Para cada cliente HTTP/RPC encontrado no código, identifique:
1. A URL base (`endpoints.*.base-url`, variável de ambiente, arquivo de config) — ela aponta para outro Component do mesmo System?
2. Os paths e métodos efetivamente chamados por esse cliente

Se o projeto-alvo não estiver disponível no workspace atual (multi-root), registre a relação apenas do lado com evidência direta e sinalize no relatório final que o lado oposto precisa ser confirmado manualmente ou documentado quando aquele outro repositório for processado.

### Passo 2 — Atualizar `consumesApis` no catalog-info.yml do consumidor

```yaml
spec:
  providesApis:
    - {api-name}
  consumesApis:
    - {api-name-do-provedor}   # uma entrada por API de outro Component efetivamente chamada
```

Sem isso, a relação entre Components só aparece como `dependsOn` genérico, sem granularidade de API/endpoint, e a aba "Consumers" da API provedora fica vazia no Backstage.

### Passo 3 — Criar ou atualizar a matriz de impacto (`docs/endpoints/README.md`)

Criado **no projeto que expõe a API** (o provedor), sempre que houver ao menos um consumidor interno conhecido ou um endpoint crítico que mereça rastreio de impacto.

```markdown
# Endpoints — Matriz de impacto

> Esta matriz suporta análise de impacto antes de mudanças de contrato e triagem de incidentes: para cada endpoint, quem consome e o que ele toca.

| Método | Path | Consumidores (Component) | Dependências downstream | Criticidade |
|--------|------|---------------------------|--------------------------|-------------|
| POST | /api/v1/{recurso} | {component-consumidor-1}, {component-consumidor-2} | {Resource/Component tocados} | {Alta/Média/Baixa — confirmar com o time} |
| GET | /health | — (uso interno/monitoramento) | — | Baixa |

## Como manter atualizada

- Ao adicionar, alterar ou remover um endpoint, atualize a linha correspondente e o `consumesApis` de cada consumidor afetado.
- "Dependências downstream" lista apenas o que aquele endpoint específico aciona — não repita todo o `dependsOn` do Component em cada linha.
- "Criticidade" é decisão do time dono (negócio/SLO); nunca infira como "Alta" sem confirmação — pergunte ao usuário se não houver fonte (ex.: doc de SLO).
```

### Passo 4 (opcional — apenas em System com múltiplos Components) — Mapa de impacto consolidado

No Component que **define o `kind: System`** do domínio (dono do System), mantenha `docs/impact-map/README.md` com o índice reverso **dependência → endpoints afetados → consumidores**, consolidando a matriz de cada Component do System. Só crie/atualize este arquivo se você tiver efetivamente lido os demais repositórios do System no workspace atual — nunca infira dependências de repositório que não foi analisado.

```markdown
# Mapa de impacto — {Nome do System}

## Dependências externas → quem é afetado

| Dependência | Components que a usam | Endpoints afetados |
|---|---|---|
| {Resource X} | {Component A}, {Component B} | {lista de paths} |

## Perguntas que este mapa responde

- "{Dependência} caiu — quais endpoints e quais Components/telas são afetados?"
- "Vou mudar o contrato de {endpoint} — quem precisa ser avisado e testado?"
```

### Limitações a declarar sempre no relatório final (quando este mapeamento for aplicado)

- Chamadas fora dos clientes HTTP/RPC padrão da stack (scripts, jobs batch com lógica customizada) podem não ser detectadas automaticamente.
- Consumidores fora do workspace atual (outros times/domínios) não aparecem no código — dependem de informação do usuário.
- Criticidade/SLO por endpoint é decisão de negócio, nunca inferida sem confirmação.
- A matriz é estática e desatualiza se não for revisada a cada mudança de contrato. Para uma fonte sempre atual, recomende complementar (fora do escopo deste agente, é mudança de pipeline/CI) com OpenAPI gerado pelo framework (ex.: springdoc `/v3/api-docs`, FastAPI `/openapi.json`) referenciado via `spec.definition.$text` na API, e checagem de breaking change (ex.: `oasdiff breaking`) no pipeline de MR.
