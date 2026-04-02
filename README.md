# Engineering SDLC Governance

Central repository owned by Engineering for SDLC governance, development standards, reusable instructions, agents, hooks, templates, examples, and enterprise skills.

## Purpose

This repository is the source of truth for how Engineering standardizes software delivery across the SDLC. It centralizes reusable guidance and automation assets that can be distributed to squad repositories and templates.

## Scope

- SDLC governance model
- Engineering standards and principles
- Reusable instructions by stack and concern
- Agents for review, architecture, testing, security, and release
- Hooks for repeatable validations and policy checks
- Skills organized by SDLC phase
- Templates and examples for service bootstrap

## Structure

- `governance/`: operating model, lifecycle, approvals, review checklists, and adoption metrics
- `standards/`: engineering principles and enterprise delivery standards
- `instructions/`: reusable instructions for languages, frameworks, infrastructure, testing, and compliance
- `agents/`: role-based agent definitions
- `hooks/`: reusable automation entry points for validation and readiness checks
- `skills/`: task-oriented assets grouped by SDLC phase
- `templates/`: baseline assets for new repositories and service archetypes
- `examples/`: examples of how to apply the governance assets
- `scripts/`: helper scripts for validation, packaging, and sync workflows

## Operating model

1. This repository is the central definition of approved SDLC assets.
2. Enterprise templates consume approved subsets from this catalog.
3. Squad repositories inherit or sync only what they need.
4. Local squad customization is allowed when it does not conflict with enterprise standards.
5. Security-sensitive and architecture-impacting assets require explicit review.

## Ownership

- Engineering Enablement: content curation and lifecycle
- Platform Engineering: automation, rollout, and repository sync
- DevSecOps: security and compliance review
- Architecture: approval of structural and design guidance

## Core conventions

- Every skill must include `SKILL.md`
- Every instruction, agent, and hook must have a documented purpose
- Security and compliance guidance must avoid exposing secrets or sensitive data
- Changes to enterprise assets must be versioned and traceable

## Suggested next steps

- Integrate the approved baseline into the enterprise service template
- Add sync automation to open pull requests in squad repositories
- Define adoption dashboards per SDLC phase, product, and squad
