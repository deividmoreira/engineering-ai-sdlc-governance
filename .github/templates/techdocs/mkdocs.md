# Configuração do MkDocs

## mkdocs.yml — geração quando ausente (obrigatório para o Backstage exibir o TechDocs)

O plugin `techdocs-core` do Backstage só constrói e exibe o TechDocs de um componente se existir um `mkdocs.yml` válido na raiz do repositório (par do `backstage.io/techdocs-ref` já declarado no `catalog-info.yml`). Sem ele, o componente aparece no catálogo mas a aba "Docs" fica vazia/erro, mesmo com `docs/` completo.

**Verifique a raiz do projeto antes de qualquer outra etapa de `docs/`:**

1. **`mkdocs.yml` existe** → apenas adicione/ajuste as entradas de `nav` necessárias (feature nova, `architecture/`, `packages/` PL/SQL, ADR). Nunca reescreva o arquivo inteiro nem remova entradas de nav existentes.
2. **`mkdocs.yml` não existe** → **gere o arquivo do zero** com o template abaixo, antes de prosseguir. Esta etapa nunca é opcional/condicional — "não encontrei mkdocs.yml" não é motivo para pular a navegação do TechDocs.

### Como obter `{repo-nome}` / `{gitlab-url}` / `{branch-ref}`

Nesta ordem de preferência:
1. Se `catalog-info.yml` já existir e tiver `backstage.io/source-location` ou `gitlab.com/project-slug` preenchidos, reutilize o mesmo valor para consistência entre os dois arquivos.
2. Caso contrário, leia `.git/config` (`[remote "origin"] url = ...`) para extrair a URL do repositório.
3. Se nenhuma fonte estiver disponível, use `#tool:vscode/askQuestions` para perguntar a URL do repositório — nunca invente um placeholder no arquivo final.
4. **Branch atual (`{branch-ref}`)**: resolva pelo protocolo de `.github/skills/environment-preflight/SKILL.md` — se este agente foi invocado como subagente (ex.: Etapa 7 do `fiserv-dod`), use a branch recebida na linha `Branch:` do prompt de delegação; caso contrário (uso direto pelo usuário), leia `.git/HEAD` (`ref: refs/heads/{branch}`), sem depender de terminal. Considere branch default apenas `main` ou `master` (confira qual delas o repositório usa); qualquer outra branch (`feature/*`, `bugfix/*`, etc.) é tratada como **não mesclada**.

### ⚠️ Consistência obrigatória entre `techdocs-ref` e a branch de trabalho

O Backstage busca `docs/`/`mkdocs.yml` exatamente na referência declarada em `backstage.io/techdocs-ref`. Se este agente criar/atualizar esses arquivos numa branch de feature ainda não mesclada, mas `techdocs-ref` apontar para a URL "nua" do repositório (que resolve para a branch default, normalmente `main`), o build do TechDocs falha com `ENOENT: no such file or directory, scandir '.../docs'` — a branch default ainda não tem os arquivos recém-criados.

A correção **não** é qualificar `techdocs-ref` com `/-/tree/{branch-ref}`: o leitor de GitLab do Backstage resolve esse ref via archive da API, que é **ambíguo quando o nome da branch contém `/`** (ex.: `feature/backstage-integration`) — ele interpreta o primeiro segmento como o ref e o restante como path, e a chamada falha com `404 Not Found: Failed to read tree (archive) from .../-/tree/feature/backstage-integration`. Como praticamente toda branch de feature/bugfix/hotfix neste padrão usa `/`, **nunca** qualifique `techdocs-ref`/`source-location`/`edit-url`/`edit_uri` com a branch atual.

**Regra**:
- `techdocs-ref`, `source-location` e `edit-url` sempre apontam para a branch default (`main`/`master`) — nunca para `{branch-ref}`, mesmo durante o desenvolvimento em uma branch de feature.
- Isso significa que o TechDocs só renderiza corretamente no Backstage **depois** que `mkdocs.yml`/`docs/`/`catalog-info.yml` forem mesclados em `main`. Deixe isso explícito no relatório final do agente.
- Para validar o conteúdo **antes** do merge, recomende rodar localmente `npx @techdocs/cli generate --no-docker && npx @techdocs/cli serve` (ou equivalente) em vez de depender do Backstage apontando para a branch de feature.

### Template de `mkdocs.yml`

```yaml
site_name: {Nome legível do projeto}
site_description: >-
  {Descrição objetiva do projeto — mesma usada no README.md raiz, máximo 3 linhas}
site_author: {Squad/equipe responsável}
docs_dir: docs
repo_url: {gitlab-url-raiz-sem-tree}
repo_name: {repo-nome}
edit_uri: -/edit/main/docs/

theme:
  name: material

plugins:
  - techdocs-core

nav:
  - Overview: index.md
  - Arquitetura: architecture/README.md
  # Para PL/SQL, adicionar também:
  # - Packages: packages/README.md
  - Features:
      - {Nome da feature atual}: {feature-slug}/README.md
```

- `nav` inicial deve conter, no mínimo: `Overview` (`index.md`), `Arquitetura` (`docs/architecture/README.md`, se esta etapa também o criou) e a entrada da feature atual sendo documentada — nunca gerar o arquivo com `nav` vazio.
- Se o projeto já tiver outras pastas em `docs/` (ex.: `onboarding/`, `adr/`, `api-reference/`), inclua-as no `nav` inicial em vez de deixá-las órfãs de navegação.
- Após gerar, confirme que `catalog-info.yml` tem `backstage.io/techdocs-ref: url:{gitlab-url-raiz-sem-tree}` no Component correspondente, **sempre apontando para a branch default** (ver "⚠️ Consistência obrigatória entre techdocs-ref e a branch de trabalho" acima — nunca qualificar com a branch de feature atual) — se estiver ausente, adicione (ver template de Component acima). Informe no relatório final que o TechDocs só renderiza no Backstage após o merge para a branch default.
