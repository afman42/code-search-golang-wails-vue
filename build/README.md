# Build Directory

Build files and assets consumed by `wails3` (Wails v3) and the Task targets in
`Taskfile.yml`. Nothing here is invoked directly — `task build`, `task package`,
and `task dev` dispatch through the root Taskfile into the per-platform
Taskfiles below.

The structure is:

* `bin/` — build output (gitignored; v3 changed this from `build/bin`)
* `Taskfile.yml` — shared frontend/build tasks
* `config.yml` — `wails3` project config (`task dev` passes it via `-config`)
* `appicon.png` — source icon; platform icons derive from it
* `darwin/` — macOS specific files
* `linux/` — Linux specific files (`nfpm` deb/rpm, AppImage)
* `windows/` — Windows specific files (`nsis` installer, MSIX)

## macOS

The `darwin` directory holds files specific to Mac builds. To return these to
the default state, delete them and rebuild with `task build GOOS=darwin`.

- `Info.plist` — main plist used for Mac builds (`task build`).
- `Info.dev.plist` — same, but used by `task dev`.
- `icons.icns`, `Assets.car`, `dmg-background.png`, `dmg-file-icon*.png` — icon
  and DMG assets.
- `Taskfile.yml` — `build`/`package`/`run` targets for `GOOS=darwin`.

Cross-compiling from Linux requires a Darwin C toolchain (`clang`); without it
`GOOS=darwin go build ./...` fails inside `runtime/cgo` with
`C compiler "clang" not found`. That is a host limitation, not a repo defect.

## Linux

- `nfpm/nfpm.yaml` — deb/rpm package metadata; `nfpm/scripts/*` are the
  pre/post install/remove hooks.
- `appimage/build.sh` — AppImage packaging.
- `code-search-golang.desktop`, `desktop/` — XDG desktop entry.
- `Taskfile.yml` — `build`/`package`/`run` targets for `GOOS=linux`.

## Windows

- `nsis/project.nsi`, `nsis/wails_tools.nsh` — NSIS installer sources. Wails v3
  moved these from `installer/` to `nsis/`; the old paths no longer exist.
- `msix/app_manifest.xml`, `msix/template.xml` — MSIX packaging.
- `icon.ico` — application icon. Replace this file to change it; if missing, one
  is generated from `appicon.png`.
- `info.json` — Windows build metadata, used by the installer and by the
  executable's right-click → properties → details.
- `wails.exe.manifest` — main application manifest.
- `Taskfile.yml` — `build`/`package`/`run` targets for `GOOS=windows`.

Windows builds work from Linux: `GOOS=windows go build ./...` and
`GOOS=windows go build -tags purego ./...` both pass. The `purego` tag avoids
cgo, which v3 requires when `CGO_ENABLED=1` (see the `buildguard` check in
`wailsapp/wails/v3`).
