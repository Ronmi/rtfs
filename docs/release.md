# Packaging, release and public snapshots

How rtfs is packaged, released and published. The release pipeline and registry are the author's own *(author)*; forks build the deb locally or install from source (`INSTALL.en.md`).

## Debian package

- `debian/` builds the `rtfs` deb: native, `Architecture: all`, depends on the author's own `quickshell` package. The `quickshell` dependency is deliberately unpinned (`>=` only).
- It installs `shell/` and the runtime `scripts/rtfs-*` to `/usr/share/rtfs/{shell,scripts}` (keeping the `shellDir/../scripts` layout the shell relies on), symlinks `/etc/xdg/quickshell` → the shell so it is QuickShell's system-wide default config (a `~/.config/quickshell` symlink takes precedence on the dev machine), and links `rtfs-ui`/`rtfs-zenity`/`rtfs-pinentry`/`rtfs-type` into `/usr/bin`.
- **New runtime scripts must be added to `debian/install`** (`shell/i18n` and the `theme/` outputs are listed there too).
- `debian/README.Debian` (Chinese, shipped) lists the setup outside the package: niri config snippets, polkit/MATE override, gpg-agent, per-machine settings. When a feature needs new niri-side or system config, update it and both `INSTALL.*.md`.
- `theme/` outputs are installed to `/usr/share/rtfs/theme`. The author's niri project and `~/.config/gtk-{3,4}.0/gtk.css` use the installed copies (since 0.8.0), so palette changes reach GTK/Qt/niri only after a release is installed.
- License MIT (`LICENSE`, `debian/copyright`).

## Release *(author)*

- Pushing a tag `v<number>[.<number>…]` runs `.forgejo/workflows/release.yml`: it regenerates `debian/changelog` with the tag's version (the committed changelog is a placeholder for local builds) and uploads the deb to the author's Forgejo Debian registry. Runner, image and secret details are in the workflow file and memory `forgejo-ci` (both private: excluded from public snapshots).
- Tags are cut from `master` only (see [development.md](development.md#branches-author)).

## Public snapshot repo *(author)*

This repository stays private (full history). The public repository is a separate git repo holding one squashed commit per published version, made in two steps (why: `INTENT.md` 定位):

1. `scripts/publish-snapshot prepare [dir] [--ref vX.Y.Z]` exports the tag's files (minus `EXCLUDE` in the script: `.claude/`, `.rmi-work/`, `.forgejo/`, `memories/forgejo-ci.md`, `scripts/publish-snapshot`), stages them and writes a review report (`<dir>/.git/rtfs-snapshot/review.md`: diff stat plus regex hits on added lines — emails, IPs, home paths, private domains, token/key shapes).
2. A human review (the user, possibly with Claude) of the report, the staged diff, and what regexes cannot see: personal life, machine security details, other people's data, screenshots in docs.
3. Only then `scripts/publish-snapshot commit [dir]`, which refuses if the staged tree changed since prepare, commits "rtfs <tag>" and tags it.

Rules:

- Never skip or automate the review step; never push for the user.
- Fix problems in this repo and tag again rather than editing the public tree.
- Notes about what a review removed must not name the removed detail, or they leak it again (lesson from v0.8.3).
- The public repo lives in `.rmi-work/public-repo` (the default `dir`): ignored by `.rmi-work/.gitignore`, excluded from snapshots, synced by Syncthing with the rest of the project. The script only accepts an in-project `dir` under an excluded prefix that git ignores. **Never run `git clean -X`/`-x` here**: it deletes the public repo too.
- What is public: everything not in `EXCLUDE`, including `INTENT.md`, `docs/` and `memories/`.
