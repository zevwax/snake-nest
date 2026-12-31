# Веб-билд: свой сайт и itch.io

Веб-версию собирает сам движок. В `snake-nest-game-root` уже лежат
`dragonruby-publish.exe`, готовая html5-заготовка `.dragonruby/stubs/html5`
(загрузчик, `dragonruby-wasm.js`, `dragonruby-wasm.wasm` 3.4 МБ, `index.html`,
`game.css`, сервис-воркер) — для сборки интернет не нужен, он нужен только для
заливки на itch (butler скачивается сам, один раз).

## 0. Пошагово, из папки SDK (то, что на скриншоте)

1. Открыть `mygame\metadata\game_metadata.txt` блокнотом, найти блок
   «Flags Required for releasing a game» и снять `#` с пяти строк, заполнив их:

   ```txt
   devid=ваш_логин_на_itch
   devtitle=Ваше Имя
   gameid=snake-nest
   gametitle=Snake Nest
   version=0035
   ```

   `orientation=landscape` и `aspect_size=720` уже стоят — это и есть кадр
   1280×720, менять не нужно. `icon=` оставить закомментированным: лежащий в
   `metadata\icon.png` — это значок DragonRuby (72×72, без альфы). Свой значок
   кладётся туда же тем же форматом, и только тогда строка включается.

2. Открыть папку SDK в проводнике (как на скриншоте), щёлкнуть по адресной
   строке, набрать `cmd` и Enter — консоль откроется в этой папке. Затем:

   ```bat
   dragonruby-publish --platforms=html5 --package mygame
   ```

   Ключи пишутся слитно, без пробелов вокруг `=`. Если консоль — PowerShell,
   то запускать exe из текущей папки надо через `.\`, иначе PowerShell отвечает
   `dragonruby-publish : The term 'dragonruby-publish' is not recognized`:
   он не ищет программы в текущем каталоге, только в `PATH`.

   ```powershell
   .\dragonruby-publish --platforms=html5 --package mygame
   ```

   Если Defender предложит заблокировать exe — «Подробнее» → «Выполнить в любом
   случае»; это обычная подпись-предупреждение для неподписанного бинарника.

3. Дождаться конца (1–3 минуты). В консоли будет
   `Starting publish for game in directory 'mygame'`, затем `Packaging` и
   десятки строк `Adding '<файл>' to zip...`, последняя строка —
   `Zipfile 'builds\snake-nest-html5-0035.zip' successfully created!`

4. Готовый архив — `snake-nest-game-root\builds\snake-nest-html5-0035.zip`
   (~90 МБ). Внутри `index.html` в **корне** архива, `manifest.json`,
   `dragonruby-html5-loader.js`, `dragonruby-wasm.js/.wasm`, `game.css`,
   `dragonruby-serviceworker.js` и `gamedata\` со всей игрой. Один и тот же
   файл идёт и на itch, и на свой сайт. Папка `builds\` в git не попадает.

5. Проверить локально: распаковать и отдать любым статическим сервером из
   распакованной папки (там, где лежит `index.html`), затем открыть
   `http://localhost:8000`:

   ```bat
   mkdir builds\web
   tar -xf builds\snake-nest-html5-0035.zip -C builds\web
   cd builds\web
   python -m http.server 8000
   ```

   Первый запуск качает игру в IndexedDB браузера (полоса «Downloaded N%»),
   второй — мгновенный. `localhost` считается безопасным контекстом, поэтому
   вложенный сервис-воркер сам выдаёт нужные COOP/COEP. Если в консоли
   `SharedArrayBuffer is not defined` — обновить страницу ещё раз (воркер
   вступает в силу после регистрации).

6. Дальше — разделы 4 (itch.io) и 3 (свой сайт) ниже.

## 1. Одна команда

Сначала в `mygame/metadata/game_metadata.txt` раскомментировать:

```txt
devid=zevwax                 # логин на itch.io
devtitle=Your Name           # имя разработчика на странице игры
gameid=snake-nest            # адрес проекта на itch.io
version=0035                 # номер версии, как CLIENT_VERSION
icon=metadata/icon.png
```

Потом из `snake-nest-game-root` (Windows):

```bat
dragonruby-publish --platforms=html5 --package mygame
```

Результат — `builds\<gameid>-html5-<version>.zip`. Внутри (проверено по
загрузчику `.dragonruby/stubs/html5/dragonruby-html5-loader.js`):

```
index.html               manifest.json              favicon
game.css                 dragonruby-html5-loader.js dragonruby-wasm.js
dragonruby-wasm.wasm     dragonruby-serviceworker.js
gamedata\...             все файлы mygame
```

`manifest.json` — карта «файл → размер и время»: загрузчик качает файлы
`gamedata/*` в IndexedDB и раскладывает их в память wasm. Поэтому первый запуск
качает игру, второй берёт из кэша браузера.

Проверить локально: распаковать zip в папку и оттуда

```
python3 -m http.server 8000
```

и открыть `http://localhost:8000` (`localhost` — «безопасный контекст», на нём
`SharedArrayBuffer` разрешён; сервис-воркер из комплекта сам добавит нужные
заголовки).

## 2. Что требует браузер

- **HTTPS** (или `localhost`) — без него нет `SharedArrayBuffer`.
- Заголовки на все ответы, иначе движок не стартует:

  ```
  Cross-Origin-Opener-Policy: same-origin
  Cross-Origin-Embedder-Policy: require-corp
  ```

- Тип `application/wasm` для `.wasm`.
- `dragonruby-serviceworker.js` умеет добавлять COOP/COEP сам (так игра живёт на
  itch и на GitHub Pages), но заголовки с сервера надёжнее: воркер включается
  только со второго захода и падает при жёсткой блокировке сторонних скриптов.

## 3. Свой сайт

На сайт идёт **не zip, а его содержимое**: корень сайта — это папка, где лежит
`index.html`. То есть из `builds\snake-nest-html5-0036\` (папка рядом с zip
создаётся при упаковке) или из распакованного `snake-nest-html5.zip`
переносится всё целиком:

```
index.html                        manifest.json
favicon.png                       game.css
dragonruby-html5-loader.js        dragonruby-serviceworker.js
dragonruby-wasm.js                dragonruby-wasm.wasm
gamedata\                         (вся игра, ~85 МБ)
```

Старую сборку заменять целиком: прежний `gamedata/` удалить, новый положить на
его место. `manifest.json` — карта именно этого каталога, поэтому смесь двух
сборок даёт вечное «Downloaded 100%» и старт, который не наступает. Сам zip на
сайт не нужен — он для itch и для архива.

Проверить, что живо новое: в левом нижнем углу экрана входа стоит штамп
`v 0036 …`. Если там старый номер — браузер отдаёт кэш: `Ctrl+Shift+R`, в
крайнем случае DevTools → Application → Storage → Clear site data.

nginx (`/etc/nginx/sites-available/snake-nest`):

```nginx
server {
  listen 443 ssl http2;
  server_name snake-nest.example.com;
  root /var/www/snake-nest;          # сюда распакован zip
  index index.html;

  add_header Cross-Origin-Opener-Policy   same-origin  always;
  add_header Cross-Origin-Embedder-Policy require-corp always;

  types { application/wasm wasm; }

  location = /index.html    { add_header Cache-Control "no-store"; }
  location = /manifest.json { add_header Cache-Control "no-cache"; }
  location /gamedata/       { add_header Cache-Control "no-cache"; }
}
```

Имена файлов в `gamedata/` не хэшируются, поэтому `no-cache` (сверка по размеру
и времени из манифеста), а не `immutable`.

Caddy:

```
snake-nest.example.com {
  root * /var/www/snake-nest
  header Cross-Origin-Opener-Policy same-origin
  header Cross-Origin-Embedder-Policy require-corp
  file_server
}
```

Netlify / Cloudflare Pages — файл `_headers` рядом с `index.html`:

```
/*
  Cross-Origin-Opener-Policy: same-origin
  Cross-Origin-Embedder-Policy: require-corp
```

Apache (`.htaccess`):

```apache
Header set Cross-Origin-Opener-Policy "same-origin"
Header set Cross-Origin-Embedder-Policy "require-corp"
AddType application/wasm .wasm
```

Встраивание в iframe чужой страницы потребует ещё
`Cross-Origin-Resource-Policy: cross-origin`.

Готовый статический сервер с этими заголовками лежит рядом:
`python3 web/serve_game.py <папка-сборки> <порт>` (`web/serve_game.py`
из корня `snake-nest-game-root`; папка по умолчанию — `web/game-build/`).
Для nginx тот же набор — `web/game/nginx-game.snippet`, для
Netlify/Cloudflare Pages — `web/game/_headers` рядом с `index.html`.

### Телефон (Android): почему чёрный экран с крестом и что проверить

Чёрный экран с большим крестом посредине и надписью про
`SharedArrayBuffer` — это загрузчик, который не смог запустить wasm:
браузер без COOP/COEP не даёт `SharedArrayBuffer`, а движку он нужен.
На телефоне это выглядит как «веб-сборка не запускается», хотя файлы
отдаются исправно. Лечится заголовками выше; сервис-воркер движка умеет
добавлять их сам, но только со второго захода и только если сам файл
воркера отдаётся нормально. Порядок проверки на хосте:

1. `dragonruby-serviceworker.js` открывается напрямую с кодом 200 и
   типом `text/javascript` (не редирект на вход, не HTML-заглушка):
   иначе регистрация падает и телефон навсегда остаётся на надписи про
   SharedArrayBuffer. Заголовки COOP/COEP нужны и на самом `index.html` —
   тогда воркер вообще не обязателен.
2. После исправления заголовков на сервере телефонному браузеру нужно
   сбросить старую регистрацию: настройки сайта → «Очистить данные»
   (Clear site data), затем открыть заново. Первый заход зарегистрирует
   воркер и один раз перезагрузится под его контролем — это норма.
3. Нужен полноценный Chrome (или Firefox): встроенные браузеры соцсетей
   и часть фирменных браузеров не поддерживают ни сервис-воркеры, ни
   SharedArrayBuffer — там веб-версии не будет никакой, это не чинится.

Игра кадр 1280×720 горизонтальный. В портрете канвас вписывается в экран
по 16:9 с чёрными полями и подсказкой «поверните устройство», касания при
этом считаются от прямоугольника канваса, поэтому кнопки нажимаются
точно; игра полноценно играется лёжа. Пальцы движок превращает в мышь
(нажатия кнопок и перетаскивание карт идут тем же путём), а браузерные
жесты поверх игры отключены разметкой страницы: `viewport` без зума,
`touch-action: none` на канвасе и запрет pull-to-refresh. Масштабировать
страницу пальцами поверх игры нельзя специально — пинч браузеру не
отдаётся, его забирает движок.

## 4. itch.io

1. <https://itch.io/game/new> → **Kind of project: HTML** (бинарии при этом тоже
   поддерживаются).
2. Заполнить `game_metadata.txt` (шаг 1) и выполнить из `snake-nest-game-root`:

   ```bat
   dragonruby-publish mygame
   ```

   Он соберёт все платформы, сам скачает butler в
   `.dragonruby\itchio-butler\` и зальёт html5-архив в канал `html5`. Либо
   вручную:

   ```bat
   butler push builds\snake-nest-html5-0035.zip zevwax/snake-nest:html5 --userversion 0035
   ```

3. На странице игры: загрузить zip → галочка **«This file will be played in the
   browser»**; **Embed options**: ☑ **SharedArrayBuffer support**, **Viewport**
   **1280×720** (наш кадр 1280×720, `aspect_size=720`), ☑ **Fullscreen**;
   мобильный вид не нужен. После первого сохранения **перепроверить** embed —
   itch иногда теряет настройки при создании страницы.

Альтернатива без движка: zip из шага 1 заливается через Uploads руками, butler
для этого не обязателен.

## 5. Вес: прочитать до первой сборки

Сейчас `mygame` — около **93 МБ**, и всё это первый запуск в браузере тянет
целиком:

| что | сколько |
| --- | --- |
| `sounds/music` (7 mp3) | 48 МБ (Maestro 26, Campfire 7.7, ambient 7.3, Rattlesnake 5.3, Authentic 3.6, The Wick 3.2) |
| `sprites` | 39 МБ, из них `resources_e3d2ddf` — 35 МБ (`background.gif` один 14 МБ) |
| `sounds/sfx` (18 wav) | 5 МБ |
| `tests`, `app`, `fonts`, `metadata` | ~1.5 МБ |

На 10 Мбит/с это ~1.5 минуты до первого кадра, на мобильном — заметно больше.
Что даёт больше всего:

- музыку в opus/ogg ~96 kbps: 48 МБ → ~12 МБ
  (`ffmpeg -i in.mp3 -c:a libvorbis -q:a 4 out.ogg`);
- wav в sfx → ogg (по гайду движка), ещё ~4 МБ;
- `background.gif` — 14 МБ: урезать кадры/размер или пересобрать;
- `pngquant`/`oxipng` по `sprites` — обычно −40…60 %;
- `ignore_directories=tests` в `game_metadata.txt` — убирает тесты из сборки.

## 6. Что проверить в вебе

- **Сохранения** идут через IDBFS — работают и переживают перезагрузку.
- **Аккаунт и облачный прогресс**: код ходит в Supabase через
  `DR.http_post_body`, а в html5 этот вызов уходит в браузерный fetch. Браузер
  выбрасывает любой ответ с чужого хоста, если в нём нет заголовков CORS, а
  edge-функции Supabase их не посылают — поэтому веб-сборка спрашивает не сами
  функции, а дверь `snake-nest-cors`: она отвечает с заголовками и передаёт тело
  в нужную функцию (`?to=name-auth`, `to=account`, `to=login`, `to=register`,
  `to=device`). Настольная сборка сокетом ходит в функцию напрямую
  (`account_direct_build?`). Если после пересборки вход в вебе всё ещё падает —
  смотреть консоль браузера: там будет либо CORS, либо отказ fetch-моста.
  Прямые вызовы `/rest/v1/rpc/...` и `/auth/v1/...` идут мимо двери: у шлюза
  Supabase CORS открыт.
- **`snake_nest_release.json`** в вебе не появится: гейт версии просто выключен,
  пока файл не положен рядом с игрой.
- **Ввод**: всё меню на мыши, в вебе это мышь и тач; клавиатура нужна полям
  ввода аккаунта. На телефоне игра — горизонтальный кадр: в портрете он
  вписан по 16:9 с подсказкой повернуть устройство, кнопки и карты
  перетаскиваются пальцем (раздел «Телефон (Android)» выше).
- **Фокус окна**: у нас нет паузы при потере фокуса — в вебе игра продолжит
  считать тики в фоновой вкладке. Рецепт паузы есть в
  `docs/guides/deploying-to-itch.md`.
- `builds/` больше не попадает в git (`.gitignore`).
