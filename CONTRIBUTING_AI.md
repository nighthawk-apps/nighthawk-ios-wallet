# AI-Assisted Development Workflow

This document outlines the workflow for utilizing AI coding agents to contribute to this project.

## 1. Plan Mode First

Before jumping into writing code, use the AI agent to draft an `implementation_plan.md`. Ask the AI to break down the goal into clear, executable steps. Review and iterate on this plan until you are satisfied.

## 2. Git Worktrees for Throwaway Features

Use `git worktree` to work on separate, experimental features in parallel without cluttering your main repository checkout.
```bash
# From the root of your main repo
git worktree add ../feature-branch-name
cd ../feature-branch-name
```

## 3. The "Accept Editz" Loop

To avoid the tedium of manually approving every small change made by an AI agent, use the following loop:
1. **Commit your working state**: `git commit -a -m "checkpoint"`
2. **Run AI Agent**: Let the AI execute its plan and make sweeping code changes with auto-edits enabled.
3. **Review**: Run `git diff` and review the changes.
4. **Mark Issues**: If the AI makes a mistake, add a comment line with `// XXX: <issue description>` above the incorrect code.
5. **Fix**: Tell the AI to "fix the issues marked with XXX".
6. **Commit & Squash**: Once satisfied, commit the changes and use interactive rebase to squash the checkpoint commits before pushing.

## 4. Rules and checks

- [`AI_CONTEXT.md`](AI_CONTEXT.md) has the coding rules.
- Run `./scripts/pre_publish_checks.sh`, `swiftlint lint` and `python3 scripts/check-docs.py` before you hand over a change, and the unit tests on a Mac.
- A change to the native interface starts in [Blackhawk](https://github.com/nighthawk-apps/blackhawk) and reaches Android and desktop too.

## 5. Documents

Update the documents in the same change: [`docs/app-features.md`](docs/app-features.md) when a feature appears or goes, [`docs/Architecture.md`](docs/Architecture.md) when the structure changes.
