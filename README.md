# A-Project Distribution

Public metadata for **A-Project Launcher**.

This repository is the source of truth for:

- which builds exist (`catalog/index.json`, schema v2),
- which files each build needs (`manifests/<id>.json`),
- what news the launcher shows (`news/index.json`),
- Ed25519 `.sig` sidecars for every document above.

**License:** [MIT](LICENSE)  
**Launcher:** [A-Project-Launcher](https://github.com/d31v0r/A-Project-Launcher)  
**Editor:** [A-Project-Admin](https://github.com/d31v0r/A-Project-Admin) (static packer — `publish.ps1` commits locally and does not push)

## Live catalog

| ID | Name | Recommended | Minecraft | Loader |
|---|---|---|---|---|
| `build3` | Тестовая 1 | yes | 1.20.1 | Forge 47.4.29 |
| `build2` | Техническая 1 | no | 1.20.1 | Forge 47.4.29 |

Both builds are version `1.0.0`. Their mods are on the **Modrinth CDN** (`cdn.modrinth.com`). GitHub Releases for this repository can be empty: a Release asset is only needed for a file that is not already on Modrinth or CurseForge.

| Document | URL |
|---|---|
| Catalog | `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/catalog/index.json` |
| News | `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/news/index.json` |
| build3 manifest | `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/manifests/build3.json` |
| build2 manifest | `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/manifests/build2.json` |

## Trust model

The launcher fetches each JSON document over HTTPS and requires a sibling **Ed25519** signature:

```text
catalog/index.json         → catalog/index.json.sig
news/index.json            → news/index.json.sig
manifests/build3.json      → manifests/build3.json.sig
manifests/build2.json      → manifests/build2.json.sig
```

- Signature = 128 hex characters (64-byte Ed25519) over the **exact** JSON bytes.
- The public key is compiled into the launcher via the repository variable `APROJECT_DISTRIBUTION_PUBLIC_KEY` (64 hex characters).
- The private key stays on the publisher machine (typically `%USERPROFILE%\.aproject\`) and must never be committed, uploaded, or pasted into CI logs or chat.
- Do not reformat signed JSON. Whitespace changes invalidate the signature.
- `.gitattributes` forces LF for `*.json`, `*.sig`, and `.gitattributes` itself.

`sources.json` is Admin bookkeeping (Modrinth project/version ids). It is **not** signed, and the launcher does not read it.

CI (`.github/workflows/verify-signatures.yml`) checks the catalog, news, and every `manifests/*.json` against its `.sig` on push and pull request to `main`. The job reads `APROJECT_DISTRIBUTION_PUBLIC_KEY` from repository variables. Set that variable to the same public key embedded in the launcher.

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
│   ├── build3.json
│   ├── build3.json.sig
│   ├── build2.json
│   └── build2.json.sig
├── sources.json
├── .gitattributes
├── .github/workflows/verify-signatures.yml
├── LICENSE
└── README.md
```

## Catalog schema (v2)

```json
{
  "schema_version": 2,
  "builds": [
    {
      "id": "build3",
      "name": "Тестовая 1",
      "description": "Описание тестовой сборки 1",
      "version": "1.0.0",
      "minecraft_version": "1.20.1",
      "loader": { "type": "forge", "version": "47.4.29" },
      "manifest_url": "https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/manifests/build3.json",
      "recommended": true
    }
  ]
}
```

- `schema_version` is `2` for new catalogs. The launcher still accepts `1`.
- `id`: unique; ASCII letters, digits, `_`, `-`; max 48 characters.
- `loader.type`: `forge`, `neoforge`, or `fabric`. Install and Play currently support **Forge** only.
- Legacy v1 field `forge_version` is still readable and normalized to `loader`. Prefer the v2 object.
- The first build with `recommended: true` is shown first. The live catalog marks `build3`.

## Manifest schema

```json
{
  "schema_version": 1,
  "id": "build3",
  "name": "Тестовая 1",
  "version": "1.0.0",
  "minecraft_version": "1.20.1",
  "loader": { "type": "forge", "version": "47.4.29" },
  "java_major": 17,
  "files": [
    {
      "path": "mods/appleskin-forge-mc1.20.1-2.5.1.jar",
      "url": "https://cdn.modrinth.com/data/EsAfCjCV/versions/XdXDExVF/appleskin-forge-mc1.20.1-2.5.1.jar",
      "sha256": "e12419e43e3babc810af289403c5cd96bd7f09809b389acc6bb2f122b4b2a426"
    }
  ]
}
```

`build3` also ships JEI and `mezz_config`. `build2` ships BetterF3. URLs in the live manifests point at Modrinth, not GitHub Releases.

Allowed path roots: `mods/` (`.jar` only), `config/`, `resourcepacks/`, `shaderpacks/`, `defaultconfigs/`, `scripts/`.  
Paths are relative, forward-slash only, with no `..` and no absolute or drive paths. URLs must be HTTPS. SHA-256 must match the exact file bytes.

## Operator checklist

1. Edit the build in **A-Project-Admin** and download the publish pack.
2. Unzip it and run `publish.cmd` (that runs `publish.ps1`). The script hashes CDN files, uploads any local (non-CDN) assets to GitHub Releases, signs JSON with the key in `%USERPROFILE%\.aproject\`, and creates a **local** commit. It does not push.
3. Review `cd _repos\distribution`, then `git push origin HEAD` yourself.
4. In the launcher, refresh the catalog and install or play.

Hand-editing signed JSON in this clone requires a new signature before push. From the launcher repo:

```powershell
.\tools\sign-distribution.ps1 -DistributionPath D:\Github\A-Project-Distribution
```

Commit each `.json` together with its `.json.sig`. README, `sources.json`, and CI files are not signed.

If JSON is pushed without a matching signature, launchers ≥ 0.5.0 reject the document.

## News feed

`news/index.json` is schema v1 and is signed the same way as the catalog. Sync it from Discord with `tools/sync-discord-news.ps1` in the launcher repo: pass `-DistributionPath` pointing at this clone, `-ChannelId`, `-GuildId`, and `-Sign`. Put `DISCORD_BOT_TOKEN` in the environment only — never in this repo.

## Security checklist

- No GitHub PATs, Discord bot tokens, passwords, or private keys in this repository.
- HTTPS URLs only.
- SHA-256 must match the published bytes (Modrinth CDN or a Release asset).
- Never re-save signed JSON without signing it again.
- Do not rotate the Distribution private key casually — every installed launcher embeds the matching public key until you ship a new launcher build.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 codexdev.ru.  
Third-party mods stay under their own licenses. This repository hosts distribution metadata; current mod JARs are downloaded from Modrinth.
