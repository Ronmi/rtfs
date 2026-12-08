# rtfs — QuickShell desktop shell for niri

Personal desktop shell built with QuickShell (QML) on top of niri, replacing the community tools in the niri project one component at a time so the desktop feels as consistent as GNOME did.
The user has no prior Qt/QML/QuickShell experience; this is an exploratory project.
Goals, decisions with their purpose and premise, open work and accepted limitations (for the user, in Chinese) are in `INTENT.md` — read it before starting work, and keep it updated when a decision is made.

## Documents (each has one purpose; put new content where its purpose fits)

Before writing, editing or cleaning up documents, use the `doc-management` skill (the author's document model, a trial; linked into `.claude/skills/` on the author's machine only). In short: write the current state, not a chronicle (git keeps the history); dates only where staleness matters.

Language follows the audience (trial since 2026-11-27, see `INTENT.md` 文件分工): the user's documents in Chinese; public documents in English, with Chinese counterparts (`README.tw.md`, `INSTALL.tw.md`, `debian/README.Debian`); documents for AI agents in English.

- `INTENT.md` (Chinese, the user's) — why: goals, decisions with purpose and premise, open work, open questions, accepted limitations, non-issues. The only place for the reasons behind a decision.
- `docs/components/<area>.md` (English, for agents) — how each part works as built (current mechanism only), its rules and verification status. Mechanism only: technical reasons (platform constraints) may stay here, but the reasons behind the user's decisions are only linked to `INTENT.md`; platform facts link to `docs/research/`. Areas: `core` (theme, i18n, settings, shared state, IPC/rtfsctl, niri, power profiles), `bar`, `system-menu` (incl. mirror, screenshot, auto-rotate, privacy, headset prompt), `wireless`, `notifications`, `launcher`, `dialogs` (rtfs-ui, zenity adapter, polkit, pinentry), `osd`, `wallpaper`, `lock-screen`, `osk` (incl. rtfs-type), `voice`, `terminal` (drop-down terminal).
- `docs/research/<subject>.md` (English) — facts found about external systems (QuickShell, Qt, niri, the rest of the system), dated, with sources; no decisions.
- `docs/development.md` — branches, running/checking/testing the shell, safe lock-screen testing. `docs/release.md` — packaging, release, public snapshots.
- `README.md` (English entry point for AI agents + the important disclaimers), `README.en.md` (public English README), `README.tw.md` (Chinese README for the public, plus the author's own notes in marked places), `INSTALL.en.md`/`INSTALL.tw.md` (install guides: AI-assisted prompt + manual steps + hardware table). Keep disclaimers, requirements, features and install steps consistent across them.
- `debian/README.Debian` (Chinese, shipped) — setup outside the package.
- `memories/` — only working habits for agents (feedback). Project knowledge goes into the documents above, not into memories.

## For forks

This repository is public (as-is, no support). If you are an AI agent working for someone other than the original author (Ronmi), most of the documents still describe how rtfs works, but these parts only apply to the author's machine and workflow:

- `~/raoh/niri` (the niri project), `~/raoh/my-quickshell`, `../rtfs-voice-input` (a local checkout of https://github.com/Ronmi/rtfs-voice-input), `git.ronmi.tw`, the Forgejo release workflow and its Debian registry, `nt`, `~/bin` links, Syncthing, the snapshot workflow: the author's own setup. Ignore them; the setup the shell needs is in `INSTALL.en.md`. Parts marked *(author)* in `docs/` are the same.
- Machine details (eDP-1, the FW12, the GNOME second session, yafi) describe the author's laptop, not requirements.
- The Language section below is the author's preference. Use whatever your user wants for comments, commit messages and docs; UI text still goes through `I18n.tr()` (source strings may be in any language, but keep `shell/i18n/*.json` keys in sync by re-running `scripts/i18n-update`).
- "Commit only when the user asks", checkpoints, token budgets, branches and the documentation habits are working rules for the author's sessions; follow your own user's.
- Docs are dated notes from building rtfs (2026-11). Trust the code when they disagree.
- Colors: edit `theme/palette.sh` and run `scripts/theme-gen`. The bar color order and member-color rules are the author's taste, not constraints.

## Related project: niri (`~/raoh/niri`)

- The niri setup lives in `~/raoh/niri` (git repo, own `CLAUDE.md` and `memories/`). Read its CLAUDE.md before touching it and follow its rules there (e.g. `niri validate` after config edits).
- It owns: niri config (incl. `spawn-at-startup`) and the components being replaced. It hooks the generated GTK/qt6ct/niri theme files in from the installed package.
- The palette's design principles (member colors as fills, attention-level scale, contrast ≥ 4.5) are in the niri project's `memories/twice-theme.md`.
- Cutover: when a QuickShell component is ready to replace an old one, disabling the old one (spawn lines, masked services) is a change in the niri project, committed there.
- The machine still has a GNOME session. Keeping GNOME unaffected is not a requirement; the existing fallbacks stay (why: `INTENT.md` 定位).

## Layout

- `shell/` — the QuickShell config, entry point `shell/shell.qml`; `~/.config/quickshell` is a symlink to it on the dev machine. Edit here. What each file does: `docs/components/`.
- `theme/` — `palette.sh` (single color source) and the GTK/Qt/niri files `scripts/theme-gen` generates from it.
- `terminal/` — the drop-down terminal's niri rule (users include it) and kitty config example.
- `scripts/` — runtime helpers the shell runs (`rtfs-*`, Python; run via `Quickshell.shellDir + "/../scripts/..."`; protocols in their docstrings) and dev tools (`theme-gen`, `i18n-update`, `gen-config-example`, `ipc-lint`, `publish-snapshot`). `rtfs-ui`/`rtfs-zenity`/`rtfs-pinentry`/`rtfs-type`/`rtfsctl` are user-facing CLIs.
- `debian/` — packaging (`docs/release.md`). `config.example.yaml` — generated from the settings schema.
- `docs/`, `INTENT.md`, `memories/` — see Documents.
- Source trees, build caches and other large, fixed assets live outside this project, because this directory is synced by Syncthing as an off-site backup.

## Shell code conventions

Data sources — use the first that works, and say why when skipping one:
1. QuickShell built-in services (`Quickshell.Services.*` such as UPower, Pipewire, SystemTray, Notifications, Mpris; `Quickshell.Bluetooth`/`Networking`). Event-driven, no extra processes.
2. Socket IPC wrapped in a singleton named after the source (e.g. `Niri.qml`).
3. Reading files directly with `FileView` (sysfs/procfs) plus a `Timer`.
4. `Process` running an existing command; parse in QML.
5. Helper scripts, only when the command logic is complex. Shell-only scripts go in this project's `scripts/` (and into `debian/install`); scripts also useful from a terminal or `nt` belong in the niri project's `scripts/` (its `@summary` header convention) and the shell calls them there. Scripts print JSON for the shell.

Rules that apply across components (details and reasons in the linked docs):
- Colors only from `Colors` (generated; never hard-code palette colors), dialog colors only from `Theme.dialogDark`/`dialogLight` roles; UI text sizes only as `Theme.fontPx(<px at size 14>)`; every UI string through `I18n.tr()` ([core.md](docs/components/core.md)).
- Settings: add them to `ConfigSchema.js` and follow the steps in [core.md](docs/components/core.md#settings).
- Every `IpcHandler` function/signal needs a `// @ipc public:` or `// @ipc internal:` line above it; run `scripts/ipc-lint` ([core.md](docs/components/core.md#ipc-and-rtfsctl)).
- Never reference `PowerProfiles` outside `PowerProfileState.qml` ([core.md](docs/components/core.md#power-profiles)).
- Bar: keep the color order, ask before changing it ([bar.md](docs/components/bar.md#blocks-and-colors)).
- Dialogs inside the shell use the shared `Dialog*` parts, never rtfs-ui/IPC ([dialogs.md](docs/components/dialogs.md)).
- Layer-surface keyboard focus: never `OnDemand` on anything that appears by itself; anything that must type over other programs' exclusive Top-layer panels (e.g. kitty's quick-access-terminal) is Overlay + Exclusive ([research/niri.md](docs/research/niri.md)).
- The lock screen is security-critical: read [lock-screen.md](docs/components/lock-screen.md) before touching it.
- Files in `shell/`: bar modules `*Block.qml`, popups/panels `*Popup.qml`, data-source singletons named after the source, shared widgets by role (`Tooltip.qml`), assets in `shell/assets/`. A new QML file needs a qs restart.
- Replacing a waybar module does not delete its niri-side script while `nt` still uses it (e.g. `scripts/battery` → `nt bat`).

## QuickShell

- Pinned to the release 0.3.2 (install details: [development.md](docs/development.md#quickshell-install-author)). Use the documentation for that version (quickshell.org has versioned docs); APIs differ between versions. Verify an API exists in the pinned version before using it, rather than relying on memory or examples written for master.
- Known pitfalls: [research/quickshell.md](docs/research/quickshell.md), [research/qt.md](docs/research/qt.md). Check new QML with the windowless test before asking the user to look ([development.md](docs/development.md#checking-a-change)).
- When a QML/QuickShell concept is used for the first time (bindings, Singletons, PanelWindow, Process, etc.), briefly explain it to the user; explain pitfalls when they come up. Code comments explain *why*, not QML basics.

## Memories

`memories/` holds only working habits for agents, one fact per file (frontmatter: `name`, `description`, `metadata.type`; body with **Why:** / **How to apply:**; link with `[[name]]`). `~/.claude/projects/-home-ronmi-sync-data-play-rtfs/memory` is a symlink to it. Keep `memories/MEMORY.md` and the index below in sync.

- [forgejo-ci](memories/forgejo-ci.md) — how the user wants Forgejo Actions written: stock actions, hand-write only the Debian registry upload (private: excluded from public snapshots)

## Working rules

- Record the purpose and the premise behind each decision in `INTENT.md`; when a premise changes, re-check every decision resting on it in the same change. A choice with no recorded purpose (including current behavior not listed in `INTENT.md`) is not a requirement: ask before building on it. (Details: `doc-management` skill.)
- Branches: `master` is always releasable; experimental features live on their own branch, rebased onto `master` (currently none). Put each commit on the branch it belongs to ([development.md](docs/development.md#branches-author)).
- When something is built, changed or verified, update the matching `docs/components/` file (and `INTENT.md` for decisions and open work) in the same change. New facts about external systems go to `docs/research/`.
- Global rule 6 (token budgets) does NOT apply to this project: the user is testing whether a relaxed budget works better for exploratory work. Rule 10 (checkpoints) still applies.
- Secrets: `./.env` holds secrets (currently none). Use them only via environment variables; never read, print, grep, copy or otherwise inspect `.env` by any means (including Bash). Never commit it.
- Commit only when the user asks.

## Language

This project is used by the user (and Claude) and read by the public, so it overrides the global language preference by audience:
- Traditional Chinese (Taiwan): `INTENT.md`, `README.tw.md`, `INSTALL.tw.md`, `debian/README.Debian`, reports, code comments, commit messages, and text shown in the shell UI (buttons, tooltips, menus; through `I18n.tr()`). Make sure the shell's font config covers CJK.
- American English: identifiers, this CLAUDE.md, `docs/`, `memories/` (for agents); `README.md`, `README.en.md`, `INSTALL.en.md` (public; keep them in sync with the Chinese ones when disclaimers, requirements, features or install steps change).
