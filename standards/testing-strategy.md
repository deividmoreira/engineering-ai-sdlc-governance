# Testing Strategy

## Principles
- Prioritize business-critical test coverage
- Keep unit tests fast and deterministic
- Use integration tests for boundaries and contracts
- Prefer contract tests for service interoperability
- Test data must avoid sensitive production data

## Quality expectations
- New code should include automated tests where appropriate
- Test failures must block promotion to higher environments
- Test evidence should be traceable in CI/CD
