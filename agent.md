# agent.md — Правила работы ИИ-агента

Инструкция для ИИ-агентов, работающих с репозиторием **Auto Plate Tycoon Russia** (Roblox Engine `0.749` / Luau `--!strict` / Rojo `7.7.1`). Интегрирует методологию `roblox-game-skill` и обязательные проектные стандарты `AGENTS.md`.

---

## 1. Обязательный Git-процесс и проверка сборки

1. **Синхронизация перед началом каждого промпта / задачи:**
   - Перед стартом работы по **каждому** новому промпту пользователя обязательно подтянуть актуальные изменения с удалённого репозитория:
     ```bash
     git pull origin main
     ```
     (Если есть локальные незакоммиченные изменения или конфликт — аккуратно синхронизировать через `git fetch origin` и `git merge`/`git rebase`, при необходимости пересобрав `AutoPlateTycoonRussia.rbxl`.)
2. **Коммит после каждой завершённой задачи:**
   - После завершения любой задачи (реализация фичи, исправление бага, рефакторинг или обновление конфигурации) обязательно:
     1. Проверить сборку:
        ```powershell
        rojo build default.project.json -o AutoPlateTycoonRussia.rbxl
        ```
        Команда обязана завершиться с кодом выхода `0`. **Запрещено добавлять `AutoPlateTycoonRussia.rbxl` в `.gitignore`** — бинарный файл `.rbxl` является проверяемым артефактом сборки репозитория.
     2. Проверить наличие `--!strict` на 1-й строке каждого нового/изменённого `.luau`-файла, отсутствие устаревших вызовов (`wait(`, `spawn(`, `delay(`) и отсутствие запрещённых конструкций из `AGENTS.md` (Engine `0.749`).
     3. Проверить `git status -s`.
     4. Выполнить `git add` и `git commit` с осмысленным сообщением (`feat(...)`, `fix(...)`, `chore(...)`).
3. **Пуш по окончании задачи:**
   - После успешного коммита по завершении каждого промпта/задачи обязательно выполнить отправку изменений в удалённый репозиторий:
     ```bash
     git push origin main
     ```

---

## 2. Связь с `AGENTS.md` и приоритет правил

- **Авторитетный источник правил проекта:** `AGENTS.md` (правила Engine `0.749`, `ProfileStore`, `InputValidator`/`RateLimiter`/`requestId`, `ui-ux-pro-max`).
- **Приоритет при расхождениях:** проектные правила `agent.md` и `AGENTS.md` имеют приоритет над общими рекомендациями `roblox-game-skill`:
  1. `AutoPlateTycoonRussia.rbxl` собирается через `rojo build` и отслеживается/проверяется в репозитории (в отличие от общей рекомендации `.gitignore *.rbxl` в `tooling-ecosystem.md`).
  2. Директива `--!strict` обязательна на 1-й строке **каждого** нового или изменённого `.luau`-модуля (строже постепенной типизации).
  3. Для сохранения данных игроков используется исключительно `ServerScriptService/Server/Vendor/ProfileStore` через `PlayerDataService` и `ProfileSchema` (с защитой редкостей `Epic`/`Legendary` от автопродажи), а не сырой `DataStoreService`.
  4. Строго соблюдаются ограничения Engine `0.749`:
     - Кириллические ключи таблиц в квадратных скобках с кавычками: `["АМР"] = true`.
     - Никакого `Ambiguous syntax` (выражение перед строкой, начинающейся с `(`).
     - Только валидные `Enum.Material` (`Metal`, `CorrodedMetal`, `DiamondPlate`; **запрещён** несуществующий `CorrugatedMetal`).
     - Запрещены `Enum.EasingStyle.Spring` / `Bezier`.
     - Запрещены beta-свойства `UIShadow` (`Mode`, `Inset`, `ShowBehindParent`, `Spread`).
     - Все `ScreenGui` создаются с `ResetOnSpawn = false` в `Players.LocalPlayer:WaitForChild("PlayerGui", 10)`.
     - Соблюдается `ui-ux-pro-max`: токены `Client/UI/Theme.luau`, контраст `>= 4.5:1` (WCAG AA), запрет неподдерживаемых глифов (`✕`, `🔒`, `→`) в `Gotham` (использовать ASCII/кириллицу: `X`, `[Закр.]`, `<<`, `>>`, код-теги `ГЛ`, `КР`, `АВ`, `УЛ`, `КЛ`, `СТ`), запрет полноразмерных разделителей внутри `UIListLayout`/`UIGridLayout`, `UiWidgets.createButton` высотой `>= 42–46px`, кнопка `< Назад`.

---

## 3. Определение режима MCP (MCP Mode Auto-Detection)

При старте каждой сессии автоматически определяй доступный режим взаимодействия со Studio:

1. **Full Mode (`MCP_MODE = "full"`, 39 инструментов — `boshyxd/robloxstudio-mcp`):**
   - Индикаторы: `execute_luau`, `get_file_tree`, `grep_scripts`, `create_build`, `search_objects`, `get_instance_properties`, `get_script_source`.
   - Возможности: прямое выполнение Luau в Studio, чтение дерева инстансов, поиск по скриптам, запуск playtest, работа с Creator Store.
2. **Standard Mode (`MCP_MODE = "standard"`, 6 инструментов — `Roblox/studio-rust-mcp-server`):**
   - Индикаторы: `run_code`, `insert_model`, `get_console_output`, `start_stop_play`, `run_script_in_play_mode`, `get_studio_mode`.
   - Возможности: выполнение кода, вставка моделей, чтение консоли, playtest.
3. **Offline / Rojo Mode (`MCP_MODE = "offline"`, 0 MCP-инструментов — текущий режим репозитория):**
   - Работа ведётся напрямую с файловой системой `src/`, `default.project.json`, тестами и проверкой сборки `rojo build default.project.json -o AutoPlateTycoonRussia.rbxl`. Весь код должен быть чистым `--!strict` Luau, готовым к немедленной сборке Rojo без ручных правок в Studio.

---

## 4. Таблица маршрутизации `roblox-game-skill`

Подбирай профильный модуль/методику `roblox-game-skill` по намерению задачи:

| Намерение / Задача (User Intent) | Модули `roblox-game-skill` | Привязка к проекту `auto-plate-tycoon-russia` |
|---|---|---|
| Build a game (simulator/tycoon/RPG/obby/horror/BR) | `workflows/new-game.md` + `templates/genre-{type}.md` + `templates/game-scaffold.md` | ГСК Tycoon loop: `CooperativeBuilder`, `Services/`, `Client/` |
| Fix bug / debug | `workflows/debug-loop.md` + `references/mcp-orchestration.md` | Воспроизведение, трассировка DataModel / Rojo build |
| Save/load data | `references/datastore-persistence.md` | `PlayerDataService` + `ProfileSchema` + `Vendor/ProfileStore` |
| Combat system | `references/combat-systems.md` + `references/security-hardening.md` | Серверная авторитативность, `InputValidator` |
| Shop / gamepass / monetization | `references/monetization-systems.md` + `references/gui-systems.md` | `ShopKiosk` (`Авто-ларёк`), серверная проверка баланса |
| Optimize performance | `workflows/performance-audit.md` + `references/performance-optimization.md` | Свет (`Shadows`), `CastShadow`, частицы, `Heartbeat` |
| Security review | `workflows/security-audit.md` + `references/security-hardening.md` | `Net/InputValidator`, `Net/RateLimiter`, `requestId` |
| Set up Rojo / external tools | `references/tooling-ecosystem.md` | `default.project.json`, Rojo `7.7.1`, локальная сборка `.rbxl` |
| Gotchas / sharp edges / common bugs | `references/sharp-edges.md` | Список `SE-1`..`SE-12` (раздел §5 ниже) |
| General Luau question | `references/luau-mastery.md` | `--!strict` + правила Engine `0.749` из `AGENTS.md` |
| Game design question | `references/game-design-roblox.md` | Баланс экономики, редкости, retention, FTUE |
| Ready to publish | `workflows/publish-checklist.md` | Предпубликационный аудит (раздел §7 ниже) |
| Review monetization | `workflows/monetization-audit.md` | Идемпотентность покупок, анти-paywall баланс |
| Review code quality | `workflows/code-review.md` | Проверка связности, DRY, `--!strict`, утечек памяти |
| Animation / VFX | `references/animation-vfx.md` | `TweenService`, `ParticleEmitter`, `SoundService` |
| Multiplayer / networking | `references/multiplayer-networking.md` | `RemotesSchema`, дельта-обновления, `RateLimiter` |
| Testing | `references/testing-patterns.md` | Проверка `.rbxl`/`.rbxlx`, геометрии и инвариантов |
| Inventory / items | `references/inventory-systems.md` | `PlateInventoryService`, `GaragePlateService`, `BasementService` |
| GUI / UI | `references/gui-systems.md` | `Client/UI/Theme.luau`, `UiWidgets`, `Views/`, `Laptop/` |

**Правило неопределённости:** если намерение задачи неоднозначно, задай один уточняющий вопрос и затем маршрутизируй по таблице.

---

## 5. Золотое правило и Top-12 Sharp Edges (`SE-1`..`SE-12`)

> **Золотое правило (Golden Rule):** **Никогда не доверяй клиенту (Never trust the client).** Любой аргумент `RemoteEvent` / `RemoteFunction` считается контролируемым злоумышленником. Сервер обязан проверять тип, диапазон, конечность (`NaN`/`inf`), владение объектом, дистанцию и кулдаун на каждый запрос.

| ID | Критичность | Опасный паттерн (Gotcha) | Обязательное решение в проекте |
|---|---|---|---|
| `SE-1` | CRITICAL | Потеря данных из-за отсутствия session locking | Использовать `ProfileStore` (`PlayerDataService`), проверять `player:IsDescendantOf(Players)`, обрабатывать `Players:GetPlayers()` при старте. |
| `SE-2` | CRITICAL | Клиентская манипуляция валютой и наградами | Вся математика баланса, редкости, цен, XP и апгрейдов — строго на сервере (`EconomyService`, `PlateRollService`, `UpgradeService`). |
| `SE-3` | CRITICAL | Ошибки `MarketplaceService.ProcessReceipt` | Идемпотентность по `PurchaseId`; выдать награду и записать в профиль **до** возврата `PurchaseGranted` (иначе `NotProcessedYet`). |
| `SE-4` | HIGH | Утечки памяти от неотключённых событий/потоков | Сохранять все `:Connect()`, экземпляры и потоки; отключать и очищать per-player/per-instance состояние в `PlayerRemoving` и `Destroying`. |
| `SE-5` | HIGH | Флуд `RemoteEvent` / `RemoteFunction` | Per-player `RateLimiter` + дедупликация `requestId` на сервере; ограничивать `OnServerInvoke`; **никогда** не вызывать `RemoteFunction:InvokeClient()`. |
| `SE-6` | HIGH | Таймаут `game:BindToClose()` (>30с) | Параллельное сохранение активных профилей через `task.spawn` с бюджетом ~25–27с (в Studio учитывать быстрое завершение). |
| `SE-7` | MEDIUM | Избыточное число `BasePart` на мобильных | Держать видимые `BasePart` < 10 000 (цель 5 000–7 000 на мобильных), `<= ~500` на модель, `Anchored = true` на статике, осознанная настройка `StreamingEnabled`. |
| `SE-8` | MEDIUM | Yielding внутри верхнего уровня `require()` | Никаких `WaitForChild`, `task.wait`, сетевых запросов в корне `ModuleScript`; использовать двухфазную инициализацию `:Init()` / `:Start()`. |
| `SE-9` | MEDIUM | Ловушка длины `#table` при `nil`-дырках | Не присваивать `arr[i] = nil` в массивах; использовать `table.remove()`, `ipairs()` или словари. |
| `SE-10` | LOW | Устаревшие `wait()`, `spawn()`, `delay()` | Использовать только библиотеку `task`: `task.wait()`, `task.spawn()`, `task.delay()`, `task.defer()`, `task.cancel()`. |
| `SE-11` | MEDIUM | Бесконечный yield у `WaitForChild` | Всегда передавать конечный таймаут (`WaitForChild(name, 10)`) и проверять возврат на `nil`. |
| `SE-12` | LOW | Regex вместо Luau string patterns | В Luau используются `%d`, `%w`, `%s`, `%a`, `%.`, нежадный квантификатор `-`, а не `\d`, `\w`, `*?`. |

---

## 6. Продакшен-правила и чеклисты по доменам

### 6.1. Архитектура и Luau (`--!strict`)
- Чёткое разделение слоёв: `ServerScriptService/Server` (логика и данные), `ReplicatedStorage/Shared` (конфиги, типы, схемы remotes), `StarterPlayerScripts/Client` (ввод, камера, UI, локальный звук). Однонаправленный граф зависимостей, без циклических `require()`.
- Модульность: избегать «God-скриптов» (> 300–400 строк бизнес-логики разносить по сервисам/контроллерам) и дублирования (DRY).
- Кэшировать `game:GetService(...)` в начале файла; присваивать `instance.Parent` в последнюю очередь после настройки свойств.
- Предпочитать `typeof()` вместо `type()`, `:IsA()` для сужения типов, `table.freeze()` для неизменяемых конфигов.

### 6.2. Безопасность и `ProfileStore`
- Каждый `OnServerEvent` / `OnServerInvoke` проверяет: `typeof()`, защиту от `NaN` (`v == v`) и `math.huge`, целочисленность (`math.floor(v) == v`), границы `[min, max]`, длину/UTF-8 строк, белый список разрешённых ключей, владение (`OwnerUserId == player.UserId`), дистанцию (`Magnitude <= MAX_RANGE`), отсутствие лишних аргументов, `RateLimiter` и `requestId`.
- Нулевое раскрытие серверных секретов, админ-списков, таблиц дропа/RNG или скрытой экономики в `ReplicatedStorage` / `Client/`. Никогда не отправлять приватные данные игрока через `FireAllClients`.
- Все мутации баланса и инвентаря проходят через единые сервисы (`EconomyService`, `PlateInventoryService`), без прямого изменения `profile.Data.Balance` в обход сервиса.

### 6.3. Производительность (Performance)
- Статическая геометрия мира: `Anchored = true`; видимые `BasePart` < 10 000; предпочитать `MeshPart` (`RenderFidelity.Automatic`) вместо CSG `UnionOperation`.
- **Бюджет света и теней (`Lighting.Technology = "Future"`):** `Shadows = true` только на ключевых источниках (`<= 6–8`, например уличные фонари и главная ёлка); на интерьерных, подвальных и декоративных лампах обязательно `Shadows = false`. Мелкие декоративные пропы (снег, гирлянды, лампочки, листва, инструменты, банки, рамки) имеют `CastShadow = false`.
- **Бюджет частиц:** суммарная эмиссия умеренная (`Rate <= ~200`, `<= 20–30` активных эмиттеров), оптимизированный `Lifetime`/`Speed`.
- **Кадровые циклы и сеть:** объединять `RunService.Heartbeat`, не создавать/уничтожать инстансы и не вызывать длинные цепочки `FindFirstChild` каждый кадр; использовать `table.create`/`table.concat`, батчинг/дельты по сети (< 50 вызовов/с на клиента).

### 6.4. 3D-мир и целостность геометрии (World & Geometry Integrity)
- **Физическое крепление элементов:** ни одна деталь (гирлянды, провода, лампы, козырьки, декор) не должна висеть в небе или отрываться от несущих конструкций/фасадов.
- **Указатели и `SurfaceGui`:** столбы, стойки, рамы и крепления не должны пересекать или перекрывать лицевую читаемую поверхность таблички; явно задавать `Adornee` и `SizingMode` (`FixedSize` / `PixelsPerStud`).
- **Коллизии и габариты:** мелкий неходный декор (гирлянды, провода, кусты, листва, сугробы, наклейки) должен иметь `CanCollide = false`; проходы, ворота (включая 100° дугу открывания), припаркованные машины и мебель не должны пересекаться и блокировать R15/R6-аватара.
- **Сервисные дефолты:** `Players.MaxPlayers` соответствует числу гаражей (`8`), `SoundService.RespectFilteringEnabled = true`, `Workspace.StreamingEnabled` настроен осознанно и безопасно для всех контроллеров и телепортов.

### 6.5. UI/UX
- Адаптивная вёрстка через `Scale` + `UISizeConstraint` / `UIAspectRatioConstraint`; обработка нажатий через `.Activated` (мышь/тач/геймпад) и `ContextActionService`.
- Тач-цели `>= 44x44 px` (`UiWidgets.createButton >= 42–46px`), читаемый текст `>= 14pt`, иерархия `DisplayOrder` (фон `1`, HUD `10`, тосты `50`, модальные окна `100`), `ResetOnSpawn = false`, переключение видимости через `Enabled`, строгий контраст и валидные символы для `Gotham` (`AGENTS.md §3`).

### 6.6. Tycoon-экономика, FTUE и Аудио
- **Цикл прогрессии:** `Earn -> Purchase -> Build -> Automate -> Expand -> (Prestige)`. Экспоненциальная кривая стоимости улучшений с **защитой от софтлока** (пассивный доход гаража и стендовых номеров + доступный старт).
- **FTUE (< 30с до первого действия):** новый игрок сразу понимает цель (кнопка/подсказка к компьютеру гаража, ларьку, воротам).
- **Аудио (`SoundService` + `SoundGroup`):** отдельные группы `SFX`, `Music`, `Ambient`; вариация `PlaybackSpeed` (`0.9..1.1`); очистка одноразовых звуков по `.Ended`; ограничение одновременных звуков (`<= 20–30`).

---

## 7. Чеклист готовности к публикации (Pre-Publish Readiness Checklist)

Перед финальной публикацией проверить все 10 категорий:

1. **Data & Persistence:** сквозное сохранение/загрузка `ProfileStore`, session locking, `BindToClose`, версионирование схемы, отсутствие частых сохранений в цикле, защита `Epic`/`Legendary`.
2. **Security:** валидация всех `OnServerEvent`/`OnServerInvoke`, `RateLimiter`, `requestId`, отсутствие серверных секретов в `ReplicatedStorage`/`Client`, серверная авторитативность.
3. **Performance:** < 10 000 `BasePart`, `Shadows = true` только на ключевых источниках света, `CastShadow = false` на мелком декоре, умеренные частицы, отсутствие утечек памяти (`SE-4`), нет `wait()`/`spawn()`/`delay()`.
4. **Monetization (если добавлена):** корректный `ProcessReceipt` с идемпотентностью по `PurchaseId` и сохранением до `PurchaseGranted`, честный не-P2W баланс.
5. **Mobile & Cross-Platform:** все действия работают на таче, кнопки `>= 44x44 px`, `Scale`-вёрстка, учёт safe area / topbar, текст `>= 14pt`, 30+ FPS на мобильных.
6. **Gameplay & FTUE (Tycoon):** полный цикл без ошибок, защита от софтлока, понятный старт < 30с–2мин, мультиплеер (до 8 игроков, 8 гаражей), чистый респавн, AFK/выход очищают владение гаражом.
7. **Metadata:** иконка 512x512, 3+ скриншота, описание, жанр Tycoon, `Players.MaxPlayers = 8`, age rating, поддерживаемые устройства.
8. **Social & Text Safety:** `TextService:FilterStringAsync()` для любого пользовательского текста (если появится), корректные публичные вывески/портрет владельца.
9. **Analytics & Error Logging:** логирование ошибок с контекстом игрока/действия, ключевые метрики прогрессии и FTUE.
10. **Final Verification:** прогон полного сценария нового игрока, проверка консоли разработчика (`F9`) без красных ошибок, прохождение всех автоматических проверок, `rojo build default.project.json -o AutoPlateTycoonRussia.rbxl` с кодом `0`.

---

## 8. Основные технические правила проекта (`AGENTS.md`)

Все детальные технические ограничения для Roblox Engine `0.749`, `ProfileStore`, `--!strict`, безопасности и `ui-ux-pro-max` описаны в `AGENTS.md` и являются обязательными к исполнению наряду с настоящим документом.
