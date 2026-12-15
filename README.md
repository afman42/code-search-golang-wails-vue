# Code Search

A cross-platform desktop app for searching text and regular expressions across code files. Built with [Wails](https://wails.io/) — Go backend + Vue 3 frontend.

## Features

**Search engine**
- Plain-text and regex search with case-sensitivity toggle
- File extension filter, file-type allow-lists, and exclude patterns (e.g. `node_modules`, `.git`, `*.log`)
- Min/max file size, max result limit
- Binary file inclusion (off by default with binary detection)
- **Streamed results**: matches render progressively as workers find them (`search-results` batches) instead of appearing only when the whole search finishes
- **Skipped-file reporting**: files that could not be read are counted exactly and a capped sample of their paths is listed, so "no matches here" is never confused with "could not look"
- Directory validated before the search runs, so a mistyped path fails with a specific message instead of an empty result set

**Results & preview**
- File path, line number, matched text, and surrounding context lines
- **Inline diff view**: Color-coded context (before/after) with line numbers and copy buttons
- Match highlighting with ReDoS protection
- Pagination (10 per page)
- Copy to clipboard, open in editor, reveal in file manager
- **Fuzzy search**: finds near-miss matches for typos (backend returns candidates, frontend scores/badges them; toggle via checkbox)
- File-preview modal with syntax highlighting via highlight.js (renders only when open)
- Modal match navigation (prev/next with Ctrl+↑/↓), jump-to-line via an inline input (offered for files over 50 lines, where the navigation controls mount), and a working line-number toggle
- **File Explorer tree** in the preview modal: browse the files found by the search (folders first, alphabetical), expand/collapse directories, filter by name, and click any file to load it in the preview
- **Find & Replace**: literal replacement across matched lines with a dry-run preview and explicit atomic apply. Cancellable, with per-phase progress; regex mode disables it and VCS is the undo path

**UI & design system**
- Central design-system token set in `frontend/src/style.css` (palette, spacing, radii, shadows, fonts, light/dark-surface and sidebar tokens) — all components reference tokens instead of hard-coded colors
- Responsive CSS grid app layout (`CodeSearch.vue`): sticky sidebar + content column, stacking to a single column on narrow screens
- **Recent-search suggestions**: a query-input dropdown lists recent searches on focus, closes on outside-click/Escape, and fills + runs the query when selected

**Symbol search**
- Search code symbols — functions, classes, variables, consts, interfaces, types — by name across Go, TypeScript, JavaScript, Vue, Python, Rust, Java, C#, and Ruby files under the selected directory
- "Load All Symbols" to index the whole tree; results show name, type, signature, and `file:line`
- Real per-file indexing progress streamed from the backend via `symbol-progress` events
- **Persistent symbol index**: extracted symbols are cached per directory (keyed by file fingerprints), so repeat searches are instant. A **Re-index** button clears the backend cache when files changed outside the app
- Click any symbol to jump to its file:line in the code preview modal with a flash highlight

**Export & multi-directory**
- **Multi-select results**: checkboxes on each result; copy selected lines or export selected/all as CSV or JSON via a native save-file dialog
- **Multi-directory search**: enter additional directory paths (one per line) to search across multiple project roots in one pass

**Log viewer**
- Live log streaming with level filter, text search, and pause-on-tail (auto-scroll toggle)

**Under the hood**
- Parallel worker pool sized to CPU count
- Line-by-line streaming for files > 1 MB (flat memory usage)
- Early termination via context cancellation
- Path-traversal protection (raw-input `..` check + `filepath.Clean` + prefix guard) and symlink-aware collection (symlinks skipped, base dir resolved via `EvalSymlinks`)
- Protected-directory guard blocks system roots and their subtrees (`/etc` → `/etc/ssh`)
- Result cap at 10 000 matches (bounds memory; default 1 000)
- Query length cap at 2 000 chars, enforced in `validateAndSetDefaults` and mirrored in the frontend validator
- Input sanitization and CSV formula-injection guard (`csvSafeCell` trims leading spaces before checking `=+-@\t\r`)
- Content-Security-Policy meta in `frontend/index.html` (`default-src 'self'`) plus per-segment `escapeHtml` before DOMPurify in `diffUtils.renderDiffHtml`
- Real-time log streaming via Wails bindings (IPC — no HTTP server)
- Log file rotation at 10 MB (bounds disk usage on long-running installs)
- Recent searches persisted in browser `localStorage`
- **Two-phase file collection** (3.6x faster than single-pass):
  - Phase 1: single-threaded directory walk with cheap filters (extension, size, exclude patterns)
  - Phase 2: parallel binary detection via worker pool (only for unknown extensions)
- **Known-text extension shortcut**: 173 text extensions (.go, .ts, .py, .md, .vue, .toml, .txt, etc.) skip the binary probe entirely — no open/read/close syscall
- **Persistent collection cache**: repeat searches in an unchanged directory skip the walk + binary probe (fingerprint-validated, filter-aware; see `collection_index.go`). Cache reads return a copy, so callers can sort/append without corrupting the entry
- **Respect .gitignore option**: honors the full chain of `.gitignore` files from the search root down to each file's own directory (deeper files override shallower ones, `!negation` re-includes) plus the root `.git/info/exclude`, via go-gitignore. Ignored directories are pruned during the walk, mirroring git
- **Known-text set drives the UI**: the backend's `GetKnownTextExtensions()` binding exposes the 173-entry known-text set and the allow-list dropdown renders it, so the UI can no longer drift from the set that decides what gets collected
- **Table-driven editor dispatch**: `OpenInEditorByName` is the sole Wails binding for opening files in editors; the table-driven `editorCatalog` (command + args per editor) replaces 17 per-editor wrapper methods, with a `"JetBrains"` file-extension router
- **Zombie-safe process launching**: every external process (editors, `xdg-open`, `explorer`, `open`) starts via `startAndReap` (`Start` + async `Wait`), so short-lived helpers are reaped instead of leaking zombies; `appendPath` copies the shared editor args so concurrent launches can't corrupt each other
- **Shared symbol-scan constants**: `symbol_scan.go` holds the single source of truth for skip-dirs and supported extensions, used by both `symbols.go` and `symbol_index.go`
- **Zero-allocation path resolution**: absolute base directory computed once, not per file
- **`useLogStreaming` composable**: encapsulates log-parsing, polling interval, and lifecycle — keeps components thin and logic testable
- **Typed IPC boundary**: shared `errorUtils` helpers (`toErrorMessage`, `asRecord`) narrow untyped Wails payloads; no `any` in `src`, with `noUnusedLocals`/`noUnusedParameters` enforced
- **Debounced fuzzy helper**: `fuzzyMatch.ts` exports a `debounce` utility and `DebouncedFn` type for throttling expensive re-scoring
## Tech stack

| Layer         | Technology                                   |
| ------------- | -------------------------------------------- |
| Backend       | Go 1.25, logrus, nxadm/tail                  |
| Frontend      | Vue 3, TypeScript, Vite, highlight.js         |
| Bridge        | Wails v3.1.0 (generated TypeScript bindings)  |
| Backend tests | Go `testing` (41 test files, 83.0% statement coverage) |
| Frontend tests| Vitest + @vue/test-utils (48 test files, 730 tests) |
| E2E tests     | Playwright (41 flow tests across 7 specs, mock backend) |

## Quick start

```bash
# Prerequisites: Go 1.26+ (go.mod pins 1.26.0; golangci-lint v2 and staticcheck
# need Go >= 1.26, and CI's setup-go uses 1.26.6), Node 24.x+, Wails3 CLI and Task
# (github.com/go-task/task). Keep the CLI version in sync with the
# github.com/wailsapp/wails/v3 version in go.mod.
go install github.com/wailsapp/wails/v3/cmd/wails3@v3.1.0
go install github.com/go-task/task/v3/cmd/task@v3

git clone <repo-url> && cd code-search-golang-wails-vue
go mod tidy
cd frontend && npm install && cd ..

task dev       # hot-reload development server (Wails dev mode)
task build     # production binary in bin/
task package   # platform installer/package (NSIS or MSIX on Windows)
```

## Usage

1. Click **Browse** to pick a directory (native OS dialog).
2. Enter a query, toggle **Regex Search** if needed.
3. Optionally set extension, exclude patterns, or other filters.
4. Click **Search Code** — progress updates in real time.

Results show the match with context. Click any result to open the file preview modal with syntax highlighting. Use the editor dropdown to open the file in a detected editor (VS Code, VSCodium, Sublime, JetBrains IDEs, Neovim, Emacs, and many more).

### Search options

| Option              | Description                           | Default |
| ------------------- | ------------------------------------- | ------- |
| Case Sensitive      | Distinguish upper/lower case          | off     |
| Regex Search        | Treat query as regular expression     | off     |
| Fuzzy Search        | Append near-miss typo candidates      | off     |
| Include Binary      | Include binary files in search        | off     |
| Respect .gitignore  | Exclude files matched by the `.gitignore` chain (root down to each file's own directory) + root `.git/info/exclude` | off |
| Max File Size       | Skip files larger than this           | 10 MB   |
| Min File Size       | Skip files smaller than this          | 0       |
| Max Results         | Stop after this many matches          | 1000 (cap 10000) |
| File Type Allow-List| Only search these extensions          | all     |
| Exclude Patterns    | Glob patterns to skip                 | none    |
| File Extension      | Single-extension filter (e.g. `.go`)  | none    |

`GetDirectoryContents` — used for directory listings rather than search — is bounded independently at 50 000 entries and 32 levels of depth, and returns an error rather than a silently truncated list when either bound is hit.
## Project structure

```
.
├── main.go                  # Entry point: log tailing + Wails app
├── app_core.go              # App struct, lifecycle, search cancellation, LRU pattern cache
├── models.go                # SearchRequest / SearchResult / types
├── search_engine.go         # SearchWithProgress orchestration, createSearchContext, CancelSearch
├── search_workers.go        # Worker pool: file processing, result/progress emission (50ms throttle)
├── search_streaming.go      # Line-by-line streaming path for files > 1 MB
├── search_fuzzy.go          # Fuzzy near-miss phase: sliding-window scoring + quota
├── search_context.go        # Shared context-window helpers + binary-probe buffer pool
├── file_collection.go       # Two-phase file collection: walk + parallel binary probe
├── collection_index.go      # Persistent collection cache (fingerprint + filter-keyed)
├── gitignore.go             # Root .gitignore + .git/info/exclude support (go-gitignore)
├── replace.go               # ReplaceInFiles binding: literal replace, dry-run + atomic apply
├── text_extensions.go       # 173 known-text extensions + GetKnownTextExtensions binding
├── editors.go               # editorCatalog table, editor detection (25 editors), OpenInEditorByName dispatcher, JetBrains routing
├── tree.go                  # GetDirectoryContents (bounded listing: 50 000 entries / depth 32)
├── fs_read.go               # ValidateDirectory, ReadFile (50 MB cap), SelectDirectory dialog, containsDotDotComponent
├── app_symbols.go           # Symbol-search Wails bindings (GetAllSymbols, SearchSymbols)
├── symbols.go               # Symbol extraction (Go/TS/JS/Vue) + progress scan + cache check
├── symbol_index.go          # Persistent symbol index: fingerprint-based dir cache
├── symbol_scan.go           # Shared skip-dirs set + symbol-supported-extensions (single source of truth)
├── export.go                # ExportSearchResults binding (CSV/JSON via SaveFileDialog)
├── logger_utils.go          # Logger, isBinary, pattern matching, validation, log rotation
├── polling_server.go        # Log buffer management + file tailing (no HTTP server)
├── app.go                   # Linux: ShowInFolder, open-in-editor, OpenInDefaultEditor
├── appWindows.go            # Windows: ShowInFolder, open-in-editor, OpenInDefaultEditor
├── appDarwin.go             # macOS: ShowInFolder, open-in-editor, OpenInDefaultEditor
├── app_shared.go            # Shared path validation + editor PATH lookup + zombie-safe runCommand + appendPath
├── *_test.go                # Backend test suites (41 files)
├── go.mod / go.sum
├── Taskfile.yml             # Wails v3 task runner (build/package/run/dev)
├── build/
│   ├── config.yml           # Wails v3 build manifest (app info, dev mode)
│   ├── Taskfile.yml         # Shared frontend/bindings/assets tasks
│   ├── linux/ windows/ darwin/   # Per-platform build + packaging tasks
│   └── appicon.png          # Icon source (icons.icns / icon.ico generated)
├── .golangci.yml            # golangci-lint v2 config (errcheck/staticcheck narrowing)
├── .githooks/pre-commit     # Opt-in commit gate (gofmt/vet/lint/staticcheck/govulncheck/test -short; vue-tsc/vitest/knip)
├── run_tests.sh             # Full validation (Go + Vitest + vue-tsc; RUN_E2E=1 adds Playwright)
├── docs/
│   ├── ARCHITECTURE.md      # Full architecture documentation
│   ├── FEATURES.md          # Feature reference
│   ├── EXTENSIONS.md        # File-extension system
│   ├── TESTING.md           # Testing documentation
│   ├── TESTING_GAPS.md      # Coverage gaps and targets
│   └── DEVELOPMENT.md       # Development workflow
└── frontend/
    ├── src/
    │   ├── main.ts          # Entry point (installs mock backend when VITE_WAILS_MOCK set)
    │   ├── App.vue          # Root component
    │   ├── style.css        # Design-system tokens: palette, spacing, radii, shadows, fonts, dark surfaces
    │   ├── components/      # UI components: SearchForm (+ modular children), SymbolSearch, LogViewer, CodeModal, InlineDiffView, ...
    │   ├── composables/     # useSearch, useReplace, useEditorDetection, useLogStreaming, useLogViewer, useToast, useCodeHighlighting, useMatchNavigation, useFilePreview, useSelectionManager, useSymbolSearch, useTheme, useKeyboardShortcuts
    │   ├── services/        # syntax highlighting, app initialization
    │   ├── mocks/           # wailsMock.ts — browser stand-in for the Go backend (E2E/dev)
    │   ├── constants/ types/ utils/ assets/    # utils/diffUtils.ts, errorUtils.ts, fuzzyMatch.ts, localStorageUtils.ts, ...
    │   └── (bindings live in ../bindings — generated Wails v3 output, aliased as `@wails/go/main/App`)
    ├── tests/               # Vitest specs (50 files, 738 tests), mocks, fixtures, services
    └── playwright-tests/    # Playwright E2E flow specs
```

## Testing

```bash
# Go backend
go test -race -covermode=atomic -coverprofile=coverage.out -timeout 600s ./...
go tool cover -html=coverage.out    # -covermode=atomic is required with -race

# Frontend
cd frontend && npm test
npx vitest              # watch mode

# Full validation (Go + Vitest + TypeScript check)
bash run_tests.sh

# Include Playwright E2E flows (needs system Chrome; starts vite with the mock backend)
RUN_E2E=1 bash run_tests.sh

# E2E only, or the mocked frontend in a browser for manual testing
cd frontend && npm run test:e2e
npm run dev:mock
```

Currently 83.0% Go statement coverage, against an 80% gate enforced in CI. See [`docs/TESTING.md`](docs/TESTING.md) for the full suite breakdown and the known gaps.

## Lint & vulnerability checks

```bash
gofmt -l .                # must print nothing
go vet ./...
golangci-lint run ./...   # errcheck govet ineffassign staticcheck unused bodyclose misspell (config: .golangci.yml)
staticcheck ./...
govulncheck ./...
```

All five are clean on `main` and run in CI before the Go tests. `golangci-lint` v2 and `staticcheck` need Go ≥ 1.26 (`go install` switches toolchain automatically). See [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md) for what `.golangci.yml` narrows and why.

A pre-commit hook in `.githooks/pre-commit` runs these checks (plus `go test -short` and the frontend `vue-tsc --noEmit`, Vitest suite, and `knip` dead-code report) when matching files are staged. It is enabled automatically by `cd frontend && npm install` (the package `prepare` script sets `core.hooksPath`); manually: `git config core.hooksPath .githooks`.

## Documentation

| File | Contents |
| ---- | -------- |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Full architecture (backend, frontend, communication, security). |
| [`docs/FEATURES.md`](docs/FEATURES.md) | Feature reference (search, results, symbol search, UX). |
| [`docs/EXTENSIONS.md`](docs/EXTENSIONS.md) | File-extension system: backend known-text set, UI dropdown, language detection. |
| [`docs/TESTING.md`](docs/TESTING.md) | Test suites, coverage, and infrastructure. |
| [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md) | Setup, build, run, and conventions. |

## Platform notes

CI runs the Go test suite on `ubuntu-latest` only. That means `appDarwin.go` (`//go:build darwin`) and `appWindows.go` (`//go:build windows`) are invisible to CI — a Linux-only build never compiles them, so those paths are verified only by a local build on their own OS. The `build` job does cross-compile Windows binaries from Linux (mingw gcc), which is the only compile-time check `appWindows.go` gets in CI.

- **Linux**: file manager and open-in-default-editor use `xdg-open` (paths validated before launch); directory dialog via Wails.
- **Windows**: file manager uses `explorer`; open-in-default-editor uses `ShellExecute` (no shell parsing, so no injection surface); directory dialog via Wails.
- **macOS**: directory selection works via Wails. Folder reveal uses `open -R` (Finder); open-in-editor needs editor CLIs on PATH (open-in-default-editor uses `open`).

## Troubleshooting

- **No results?** Check the directory exists, query isn't too strict, and extension/exclude filters aren't removing expected files. Files > 10 MB are skipped.
- **Slow on large trees?** Add exclude patterns like `node_modules` and `.git`. Lower max results or simplify expensive regexes.
- **Build issues?** Run `go mod tidy && cd frontend && npm install`.
  Update the Wails3 CLI with `go install github.com/wailsapp/wails/v3/cmd/wails3@v3.1.0`,
  keeping it in sync with the `github.com/wailsapp/wails/v3` version in `go.mod`.
  The v2 CLI (`wails build`) no longer works — `wails.json` was removed in the
  v3 migration and the entry point is now the Taskfile (`task build`).

## License

MIT
