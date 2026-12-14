# Команды оператора

Эти значения задал пользователь. Читать их нужно в начале работы, а не угадывать.
Команда приходит в чат буквально, одной строкой; ответ — по-русски.

| команда | что делаю |
| --- | --- |
| `/v?` `/v` | называю текущий номер версии, build id и имя архива в `download/` |
| `/v+` `/vv` | версия + 1: правлю `CLIENT_VERSION`, пересобираю архив `snake_nest_v0XX.zip`, перелинковываю `index.html`, удаляю старый архив, коммит + пуш |
| `/vXXXX` | ставлю версию ровно `XXXX` (ведущие нули сохраняются: `/v0030` → 30, архив `snake_nest_v0030.zip`) + пересборка архива |
| `/rs` | заново тяну ветку `resources` (нужен wildcard-фетч, `remote.origin.fetch` тут зафиксирован на две ветки — делаю `git fetch origin '+refs/heads/*:refs/remotes/origin/*' --prune`), читаю `info.txt` / `desc.txt` по всем разделам и обновляю игру по новой документации |
| `//` | 1) перепроверяю, какие тикеты реально не закрыты → 2) продолжаю их; если блокер — называю его и что нужно сделать → 3) аудит в конце: архив собран и совпадает с кодом, тесты (свои падения отдельно от известных 10), соответствие дропу |
| `/?` `/help` `/info` | этот список |

## Корень репозитория

В корне ровно четыре папки: `snake-nest-game-root` (игра), `snake-nest-db-root`
(деплой базы), `snake-nest-download-root` (архив и `index.html`) и `agent-root`
(мои рабочие файлы). Файлов в корне быть не должно: заметки, проверочные
картинки и дампы кладу в `agent-root`, а не рядом с папками.

## Где что лежит

- `snake-nest-game-root/mygame/app/release.rb` — `CLIENT_VERSION`.
- `snake-nest-game-root/mygame/app/build_id.rb` — в репозитории `dev build`; `package_release.py` перезаписывает его внутри архива строкой `<версия> <короткий хеш коммита>`.
- `snake-nest-download-root/package_release.py` — сборка архива; `snake-nest-download-root/index.html` всегда указывает на единственный актуальный архив в `snake-nest-download-root/download/`.
- `public.snake_nest_release` в проекте Supabase `snake-nest-online` (`ieypkiicvvnmvnvkxlea`) — единственная строка: `latest_version`, `download_url`. Сервер допускает к онлайну клиента, чей `CLIENT_VERSION` не ниже `latest_version`.

## Правило версии

Номер версии меняется только по `/v+`, `/vv` или `/vXXXX`. Своей волей — никогда.
