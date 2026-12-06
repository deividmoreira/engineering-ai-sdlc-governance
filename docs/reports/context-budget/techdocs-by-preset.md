# Contexto por preset · TechDocs

Referência de comparação: `da83610e74e4` contra a extração dos templates do TechDocs. Apliquei o mesmo `1flow-sdlc context-budget --json` às duas árvores, cada uma com sua própria pasta `.github` e seu próprio manifesto. Veja o [procedimento de reprodução](../../../app/docs/Install-doc.md#medir-o-contexto-por-preset).

O corpo do `fiserv-techdocs.agent.md`, excluído o frontmatter, caiu de **73.380 para 16.913 bytes UTF-8** (**−77%**). Os nove recursos ficam em `.github/templates/techdocs/` e o agente indica quando abrir cada um.

| Preset | Corpos dos agentes antes (bytes) | Corpos dos agentes depois (bytes) | Delta (bytes) |
|---|---:|---:|---:|
| `all` | 268.400 | 211.933 | −56.467 |
| `backend-java` | 163.140 | 106.673 | −56.467 |
| `bankworks` | 158.394 | 101.927 | −56.467 |
| `cucumber` | 155.137 | 98.670 | −56.467 |
| `frontend-react` | 21.409 | 21.409 | 0 |
| `qa` | 123.724 | 67.257 | −56.467 |
| `zephyr-qtest-migration` | 4.997 | 4.997 | 0 |

Os totais somam os corpos disponíveis no catálogo de cada preset. O contexto por sessão depende de quais agentes e recursos o Copilot carrega. Bytes de arquivos servem para acompanhar mudanças no repositório. Tokens, latência e créditos por tarefa precisam de medição no cliente.
