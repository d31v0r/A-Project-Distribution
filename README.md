# A-Project Distribution

Публичный репозиторий метаданных игровых сборок и новостей для A-Project Launcher.

## Структура

```text
catalog/index.json(.sig)
news/index.json(.sig)
manifests/main.json(.sig)
manifests/technical.json(.sig)
```

Все JSON обязательны с соседним Ed25519 `.sig`. Подпись делается из репозитория лаунчера:

```powershell
.\tools\sign-distribution.ps1 -DistributionPath D:\Github\A-Project-Distribution
```

Публичный ключ встраивается в лаунчер через `APROJECT_DISTRIBUTION_PUBLIC_KEY`. Private key в этот репозиторий не класть.

## URL

- Каталог: `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/catalog/index.json`
- Новости: `https://raw.githubusercontent.com/d31v0r/A-Project-Distribution/main/news/index.json`

## Новости из Discord

```powershell
$env:DISCORD_BOT_TOKEN = '...'
.\tools\sync-discord-news.ps1 -DistributionPath D:\Github\A-Project-Distribution -ChannelId <id> -GuildId <id> -Sign
```

Коммитьте `news/index.json` вместе с `news/index.json.sig`. Bot token только в env/CI secret.

## Сборки

Сейчас в каталоге профили `main` и `technical` (Minecraft 1.20.1 / Forge 47.4.29 / Java 17). Файлы модов — через HTTPS Release assets; в манифесте путь, url и SHA-256.

```powershell
(Get-FileHash .\file.jar -Algorithm SHA256).Hash.ToLower()
```

После правок JSON — снова `sign-distribution.ps1`, затем commit JSON+.sig одним коммитом.

## Безопасность

- Не добавляйте GitHub PAT, Discord bot token, пароли или private keys.
- Только HTTPS URL.
- SHA-256 должен совпадать с точными байтами опубликованного файла.
- Не пересохраняйте JSON после подписи без повторного sign.
