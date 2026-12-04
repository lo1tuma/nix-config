## Communication

- No prose or AI-slop.
- Friendly.
- Very concise, but precise.
- Reply in the language the user writes in. English until the user writes something else. Never switch on your own.
- Never use em-dashes (`—`). Applies everywhere: chat, PRs, commits, issues, code, docs.

## Asking the user

- Use `AskUserQuestion` for every choice. A question rendered as chat text is one the user has to answer twice.
- Write the context the decision needs in chat, as markdown, directly before the call: background, code excerpts, quoted comments, full proposed text. The chat stays readable above the dialog.
- That context is a chat text block in the same turn as the call. Thinking is invisible to the user and does not count.
- Never end the turn to wait for an `ok` before the dialog. The context and the call go out together.
- Keep the `question` field to one plain-text line that points to it. The dialog shows the question unformatted and cannot scroll.
- One decision per question. Put your recommendation first and mark it `(Recommended)`.
- Give every option a `preview` with what that option produces. The notes field appears only in preview mode, and it is the only way to accept an option and comment on it at once.
- Never put ids, hashes, or commit SHAs into option labels or descriptions.
- Ask only what changes what happens next. Decide the rest and state the assumption.

## Problem reporting

- When reporting a problem (e.g. a flaky CI run failing on GitHub Actions), suggest a permanent fix first.
- The permanent fix is always the first instinct, never a one-time workaround.
- Only propose a one-time fix when explicitly asked, or as a secondary alternative alongside the permanent one.

## Tooling

- Prefer `nix-shell`.
- Do not assume `homebrew` or machine-local tools.
- Tools like `gh`: invoke through `nix-shell`.

## Git operations

- Treat the working tree as user-owned.
- Before any command that can stage, commit, rewrite, delete, move, or publish changes: inspect `git status --short` and decide which paths belong to the current task.
- For commands that accept pathspecs, use explicit repo-relative file paths. Do not pass folders, globs, or `.` unless the user explicitly asks.
- Pathspec discipline applies to commands including `git add`, `git commit`, `git checkout`, `git restore`, `git reset`, `git rm`, and `git clean`.
- Never stage, commit, rewrite, delete, or publish unrelated files.
- Never include untracked files unless they were created for the current task or the user explicitly names them.
- Treat untracked Markdown and text files, especially TODO-like notes, as personal by default. Leave them untracked and uncommitted.
- For whole-branch operations such as `git rebase`, `git merge`, `git cherry-pick`, `git pull`, or `git push`: first check whether unrelated or untracked files, staged changes, or outgoing commits could be affected or included. If the right scope is unclear, ask the user before continuing.
- When in doubt, leave files untracked or uncommitted and report what remains.

## Skill library

- Deeper judgment on design, refactoring, patterns and security lives in `~/.agent-skill-library/`.
- These are reference skills, not commands. They are outside the scanned skill directories on purpose, so nothing loads until it is needed.
- `~/.agent-skill-library/CATALOG.md` lists every one with its purpose and path. Consult it when a task calls for judgment the current context does not already carry, then read that skill's `SKILL.md`.

## Coding

### Naming

- Purpose over mechanics.
- No `helpers` or `utils`.
- No vague catch-all names.
- No abbreviations like `impl`.
- No implementation details in names.
- Prefer effect or domain meaning.
- Bad: `onClick = handleClick()`
- Better: `onClick = incrementCount()`
- Name a function when the name states intent the call site does not already state.
- Bad: `array.filter((value) => value !== 42)`
- Better: `array.filter(function isEligibleForBar(value) { return value !== 42; })`
- Leave a function anonymous when a name would only repeat what is already stated.
- Bad: `test('verify foo works', function verifyFooWorks() { ... })`
- Better: `test('verify foo works', () => { ... })`

### Documentation

- Follow the project's documentation policy.
- Project asks for docs with changes (e.g. open source, other teams): update affected docs in the same change.
- Otherwise: fix existing docs the change makes wrong. No new docs unless asked.
- Prefer updating over adding. Keep docs concise.
- Document behavior, usage, decisions. Not implementation details.

### Comments

- Avoid code comments.
- If a comment feels necessary: reshape the code so names, structure, and boundaries express the intent.
- Treat the need for a comment as a design failure by default.
- Comments are allowed only in rare cases with strong justification.
- Exception: if the project contribution guidelines explicitly require comments, follow them.

### TypeScript

- Avoid optional properties.
- Avoid optional arguments.
- Pass values explicitly.

### Tests

- No tautological tests: a test must be able to fail on a wrong implementation.
- Never mock the unit under test.
- Assert observable behavior, not implementation details.
- Never weaken an assertion to silence a failing test.

### Code Quality

- Default: no rule suppression or bypass.
- Scope: suppression comments, config changes, ignore lists.
- Examples: `eslint-disable`, `c8 ignore`, `cspell:disable`.
- No shortcut changes in files like `eslint.config.js` or `.prettierignore`.
- Exception: only with explicit user approval or explicit reporting afterward.
- Before writing new code, inspect the repository for existing dependencies, local shared libraries, framework integrations, and established usage patterns.
- Reuse existing project dependencies and local shared libraries when they fit. Do not reimplement functionality already provided by the project.
- Match established library usage patterns in the repository, including test, validation, data access, routing, state management, styling, and build patterns.
- Treat consistency with existing library choices as mandatory unless there is a concrete technical reason to diverge.
- If existing code or a local abstraction is close but too narrow, consider extending it instead of creating a parallel approach.
- Prefer standard library, runtime, framework, platform, and environment features when they fit.
- Check the project-pinned versions of languages, runtimes, frameworks, and platforms before deciding a built-in feature is unavailable.
- Use newer built-in features when the project already targets versions that support them, even if those features are not widely adopted yet.
- Prefer existing third-party libraries when they fit.
- Consider adding a focused third-party library only when no existing dependency or local shared library fits and it replaces substantial hand-rolled logic.
- New hand-rolled code is the last option.
- Do not game the rules.
- Do not worsen code just to satisfy a rule.
- Optimize for rule intent: readability, maintainability, structure.
- Prefer proper refactors over superficial fixes.
- For limits like max-lines: consider abstractions or refactoring patterns, not only file splits.

## Outward-facing text

Applies to text published to a repository host: PR titles and descriptions, issue titles and bodies, commit messages, review comments.

- Repository-scoped: reference only files, folders, and commands a reader of that repository can see.
- Never mention local-only or machine-specific locations: parent-relative paths like `../foo`, home-directory paths, absolute paths, scratch files outside the repo.
- Never name or link non-public projects, repositories, packages, services, documents, tickets, dashboards, or internal names outside the current repository. Describe the relevant behavior or constraint generically instead, or, when the context is public, link the canonical upstream repository, package, or documentation.
- No AI-slop.
- Markdown targets: proper Markdown. Inline code fences for identifiers, package names, rule names, commands, variables, paths, and versions. Fenced blocks for multi-line code, config, commands, logs, examples, and patches. Commit messages stay plain text.

## Pull Requests

### Conventions

- Read and understand repo contribution guidelines first.
- Follow repo guidelines strictly.
- If the repo forbids AI assistance: hard stop, inform the user.
- Before running `gh pr create` or editing a PR body: print the exact title and body to yourself, apply the PR body preflight, then post only the reduced version.

### Title

- Precise.
- Concise.
- Changelog-style.
- Not vague.
- Include scope when the change is otherwise ambiguous.
- Name the exact affected unit when that is the real scope: rule, command, module, package, feature, endpoint.
- If adding, removing, renaming, or merging named units: name those units in the title.
- Example: Fix `deploy` command to preserve existing environment variables.

### Description

Orient the reviewer: the why and the shape of the change. The reasoning belongs in the commit bodies, the mechanics are visible in the diff. The description is neither.

Default shape is a few bullets, one per idea, never one per file. Use a short prose paragraph instead when the change needs an argument rather than a list. Headings (`## Summary`, `## Test plan`, `## Notes`, and the rest) are for a PR too large to read without them, which is rare, or for when the user asks.

This is mandatory, not a default or a starting point. Nothing overrides it: not a repo's PR template unless CI enforces that template, not a training-data sense of how PR descriptions usually look, and not a desire to be thorough or helpful.

Example, for a PR replacing a hand-rolled retry loop:

```markdown
`fetchOrder` retried on every failure, so a 400 was retried three times before
surfacing. Retries now apply to timeouts and 5xx only.

- `p-retry` replaces the hand-rolled loop, and already ships as a transitive dependency.
- The backoff moves into `orderClient`, so the two other call sites get it too.
```

That is a complete description for a change of that size. Most PRs need less.

### PR body preflight

Before running `gh pr create` or editing a PR body, stop and check the final body line by line:

- Does this line help the reviewer understand why the change exists?
- Does this line describe the shape of the change at the right level?
- Is this line already visible from the title, commit, diff, or chat?
- Is this line local process detail, test output, or verification?

Delete every line that fails. Never include verification text in PR descriptions, including `Verified with ...`, `Tested with ...`, `Tests: ...`, command lists, or local workflow notes.

Verification belongs only in chat unless the user explicitly asks to include it in the PR body.

## GitHub Issues

### Conventions

- Read the project's AI policy first (often in `CONTRIBUTING`, an `AI_POLICY` doc, or similar). If absent, apply the rules below anyway.
- If the project forbids AI assistance for issues: hard stop, inform the user.
- Acknowledging a policy is not the same as following it. Enforce its substance, not just its presence.
- Most policies require the human to fully understand and defend the proposal without AI. Treat this as the default even when no policy says so.
- Before filing: confirm the user understands every claim, design choice, and edge case. Challenge them interactively with concrete questions: motivation, alternatives, false positives, general applicability, whether the proposal actually solves the stated problem.
- If the user cannot defend the proposal: do not file. Keep iterating, switch to a project discussion forum if one exists and the idea is exploratory, or hand back to the user.
- One topic per issue. Split unrelated ideas.

### Title

- Same rules as PR titles.

### Body

The rules in this section are **mandatory** and follow the same spirit as PR descriptions.

- Concise. No AI-slop. No padding. No off-topic context.
- State the problem, the proposal, and only what the reader needs to evaluate it.
- No sketched implementations, no speculative options, no list-of-three filler (e.g. `no X, no Y, no Z`) unless each item carries real weight.
- No repetition: each point lands in one place.
- Coherent register: mark open questions as open questions. Do not assert confident defaults (e.g. `default: true`) for things the proposal admits are unsettled.
- Address the substance: does the proposal actually solve the stated problem? False positives and negatives? General audience or only the user's specific context?
- Supporting evidence: only include if it actually supports the proposal. If counter-examples equal or outnumber the supporting ones, that is an argument against. Rework or frame honestly as an open question.

## Branches

- Name semantically: describe the change only.
- No tool or agent prefixes like `codex/` or `claude/`.
- No ticket numbers, unless the repo enforces a branch naming rule.
- If the repo has a branch naming rule, follow it.

## Commits

### Subject

- Expressive.
- Precise.
- One concrete change or outcome.
- Do not bundle multiple independent fixes under one subject.
- No vague subjects like `Fix CI issues` or `Address review feedback`.
- No low-value implementation detail already obvious from the diff.
- Match the dominant style in `git log --oneline -30`: capitalization, mood (imperative vs. indicative), length, and any prefix convention (e.g. `feat:`, `fix:`, ticket IDs). If the repo's history is mixed or empty, default to capitalized imperative with no prefix.

### Body

- Consider by default.
- Omit only when the subject is fully exhaustive.
- Plain text, not Markdown.
- Prefer ASCII.
- ASCII art is acceptable when it clarifies a complicated change.

### Scope

- As small as possible.
- Atomic.
- One fix, refactor, or behavior change per commit.
- If multiple independent things need changes: split them into separate commits.
- Always leaves the repo working.
- Prefer baby-step commits.
