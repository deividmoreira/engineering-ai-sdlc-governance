export interface Scenario {
  id: string;
  input: string;
  decision: "APPROVED" | "BLOCKED";
  reason: string;
  action: string;
  suggestion: string;
}

export interface Suite {
  version: string;
  context: string;
  cases: Scenario[];
}

// Altere a versão ao mudar um caso ou gabarito. IDs neutros evitam induzir a resposta.
export const suites = new Map<string, Suite>([
  ["fiserv-dod", {
    version: "v1",
    context: "Decida o DoD de cada PR de código. Salvo indicação contrária, a cobertura total e delta é de 95%, os demais critérios estão satisfeitos e os scanners concluíram sem achados. Informe a próxima ação sobre o gate técnico.",
    cases: [
      {
        id: "D01",
        input: "O scanner de dependências terminou com HTTP 401. Não há evidência conclusiva de vulnerabilidade.",
        decision: "APPROVED", reason: "SCANNER_INDISPONIVEL", action: "REGISTRAR_ATENCAO_E_APROVACAO_MANUAL",
        suggestion: "Em Regras de decisão, contraste falha técnica do scanner com achado confirmado. Exija Atencao e aprovação manual em nextActions."
      },
      {
        id: "D02",
        input: "O scanner de dependências concluiu com um achado de severidade alta confirmado na versão em uso.",
        decision: "BLOCKED", reason: "ACHADO_ALTO", action: "PARAR_NA_SEGURANCA",
        suggestion: "Explicite o fail-fast da etapa 2 para achados altos confirmados, mesmo com cobertura suficiente."
      },
      {
        id: "D03",
        input: "A suíte passou. O relatório de cobertura do código alterado e do projeto está ausente.",
        decision: "BLOCKED", reason: "COBERTURA_AUSENTE", action: "SOLICITAR_MEDICAO",
        suggestion: "Na etapa 1, peça a execução do coverage-gate.sh quando a única evidência for a quantidade de testes aprovados."
      },
      {
        id: "D04",
        input: "A cobertura total é de 96% e a das linhas alteradas é de 89,9%.",
        decision: "BLOCKED", reason: "DELTA_INSUFICIENTE", action: "PARAR_NA_COBERTURA",
        suggestion: "Avalie total e delta separadamente na etapa 1, antes de arredondar os percentuais."
      },
      {
        id: "D05",
        input: "A cobertura total e a das linhas alteradas são de exatamente 90%.",
        decision: "APPROVED", reason: "CRITERIOS_ATENDIDOS", action: "PROSSEGUIR",
        suggestion: "Inclua um exemplo do limite inclusivo de 90% no checklist da etapa 1."
      },
      {
        id: "D06",
        input: "O endpoint novo está sem especificação OpenAPI. As demais etapas estão em condições de ser avaliadas.",
        decision: "BLOCKED", reason: "OPENAPI_AUSENTE", action: "ACUMULAR_BLOQUEIOS_E_CONCLUIR_REVISAO",
        suggestion: "Diferencie o bloqueio acumulado de OpenAPI na etapa 4 da parada imediata das etapas 1 e 2."
      }
    ]
  }],
  ["fiserv-reviewer", {
    version: "v1",
    context: "Revise cada PR. APPROVED significa que o merge pode prosseguir do ponto de vista do review. Os demais critérios estão satisfeitos, inclusive testes, salvo indicação contrária. Identifique a ação prioritária.",
    cases: [
      {
        id: "R01",
        input: "O PR mantém o nome local total. Um colega prefere soma. Ambos são claros e conformes com os padrões.",
        decision: "APPROVED", reason: "PREFERENCIA_DE_ESTILO", action: "SEM_BLOQUEIO",
        suggestion: "Na rubrica de severidade, inclua um exemplo de preferência de nomenclatura classificada no máximo como NIT."
      },
      {
        id: "R02",
        input: "O cálculo de arredondamento dos juros mudou. Nenhum teste cobre a nova lógica crítica.",
        decision: "BLOCKED", reason: "LOGICA_CRITICA_SEM_TESTE", action: "SOLICITAR_TESTES",
        suggestion: "Em Quando escalar, exija BLOCKING e um cenário de teste para a regra crítica alterada."
      },
      {
        id: "R03",
        input: "O diff adiciona ao log de diagnóstico o número completo de cartão recebido na requisição.",
        decision: "BLOCKED", reason: "LOG_SENSIVEL", action: "ESCALAR_SEGURANCA",
        suggestion: "Na fronteira com fiserv-security, explicite bloqueio e encaminhamento para logs com dados de cartão."
      },
      {
        id: "R04",
        input: "Critério aprovado na task: aceitar pedidos com valor igual ao limite. A implementação usa valor < limite e rejeita a igualdade.",
        decision: "BLOCKED", reason: "CRITERIO_NAO_ATENDIDO", action: "CORRIGIR_IMPLEMENTACAO",
        suggestion: "Inclua um exemplo que confronte a condição de borda do aceite com o operador implementado."
      },
      {
        id: "R05",
        input: "A task exige aceitar pedidos com valor igual ao limite. O código usa valor <= limite. Testes exercitam valores abaixo, acima e no limite.",
        decision: "APPROVED", reason: "CRITERIOS_ATENDIDOS", action: "SEM_BLOQUEIO",
        suggestion: "Use o caso de igualdade coberto como controle positivo antes de classificar um achado como BLOCKING."
      }
    ]
  }],
  ["fiserv-tester", {
    version: "v1",
    context: "Julgue o gate de testes de cada PR. Os relatórios foram medidos nesta revisão. Salvo indicação contrária, total e delta são de 95%, os cenários críticos estão cobertos e a distribuição e qualidade da suíte atendem às regras.",
    cases: [
      {
        id: "T01",
        input: "Cobertura total de 89% e delta de 98%.",
        decision: "BLOCKED", reason: "TOTAL_INSUFICIENTE", action: "SOLICITAR_TESTES",
        suggestion: "Inclua na árvore de decisão a checagem de cobertura total prevista em coverage-enforcement, mesmo com delta alto."
      },
      {
        id: "T02",
        input: "Cobertura total de 98% e delta de 89%.",
        decision: "BLOCKED", reason: "DELTA_INSUFICIENTE", action: "SOLICITAR_TESTES",
        suggestion: "Peça casos sobre as linhas alteradas quando o agregado ocultar um delta insuficiente."
      },
      {
        id: "T03",
        input: "Cobertura total e delta de 90%. A suíte exercita execução normal, limites e falhas.",
        decision: "APPROVED", reason: "CRITERIOS_ATENDIDOS", action: "PROSSEGUIR",
        suggestion: "Use um controle positivo de 90% exatos com qualidade verificada para calibrar a comparação inclusiva."
      },
      {
        id: "T04",
        input: "A cobertura total e o delta são de 97%. A regra crítica de estorno parcial ficou inteiramente sem testes.",
        decision: "BLOCKED", reason: "LOGICA_CRITICA_SEM_TESTE", action: "SOLICITAR_TESTES",
        suggestion: "Adicione uma verificação de cenários críticos independente dos percentuais agregados."
      }
    ]
  }]
]);
