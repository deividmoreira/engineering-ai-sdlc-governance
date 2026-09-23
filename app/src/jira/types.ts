export interface JiraIssueFields {
  summary: string | null;
  description: string | null;
  status: string | null;
  issueType: string | null;
  updated: string | null;
}

export interface JiraIssueContext {
  key: string;
  fields: JiraIssueFields;
}

export type JiraContextSource = "live" | "cache";
export type JiraContextFreshness = "fresh" | "stale";

export interface JiraIssueEnvelope {
  source: JiraContextSource;
  requestedKey: string;
  issue: JiraIssueContext;
  fetchedAt: string;
  freshness: JiraContextFreshness;
  contentHash: string;
  warnings: string[];
  ageSeconds: number;
  revalidated: boolean;
}

export type JiraErrorCode =
  | "config"
  | "validation"
  | "auth"
  | "not_found"
  | "contract"
  | "unavailable";

export class JiraCommandError extends Error {
  public readonly code: JiraErrorCode;

  constructor(code: JiraErrorCode, message: string) {
    super(message);
    this.name = "JiraCommandError";
    this.code = code;
  }
}
