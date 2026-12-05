---
name: coverage-enforcement
description: Garantir e monitorar cobertura de testes ≥ 90% por stack e tipo.
category: test
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Garantir que a cobertura de testes atinja e mantenha a meta de ≥ 90%, com distribuição adequada entre unitários (≥ 70%), integração (≥ 20%) e e2e/contrato (≥ 10%).

# Quando usar

- Ao revisar relatório de cobertura antes de merge
- Ao configurar quality gates de cobertura no pipeline
- Ao avaliar se exceções de cobertura são válidas
- Ao diagnosticar queda de cobertura

# Instruções

1. Verifique cobertura total ≥ 90% no relatório (JaCoCo, Istanbul, coverage.py)
2. Confirme delta coverage ≥ 90% para código novo ou alterado
3. Valide distribuição: ≥ 70% unitários, ≥ 20% integração, ≥ 10% e2e/contrato
4. Verifique exclusões configuradas corretamente (DTOs, config, main, código gerado)
5. Confirme que exclusões não escondem código sem teste (ex: classes com lógica)
6. Valide que coverage gate está habilitado no pipeline (bloqueante)
7. Para queda de cobertura: identifique os arquivos sem cobertura
8. Oriente criação de testes priorizando lógica de negócio crítica
9. Confirme que SonarQube está configurado com coverage gate
10. Verifique que relatório de cobertura é publicado como artifact no CI

# Checklist de verificação

- [ ] Cobertura total ≥ 90%
- [ ] Delta coverage ≥ 90%
- [ ] Distribuição: ≥ 70% unitários, ≥ 20% integração, ≥ 10% e2e/contrato
- [ ] Exclusões configuradas e justificadas
- [ ] Coverage gate habilitado no pipeline (bloqueante)
- [ ] Relatório publicado como artifact
- [ ] SonarQube com coverage gate configurado
- [ ] Sem `@Disabled` / `xit` / `skip` sem issue de tracking

# Ferramentas por stack

| Stack | Ferramenta | Relatório | Configuração CI |
|-------|-----------|-----------|-----------------|
| Java | JaCoCo | XML (para SonarQube) | Maven/Gradle plugin |
| Node.js | Istanbul/nyc | lcov (para SonarQube) | Jest `--coverage` |
| Python | coverage.py + pytest-cov | XML (para SonarQube) | `pytest --cov` |

# Exclusões válidas

Código que pode ser excluído do cálculo de cobertura:
- DTOs puros (apenas getters/setters, sem lógica)
- Classes de configuração (beans, profiles, config)
- Main class / entry point
- Código gerado automaticamente (MapStruct, Lombok, Protobuf, OpenAPI codegen)
- Migrations de banco de dados

Código que NÃO pode ser excluído:
- Services com lógica de negócio
- Validators
- Mappers com lógica de transformação
- Error handlers
- Middleware/Filters

# Exemplos

## Bom: configuração JaCoCo com exclusões corretas
```xml
<configuration>
  <excludes>
    <exclude>**/dto/**</exclude>
    <exclude>**/config/**</exclude>
    <exclude>**/Application.class</exclude>
    <exclude>**/generated/**</exclude>
  </excludes>
</configuration>
```

## Ruim: exclusão que esconde código sem teste
```xml
<configuration>
  <excludes>
    <exclude>**/service/**</exclude>  <!-- Escondendo services sem teste! -->
    <exclude>**/controller/**</exclude>
  </excludes>
</configuration>
```

# Escalation

- Cobertura < 90%: [BLOCKING] — criar testes antes de merge
- Exclusão de service/controller: [BLOCKING] — exclusão inválida
- Queda > 5% em uma PR: [BLOCKING] — investigar causa
- Exceção temporária: via `governance/exception-process.md` (máximo 30 dias)

# Referências

- `.github/instructions/testing-strategy.md` — estratégia e pirâmide de testes
- `.github/instructions/quality-gates.md` — metas numéricas
- `.github/instructions/guardrails.md` — GR-QUA-01 (cobertura ≥ 90%)
- `.github/instructions/testing.instructions.md` — instruções de teste
- `ci-hooks/coverage-gate.sh` — hook de enforcement
