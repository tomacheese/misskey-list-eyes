# AGENTS.md

## Language

- All deliverables are written in English: commit messages, PR/Issue text, review comments, code comments and JSDoc, and documentation (README, AGENTS.md, etc.).
- Exceptions: end-user-facing message text and localized UI strings (e.g. the Discord embed title and the Misskey UI label `もっと見る` that the screenshot code matches), quotations, technical identifiers, external text, and generated files.
- Error and log messages are in English.

## Overview

misskey-list-eyes watches a Misskey list timeline, takes a screenshot of each new note with Puppeteer, and posts it to a Discord webhook. It runs in Docker (`entrypoint.sh` loops forever: run `node --enable-source-maps ./dist/main.js` (compiled output), then sleep 5 minutes).
The Docker image is multi-stage: the builder compiles with `pnpm run build`, and the runner contains only production dependencies, `dist/`, `package.json` and `entrypoint.sh` (no tsx, typescript, devDependencies or `.ts` sources).

## Commands

Package manager is pnpm (enforced by `preinstall`).

```bash
pnpm install   # install dependencies
pnpm build     # compile src/ to dist/ with tsc -p tsconfig.build.json (tests excluded)
pnpm start     # run the compiled dist/main.js (run pnpm build first)
pnpm dev       # tsx watch (hot reload, development only)
pnpm test      # vitest run
pnpm lint      # prettier --check src, eslint, tsc (run via npm-run-all2)
pnpm fix       # prettier --write src, eslint --fix
```

CI (`.github/workflows/nodejs-ci-pnpm.yml`) uses the shared `book000/templates` reusable workflow; Docker images are built by `.github/workflows/docker.yml`.

## Architecture

- `src/main.ts`: entry point. Validates env vars, fetches the list timeline with `fetch`, launches the browser and calls `processNotes` (oldest first).
- `src/process-notes.ts`: `processNotes(notes, deps)`, the per-note loop. Skips notes younger than 5 minutes, screenshots, sends to Discord, and records the note as notified only after a successful send. A per-note screenshot or Discord failure leaves the note unsent so it is retried on the next loop iteration and does not block later notes; a `DiscordApiError` with `abortBatch` (HTTP 429, 401, 403, 404 or a network failure) stops the run.
- `src/misskey.ts`: Misskey API types.
- `src/discord.ts`: Discord webhook client (sends via `fetch`). Throws `DiscordApiError` with `status`, `abortBatch` (true for HTTP 429, 401, 403, 404 and network failures) and `retryAfterMs`.
- `src/notified.ts`: notified-note store at `data/notified.json` (override with `NOTIFIED_PATH`; the Docker image sets `/data/notified.json`). On the first run (no file) existing notes are recorded without notifying. The parent directory is created on write. Writes are atomic (`writeJsonAtomicSync` from `@book000/node-utils`: a hidden temporary file in the same directory, fsync, rename over the ledger). An already-recorded ID is not written twice. An invalid ledger (empty, malformed JSON, or not an array of strings) is never repaired automatically: the run fails with an `Invalid notified ledger at <path>: ...` error and the operator must repair the file or delete it (deleting makes the next run a first run, which records current notes without notifying).
- `src/utils.ts`: Puppeteer (`puppeteer-core`) launch with retry, main-article selection, CW/sensitive-media reveal and screenshot capture.
- `src/utils.test.ts`, `src/discord.test.ts`, `src/process-notes.test.ts`, `src/notified.test.ts`: Vitest tests (`src/*.test.ts`).
- `tsconfig.build.json`: build-only config extending `tsconfig.json`; excludes tests, emits no declarations and is not incremental.

Configuration is via environment variables: `INSTANCE_DOMAIN`, `LIST_ID`, `API_ACCESS_TOKEN`, `DISCORD_WEBHOOK_URL`, and optionally `NOTIFIED_PATH`.

## Conventions

- Commits follow [Conventional Commits](https://www.conventionalcommits.org/); branches follow [Conventional Branch](https://conventional-branch.github.io) (`feat/xxx`, `fix/xxx`).
- Do not add commits to PRs created by Renovate.
- Use native `fetch` for HTTP; do not add axios or other HTTP client libraries.
- Do not work around TypeScript errors with `skipLibCheck`.
- Add JSDoc to new functions and interfaces.
- If an existing error/log message starts with an emoji, give new messages the same style.
- Do not depend on hashed CSS Modules class names of misskey.io; identify elements by semantic attributes or text.
- Runtime imports (`puppeteer-core`, `@book000/node-utils`) belong in `dependencies`; everything else belongs in `devDependencies`.
- Do not run TypeScript with tsx in the production path, do not add a `prestart` build, and make the Docker entrypoint call `node` directly, not `pnpm start`.
- The `#/*` alias: `package.json` `imports` maps `#/*` to `./dist/*`, `tsconfig.json` `paths` maps `#/*` to `./src/*`, and `vitest.config.ts` aliases it to `src/` for tests.
- Import statements using `#/*` need an explicit `.js` extension (e.g. `#/utils.js`); do not add a runtime path resolver such as tsconfig-paths.
- Update `README.md` when project structure or dependencies change.
- Review findings with confidence >= 50 must always be addressed, never silently ignored.
- Git Worktree layout: `.bare/` holds the bare repository and `<branch_name>/` holds each branch's worktree.

## Testing

- Vitest; tests live in `src/*.test.ts`. Add or update tests when changing logic.
- Run `pnpm lint` and `pnpm test` before committing.

## Security

- Never put or commit `INSTANCE_DOMAIN`, `LIST_ID`, `API_ACCESS_TOKEN`, `DISCORD_WEBHOOK_URL` or other secrets in code.
- Do not log secrets or personal information, including in exception messages.
- Always close the Puppeteer browser and pages so resources do not leak.
- Handle error responses from the Misskey API and Discord webhook explicitly.
