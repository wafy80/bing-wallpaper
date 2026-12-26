# Bing Wallpaper Archive & Gallery

An automated, self-hosted collection of Microsoft Bing daily wallpapers.

Every day the project fetches the latest Bing wallpaper across multiple regional markets, downloads it in the highest available resolution, adds the title and copyright watermark, and publishes everything to a static web gallery hosted on GitHub Pages. Images are stored as monthly GitHub Releases to keep the repository small, while lightweight metadata files describe each wallpaper.

**Live gallery:** https://wafy80.github.io/bing-wallpaper/

---

## Table of contents

- [How it works](#how-it-works)
- [Repository layout](#repository-layout)
- [Quick start](#quick-start)
- [Configuration](#configuration)
- [Scripts reference](#scripts-reference)
- [Metadata format](#metadata-format)
- [Storage model](#storage-model)
- [GitHub Actions](#github-actions)
- [Gallery features](#gallery-features)
- [Contributing](#contributing)
- [Good first issues](#good-first-issues)
- [Troubleshooting](#troubleshooting)
- [Credits](#credits)

---

## How it works

```text
Bing HPImageArchive API
        │
        ▼
scripts/download-today.sh ──► docs/bing_<Key>.jpg + docs/bing_<Key>.txt
        │                          (watermarked image + metadata)
        ▼
scripts/upload-to-releases.sh ──► GitHub Releases (wallpapers-YYYY-MM)
        │                           + docs/releases-manifest.json
        ▼
scripts/generate-gallery.sh ──► docs/index.html (+ docs/thumbs/)
        │
        ▼
GitHub Pages (static gallery)
```

1. **Fetch** — `download-today.sh` queries Bing's public `HPImageArchive` endpoint for each configured market.
2. **Download** — tries UHD (`_UHD.jpg`), then 4K, then 1920×1080.
3. **Deduplicate** — the Bing image key (for example `OHR.HolidayNeddick_…`) identifies the same wallpaper across markets; duplicates are skipped.
4. **Watermark** — when ImageMagick is available, the title and copyright are drawn on the image.
5. **Describe** — a `.txt` sidecar file records title, copyright, date, market, hash and URL.
6. **Publish images** — images are uploaded to monthly GitHub Releases and indexed in `docs/releases-manifest.json`.
7. **Build gallery** — `generate-gallery.sh` reads all metadata files and emits a single static `docs/index.html` with a Year → Month accordion, search, market filter, lightbox and download/share actions.

The repository keeps only metadata, thumbnails and the generated page. Full-size images are delivered from GitHub Releases via the manifest.

---

## Repository layout

```text
.
├── .github/workflows/
│   ├── daily-wp.yml          # Scheduled update pipeline (every 12 hours)
│   └── copy-releases.yml     # Manual utility to copy releases between repos
├── docs/                     # GitHub Pages root
│   ├── index.html            # Generated gallery (do not edit by hand)
│   ├── thumbs/               # Generated 300px thumbnails
│   ├── bing_*.txt            # One metadata file per wallpaper
│   └── releases-manifest.json
└── scripts/
    ├── download-today.sh       # Fetch today's wallpapers from Bing
    ├── generate-gallery.sh     # Build docs/index.html
    ├── upload-to-releases.sh   # Upload images to monthly GitHub Releases
    ├── download-from-releases.sh # Restore all images locally (bash)
    ├── download-from-releases.py # Restore all images locally (Python)
    └── config.conf.example     # Example configuration
```

---

## Quick start

### Prerequisites

Required for the core scripts:

- **bash** (Linux, macOS, Windows via Git Bash/WSL/Cygwin)
- **curl**
- **jq**
- **ImageMagick** (`convert`, `identify`) — optional, used for watermarks and thumbnails
- **GitHub CLI** (`gh`) — only for `upload-to-releases.sh`

Python 3 is needed only for `download-from-releases.py`.

### Download today's wallpapers

```bash
cd scripts
cp config.conf.example config.conf   # edit paths if you like
bash download-today.sh
```

By default images and metadata are written to `docs/`.

### Build the gallery

```bash
bash scripts/generate-gallery.sh
# then open docs/index.html
```

### Publish images to GitHub Releases

```bash
gh auth login                 # or export GITHUB_TOKEN
bash scripts/upload-to-releases.sh
```

### Restore all wallpapers locally

```bash
bash scripts/download-from-releases.sh      # or:
python3 scripts/download-from-releases.py
```

---

## Configuration

Copy `scripts/config.conf.example` to `scripts/config.conf` and adjust the values. The file is sourced by most scripts.

| Variable | Default | Description |
| --- | --- | --- |
| `WALLPAPER_DIR` | `docs` | Output directory for images, metadata and the gallery |
| `SAVE_METADATA` | `true` | Write a `.txt` sidecar for every downloaded image |
| `GENERATE_GALLERY` | `true` | Read by the download script; gallery generation is also run explicitly by the workflow |
| `THUMB_SIZE` | `300` | Thumbnail width in pixels for `generate-gallery.sh` |

> `config.conf.example` also lists `FILENAME_FORMAT`, `BATCH_SIZE`, `DOWNLOAD_DELAY`, `BING_MARKET`, `DAILY_MARKETS` and `ENABLE_NOTIFICATIONS`. These keys are example settings from earlier versions and are not currently read by the scripts. See [Good first issues](#good-first-issues) if you would like to wire them up.

Markets downloaded daily are defined in the `MARKETS` array inside `scripts/download-today.sh`:

`en-US`, `en-GB`, `en-CA`, `en-AU`, `en-IN`, `it-IT`, `es-ES`, `fr-FR`, `fr-CA`, `pt-BR`, `de-DE`, `ja-JP`, `zh-CN`.

---

## Scripts reference

### `scripts/download-today.sh`

Downloads today's wallpaper for every configured market.

- Queries `https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=1&mkt=<market>`.
- Extracts the OHR image key; skips a wallpaper already seen from a higher-priority market or already present on disk.
- Falls back from UHD to 4K to 1080p when a resolution is unavailable.
- Adds a title/copyright watermark with `convert` when available.
- Writes `docs/bing_<Key>.jpg` and a matching `.txt` metadata file.

### `scripts/generate-gallery.sh`

Builds the static site from metadata files.

- Reads all `docs/bing_*.txt` and `docs/bing-*.txt` files.
- Generates thumbnails into `docs/thumbs/` when local `.jpg` files exist.
- Resolves full-size image URLs from `docs/releases-manifest.json`, falling back to the `wallpapers-<YYYY-MM>` release pattern.
- Emits `docs/index.html` with a Year → Month accordion, text search, market filter, lightbox navigation and share/download buttons.

### `scripts/upload-to-releases.sh`

Publishes images to GitHub Releases using the `gh` CLI.

- Groups metadata files by month (`Date: YYYYMMDD`).
- Creates or reuses the release `wallpapers-YYYY-MM`.
- Uploads missing `.jpg` assets, skipping files already present in the release.
- Regenerates `docs/releases-manifest.json` (format version 2).

### `scripts/download-from-releases.sh`

Cross-platform Bash downloader for the published wallpapers.

- `-m, --manifest` — download using `releases-manifest.json` (default when present).
- `-a, --all` — download every `wallpapers-*` release.
- `-d, --dir PATH` — destination directory.
- `-r, --repo USER/REPO` — source repository (default `wafy80/bing-wallpaper`).
- `GITHUB_TOKEN` is optional and raises API rate limits.

### `scripts/download-from-releases.py`

Python equivalent for end users, including downloading from the published `index.html` list of `data-full` URLs. Run with `--help` for options (`-d`, `-r`, `-a`, `--delay`).

---

## Metadata format

Each wallpaper has a sidecar file in `docs/`, named after the image:

```text
Title: Coyote Buttes, Vermilion Cliffs National Monument, Arizona
Copyright: © James Hager/Getty Images
Date: 20260903
Full Date: 202609030700
Hash: 293dfaa334b21acfa31c774a85f79534
URL: https://www.bing.com/th?id=OHR.AZWilderness_EN-US4070936347_UHD.jpg&rf=LaDigue_UHD.jpg&pid=hp
Market: en-US
Source: Bing Daily Wallpaper
```

| Field | Meaning |
| --- | --- |
| `Title` | Wallpaper title (used by the gallery and watermark) |
| `Copyright` | Copyright and author line |
| `Date` | Start date as `YYYYMMDD` |
| `Full Date` | Raw Bing `fullstartdate` value |
| `Hash` | Bing hash when provided |
| `URL` | Source image URL |
| `Market` | Market code the wallpaper was fetched for |
| `Source` | Constant attribution string |

Older metadata files may have an empty `Hash` or omit fields; the gallery handles missing values.

---

## Storage model

- **Metadata, thumbnails and gallery** live in `docs/` and are served by GitHub Pages.
- **Full-size images** are stored as assets of monthly GitHub Releases named `wallpapers-YYYY-MM`.
- `docs/releases-manifest.json` maps `YYYY-MM` to its release tag, base URL and asset count.
- Files are named `bing_<ImageKey>.jpg`, so the same wallpaper appearing on different dates or markets is stored once.
- Thumbnails are generated at `THUMB_SIZE` pixels wide (default `300`) under `docs/thumbs/`.

---

## GitHub Actions

### `daily-wp.yml`

Runs on a schedule every 12 hours and can be triggered manually.

1. Cleans up the `github-pages` deployment environment and old workflow runs.
2. Installs ImageMagick, curl, jq and fonts.
3. Runs `download-today.sh` and `generate-gallery.sh`.
4. Uploads images with `upload-to-releases.sh` using `GITHUB_TOKEN`.
5. Sends a status notification to ntfy.sh.
6. Squashes the update into a single orphan commit on `main` (metadata, gallery, thumbnails and manifest only).

### `copy-releases.yml`

Manual maintenance workflow that copies `wallpapers-*` releases from one repository to another, with optional `start_tag` / `end_tag` filters and upload retries. Requires a `GH_TOKEN` secret with access to both repositories.

---

## Gallery features

- Year → Month accordion navigation, newest first.
- Instant text search across title, copyright and date.
- Market filter with flags, built from the metadata in the page.
- Lightbox with keyboard navigation (`←`, `→`, `Esc`).
- Per-image Download, Open Full, Copy URL, Copy Info and Share actions.
- Responsive layout for desktop and mobile.
- Fully static: no backend, no build step beyond `generate-gallery.sh`.

---

## Contributing

Contributions are welcome — bug fixes, new markets, gallery improvements, documentation and tooling ideas.

### Getting set up

```bash
git clone https://github.com/wafy80/bing-wallpaper.git
cd bing-wallpaper/scripts
cp config.conf.example config.conf
```

Use a scratch directory for experiments so you do not overwrite the repository's `docs/`:

```bash
WALLPAPER_DIR=/tmp/bing-test bash scripts/download-today.sh
WALLPAPER_DIR=/tmp/bing-test bash scripts/generate-gallery.sh
```

### Before opening a pull request

1. Keep changes focused; one topic per PR.
2. Run `bash -n` on every shell script you touched.
3. Test shell changes with `WALLPAPER_DIR` pointing to a temporary directory.
4. Do not hand-edit `docs/index.html` or `docs/thumbs/` — they are generated by `generate-gallery.sh`.
5. Avoid committing full-size `.jpg` images to `docs/`; images belong in GitHub Releases.
6. Write commit messages in English, describing what changed and why.

### Reporting a bug or requesting a feature

Open an issue with:

- What you expected and what happened.
- The command you ran and the relevant output.
- Your OS and tool versions (`bash`, `jq`, `curl`, ImageMagick, `gh`).
- For gallery issues: browser, screen size, and a screenshot if possible.

### Areas where help is especially useful

- **New markets** — adding regional markets and display names to `download-today.sh` and the gallery flag map.
- **Resilience** — better retry/backoff, handling Bing API or GitHub rate limits, and partial-failure recovery.
- **Gallery UX** — accessibility, keyboard support, lazy loading, localization, layout polish.
- **Testing** — there is currently no automated test suite; scripts could use shell-based tests or fixtures.
- **Tooling** — consolidating `download-from-releases.sh` and `.py`, or adding a cross-platform installer.
- **Documentation** — examples, screenshots, troubleshooting notes, translations.

---

## Good first issues

Small, self-contained tasks suitable for a first contribution:

- Add a market to the daily download list and gallery flag map.
- Improve the gallery search placeholder and empty-state text.
- Add `bash -n` / ShellCheck checks to the workflow.
- Make the watermark font configurable and document it.
- Add a `--help` flag to `download-today.sh`.
- Document metadata fields missing in older files.
- Add a LICENSE file if the project should be reusable by others.

---

## Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| `jq: command not found` | Install `jq` (`apt install jq`, `brew install jq`) |
| Images download but have no watermark | ImageMagick is missing; install it and ensure `convert` is on `PATH` |
| `gh: command not found` or auth error | Install GitHub CLI and run `gh auth login`, or set `GITHUB_TOKEN` |
| Gallery shows `N/A` or empty months | No `docs/bing_*.txt` metadata files were found in `WALLPAPER_DIR` |
| Images missing in the gallery | The full-size file is not attached to its `wallpapers-YYYY-MM` release; run `upload-to-releases.sh` |
| `download-today.sh` downloads nothing | Bing returned the same key for every market (already present) or the API request was rate-limited |

---

## Credits

- Wallpaper data and images are provided by Microsoft Bing and their respective authors; copyright information is preserved in each metadata file.
- Built as a personal automation project by [wafy80](https://github.com/wafy80) and powered by GitHub Actions, GitHub Pages and GitHub Releases.
