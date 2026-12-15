import { defineConfig } from "vite";
import vue from "@vitejs/plugin-vue";

// https://vitejs.dev/config/
// Aliases (@/, @wails/) are defined in tsconfig.json `paths` and resolved
// natively by Vite via resolve.tsconfigPaths.
import wails from "@wailsio/runtime/plugins/vite";
import { fileURLToPath } from "node:url";

const mock = fileURLToPath(new URL("./src/mocks/wailsMock.ts", import.meta.url));

export default defineConfig(({ command }) => {
  const mockBackend = command === "serve" && process.env.VITE_WAILS_MOCK === "1";
  return {
  plugins: [vue(), !mockBackend && wails("./bindings")],
  resolve: {
    alias: mockBackend ? { "@wails/go/main/App": mock, "@wails/runtime": mock } : {},
    tsconfigPaths: true,
  },
  build: {
    cssCodeSplit: false,
    sourcemap: false,
    // Vite 8 uses Oxc for minification by default. "esbuild" is deprecated
    // and requires esbuild as a separate dependency.
    minify: true,
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (id.includes("node_modules/highlight.js")) {
            return "highlightjs";
          }
          if (id.includes("node_modules/vue")) {
            return "vendor";
          }
        },
      },
    },
  },
  };
});
