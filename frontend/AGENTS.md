# Frontend Architecture & Development Guidelines

A Vue 3 + TypeScript frontend for a Wails-based code-search tool. This document
describes the conventions the existing codebase actually follows.

Tech stack: Vue 3 (`<script setup lang="ts">`, Composition API), TypeScript
(`strict: false`, `noUnusedLocals`/`noUnusedParameters` on), Vite 8, Vitest for
unit tests, Playwright for e2e. Wails v3 generates the Go↔JS bindings under
`bindings/` (top-level in `frontend/`, not `src/`).

---

## 1. Directory Structure

```
frontend/
├── src/
│   ├── App.vue                      # Root: startup loader → CodeSearch
│   ├── main.ts                      # createApp + service init
│   ├── style.css                    # Global styles + CSS custom properties
│   ├── components/
│   │   ├── CodeSearch.vue           # Top-level layout component
│   │   ├── StartupLoader.vue
│   │   └── ui/                      # Reusable UI components (.vue only)
│   ├── composables/                 # use*.ts — reactive state + domain logic
│   ├── utils/                       # Pure, side-effect-free helpers
│   ├── services/                    # App-level singletons / startup logic
│   ├── constants/                   # appConstants.ts and similar
│   ├── types/                       # One .ts file per domain
│   └── mocks/                       # wailsMock.ts for dev/test
├── tests/
│   ├── unit/                        # *.spec.ts, mirrors src/ tree
│   ├── __mocks__/                   # wailsjs mock bindings
│   └── fixtures/
├── playwright-tests/                # Playwright e2e specs (the only e2e location)
├── bindings/                        # Generated Wails v3 bindings (do not hand-edit)
├── tsconfig.json
├── vite.config.ts
└── vitest.config.ts
```

---

## 2. Import Rules

### 2.1 Use `@/` for `src/` and `@wails/` for `bindings/` alias
For example, if your `tsconfig.json` looks like this:
```typescript
"compilerOptions": {
    "baseUrl": ".",
    "paths": {
      "@/*": ["src/*"],
      "@wails/*": ["bindings/*"]
    }
  }
```
For example, if your `vite.config.ts` looks like this:
```js
export default defineConfig({
    plugins: [vue()],
    resolve: {
      tsconfigPaths: true,
    }
});
```
```typescript
// ✅ Correct
import type { SearchState } from '@/types';

// ❌ Incorrect
import type { SearchState } from '../../types/search';
import EditorSelect from './EditorSelect.vue';
```

### 2.2 Barrel imports (`types/`, `utils/`, `composables/`, `services/`)

There is a barrel `index.ts` in each of these directories.

```typescript
// ✅ Correct
import type { SearchRequest } from '@/types';

// ❌ Don't
import type { SearchRequest, SearchResult } from '@/types/search';
import type { RecentSearch } from '@/types/recentSearch';
```

Use `import type` for interfaces/types; plain `import` when the module also
exports a runtime value — `types/search.ts` exports the `isSearchStatus` type
guard alongside its interfaces, so that one import must not be type-only.

**The barrel is not optional for types.** A type declared in
`types/search.ts` but absent from `types/index.ts` fails `vue-tsc` the moment a
consumer imports it from `@/types` — that is exactly how `SearchResultBatch`
and `ReplaceProgress` first broke the type check. Add every new type to the
`export type { … }` block; runtime values need their own plain `export` line.
The current search-domain set: `SearchResult`, `SearchRequest`,
`SearchProgress` (now carrying `failedPaths`, a backend-capped sample of
unreadable files, populated on the terminal `completed` event only),
`SearchResultBatch` (`{seq, results}`, one streamed slice from the
`search-results` event), `ReplacePhase`
(`"staging" | "writing" | "cancelled" | "complete"`), and `ReplaceProgress`.

Two exceptions where the barrel deliberately does not carry the export:
`useToast` (see below) and `ExportFormat` from
`composables/useSelectionManager.ts` — import those from the file.

#### `@/utils`

```typescript
// ✅ Correct
import { findMatchRanges, buildDiffSegments, formatFilePath } from '@/utils';

// ❌ Don't
import { formatFilePath } from '@/utils/fileUtils';
import { findMatchRanges, buildDiffSegments } from '@/utils/diffUtils';
```

#### `@/composables`

```typescript
// ✅ Correct
import { 
    useCodeHighlighting,
    makeDefaultEditorAvailability,
    makeDefaultEditorDetectionStatus,
    subscribeToEditorDetectionEvents,
    startEditorDetection,
} from "@/composables";
  
// ❌ Don't
import { useCodeHighlighting } from "@/composables/useCodeHighlighting";
import {
  makeDefaultEditorAvailability,
  makeDefaultEditorDetectionStatus,
  subscribeToEditorDetectionEvents,
  startEditorDetection,
} from "@/composables/useEditorDetection";
```

#### `@/services`

```typescript
// ✅ Correct
import {
  isHighlightJsLoaded,
  loadHighlightJs,
  detectLanguage,
  highlightCode,
} from "@/services";

// ❌ Don't
import {
  isHighlightJsLoaded,
  loadHighlightJs,
} from "@/services/syntaxHighlightingService";
```

> `useToast` must stay file-imported (`@/composables/useToast`). A barrel
> export would create a composables → services → composables import cycle
> (verified by Lane4).

### 2.3 Components: one file barrel import

Inside `@/components/ui`:

```typescript
// ✅ Correct
import { EditorSelect } from '@/components/ui';

// ❌ Don't
import EditorSelect from '@/components/ui/EditorSelect.vue';
```

Outside `@/components`:

```typescript
// ✅ Correct
import { EditorSelect } from '@/components';

// ❌ Don't
import EditorSelect from '@/components/ui/EditorSelect.vue';
import { EditorSelect } from '@/components/ui';
```

**Lazy exception:** `CodeModal` and `LogViewer` are deliberately OUTSIDE the
`@/components/ui` barrel. They load via `defineAsyncComponent` + direct `.vue`
paths inside `<Suspense>` (CodeSearch owns both; SearchResults owns its own
CodeModal), so Vite splits them into separate chunks (~6 KB modal, ~4.5 KB
viewer). Import them directly:
`const CodeModal = defineAsyncComponent(() => import("@/components/ui/CodeModal.vue"))`.

### 2.4 Wails bindings

Generated bindings live under `bindings/`. Always import through the alias —
never a relative path, and never the deleted `wailsjs/` tree:

```typescript
import { SearchWithProgress, CancelSearch } from '@wails/go/main/App';
import { EventsOn } from '@wails/runtime';
```

Never hand-edit `bindings/` — it is regenerated by `wails3 generate bindings`
(run automatically as part of `wails3 build`).

---

## 3. Component Conventions

### 3.1 SFC structure

All components use `<script setup lang="ts">`:

```vue
<template>
  <!-- markup -->
</template>

<script setup lang="ts">
import { ref, computed } from 'vue';
import type { SearchState } from '@/types';
import { EditorSelect, CodeModal } from '@/components';

interface Props {
  directory: string;
  disabled?: boolean;
}
const props = withDefaults(defineProps<Props>(), { disabled: false });
const emit = defineEmits<{ select: []; update: [value: string] }>();
</script>

<style scoped>
/* component-scoped styles */
</style>
```

Order: `<template>` → `<script setup lang="ts">` → `<style scoped>`. Styling is
scoped per component; shared design tokens live as CSS custom properties in
`src/style.css` (e.g. `--color-accent`, `--radius-sm`, `--font-mono`).

### 3.2 Props and events

- Define props with `defineProps<T>()` (TS interface), almost always paired
  with `withDefaults` for optional props.
- Emit typed events with `defineEmits`. The codebase uses **both** valid
  syntaxes — pick either, but stay consistent within a file:
  ```typescript
  // Tuple short-form (preferred for new code; majority usage)
  const emit = defineEmits<{
    select: [];
    update: [value: string];
  }>();

  // Call-signature form (also present in older components)
  const emit = defineEmits<{
    (e: 'fileClick', path: string): void;
  }>();
  ```
- Child→parent communication is via events; parent→child is via props. Do not
  reach into a child's internals with template refs unless necessary.

---

## 4. Separation of Concerns

| Layer | Location | What goes here | What does NOT |
|:---|:---|:---|:---|
| **UI rendering** | `components/**/*.vue` | Template, presentational logic, transient UI state (toggle, hover, modal open) | API calls, business rules |
| **Reactive state / domain logic** | `composables/use*.ts` | `reactive`/`ref` state, Wails calls, event subscriptions, reusable domain behavior | Markup, CSS |
| **Pure helpers** | `utils/*.ts` | Synchronous, side-effect-free functions (formatting, parsing, fuzzy match) | State, network, DOM mutation |
| **App singletons** | `services/*.ts` | Startup orchestration, lazily-loaded shared modules | Per-component state |
| **Constants** | `constants/*.ts` | Plain exported `const` values | Logic, state |

### 4.1 Composable pattern

**State-pattern rule:** choose the pattern by scope, and stay consistent:

- **Factory composables** (`useSearch`, `useSymbolSearch`, ...) are the default.
  Each call returns fresh `reactive()`/`ref()` state owned by that component
  instance. Use this for anything tied to a component's lifecycle.
- **Module-level singletons** (e.g. `toastManager` from `useToast.ts`) are
  reserved for truly app-global concerns (toasts, theme). A singleton must be
  exported as a pre-built instance and documented as shared. Do not convert a
  factory composable into a singleton just to avoid prop drilling — pass props
  or provide/inject instead.
- **Presentational components** hold only transient UI state (open/closed,
  hover) and communicate via props down / events up.

When adding a new composable, default to the factory pattern; justify any
singleton in a comment at the export site.

```typescript
// composables/useSearch.ts
import { reactive } from 'vue';
import { SearchWithProgress } from '@wails/go/main/App';
import type { SearchState } from '@/types';

export function useSearch() {
  const state = reactive<SearchState>({ /* ... */ });
  // domain logic using Wails bindings + utils
  return { state, /* exposed actions */ };
}
```

Composables return reactive state plus actions. For app-wide shared state, a
composable may hold module-level state and export a singleton instance
(`useToast.ts` does this with `export const toastManager = useToast()`).

### 4.2 Error handling for Wails boundaries

Wails binding rejections and event payloads arrive typed as `unknown`. Use the
shared helpers in `utils/errorUtils.ts` rather than ad-hoc casts:

```typescript
import { toErrorMessage, asRecord } from '@/utils';

try {
  await SearchWithProgress(req);
} catch (e) {
  toast.error(toErrorMessage(e));
}

// Narrowing an unknown event payload:
function coerceProgress(payload: unknown): SearchProgress {
  const p = asRecord(payload);
  // read fields with typeof checks — degrade to defaults, never throw
}
```

---

## 5. Styling

- **Scoped styles** per component via `<style scoped>`.
- **Design tokens** are CSS custom properties defined in `src/style.css`. Prefer
  `var(--color-accent)` over hard-coded values.
- **No CSS-in-JS.** No Tailwind. Plain CSS + custom properties.
- Global stylesheets (`src/style.css`, `src/assets/css/highlightjs-agate.css`)
  are imported once in `main.ts` / a service.

---

## 6. Testing

### 6.1 Unit tests (Vitest)

- Location: `tests/unit/`, mirroring the `src/` tree
  (`tests/unit/components/`, `tests/unit/composables/`, `tests/unit/utils/`,
  `tests/unit/services/`).
- Naming: `<SourceName>.spec.ts`. Additional specs for the same source append a
  suffix (`useSearch.fixes.spec.ts`, `useSearch.comprehensive.spec.ts`).
- Setup: `tests/setup.ts`; Wails mocks under `tests/__mocks__/wailsjs/`. `tests/__mocks__/wailsjs/go/main/App.ts` is the single place bindings are stubbed — declare a new binding there rather than re-mocking it per spec. `GetAllSymbols`/`SearchSymbols` used to be re-declared in a local `vi.mock` by every symbol spec with nothing detecting the drift; they are now centrally declared and default to `[]`. `ValidateDirectory` defaults to `true`, because `useSearch` gates every search on it and an unset mock rejects each spec's search before it reaches the backend. The stale `SearchCode` export is gone — no such binding exists.
- Run: `npx vitest` (config in `vitest.config.ts`).

### 6.2 E2E tests (Playwright)

- Location: `playwright-tests/*.spec.ts` — the only e2e location. (`tests/e2e/` was empty and untracked; it has been deleted. Do not recreate it.)
- Config: `playwright.config.js`.
- Run: `npx playwright test`.

### 6.3 What to test

- Components: props→render behavior, emitted events, user interactions.
- Composables: state transitions, Wails call sequencing (mocked), event handling.
- Utils: pure-function behavior, edge cases, determinism.

---

## 7. Key Files Reference

| File | Role |
|:---|:---|
| `src/App.vue` | Root: shows `StartupLoader` until backend signals ready, then `CodeSearch` |
| `src/components/CodeSearch.vue` | Main layout, wires composables to child components |
| `src/composables/useSearch.ts` | Search state machine: directory select, search w/ progress, cancel, fuzzy match. Subscribes to both `search-progress` and `search-results` (streamed batches, appended as they arrive; a batch with `seq <= lastBatchSeq` is dropped and `maxResults` is respected while streaming). Warns by toast when `failedFiles > 0` — a search that silently skipped unreadable files otherwise looks like "no matches here". Calls `ValidateDirectory` before searching, fail-soft: only a definitive `false` rejects, since the backend's `validateAndSetDefaults` is the real trust boundary. In-flight state and the generation token are committed *before* that first `await`, so the async guard cannot let a second search past the `isSearching` check |
| `src/composables/useReplace.ts` | Replace preview/apply. Subscribes to `replace-progress` for the duration of one call (per-call, so a stale handler cannot repopulate progress after its operation finished) and exposes a `progress` ref, null when idle |
| `src/composables/useSymbolSearch.ts` | Symbol search + full index. `reindexSymbols()` calls the `ClearSymbolCache` binding and participates in the same stale-response generation guard as `fetchAllSymbols` |
| `src/composables/searchProgress.ts` | `coerceProgress` / `coerceResultBatch` — defensive narrowing of the `search-progress` and `search-results` payloads |
| `src/composables/useSelectionManager.ts` | Selection state + `exportSelectedResults(results, exportFn, format)`. Exports the `ExportFormat` type (`"csv" \| "json"`), which the `@/composables` barrel does **not** re-export — import it from `@/composables/useSelectionManager` directly |
| `src/composables/useToast.ts` | Global toast store (`toastManager` singleton) |
| `src/composables/useEditorDetection.ts` | Detects available code editors |
| `src/constants/appConstants.ts` | Defaults, storage keys, timing constants |
| `src/utils/errorUtils.ts` | `toErrorMessage`, `asRecord` — shared narrowing helpers |
| `bindings/code-search-golang/app.ts` | Generated Go bindings (regenerated by Wails v3) |

Components worth knowing before you touch their props:

| Component | Note |
|:---|:---|
| `ui/SearchForm.vue` | Owns the single-extension filter input (`id="extension"`, reusing `QueryInput` rather than a bespoke field). `SearchRequest.extension` had always been plumbed through request, state, and history with no control, so a history entry could carry an extension the user could never set or clear. Passes `:knownTextExtensions="data.knownTextExtensions"` down to `PatternSelector` |
| `ui/PatternSelector.vue` | Allow-list dropdown is backend-driven via the `knownTextExtensions?: string[]` prop (loaded from `GetKnownTextExtensions()`), normalized to dotted form. `fallbackAllowOptions` is a short hardcoded list used **only** when the prop is empty because the binding failed — do not grow it into a parallel extension list |
| `ui/ProgressIndicator.vue` | Renders `searchProgress.failedFiles` plus the capped `failedPaths` sample, and an "…and N more" line when the count exceeds the list. The count is exact; the list is a backend sample, so never imply the list is complete |
| `ui/TreeViewPanel.vue` | Owns the tree filter input: an uncontrolled `type="search"` field whose only committer is a 150ms `debounce` (`FILTER_DEBOUNCE_MS`) from `@/utils`, feeding `filterText` down to `EnhancedTreeItem`'s `filter-text` prop — that prop's filtering path was previously unreachable. Trims on commit, hides non-matching roots, and shows a distinct "No files match" empty state separate from "No files found" |
| `ui/SymbolSearch.vue` | Has a **Re-index** button wired to `reindexSymbols` (clears the backend symbol cache, then redoes whatever is on screen), disabled while a fetch or search is in flight |
| `ui/CodeModal.vue` | No native `prompt()` — it is unstyled inside the WebView. The footer's "Jump to Line" calls `matchNavRef.value?.focusLineInput()`, focusing the inline line input that `MatchNavigationControls.vue` owns and exposes via `defineExpose`. It is only offered when `totalLines > LINE_JUMP_MIN_LINES` (50), i.e. exactly when `MatchNavigationControls` renders the input |

---

## 8. Do / Don't Summary

**Do**
- Use `import type` for type-only imports.
- Put reactive/domain logic in `composables/use*.ts`, pure helpers in `utils/`.
- Wrap Wails calls in try/catch; narrow `unknown` with `toErrorMessage`/`asRecord`.
- Mirror the `src/` tree in `tests/unit/` with `*.spec.ts` files.
- Use CSS custom properties from `src/style.css` for theming.
- Create barrel `index.ts` files in `types/` or `components/ui/` or
  `utils/` or `components/` or `services/` or `composables/`.
- Use the `@/` and `@wails/` aliases.

**Don't**
- Don't write `.tsx`/`.jsx` — this is a Vue SFC project.
- Don't hand-edit `bindings/` — it's generated.
- Don't put business logic or API calls inside `.vue` `<script setup>`; extract
  to a composable.
- Don't mutate reactive state outside the owning composable's returned actions.
