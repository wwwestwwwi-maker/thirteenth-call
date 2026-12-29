# Тринадцатый звонок

Нативная хоррор-визуальная новелла для iPhone: SwiftUI, iOS 17+, только
landscape, без HTML/WebView и внешних зависимостей. Bundle ID
`com.tima.thirteenthcall`, версия 1.0.0 (1). Собирается в unsigned IPA
через XcodeGen + GitHub Actions (macos-15), как Expressive Keys.

## Куда класть файлы (точно)

### История — обычный текст

```
Story/story.json
```

`build-ipa.sh` копирует его в `ThirteenthCall/Resources/Story/story.json`,
откуда он попадает в бандл как `Resources/Story/story.json`. Движок читает
его оттуда. Если `Story/story.json` нет, сборка падает с понятной ошибкой.

### Арт — base64-текст в AssetsB64/

Бинарные файлы не проходят snapshot push, поэтому арт лежит в репозитории
как base64: имя файла = имя ассета + `.b64`. `build-ipa.sh` декодирует всё
из `AssetsB64/*.b64` в `ThirteenthCall/Resources/Assets/` (на macOS
`base64 -D -i <файл> -o <выход>`), и папка `Resources/` целиком копируется
в бандл как folder reference.

Фоны и CG — **JPG**, спрайты персонажей — **PNG**, иконка — **PNG**.
Движок ищет фон/CG сначала как `.jpg`, потом как `.png`; спрайты — сначала
`.png`, потом `.jpg`. Отсутствующий ассет не роняет игру: фон заменяется
тёмным градиентом с луной, персонаж — силуэтом-заглушкой.

Ожидаемые файлы в `AssetsB64/`:

```
# Фоны и CG (JPG, лучше 2532x1170 или 1920x1080, landscape)
bg_station.jpg.b64
bg_school.jpg.b64
bg_shrine.jpg.b64
bg_train.jpg.b64
bg_town.jpg.b64
bg_mirror.jpg.b64
cg_title.jpg.b64        # главный экран
cg_sister.jpg.b64
cg_conductor.jpg.b64
cg_dawn.jpg.b64

# Спрайты персонажей (PNG с прозрачностью, в полный рост)
char_misaki_normal.png.b64
char_misaki_scared.png.b64
char_misaki_dark.png.b64
char_ren_normal.png.b64
char_ren_scared.png.b64
char_ren_dark.png.b64
char_yuki_normal.png.b64
char_yuki_scared.png.b64
char_yuki_dark.png.b64
char_conductor_normal.png.b64
char_conductor_scared.png.b64
char_conductor_dark.png.b64

# Иконка приложения: PNG 1024x1024, без прозрачности (alpha)
AppIcon.png.b64
```

Закодировать файл в base64 (macOS):

```sh
base64 -i bg_station.jpg -o AssetsB64/bg_station.jpg.b64
```

### Иконка приложения

`build-ipa.sh` берёт декодированный `AppIcon.png`, через `sips` нарезает
все размеры и генерирует `ThirteenthCall/Assets.xcassets/AppIcon.appiconset`
(Contents.json + icon-*.png). В `project.yml` задан
`ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`, поэтому иконка реально
попадает в приложение (`Assets.car` в бандле, скрипт это проверяет).
Если `AppIcon.png.b64` нет, генерируется тёмная заглушка, сборка не падает.

## Как собрать

Локально на Mac или в GitHub Actions (macos-15):

```sh
brew install xcodegen   # если ещё нет
./build-ipa.sh
```

Скрипт: копирует story, декодирует ассеты, генерирует иконку,
`xcodegen generate`, `xcodebuild` Release/iphoneos с
`CODE_SIGNING_ALLOWED=NO`, проверяет `.app`, `Resources/Story/story.json`
и `Assets.car`, упаковывает `ThirteenthCall-unsigned.ipa`.
Ставить через AltStore / SideStore / TrollStore.

Важно: собирать именно через `build-ipa.sh`, а не голым `xcodegen` —
папки `ThirteenthCall/Resources/` и `Assets.xcassets` генерируются
скриптом и в репозитории не лежат (они в `.gitignore`).

## Структура

```
project.yml                  XcodeGen: один target ThirteenthCall, iOS 17
build-ipa.sh                 декодирование ассетов + иконка + сборка IPA
Story/story.json             сценарий (текст, лежит в репозитории)
AssetsB64/*.b64              арт в base64 (текст, лежит в репозитории)
ThirteenthCall/
  ThirteenthCallApp.swift    @main, роутер экранов
  Models.swift               формат story.json, сейв, настройки
  GameEngine.swift           движок: узлы, флаги, выборы, концовки, автосейв
  Theme.swift                тема, загрузка картинок, фон, спрайты, кнопки
  MenuViews.swift            меню, галерея концовок, настройки, экран концовки
  GameView.swift             игровой экран, выборы, эффекты, дождь, журнал
  AmbientAudio.swift         процедурный эмбиент через AVAudioEngine
  Resources/                 ГЕНЕРИРУЕТСЯ build-ipa.sh (Story/ + Assets/)
  Assets.xcassets/           ГЕНЕРИРУЕТСЯ build-ipa.sh (AppIcon)
```

## Формат story.json

```json
{"title":"...","start":"n001","nodes":[
  {"id":"n001","chapter":"Глава 1","bg":"bg_station",
   "chars":[{"id":"misaki","pos":"center","variant":"normal"}],
   "speaker":"Мисаки","text":"...","effect":"none","next":"n002"},
  {"id":"n010","bg":"bg_school","text":"...","choices":[
    {"text":"...","next":"n011","set":{"trust_ren":1}}]},
  {"id":"n100","text":"...","next":"n103","nextIf":[
    {"flag":"trust_ren","gte":2,"next":"n101"},
    {"flag":"said_name","equals":true,"next":"n102"}]},
  {"id":"n900","bg":"cg_dawn","text":"...",
   "ending":{"id":"dawn","title":"Концовка 1. Рассвет"}}
]}
```

- `bg` — имя без расширения (`bg_station` → `bg_station.jpg`).
- `chars[].id` + `variant` → `char_<id>_<variant>.png`, `pos`: left/center/right.
- `set`: bool устанавливает флаг, int прибавляется к счётчику.
- `nextIf`: проверяются по порядку, `equals` (bool) или `gte` (int);
  если ни одно не сработало — обычный `next`.
- `effect`: `none`, `glitch`, `shake`, `red`, `rain`, `fade`.
- Финальный узел: `ending` без `next`; текст узла показывается, тап ведёт
  на экран концовки, концовка записывается в галерею.

## Что умеет движок

- Главный экран на `cg_title`: Новая игра / Продолжить (если есть сейв) /
  Концовки (галерея, закрытые — `???`) / Настройки.
- Игровой экран landscape: фон с медленным Ken Burns, спрайты
  left/center/right с анимацией появления, говорящий ярче, остальные
  затемнены; диалоговое окно в аниме-стиле с плашкой имени, печатная
  машинка (тап — допечатать, ещё тап — дальше), индикатор продолжения.
- Выборы кнопками по центру, флаги и счётчики, ветвления через `nextIf`.
- Эффекты: glitch и shake (смещение экрана), red (красная виньетка),
  rain (анимированный дождь на Canvas), fade. Вибрация на страшных
  эффектах, отключается в настройках.
- Верхние кнопки: Авто (задержка настраивается), Пропуск (перемотка до
  выбора/концовки), Журнал (backlog), Меню (сохранить/загрузить/в меню/
  настройки). Автосейв узла, флагов и журнала в UserDefaults.
- Экран концовки: название, счётчик открытых, в меню / начать заново.
- Звук: процедурный эмбиент (низкий гул + редкие колокола) через
  AVAudioEngine, без файлов; mute в настройках.
- Настройки: скорость текста, задержка авто-режима, вибрация, звук;
  всё сохраняется между запусками.
