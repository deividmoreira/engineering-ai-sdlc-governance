# 1Flow Usage Telemetry — extract-subagents.jq
#
# Distills structural subagent invocation events from the Copilot transcript
# (GitHub.copilot-chat/transcripts/<sessionId>.jsonl). Free-form arguments are
# deliberately ignored; only stable structural metadata is retained.

def validSlug: type == "string" and test("^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$");

[ .[]
  | select((.data.arguments.agentName? | type) == "string")
  | select(.data.toolCallId? | validSlug)
  | select(.id? | validSlug)
  | select((.parentId? == null) or (.parentId | validSlug))
  | select((.data.toolName? == null) or (.data.toolName | validSlug))
  | {
      eventId: .id,
      parentEventId: (.parentId // null),
      toolCallId: .data.toolCallId,
      toolName: (.data.toolName // null),
      agentName: .data.arguments.agentName,
      timestamp: (.timestamp // null),
      metricSource: "copilot-transcript",
      accountingScope: "unallocated",
      observedCredits: null,
      reconciliationStatus: "unreconciled",
      confidence: "none"
    }
]
| unique_by(.toolCallId)