# Автономера · ГСК-Тюнинг · Гараж и прогресс

Откройте **GSK-Drive.rbxl** и нажмите **F5**. В стартовом меню под зелёной кнопкой есть четыре плитки. Выберите «Гараж», затем «Купить» и подтвердите покупку «Классики 07» за 1 200 ₽. До покупки дерево доступно через «Превью». Начальный баланс стандартного нового профиля составляет 5 000 ₽.

В репозитории тот же плейс называется **AutoPlateTycoonRussia.rbxl**. SHA-256 сборки `bfe4a4e2eb92bdb46b4d6e2d9414de0bfbabcefdbf557328b5cb3a8661bd824d`.

## 1. Карта экранов

| Экран | Что было в основной ветке | Что можно проверить в этой сборке |
|---|---|---|
| Старт | Анимированная 3D-сцена, персонаж с номером, машина и музыка | Вход в игру и четыре прямых перехода |
| Клуб и HUD | Боковые плитки, шесть мест для номеров, кошелёк, быстрые действия | Серверная удача, дельта, подсказка, переходы в гараж, склад и магазин |
| Выбивание | Компьютер в гараже, прокрутка, 1–5 номеров, автоматизация | Шансы серий по текущим бонусам. Вдали от компьютера предлагается перемещение |
| Коллекция | Сетка с пагинацией, фильтрами и поиском | Таблица номеров и предметов, количество, расположение и эффект, переход к карточке номера |
| Улучшения | Пресс, вместимость, подвал и автоматизация | Отдельный переход к дереву выбранной машины |
| Магазин | Чай и билеты за рубли | Семь разделов каталога Roblox, примерка и доступ к прежней лавке |
| Обмен | Приглашение, предметы, деньги, готовность и подтверждение | Исключены номера на авто, оплаченные и привязанные номера |
| Рейтинг | Номера, уровень и богатство, мир или сервер | Сохранены категории, личное место и аватары |
| Настройки | Управление звуком, тенями, меню и запросами | Ползунки музыки и эффектов, уведомления, видимость номеров на чужих автомобилях |
| Профиль | Паспорт игрока и перелистывание | Переход из HUD, загрузка аватара с подписью клуба |
| Игроки | Tab, список, сортировка, журнал событий | Приглашение в обмен из строки игрока и переход к своей машине |
| Подвал | Банки и ящики коллекций | Учёт регионов из ящиков и исключение номеров с машин из кандидатов на перенос |
| Гараж и тюнинг | Демонстрационная машина | Витрина A, дерево C, покупка, выбор, окраска, модель в боксе и 54 уровня на авто |
| Сезон и удача | Разовые квесты | Ежедневные цели, мастерство, коллекции регионов, сезон и разбор вероятностей |

## 2. Стиль

- Фон #16202C, панели #202F3E и #2C3F51, кромка #6C8497.
- Белый #FFFFFF и вспомогательный #DAE2EE. Текущий раздел выделен янтарным #F5C22E.
- Покупка #127937, переходы #126A9D, закрытие #C22D36.
- GothamBlack для заголовков, GothamBold и GothamMedium для действий и пояснений. Базовые размеры 12, 14, 16, 20 и 26.
- Интервалы 4, 8, 12, 16 и 24. Радиусы 6–10. Стальные кромки, тёмная нижняя грань, отдельный световой контур подиума.
- Прозрачные объёмные иконки с бликами на металле и контрастным силуэтом.
- Анимация Quad Out. Нажатие 120 мс, наведение 140 мс, вход 220 мс. Акцент на старте и дельта удачи используют период из Theme.

## 3. Компоновка и игровой цикл

Гараж показывает машину на подиуме и блок характеристик. Карусель меняет модель. Образец цвета меняет только превью до покупки или применения. После установки улучшения в боксе меняется геометрия деталей. Статы отражают сборку машины в игре. Вождение и физика гонок в эту версию не добавлялись.

При ширине содержимого ниже 800 блок характеристик уходит под подиум. Ниже 690 ветки тюнинга образуют две колонки под машиной. При ширине меньше 276 уровни делятся на два ряда. В таблице склада остаётся до 12 переиспользуемых строк. Выбор показывает описание и доступные действия сверху. Узкие экраны получают вертикальную прокрутку.

Номера на стене дают один вклад в удачу, на машине — двойной. Учитываются все машины владельца. Снять номер с другой машины можно на складе. Подвальные коллекции учитываются в бонусах за регионы. Шансы редких и более ценных серий вычисляются из нормализованных весов. Вес удваивается под платным бустом, а итоговая вероятность зависит от весов всех серий.

За каждый выбитый номер начисляется деталь, за каждый восьмой — звезда. Уровень мастерства растёт каждые 25 номеров до 30. Ежедневные цели сбрасываются в полночь по Москве. Повторные временные награды продлевают эффект. Цены, набор машин и баланс прогрессии выбраны при реализации и доступны в конфигурации.

## 4. Концепты и графика

В `assets/ui/concepts/garage_1024x1536.png` показаны три композиции. Выбран верхний вариант A для покупки и нижний C для веток. Остальные экраны представлены тремя листами `screens_*_1536x1024.png`. Это дизайн-концепты. Текст, игроки и цены в игре поступают из профиля и конфигурации.

| Лист | Отбор | Имена файлов без суффикса |
|---|---|---|
| A | 6 | engine, turbo, nitro, special, parts, suv |
| B | 4 | suspension, transmission, crown, hatch |
| C | 6 | grip, aero, electronics, pass, spray, number |

Пути имеют вид `assets/ui/icons/<имя>_256.png`. Полная сетка и промпты записаны в `assets/ui/MANIFEST.md`. У иконок прозрачные края, без растяжения 9-slice. Для интерфейса используются `assets/ui/atlases/drive_640.png` и `studio_960x755.png`. Встроенные модули ReferenceArt собирают EditableImage в памяти клиента. Публиковать PNG по отдельности для локального просмотра не требуется. На целевых устройствах стоит проверить бюджет памяти EditableImage.

## 5. Код и данные

- В `src/ReplicatedStorage/Shared/Config/` расположены Vehicles, ClubProgression и DonationShop. Типы Car, Branch, Build, Drive и PlateRecord отделены от представления.
- `src/ReplicatedStorage/Shared/ShowCar.luau` собирает одну модель для ViewportFrame и бокса. LivingWorldService обновляет её при смене машины, краски, детали или номера.
- `src/ServerScriptService/Server/Services/` содержит VehicleService, DriveProgress, LuckService и MonetizationService. Проверки владения, цен, условий, размещения и выдачи проходят на сервере. Схема 2 использует прежнее хранилище ProfileStore. При миграции игрок с установленным номером и без машин получает стартовую машину для сохранения установки.
- `src/StarterPlayer/StarterPlayerScripts/Client/UI/Drive/` содержит Kit, Showroom, Inventory, Premium и Progress. Точка входа — `Client/Controllers/DriveController.luau`. Событие LuckChanged обновляет StateController. Результат покупок приходит через PurchaseNotice. Отрисовка использует существующие Theme, DashboardKit, UiWidgets и TweenService.
- Обработчик RenderStepped отсоединяется при уничтожении ViewportFrame. Закрытие уничтожает окно и пул строк. Подписки движения ползунков отключаются при удалении контролов. Обработчики уровня клиента подключаются один раз.
- Для престижа есть проверка VehicleService.canPrestige. Сброс дерева и новая валюта престижа не включены.

### Оплата

В `DonationShop.luau` идентификаторы равны нулю. Выдача не эмулируется в игровом клиенте. Тип Product назначен жетонам, конкретному номеру, бусту и набору. Тип Pass назначен машине, цвету и клубному пропуску. Витрина берёт цену из Roblox и показывает подтверждение перед системным окном.

Для включения нужны опубликованный плейс и настоящие идентификаторы из Creator Dashboard. См. [Developer Products](https://create.roblox.com/docs/production/monetization/developer-products) и [Passes](https://create.roblox.com/docs/production/monetization/passes). Для платного буста дополнительно проверяется PolicyService. Перед покупкой показываются текущие и усиленные шансы. См. [правила Roblox для платных случайных предметов](https://create.roblox.com/docs/production/monetization/paid-random-items).

ProcessReceipt сохраняет идентификатор чека вместе с наградой. Подтверждение зависит от LastSavedData. При отсутствии игрока или незавершённой записи Roblox получает NotProcessedYet. Если коллекция заполнена, оплаченный номер ожидает получения. Недостаток Robux обрабатывается системным окном. Клиент не знает точную причину отмены.

## 6. Таблица элементов

В столбце Icon path пути с расширением PNG отсчитываются от `assets/ui/icons/`, если не указан другой каталог. Группы повторяющихся кнопок приведены одной строкой. Обычный набор состояний включает покой, наведение и нажатие. Блокировки обозначены отдельно. Ожидание у серверных действий отображается общей панелью. Строки с текстовой или 3D-визуализацией не требуют отдельного PNG.

| Элемент | Label | Icon path / визуал | States | Handler |
|---|---|---|---|---|
| Старт | Играть, звук | Треугольник, bell_256.png | Обычные, переход, без звука | startTransition, toggleMusic |
| Быстрый вход | Гараж, номера, магазин, сезон | garage_256.png, number_256.png, cart_256.png, pass_256.png | Обычные, блокировка входа | startTransition → Drive.show |
| Навигация гаража | Гараж, тюнинг, склад, магазин, сезон, удача | garage_256.png, engine_256.png, bag_256.png, cart_256.png, pass_256.png, clover_256.png | Обычные, выбранная, ожидание | nav, Drive.show |
| Окно | X, отмена, подтвердить | Текст и key_256.png | Обычные, модальное окно | close, dismiss, confirm |
| Карусель | Назад, вперёд | < и >, ShowCar | Обычные, текущий индекс | change |
| Машина | Купить, выбрать, номера | key_256.png, number_256.png | Превью, владение, выбор, ожидание | DriveAction buy, select, nav |
| Машина для пропуска | Пропуск | hatch_256.png | Превью, доступ | nav Store, verifyPass |
| Окраска | Имя краски, покрасить | Образец, spray_256.png | Превью, выбрана, нужна покупка | DriveAction paint |
| Переход | В гараж | assets/ui/icon_teleport.png | Обычные, ожидание | teleportToGarage |
| Ветки | Двигатель, турбо, сцепление, нитро, подвеска, трансмиссия | engine_256.png, turbo_256.png, grip_256.png, nitro_256.png, suspension_256.png, transmission_256.png | Превью, закрыта, открыта, установлена, максимум | q.branch, Vehicles.lockReason |
| Поздние ветки | Аэродинамика, электроника, спецмодули | aero_256.png, electronics_256.png, special_256.png | Условие, доступ, максимум | q.branch, Vehicles.lockReason |
| Уровни | I–VI, улучшить | parts_256.png, tune_256.png, assets/ui/icon_lock.png | Просмотр, недоступен, установлен, ожидание | q.tier, DriveAction upgrade |
| Таблица | Тип, сортировка, страница | Текстовый фильтр, номер страницы | Выбор, граница, пустой результат | rows, q.filter, q.sort, q.index |
| Строки | Название и количество | number_256.png, clover_256.png, money_256.png, turbo_256.png, pass_256.png | Обычные, выделение, подсказка | bindCell → inspect |
| Предмет | Использовать | Иконка эффекта | Доступ, ожидание | useShopItem |
| Номер | На авто, снять | number_256.png, GostPlateWidget | На машине, на стене, в инвентаре | club mount, DriveAction unmount |
| Стена | На стену, снять | Макет номера и место | Требуется компьютер, занято, ожидание | placePlate, movePlate, removePlateFromGarage |
| Сетка | Детали, сетка номеров, поиск, редкость | GostPlateWidget | Пусто, выбор, подсказка | focusPlate, rebuildGrid |
| Инспекция | Замок, стеллаж, продажа, обмен | Макет номера, сумма | Занято, защищён, ожидание | setPlateLocked, sellPlate, placePlate, ClubController |
| Каталог | Валюта, авто, косметика, номера, бусты, пропуск, наборы | money_256.png, hatch_256.png, spray_256.png, number_256.png, clover_256.png, pass_256.png, assets/ui/illustrations/rewards_768x224.png | Фильтр, загрузка цены, недоступен, куплено | DonationShop.items, GetProductInfoAsync |
| Оплата | Купить, повторить, подтвердить | cart_256.png, key_256.png | Нет ID, цена, подтверждение, отмена, чек | PromptProductPurchase, PromptGamePassPurchase, ProcessReceipt |
| Получение | Забрать оплаченные номера | number_256.png | Полный склад, ожидание | DriveAction collect |
| Лавка | Магазин за рубли, купить, использовать | clover_256.png, gift_256.png | Остаток, ожидание, нет товара | ShopController.open, buyShopItem, useShopItem |
| Сезон | Забрать, пропуск, все квесты | crown_256.png, pass_256.png, gift_256.png | Цель, закрыто, получено, ожидание | daily, season, ClubAction quest |
| Удача | Множитель, все шансы | clover_256.png | Дельта, подсказка, временный бонус | LuckChanged, Drive.show Luck |
| HUD | Выбить, тюнинг, гараж, инвентарь, топ, магазин, квесты | roll_256.png, tune_256.png, garage_256.png, bag_256.png, trophy_256.png, cart_256.png, gift_256.png | Обычные, счётчик | HudView.setOnQuickAction |
| Быстрые места | 1–6, снять, установить, профиль, меню | GostPlateWidget, passport_256.png, settings_256.png | Пустой слот ведёт к выбору, установка | selectSlot, mountPlate, openToPage |
| Компьютер | x1–x5, выбить, автокрутка, быстрая анимация | roll_256.png, dice_256.png, номер | Цена, нужен компьютер, идёт выдача | rollPlates, setAutoRollEnabled, teleport |
| Оборудование | Улучшить, тюнинг авто | tune_256.png, assets/ui/illustrations/bench_768x224.png | Цена, блокировка, максимум | purchaseUpgrade, Drive.show Tree |
| Торговля | Пригласить, добавить, готово, подтвердить, отмена | swap_256.png, карточки номеров | Запрос, правка, готовность двух сторон | ClubAction, swapOffers |
| Топ | Номера, уровень, богатство, сервер, мир | bag_256.png, trophy_256.png, money_256.png | Загрузка, категория, личный результат | getLeaderboard |
| Игроки | Tab, журнал, пригласить | Аватар, trophy_256.png | Сортировка, пустая история, приглашение | ServerBoard.refresh, club invite |
| Настройки | Музыка и эффекты | bell_256.png, dice_256.png, ползунок | Громкость, перетаскивание, ноль | AudioController.setVolume |
| Переключатели | Уведомления, номера, тени, боковое меню, запросы | bell_256.png, number_256.png, garage_256.png, settings_256.png, swap_256.png | Вкл., выкл. | setEnabled, togglePlates, GlobalShadows, privacy |
| Профиль | Страницы, закрыть | passport_256.png, аватар | Перелистывание, загрузка | PassportWindow.setPage, close |
| Подвал | Банки, ящики, сложить, забрать | crate_256.png, assets/ui/illustrations/cellar_768x224.png | Замок, пусто, таймер | activatePreserve, storePlateInCrate, withdrawPlateFromCrate |
| Уведомления | Закрыть, журнал | bell_256.png и иконка события | Повтор, таймер, скрыто | NotificationsView.showToast, remove, history |

## 7. Проверки и остаточные риски

- [x] Скомпилированы 151 Luau-файл из src и три сценария в tests. Это проверка синтаксиса, без полного статического анализа типов Roblox.
- [x] Rojo собрал бинарный плейс. После распаковки его свойств Source найдены 151 из 151 исходников. Файлы для Studio и Git совпадают по байтам.
- [x] Два встроенных атласа совпадают с PNG. Проверены 97 областей, размеры и альфа-канал 32 иконок и четырёх иллюстраций.
- [x] На имитации API Roblox проверены 352 комбинации экранов и данных на восьми ширинах и 30 открытий через контроллер. Пройдены размеры 320×630, 844×390, 768×1024, 1280×720 и 1920×1080.
- [x] Проверены все 54 тира, повторный запрос, нехватка средств, зависимые ветки, миграция, двойное размещение, коллекции, ежедневные и сезонные награды.
- [x] Чек до сохранения, повторная доставка, отсутствие игрока, повторное подтверждение пропуска и отложенный номер при полном складе проверены на имитации сервисов.
- [x] Отдельные имитационные тесты охватили компьютер, перемещение, x3, смену страницы при 61 номере, обмен, журнал, Tab, паспорт, лавку и подвал.
- [x] Открытие GSK-Drive.rbxl подтверждено заголовком окна Studio.
- [ ] Игровой режим Studio. Проверить анимации, клики, переносы, фактическое разрешение атласа, все старые кнопки, контраст и размер зон касания на реальных устройствах. Автоматический тест не измеряет итоговые пиксели.
- [ ] Проверить обмен между двумя клиентами, повторное подключение к DataStore, недоступность сети и потребление памяти при долгой игре.
- [ ] После подключения товаров проверить окно Roblox, реальные отмену, оплату, отложенный чек и получение пропуска. Игра в Roblox не публиковалась.

## 8. Изменения и подключение

Основа — main на коммите `346c062`. Всего с этим отчётом 57 добавленных и 37 изменённых файлов. Ключевые добавления — пять представлений и компонентов Drive, контроллер, модель автомобиля, три конфигурации, четыре серверных модуля, тест VerifyDrive, 16 иконок, четыре листа, атлас и 20 модулей его загрузки.

Открыть гараж из любого контроллера клиента после штатной инициализации можно одной строкой.

```luau
require(script.Parent.DriveController).show("Garage")
```

Сборка из корня проекта выполняется командой `rojo build default.project.json -o AutoPlateTycoonRussia.rbxl`.

### Список файлов

A обозначает новый файл, M — изменённый.

```text
M	AutoPlateTycoonRussia.rbxl
M	assets/ui/MANIFEST.md
A	assets/ui/atlases/drive_640.png
A	assets/ui/concepts/drive_A_1254.png
A	assets/ui/concepts/drive_B_1254.png
A	assets/ui/concepts/drive_C_1254.png
A	assets/ui/concepts/garage_1024x1536.png
A	assets/ui/icons/aero_256.png
A	assets/ui/icons/crown_256.png
A	assets/ui/icons/electronics_256.png
A	assets/ui/icons/engine_256.png
A	assets/ui/icons/grip_256.png
A	assets/ui/icons/hatch_256.png
A	assets/ui/icons/nitro_256.png
A	assets/ui/icons/number_256.png
A	assets/ui/icons/parts_256.png
A	assets/ui/icons/pass_256.png
A	assets/ui/icons/special_256.png
A	assets/ui/icons/spray_256.png
A	assets/ui/icons/suspension_256.png
A	assets/ui/icons/suv_256.png
A	assets/ui/icons/transmission_256.png
A	assets/ui/icons/turbo_256.png
A	src/ReplicatedStorage/Shared/Config/ClubProgression.luau
A	src/ReplicatedStorage/Shared/Config/DonationShop.luau
M	src/ReplicatedStorage/Shared/Config/ProfileConfig.luau
A	src/ReplicatedStorage/Shared/Config/Vehicles.luau
M	src/ReplicatedStorage/Shared/Net/RemotesSchema.luau
A	src/ReplicatedStorage/Shared/ShowCar.luau
M	src/ReplicatedStorage/Shared/Types/GameTypes.luau
M	src/ServerScriptService/Server/Club.server.luau
M	src/ServerScriptService/Server/Main.server.luau
M	src/ServerScriptService/Server/Services/BasementService.luau
A	src/ServerScriptService/Server/Services/DriveProgress.luau
M	src/ServerScriptService/Server/Services/EconomyService.luau
A	src/ServerScriptService/Server/Services/LuckService.luau
A	src/ServerScriptService/Server/Services/MonetizationService.luau
M	src/ServerScriptService/Server/Services/PlateGenerator.luau
M	src/ServerScriptService/Server/Services/PlateInventoryService.luau
M	src/ServerScriptService/Server/Services/PlateRollService.luau
M	src/ServerScriptService/Server/Services/PlayerDataService.luau
M	src/ServerScriptService/Server/Services/ProfileSchema.luau
A	src/ServerScriptService/Server/Services/VehicleService.luau
M	src/ServerScriptService/Server/World/LivingWorldService.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/AudioController.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/ClubController.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/DriveController.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/HudController.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/LaptopApi.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/LaptopController.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/MainMenuController.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/NotificationController.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Controllers/StateController.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/Main.client.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Basement/BasementWindow.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Components/UiWidgets.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/Drive/Inventory.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/Drive/Kit.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/Drive/Premium.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/Drive/Progress.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/Drive/Showroom.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Laptop/Pages/InventoryPage.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Laptop/Pages/RollPage.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Laptop/Pages/UpgradePage.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/MainMenu/MainMenuView.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Profile/PassportWindow.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive0.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive1.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive10.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive11.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive12.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive13.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive14.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive15.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive16.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive17.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive18.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive2.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive3.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive4.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive5.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive6.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive7.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive8.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/Drive9.luau
A	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/DriveMap.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/ReferenceArt/init.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Views/HudView.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Views/NotificationsView.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Views/QuickBar.luau
M	src/StarterPlayer/StarterPlayerScripts/Client/UI/Views/ServerBoard.luau
A	tests/VerifyDrive.luau
M	tests/VerifyStage2Economy.luau
A	docs/GSK-Drive.md
```
