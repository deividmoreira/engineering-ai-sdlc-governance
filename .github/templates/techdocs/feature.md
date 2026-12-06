# TechDoc de feature e índice

### TechDoc Feature (`docs/{slug}/README.md`)

````markdown
# {Nome da Feature}

## Propósito
[O que faz, qual problema resolve, qual domínio atende]

## Como funciona
[Fluxo técnico em prosa — sem código, com referências a arquivos e funções-chave]

## Arquitetura

> ⚠️ **Esta seção é obrigatória.** Inclua ao menos um diagrama Mermaid representando o fluxo principal.

### Diagrama de componentes

```mermaid
graph TD
    A["Componente A"] --> B["Componente B"]
    B --> C[("Banco / Fila")]
    B --> D["Serviço Externo"]
```

### Diagrama de sequência (fluxo principal)

```mermaid
sequenceDiagram
    actor User
    participant API
    participant Service
    participant Repository
    participant External

    User->>API: POST /api/...
    API->>Service: process(request)
    Service->>Repository: save(entity)
    Service->>External: call(data)
    External-->>Service: response
    Service-->>API: result
    API-->>User: 201 Created
```

## Endpoints REST novos ou alterados
| Método | Path | Descrição | Auth | Response |
|--------|------|-----------|------|----------|
| POST | /api/... | ... | Bearer | 201 / 400 |

## Regras de negócio

> Se este Component pertence a um APM com `docs/context/` (link no `AGENTS.md` do repositório), **não crie um novo ID aqui**: liste as RN afetadas por esta feature e aponte para a jornada correspondente — a definição completa fica no contexto do APM, atualizado via handoff para `fiserv-context-discovery` (`Foco: regras`). Sem APM associado, use o cartão abaixo com IDs locais da feature. Formato completo: `.github/skills/business-rules-extraction/SKILL.md`.

| RN | Nome | Tipo | Criticidade | Confiança | Rastreabilidade técnica |
|---|---|---|---|---|---|
| RN-{NNN} | {nome} | {tipo} | {criticidade} | `[C\|I\|X\|O]` | `{Classe}#{método} — {arquivo}:{linha}` |

### Em linguagem de negócio
{1 a 3 frases por regra nova/alterada, sem jargão técnico}

### Condições e resultado
| Condição | Resultado | Código/mensagem |
|---|---|---|
| {condição} | {resultado} | {código/mensagem, se houver} |

## Categoria (Obrigatório Para SQL e PL/SQL)
|---------------------------------------------------------------------------------|
|[-] Categoria: Utilitários                                                       |
|---------|-----------------------------------------------------------------------|
| Package | Procedure/Function | Tipo | Descrição |
|---------|-------------------|------|-----------|
| `BW_BUILD_SETUP` | `PRC_BUILD_SETUP` | Procedure | Criação de service contracts |
|---------------------------------------------------------------------------------|
|[-] Categoria: EDI                                                               |
|---------|-----------------------------------------------------------------------|
| Package | Procedure/Function | Tipo | Descrição                                 |
|---------|-------------------|------|--------------------------------------------|
| `BW_EXTRATO_EDI_VENDA` | N/A | N/A | Processa um arquivo EDI Venda              |
|---------------------------------------------------------------------------------|
| `BW_EXTRATO_EDI_PAGTO` | N/A | N/A | Processa um arquivo EDI Pagamento          |
|---------------------------------------------------------------------------------|
|[+] Categoria: Alguel                                                            |
|---------------------------------------------------------------------------------|
|[+] Categoria: Cliente                                                           |
|---------------------------------------------------------------------------------|


### Packages PL/SQL novos ou alterados (se aplicável)

| Package | Procedure/Function | Tipo | Descrição |
|---------|-------------------|------|-----------|
| `BW_PAYMENT_PROC` | `prc_process_payment` | Procedure | Processa um pagamento |
| `BW_CLIENT_SERVICE_MAINTENANCE` | `fnc_validate_amount` | Function | Valida valor do pagamento |

> Detalhes completos: [docs/packages/bw_payment_proc.md](../packages/bw_payment_proc.md)

## Variáveis de ambiente
| Variável | Descrição | Obrigatória | Default |
|----------|-----------|-------------|---------|
| `VAR_NAME` | ... | Sim | — |

## Dependências externas
[Serviços, bancos, filas, APIs externas usadas por esta feature]

## Estrutura de dados principal
[Entidades / tabelas / schemas criados ou alterados — descrever campos críticos]

## Observabilidade
- **Logs**: [eventos emitidos, padrão GR-OPS-07 quando aplicável]
- **Health impact**: [afeta algum health check?]
- **SLO risk**: [baixo / médio / alto]

## Runbook
### Problema: {Sintoma comum}
**Causa provável**: ...
**Diagnose**: ...
**Remediação**: ...

## ADRs relacionadas
- [ADR-NNNN: Título](../../adr/NNNN-titulo.md)

## Changelog
- `YYYY-MM-DD` — [versão] — criação / alteração
````

### Index (`docs/index.md`)

```markdown
# TechDocs Index

| Feature | Slug | Data | Autor |
|---------|------|------|-------|
| [Nome da Feature](./slug/README.md) | `slug` | YYYY-MM-DD | AI SDLC |

## Packages PL/SQL (se aplicável)

| Package | Doc | Data | Autor |
|---------|-----|------|-------|
| [PKG_PAYMENTS](./packages/pkg_payments.md) | Inventário | YYYY-MM-DD | AI SDLC |
```
