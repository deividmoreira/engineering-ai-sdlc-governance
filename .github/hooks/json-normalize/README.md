# json-normalize — normalização de BOM/CRLF no pre-commit

Rede de segurança do passo `15` da cadeia de pre-commit (ver
[docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md](../../../docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md)):
remove BOM UTF-8 inicial e todo CR (`\r`) dos arquivos JSON do framework que
estiverem staged, antes de deixar o commit prosseguir para o DoD Gate.

## O que é monitorado

- `.1flow/metrics/*.json` (telemetria de uso de IA)
- `docs/reports/dod/*.json` (relatório do agente `fiserv-dod`)

Nenhum outro arquivo é tocado.

## Comportamento

1. Lista os arquivos staged (`git diff --cached`) que casam com os globs acima.
2. Para cada um, se já estiver limpo (sem BOM e sem CR), não faz nada.
3. Se o arquivo tiver **alterações não staged** (working tree diferente do
   índice), **não normaliza** — apenas avisa em stderr e orienta rodar
   `1flow-sdlc doctor --fix` depois de resolver a edição em andamento. Isso
   evita stagear uma mudança que o usuário ainda não decidiu incluir no commit.
4. Caso contrário, remove BOM/CR do arquivo em disco e faz `git add` do
   resultado.
5. Se `jq` estiver disponível, valida o resultado (`jq empty`); se a
   normalização produzir um JSON inválido, reverte para o conteúdo original e
   avisa — nunca deixa um artefato corrompido no índice.

**Sempre termina com `exit 0`** (fail-open) — nunca bloqueia o commit, mesmo em
caso de erro de E/S ou de reversão.

## Bypass

```bash
SKIP_1FLOW_JSON_NORMALIZE=true git commit -m "..."
```

## Limitações conhecidas

- Depende de `.github/hooks/lib/platform.sh` (biblioteca de portabilidade
  compartilhada). Sem ela (instalação desatualizada), o normalizador não faz
  nada — rode `1flow-sdlc update --target .` para repará-la.
- Não normaliza arquivos com alterações não staged (ver item 3 acima) — use
  `1flow-sdlc doctor --fix` nesse caso.
- Não substitui a necessidade de os **writers** (agente DoD, telemetria)
  gravarem corretamente desde o início — é uma camada adicional, não a única.

## Testes

```bash
bash .github/hooks/json-normalize/test-normalize.sh
```
