# RockieSearch

This repository is a fork of [driceroland/Search](https://github.com/driceroland/Search),
re-released as **RockieSearch** by RockieStar. Upstream is a macOS browser;
the fork changes its name, its bundle id, its feed and its updater, and
nothing else.

The one rule everything here follows: **the smallest possible diff in
upstream files.** New behaviour lives in new fork-only files, every brand
value lives in one place, and every value falls back to upstream's when the
fork's file is absent. A plain `./build.sh` and the test suite build
upstream's Search, unbranded.

## What differs

Fork-only files (upstream has none of these, so a merge never touches them):

| File | What it is |
|---|---|
| `brand.env` | Every brand value, in one place. Shell vars, sourced by `build.sh` when `ROCKIE=1` is set, and by `publish.sh` and `rockie-release.sh`. |
| `rockie-release.sh` | Builds both chips, notarises, writes the Sparkle appcasts, publishes the site and cuts the GitHub release. |
| `Sources/Search/Brand.swift` | The brand values as Swift, read from `Info.plist` with upstream's value as the fallback. |
| `Sources/Search/SparkleUpdates.swift` | The Sparkle updater, for a branded build only. |
| `.github/workflows/upstream-sync.yml` | Weekly upstream merge into an `upstream-sync` branch and a pull request. |
| `FORK.md` | This file. |

Upstream files touched, and how:

| File | Change |
|---|---|
| `build.sh` | Sources `brand.env` when `ROCKIE=1`; one guarded block after the `Info.plist` heredoc that brands the bundle and writes the Sparkle keys; copies and signs `Sparkle.framework`; signs inside-out instead of `--deep`; `BASE` and the AI-engine team fall back to the brand values; notarises through `asc` when `brand.env` names a profile. |
| `Package.swift` | A `Sparkle` binary target (2.10.1) and `"Sparkle"` in the `Search` target's dependencies. |
| `publish.sh` | Sources `brand.env`; the team in both `codesign -R=` requirements is `${BRAND_TEAM:-7BYKA895MC}`. |
| `Sources/Search/Updater.swift` | `team` is `Brand.team`; `feed` prefers `Brand.feed`; `check(then:)` and `checkByHand()` hand over to Sparkle when it is active. |
| `Sources/Search/Store.swift` | `ownContainer` treats the branded id as the real app; `folder` is named for the brand. |
| `Sources/Search/DevToolsPackages.swift` | The settings suite is named for the running bundle id. |
| `Sources/Search/Webmail.swift` | `otherMailApp` treats both bundle ids as "ours". |
| `Sources/Search/Settings.swift`, `About.swift`, `App.swift` | The user-visible name and maker line come from `Brand`. |
| `Sources/Search/Browser.swift`, `Prefs.swift` | One guarded call each: start Sparkle at launch; keep its download switch in step. |
| `.gitignore` | `.rockie-plan.md`. |

Log subsystems, keychain service names and the `com.officecommun.search.appcast`,
`.ai-engine` and `.devtools.*` signing identifiers are **not** changed: they are
what an upgrade over an installed Search has to keep matching.

## Merging upstream

```sh
git fetch upstream            # https://github.com/driceroland/Search
git merge upstream/main
```

The weekly workflow does this on a branch and opens a pull request. Conflicts
are almost always in `build.sh` — the fork edits it most — and are resolved by
keeping the guarded brand block and taking upstream's changes around it. The
`Info.plist` heredoc and the rest of the file are upstream's.

## Releasing

```sh
./rockie-release.sh              # build both chips, notarise, publish
./rockie-release.sh --skip-build # publish what is already in build/
```

It builds arm64 and Intel, notarises the DMG, the ZIP and the devtools
packages, writes `appcast.xml` per chip (Sparkle, signed with `sign_update`)
beside the old `appcast.json` (AI engine and devtools only), copies
`RockieSearch.dmg` and an `index.html` into the site, force-pushes the site as
a single orphan `gh-pages` commit, and cuts the `rockie-v<version>` GitHub
release.

Needs, once: a Developer ID Application certificate for the team in
`brand.env`, `asc` signed in with the profile `brand.env` names, `gh`
authenticated as a user who can push `MikeChongCan/RockieSearch`, and the
Sparkle EdDSA private key in the login keychain (`sign_update` finds it; never
run `generate_keys` without `-p`).

The DMG and the ZIP hold `RockieSearch.app`: a branded `build.sh` copies the
signed `build/Search.app` under the brand's name before it packs them, so
RockieSearch never replaces an installed upstream `Search.app`. The
executable inside stays `Search`, and `build/Search.app` stays for the tests.
RockieSearch keeps its data in `~/Library/Application Support/RockieSearch`.

## Decisions

- **No passkeys, no iCloud.** The entitlements both need are granted by Apple
  to a specific bundle id and carried in a provisioning profile tied to it.
  The fork's id has neither, so `brand.env` sets
  `SEARCH_ALLOW_NO_PASSKEYS=1` and the branded build ships without the
  restricted entitlements. An upgrade from upstream Search therefore does not
  take its passkeys or its sync along; the fork's data folder is its own.
- **The AI sign-in still points at Office Commun's service.** The AI add-on
  authenticates against upstream's backend; the fork does not run one. It is
  left as it is.
- **No AI engine in the fork's feed.** `appcast.json` carries the devtools
  packages, but the fork does not build or sign an AI engine binary, so no
  `ai` block is written. The old JSON feed stays where it is for exactly this:
  what the app already reads that Sparkle does not carry.
- **Sparkle, not the built-in updater.** The custom updater swaps a bundle in
  place and keeps working for upstream; a branded build hands app updates to
  Sparkle (EdDSA-signed appcast, `SUFeedURL` in `Info.plist`) and the custom
  updater is left to the AI engine and devtools offers alone. It is never
  offered, and never installs, an app.
- **Separate data folder.** A branded build keeps
  `~/Library/Application Support/RockieSearch`, so it never shares history,
  sessions or settings with an installed upstream Search.
