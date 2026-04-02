# Engineering SDLC Governance Operating Model

## Purpose
This repository centralizes SDLC governance assets owned by Engineering. It defines standards, reusable instructions, agents, hooks, templates, and skills that guide how teams design, build, test, secure, release, and operate software.

## Objectives
- Standardize AI-assisted and non-AI-assisted engineering practices across squads
- Reduce variability in code quality, security posture, and delivery readiness
- Make approved engineering guidance reusable at scale
- Provide controlled rollout of SDLC assets into squad repositories

## Operating principles
1. Central definition, local execution
2. Reuse before reinvention
3. Security and compliance by default
4. Traceable changes with versioning and approvals
5. Incremental adoption by SDLC phase and product criticality

## Asset types
- Standards: enterprise engineering rules and principles
- Instructions: reusable development guidance per stack and concern
- Agents: focused roles for architecture, review, testing, security, and release
- Hooks: project automation entry points for validation and policy checks
- Skills: reusable task-oriented guidance organized by SDLC phase
- Templates: bootstrap assets for new services and repositories

## Adoption model
- This repository is the source of truth
- Templates consume approved subsets
- Product repositories receive baseline assets through template generation or sync automation
- Teams may extend locally for domain needs without violating enterprise controls

## Change governance
- Engineering Enablement curates content
- Platform Engineering governs rollout and automation
- DevSecOps approves security-sensitive changes
- Architecture approves structural and design guidance
