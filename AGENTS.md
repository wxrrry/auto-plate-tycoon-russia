# AGENTS.md — Правила разработки Auto Plate Tycoon Russia

Инструкция для ИИ-агентов и разработчиков, работающих с репозиторием **Auto Plate Tycoon Russia** (Roblox / Luau `--!strict` / Rojo).

---

## 1. Обязательные Skills

Перед началом любой задачи по проекту обязательно изучай и применяй следующие Skills:

### 1.1. `roblox-dev-skill` (Roblox, Luau, архитектура, DataStore, безопасность, Studio)
- **Назначение:** актуальные правила движка Roblox (Engine `0.749` / Luau `--!strict`), `ProfileStore`, безопасность `RemoteEvent`/`RemoteFunction`, UI-примитивы и проверка API перед написанием кода.
- **Где брать:** установлен локально в глобальных скиллах (`roblox-dev-skill/SKILL.md`), а при работе в новой среде подключается из каталога Roblox-разработки / документации Roblox API.
- **Когда использовать:** для **любых** изменений в серверном, общем или клиентском Luau-коде.

### 1.2. `ui-ux-pro-max` (UI/UX-дизайн и интерфейсная архитектура)
- **Репозиторий / источник:** https://github.com/nextlevelbuilder/ui-ux-pro-max-skill
- **Ключевой инструмент:** `src/ui-ux-pro-max/scripts/search.py` (`--design-system`, `--density 8`, `--domain ux|style|color|typography`, `references/pro-rules.md`).
- **Когда использовать:** при проектировании, доработке и ревью любых экранов HUD, уведомлений, интерфейса компьютера (`АВТОНОМЕР-ПРО`) и интерактивных компонентов.

---

## 2. Критические технические правила проекта (Luau / Roblox)

1. **Строгая типизация:** каждый новый и изменённый модуль начинается с `--!strict`.
2. **Серверная авторитативность:**
   - Баланс, генерация номеров, оценка редкости, списания, улучшения, автокрутка и автопродажа вычисляются **только на сервере** (`ServerScriptService/Server/Services`).
   - Все входящие аргументы `RemoteFunction`/`RemoteEvent` проходят санитизацию через `InputValidator`, `RateLimiter` и `requestId`-дедупликацию.
3. **Сохранение данных (`ProfileStore`):**
   - Используется исключительно `ServerScriptService/Server/Vendor/ProfileStore` через `PlayerDataService` и `ProfileSchema`. Не создавать параллельных хранилищ на `DataStoreService`.
   - Защищённые редкости (`Epic`, `Legendary`) никогда не попадают в автопродажу.
4. **Синтаксис и API Roblox (`0.749`):**
   - Кириллические строковые ключи в таблицах всегда писать в квадратных скобках с кавычками: `["АМР"] = true` (без кавычек парсер Luau падает с `Expected identifier`).
   - Не оставлять выражение перед строкой, начинающейся с `(` (избегать `Ambiguous syntax` в Luau).
   - Использовать только существующие значения `Enum.Material` (например, `Enum.Material.Metal`, `CorrodedMetal`, `DiamondPlate`; несуществующий `CorrugatedMetal` ломает генерацию мира).
   - Для анимаций не использовать `Enum.EasingStyle.Spring` / `Bezier`.
   - Для `UIShadow` не использовать beta-свойства (`Mode`, `Inset`, `ShowBehindParent`, `Spread`).
   - Все `ScreenGui` создаются с `ResetOnSpawn = false` и добавляются в `Players.LocalPlayer:WaitForChild("PlayerGui")`.

---

## 3. Правила UI/UX (по `ui-ux-pro-max-skill`)

1. **Палитра и контрастность:** использовать токены из `Client/UI/Theme.luau`; контраст обычного текста на тёмных поверхностях — не ниже `4.5:1` (WCAG AA).
2. **Никаких неподдерживаемых Unicode-глифов и emoji в контролах:** в шрифте `Gotham` избегать символов вроде `✕`, `🔒`, `→`, которые рендерятся квадратами; использовать ASCII/кириллицу (`X`, `[Закр.]`, моноширинные код-теги `ГЛ`, `КР`, `АВ`, `УЛ`, `КЛ`, `СТ`).
3. **Стабильность раскладок:** никогда не помещать полноразмерные разделители/оверлеи (`SidebarDivider` и т.п.) внутрь контейнеров с `UIListLayout` / `UIGridLayout`.
4. **Тактильность и адаптивность:** все кнопки строятся через `UiWidgets.createButton` (плавные `TweenService` hover/press-переходы без сдвига размеров), ключевые действия имеют высоту `>= 42–46px`, обязательна кнопка возврата `< Назад` на подразделах.

---

## 4. Сборка и публикация

- Карта проекта описана в `default.project.json` (`Shared`, `Server`, `Client`).
- Сборка актуального файла для Roblox Studio:
  ```powershell
  rojo build default.project.json -o AutoPlateTycoonRussia.rbxl
  ```
- Перед началом каждого промпта/задачи обязательно подтягивать изменения с удалённого репозитория (`git pull origin main`); после каждой завершённой задачи проверять `git status -s`, делать `git commit` и по окончании выполнять `git push origin main` (подробнее см. `agent.md`).
