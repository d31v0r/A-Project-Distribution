# A-Project Distribution

Public metadata and release assets for **A-Project Launcher**.

This repository is the source of truth for:

- which builds exist (catalog),
- which files each build needs (manifests),
- what news the launcher shows,
- and the actual mod/config blobs attached to GitHub Releases.

**License:** [MIT](LICENSE)  
**Launcher:** [A-Project-Launcher](https://github.com/d31v0r/A-Project-Launcher)  
**Editor:** [A-Project-Admin](https://github.com/d31v0r/A-Project-Admin) (static ZIP packer — never publishes by itself)

## Trust model

Every JSON document here is fetched by the launcher over HTTPS and must ship with a sibling **Ed25519** signature file:

```text
catalog/index.json            → catalog/index.json.sig
news/index.json               → news/index.json.sig
manifests/<build-id>.json     → manifests/<build-id>.json.sig
```

- Signature = 128 hex characters (64-byte Ed25519) over the **exact** JSON bytes.
- Public key is compiled into the launcher via `APROJECT_DISTRIBUTION_PUBLIC_KEY`.
- Private key lives only on the publisher machine (typically `%USERPROFILE%\.aproject\`) — **never** in this repo, Releases, CI logs, or chat.
- Do not reformat JSON after signing. Whitespace changes invalidate the signature.
- Keep LF line endings for JSON and `.sig` (see `.gitattributes`).

Signing is done from the **launcher** clone:

```powershell
.\tools\sign-distribution.ps1 -DistributionPath D:\Github\A-Project-Distribution
```

Always commit `.json` + matching `.json.sig` together.

## Live URLs

| Document | URL |
|---|---|
| Catalog | `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/catalog/index.json` |
| News | `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/news/index.json` |
| Manifest example | `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/manifests/main.json` |

Mod JARs and configs are **not** stored in Git. They are uploaded as GitHub Release assets and referenced by HTTPS URLs inside manifests.

## Repository layout

```text
A-Project-Distribution/
├── catalog/
│   ├── index.json
│   └── index.json.sig
├── news/
│   ├── index.json
│   └── index.json.sig
├── manifests/
│   ├── main.json
│   ├── main.json.sig
│   ├── technical.json
│   └── technical.json.sig
├── .gitattributes
├── LICENSE
└── README.md
```

Release assets live under tags such as `main-1.0.4` (pattern: `<build-id>-<version>`).

## Catalog schema (v2)

```json
{
  "schema_version": 2,
  "builds": [
    {
      "id": "main",
      "name": "Main build",
      "description": "Minecraft 1.20.1, Forge 47.4.29, curated mods.",
      "version": "1.0.4",
      "minecraft_version": "1.20.1",
      "loader": {
        "type": "forge",
        "version": "47.4.29"
      },
      "manifest_url": "https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/manifests/main.json",
      "recommended": true
    }
  ]
}
```

Rules:

- `schema_version` should be `2`.
- `id` unique; ASCII letters, digits, `_`, `-`; max 48 characters.
- `loader.type` one of: `forge`, `neoforge`, `fabric`.
- Launcher **install** currently supports **Forge only**; other known types are accepted in the catalog and rejected at Play until installers exist.
- Legacy v1 field `forge_version` is still readable by the launcher and normalized to `loader: { type: "forge", version: ... }`. Prefer the v2 object for new edits.
- Exactly one build may be `recommended: true` (shown first in the UI).

Current published profiles:

| ID | Purpose |
|---|---|
| `main` | Primary playable build (mods + configs) |
| `technical` | Clean 1.20.1 / Forge 47.4.29 isolation test |

## Manifest schema

```json
{
  "schema_version": 1,
  "id": "main",
  "name": "Main build",
  "version": "1.0.4",
  "minecraft_version": "1.20.1",
  "loader": { "type": "forge", "version": "47.4.29" },
  "java_major": 17,
  "files": [
    {
      "path": "mods/appleskin-forge-mc1.20.1-2.5.0.jar",
      "url": "https://github.com/d31v0r/A-Project-Distribution/releases/download/main-1.0.4/appleskin-forge-mc1.20.1-2.5.0.jar",
      "sha256": "64_lowercase_hex_characters"
    }
  ]
}
```

### Managed paths

Allowed roots:

- `mods/` — `.jar` only
- `config/`
- `resourcepacks/`
- `shaderpacks/`
- `defaultconfigs/`
- `scripts/`

Paths must be relative, forward-slash only, no `..`, no absolute/drive paths.  
URLs must be HTTPS. SHA-256 must match the exact published bytes.

```powershell
(Get-FileHash .\file.jar -Algorithm SHA256).Hash.ToLower()
```

## Publishing a build update

Preferred path for editors who do not want to hand-edit JSON: use **A-Project-Admin**, download the ZIP, then follow the steps below.

Manual path:

1. Prepare files (mods/configs) with stable filenames.
2. Create a GitHub Release with tag `<id>-<version>` (example: `main-1.0.5`).
3. Upload every asset **with the exact filename** referenced by the manifest URL.
4. Update `manifests/<id>.json` (paths, URLs, hashes, version, loader).
5. Update `catalog/index.json` if version / description / loader / recommended flags changed.
6. Sign from the launcher repo:

```powershell
.\tools\sign-distribution.ps1 -DistributionPath D:\Github\A-Project-Distribution
```

7. Commit and push JSON + `.sig` together.
8. Launch the client → refresh catalog → Play.

If JSON is pushed without a matching signature, launchers ≥ 0.5.0 reject the document.

## News feed

`news/index.json` is also signed. Sync from a Discord channel using the launcher helper (bot token only in env / CI secret — never in this repo):

```powershell
$env:DISCORD_BOT_TOKEN = '...'
.\tools\sync-discord-news.ps1 `
  -DistributionPath D:\Github\A-Project-Distribution `
  -ChannelId <channel-id> `
  -GuildId <guild-id> `
  -Sign
```

Commit `news/index.json` + `news/index.json.sig` together.

## Security checklist

- No GitHub PATs, Discord bot tokens, passwords, or private keys in this repository.
- HTTPS URLs only.
- SHA-256 must match Release asset bytes exactly (re-upload with a new name/hash if you rebuild a JAR).
- Never re-save JSON after signing without running `sign-distribution.ps1` again.
- Do not rotate the Distribution private key casually — every installed launcher embeds the matching public key until you ship a new launcher build.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 codexdev.ru.  
Third-party mods remain under their own licenses; this repository only hosts distribution metadata and publisher-chosen Release assets.
