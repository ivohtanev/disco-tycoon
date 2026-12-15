# Nightclub Tycoon — Developer Mode Prototype

**Документ:** Implementation Plan / Agent Task Specification  
**Версия:** 0.1  
**Обхват:** Само първия Developer Mode прототип  
**Енджин:** Godot (използвай версията, налична в проекта/средата; не прави произволен engine upgrade)  
**Изходен документ за концепцията:** `nightclub_tycoon_game_concept.md`  
**Статус:** Готов за подаване към coding agent

> **Статус на имплементацията (2026-12-14):** Milestones 0–9 от този план са
> завършени в Developer Mode. По изрично искане на потребителя е реализиран и
> игрален прототип (Етап 2 от концепцията) върху същата симулация. Текущото
> състояние, тестовете и известните ограничения са в `PROGRESS.md`, а дизайнът
> на игралния режим — в `docs/game_prototype.md`.

---

## 1. Цел на задачата

Изгради първия технически прототип на **Nightclub Tycoon**, чиято основна цел е да позволи на разработчика да тества, наблюдава и настройва всички важни алгоритми и коефициенти, преди да започне разработката на нормалния gameplay.

**Първият deliverable е само Developer Mode.** Не разработвай player-facing игра, финален интерфейс, графични assets или визуалните ефекти на бъдещата игра.

Прототипът трябва да има:

1. Работеща 2D top-down тестова сцена.
2. Минимален layout editor за поставяне и местене на бар, обикновени маси, VIP сепарета и DJ зона.
3. Реална симулация на входящи групи, клиентски бюджети, избор на място, чакане, поръчки, бармани, сервитьорки, движение, приходи и Popularity.
4. Developer Mode UI, от който всички важни параметри се променят в реално време.
5. Статистики, debug информация и обяснение защо алгоритмите вземат конкретни решения.
6. Запазване и зареждане на конфигурационни профили.
7. Повторяеми тестове чрез фиксиран random seed.

Крайният резултат трябва да е използваем инструмент за баланс. Разработчикът трябва да може да промени например Popularity, вероятността за споделяне на маса, бюджета на клиентите, 70% randomness при сервитьорките или скоростта на бара и веднага да види как се променя симулацията — без промяна на кода и без рестарт.

## 2. Инструкции към coding agent

Преди имплементацията:

- Провери състоянието на repository-то, наличните файлове, Godot проекта и версията на Godot.
- Ако repository-то вече съдържа проект, запази съществуващата структура и работещите части. Не презаписвай файлове без проверка.
- Ако repository-то е празно, създай минимален Godot проект за този прототип.
- Не добавяй външни плъгини или зависимости, освен ако няма реална необходимост. Предпочитай native Godot възможности.
- Използвай типизиран GDScript и разделяй логиката на малки, отговорни модули.
- Кодът, имената на класове/методи/променливи и code comments трябва да са на английски. Обясненията към потребителя и основната проектна документация могат да са на български.
- Не слагай симулационна логика в UI скриптове или във визуалните Node-ове.
- Не използвай твърдо зададени коефициенти из различни скриптове. Всички балансови параметри трябва да идват от централната конфигурация.
- След всеки завършен milestone актуализирай `PROGRESS.md` с направеното, тестовете, известните проблеми и следващите стъпки. Преди да приключиш сесията, запиши актуалното състояние.
- Ако съществуващ `AGENTS.md` задава допълнителни правила, следвай го. Не създавай глобални инструкции, които променят поведението на други проекти.

В края предостави кратък отчет: какво е изградено, как се стартира, как се изпълняват тестовете, къде се намират конфигурациите и какво остава незавършено.

## 3. Обхват на прототипа

### 3.1. Задължително за първата версия

- Стартиране директно в Developer Mode.
- Празно помещение с ясно очертани граници.
- Режим за поставяне на първия бар; симулацията може да започне едва след валидно поставяне на бара.
- Клиентите се изобразяват само като цветни точки/кръгчета. Цветът и размерът показват клиентския сегмент/платежоспособността.
- Клиентските групи се генерират и движат/преместват според състоянието си.
- При липса на маси клиентите могат да стоят прави около бара и да поръчват директно.
- Могат да се поставят обикновени маси и VIP сепарета за тестове. Поставянето на първата обикновена маса отключва сервитьорките.
- DJ не е наличен в началната конфигурация. Developer Mode позволява ръчно да се включи DJ категорията и да се настройват нейните нива.
- Работещи алгоритми за поток, клиентски сегменти, бюджети, престой, търпение, настаняване, споделяне на маси, приоритет на обслужване, поръчки, бар, сервитьорки и navigation.
- Настройки за всеки съществен коефициент, включително min/max/step.
- Статистики и debug log.
- Pause, resume, single-step, reset и промяна на скоростта на симулацията.
- Save/load/reset на профили и фиксиран random seed.

### 3.2. Изрично извън обхвата

Не разработвай в този етап:

- нормален режим за играч и финално меню за upgrade-и;
- завършена progression/shop система и пълна икономическа крива;
- текстури, детайлни sprites, emoji лица, шапки или финални assets;
- glow, particle effects, easing, танцови анимации или анимации на маси;
- реални soundtrack аудио файлове или музикален playback;
- няколко заведения или управление на други бизнеси;
- финален UX, tutorial, save/load на player game и release подготовка.

Вместо това, прототипът трябва да симулира ефектите на upgrade нивата чрез Developer Mode controls. Например разработчикът може да зададе `DJ Purchased = ON`, `DJ Experience Level = 3` или `Pickup Capacity = 2`, без да има готова player-facing покупка.

## 4. Основен интерфейс и тестова сцена

### 4.1. Layout на Developer Mode

Препоръчителен работен изглед:

- **Център:** top-down venue canvas.
- **Горна лента:** Start / Pause / Resume / Step / Reset, simulation speed, random seed, sim time, Popularity и налични пари.
- **Лява или долна лента:** инструменти за layout editor — Select, Place Bar, Place Table, Place VIP, Place DJ, Move, Delete.
- **Десен панел:** настройки в отделни категории.
- **Долен панел или отделен tab:** live статистики, event log и debug inspector.

Интерфейсът може да е минималистичен, но трябва да е четим и да позволява бързо настройване. Не е необходим финален дизайн.

### 4.2. Визуално представяне

В прототипа използвай само:

- почти черен/черен фон;
- ясни прости outline форми за границите и обектите;
- бар, маси, VIP сепарета и DJ зона като контури с етикет;
- клиенти като цветни кръгчета/точки;
- route линии, navigation grid и блокирани клетки само когато debug visualization е включена;
- кратки `+` / `-` маркери над клиентите при промяна на Popularity.

Без текстури, лица, шапки, glow, визуални easing ефекти и анимации на маси. Важно е да се вижда ясно кой обект какъв е, къде са клиентите и как се движи персоналът.

### 4.3. Layout editor

Направи grid-based редактор с възможности:

- поставяне, местене и изтриване на бар, обикновена маса, VIP сепаре и DJ зона;
- задаване на footprint/размер на обектите;
- показване на свободни и блокирани клетки;
- показване на access points — местата, до които клиент или сервитьор трябва да достигне, за да взаимодейства с обекта;
- проверка за припокриване и невалидно поставяне;
- визуализация на маршрутите и недостъпните позиции;
- поставяне/преместване на входа или задаване на началната му позиция чрез конфигурация.

Барът е задължителен преди стартиране на симулацията. Масите, VIP зоната и DJ са опционални. При поставяне на първата обикновена маса се отключва service системата. VIP сепарето не трябва само по себе си да отключва сервитьорките, освен ако по-късно дизайнът изрично не промени това правило.

## 5. Архитектура на проекта

Раздели проекта приблизително на следните отговорности. Имената са предложения — може да ги адаптираш към вече съществуващата структура, без да обединяваш всички системи в един огромен скрипт.

```text
res://
  scenes/
    developer/DeveloperMain.tscn
    venue/VenueCanvas.tscn
    ui/SettingsPanel.tscn
    ui/StatsPanel.tscn
    ui/InspectorPanel.tscn
  scripts/
    app/DeveloperModeController.gd
    simulation/SimulationController.gd
    simulation/SimulationClock.gd
    simulation/SimulationState.gd
    simulation/SimulationRng.gd
    simulation/GuestGenerator.gd
    simulation/ArrivalManager.gd
    simulation/GuestBehaviorManager.gd
    simulation/SeatingManager.gd
    simulation/PopularityManager.gd
    simulation/OrderManager.gd
    simulation/BarManager.gd
    simulation/WaitressManager.gd
    simulation/ServicePriorityCalculator.gd
    simulation/EconomyManager.gd
    navigation/VenueGrid.gd
    navigation/PathfindingService.gd
    layout/LayoutManager.gd
    config/ConfigManager.gd
    config/ConfigSchema.gd
    debug/TelemetryCollector.gd
    debug/DecisionLogger.gd
    models/GuestGroup.gd
    models/GuestSegment.gd
    models/VenueObject.gd
    models/Order.gd
    models/Waitress.gd
  config/default_simulation_config.json
  tests/
  docs/
  PROGRESS.md
```

### 5.1. Разделяне на симулацията от визуализацията

Simulation systems трябва да работят с данни и събития, а не с конкретните UI Nodes. Например `SeatingManager` решава къде да бъде настанена групата и обновява simulation state; `VenueCanvas` само визуализира резултата.

Това ще позволи по-късно да се смени прототипното представяне с финалните графики, без да се пренаписват алгоритмите.

### 5.2. Simulation clock

Използвай фиксирана стъпка на симулацията, отделна от frame rate-а на визуализацията. Начална препоръка: **0.25 simulation seconds per tick**, като стойността да може да се променя за тестове.

Трябва да има:

- Pause / Resume;
- Single Step;
- Simulation speed multiplier;
- Reset simulation;
- отделно реално време и simulation time;
- фиксиран random seed за повторяемост.

Не изпълнявай цялата логика на всеки render frame. Движението може да се визуализира плавно между simulation updates, но решенията на поведението трябва да са управляеми и повторяеми.

### 5.3. Randomness

Използвай един централен RNG service или ясно отделени RNG streams, инициализирани от зададения seed. Всички случайни решения трябва да минават през тях — не използвай произволни независими `randf()` извиквания из несвързани скриптове.

Същият seed + същата конфигурация + същите действия трябва да дават повторяеми резултати след Reset. В UI показвай активния seed и позволявай нов seed.

### 5.4. Основни модели данни

**GuestGroup** минимум съдържа:

- уникален ID;
- брой хора;
- segment ID;
- общ бюджет и/или среден бюджет на човек;
- предпочитания за бар, обикновена маса и VIP;
- willingness за споделяне на маса;
- patience range и текущо оставащо търпение;
- stay duration и оставащо време;
- удовлетворение;
- текущо състояние;
- текущо място и свързани поръчки.

Във визуализацията всяка група може да се показва като няколко точки — по една за човек — но симулацията трябва да пази груповия контекст.

**VenueObject** минимум съдържа ID, тип, позиция, footprint, access points, капацитет, заетост и blocking cells.

**Order** минимум съдържа ID, guest group/table ID, стойност, статус, preparation time, created time и relevant service state.

**Waitress** минимум съдържа ID, позиция, state, current route, текуща задача, носени поръчки и групи поръчки, които е поела.

## 6. Алгоритми и задължително поведение

### 6.1. Генериране на входящ поток и посещение

Popularity влияе върху **вероятността за посещение** и върху **разпределението на клиентските сегменти**. Не я използвай като директен множител за времето на престой.

Предложен pipeline:

1. Генерирай потенциални групи според Base Arrival Attempt Rate.
2. Изчисли вероятност групата да избере заведението според Popularity, общата привлекателност и случайността.
3. Изтегли решение чрез RNG.
4. При успешно посещение избери клиентски сегмент според тежести, повлияни от Popularity.
5. Генерирай размер на групата, бюджет, предпочитания, търпение и престой.

Използвай вероятностен/Poisson-подобен модел, а не фиксиран spawn през еднакъв интервал. Избягвай двойно прилагане на Popularity — тя трябва да влияе последователно, а не веднъж върху arrival rate и втори път върху visit chance без ясна причина.

Извеждай отделно:

- потенциални групи;
- групи, решили да посетят заведението;
- реално влезли групи;
- отказали се при оценка на заведението;
- напуснали поради липса на приемливо място/капацитет.

### 6.2. Клиентски сегменти и бюджети

Първоначално създай поне 5 конфигурируеми сегмента: `Poor`, `Low`, `Medium`, `Wealthy`, `VIP/Special`. Системата трябва да позволява добавяне на още сегменти чрез конфигурация, без промени по алгоритмите.

Бюджетът трябва да се генерира от средна стойност за сегмента плюс контролирана случайна вариация. Не използвай твърди бюджетни прагове, които забраняват на богат клиент да се появи при ниска Popularity. При ниска Popularity богатите гости са по-редки, но все още възможни.

Специални и много платежоспособни гости могат да пристигат още от началото. Те могат да откажат да останат и да си тръгнат веднага, ако качеството на заведението/музиката/менюто не отговаря на очакванията им. Това трябва да е вероятностно, а не фиксирана забрана.

### 6.3. Време за престой и поръчки

Времето за престой е отделно от Popularity. Генерирай го от диапазон за съответния сегмент и регулируема случайност. DJ Experience, sound/music quality и категорията на менюто могат да дават модификатори, но Popularity няма директен modifier върху престоя.

По-дълъг престой може да доведе до повече поръчки. Пази отделни параметри за:

- базова честота на повторна поръчка;
- случайност на интервала;
- вероятност за допълнителна поръчка;
- бюджет/оставащ бюджет на групата.

Не допускай безкрайни поръчки или отрицателен бюджет.

### 6.4. Избор на място и настаняване

Възможни избори:

- стоене прави около бара;
- свободна обикновена маса;
- свободно VIP сепаре;
- споделяне на частично заета маса;
- изчакване, ако има такава възможност;
- отказ и напускане.

Не използвай правило „най-близкото свободно място печели“. За всяка валидна опция изчислявай suitability score чрез комбинация от:

- размер на групата спрямо свободния капацитет;
- платежоспособност и очаквана стойност;
- предпочитание за обикновена маса или VIP;
- качество на музиката/заведението и менюто;
- разстояние;
- дали масата вече е заета;
- лични предпочитания и random influence.

Изборът да става чрез weighted random. Твърди прагове за избор на bar/table/VIP не се използват. Единствените твърди ограничения са физически и логистични: свободен капацитет, валидно място за сядане и достижим маршрут.

**Споделяне на маса:** ако маса с капацитет 4 има двама души и две свободни места, нов сам клиент или група до двама души може да се настани там. Начален шанс: **55%**, препоръчителен тестов диапазон **40–70%**. Този параметър е регулируем. Никога не допускай надвишаване на капацитета.

Малка/по-бедна група може да предпочете малка обикновена маса и да откаже VIP, дори ако VIP е единствената свободна опция. Решението да е вероятностно и да зависи от групата, бюджета, предпочитанията и качеството на заведението.

### 6.5. Търпение, чакане и напускане

Бедните клиенти трябва средно да могат да чакат малко по-дълго от богатите. Реализирай го чрез отделни случайни диапазони на търпение по сегмент, а не чрез фиксиран таймер за всички.

Когато група чака дълго:

- удовлетворението постепенно спада;
- вероятността да напусне нараства;
- при недоволно напускане Popularity намалява леко;
- над точките на групата се показва `-` маркер;
- положителните събития могат да показват `+` маркер и да увеличават Popularity с малка стойност.

Трябва да има защита от starvation: времето на чакане постепенно повишава приоритета, за да не бъдат бедните/далечните клиенти игнорирани безкрайно.

### 6.6. Алгоритъм за приоритет на обслужване

Приоритетът трябва да балансира:

- платежоспособност;
- време на чакане;
- разстояние/време за достигане;
- тип и готовност на задачата.

Начални weights:

| Фактор | Начална стойност |
|---|---:|
| Wealth / customer value | 35% |
| Waiting time | 30% |
| Distance | 20% |
| Task type / readiness | 15% |
| Randomness influence | **70%** |

Нормализирай компонентите до съпоставим диапазон преди комбиниране. Начална формула за random influence:

`final_score = lerp(deterministic_weighted_score, random_score_0_to_1, randomness_influence)`

Всички weights и randomness influence се настройват в Developer Mode. 70% е начална хипотеза, не финален баланс. Записвай в decision log компонентите, deterministic score, random modifier и крайния score, за да е ясно защо е избрана конкретна маса.

### 6.7. Бар, поръчки и бармани

В началото клиентите поръчват директно на бара. Когато има маси, сервитьорките предават поръчките към бара.

Барът трябва да има:

- order queue;
- отделно време за подготовка на поръчка;
- отделен брой паралелни preparation slots/бармани;
- статус на всяка поръчка;
- случайна вариация на preparation time;
- telemetry за чакащи, активни и готови поръчки.

Повече бармани увеличават паралелността; по-добрият upgrade за скорост намалява времето за подготовка. Това са различни механики и трябва да останат отделни параметри.

Препоръчителни order states: `Created → Queued → Preparing → Ready → PickedUp → Delivered → Paid`. Поддържай cancel/abandon при напускане на група, където е приложимо.

Плащането от маса се отчита при доставяне на поръчката. За клиентите на бара използвай отделен директен flow без сервитьорка.

### 6.8. Сервитьорки и service state machine

Сервитьорки няма в началото. Поставянето на първата обикновена маса отключва системата. Броят сервитьорки и възможностите им се задават глобално — upgrade-ите важат за всички сервитьорки, не за отделни служители.

Pickup Capacity и Delivery Capacity са отделни параметри:

- **Pickup Capacity:** колко маси може да обслужи за взимане на поръчка в едно излизане.
- **Delivery Capacity:** колко готови поръчки може да вземе от бара и да достави в едно излизане.

Level 1 flow:

1. Отива до маса и приема поръчката.
2. Връща се до бара и регистрира поръчката.
3. Изчаква готовността ѝ.
4. Взима готовата поръчка.
5. Доставя я до масата и събира плащането.
6. След това поема следваща задача.

Experience Level 2 — първият upgrade на опит:

1. Сервитьорката взима готова поръчка или delivery batch според Delivery Capacity.
2. Доставя всички поръчки от текущата batch.
3. **Докато носи поръчки, няма право да взима нови.**
4. След като остави всички поръчки, може да отиде до чакаща маса/маси и да вземе нови поръчки, без първо да се връща до бара.
5. Pickup Capacity ограничава колко маси може да посети.
6. След това се връща до бара, регистрира всички нови поръчки и започва следващ цикъл.

Използвай ясни states, например:

`Idle → SelectTask → WalkToOrderTable → TakeOrder → WalkToBar → RegisterOrder → WaitForReady → PickupBatch → DeliverBatch → (optional) CollectNextOrders → WalkToBar → RegisterOrder → Idle`

Не допускай сервитьорка да вземе нова поръчка, докато носи недоставена batch. Ако няма валиден маршрут, задачата трябва да се регистрира като blocked/unreachable, а не да остави служителя в безкрайно състояние.

### 6.9. DJ и Soundtrack система

DJ започва изключен. Developer Mode може да включи `DJ Purchased` и да зададе нива за:

- Sound System;
- DJ Equipment;
- DJ Experience;
- soundtrack library/rotation.

След включване на DJ системата началната библиотека съдържа **1 soundtrack**. Upgrade-ите могат да увеличават наличния брой soundtrack-ове и да намаляват интервала между смените. Реален аудио playback не е необходим в прототипа — визуализирай само текущия условен soundtrack ID, броя налични tracks и оставащото време до смяна.

DJ Experience и музикалното качество могат да влияят на престоя и привлекателността за посещение. Popularity не влияе директно на престоя.

### 6.10. Economy и Popularity

Добави опростена икономическа симулация:

- клиентски бюджет;
- стойност на поръчка;
- приходи при доставка/плащане;
- текущи и общи приходи;
- конфигурируеми множители за меню и upgrade нива;
- малка положителна/отрицателна промяна на Popularity при определени customer experience събития.

Не изграждай финалния upgrade shop. В Developer Mode трябва да има controls за задаване на upgrade нива и да се пресмята ефектът им върху симулацията.

## 7. Developer Mode Settings — конфигурационна система

### 7.1. Data-driven settings UI

Създай централен config schema. Всеки параметър трябва да има поне:

- `id`;
- категория;
- display name;
- кратко описание/tooltip;
- тип (`float`, `int`, `bool`, `enum`);
- default;
- min;
- max;
- step;
- единица;
- apply scope — кога се прилага.

UI трябва да генерира подходящия контрол автоматично от schema-то: slider + стойност, SpinBox/числово поле, checkbox или dropdown. Не създавай ръчно отделен UI код за всеки коефициент.

Всеки slider трябва да показва текущата стойност и min/max. За процентите използвай ясна процентна презентация. За тегла осигури нормализация или показвай изрично, че стойностите се нормализират автоматично.

При промяна на параметър:

- валидирай min/max и типа;
- актуализирай runtime config;
- приложи промяната без рестарт;
- отбележи дали се прилага веднага, при следващо решение, или само за новогенерирани групи;
- запиши промяната в config event log.

Промяната на търпението на вече създадена група например може да важи само за нови групи, освен ако разработчикът не избере explicit re-roll/apply-to-existing функция. Не променяй мълчаливо вече генерирани характеристики.

### 7.2. Категории в настройките

Създай отделни tabs/sections:

1. Simulation & Randomness
2. Popularity & Arrivals
3. Guest Segments & Budgets
4. Group Size & Preferences
5. Stay Duration & Patience
6. Seating & Shared Tables
7. Service Priority
8. Bar & Orders
9. Waitresses & Service Upgrades
10. DJ & Soundtrack
11. Economy
12. Navigation & Layout
13. Debug & Telemetry

Добави `Reset Section` и `Reset All`. Не скривай параметри, които са важни за баланса, зад hardcoded стойности.

### 7.3. Профили

Изисквани действия:

- Save Profile;
- Save As / Duplicate Profile;
- Load Profile;
- Export JSON;
- Import JSON;
- Reset Section;
- Reset All Defaults.

Записвай профилите под `user://` (например `user://developer_profiles/`). Не записвай runtime промените върху default config файла в `res://`.

При зареждане валидирай схемата и показвай разбираемо съобщение за липсващи/невалидни параметри. Ако в следваща версия се добавят нови настройки, използвай defaults за тях при зареждане на стар профил.

## 8. Начални стойности за конфигурацията

Тези стойности са **стартови хипотези за прототипа**, а не финален баланс. Запази ги като defaults и направи всички важни параметри редактируеми. Добавяй допълнителни настройки, когато алгоритъмът има нужда от тях.

### 8.1. Simulation & Randomness

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Simulation tick | 0.25 sec | 0.05 | 1.00 | 0.05 |
| Simulation speed | 1.0x | 0.25 | 8.0 | 0.25 |
| Random seed | 12345 | 0 | 2,147,483,647 | 1 |
| Maximum active guest persons | 30 | 5 | 200 | 1 |

Random seed е отделен от симулационната скорост. При reset с един и същ seed трябва да се получава повторяем резултат при идентични действия.

### 8.2. Popularity & Arrivals

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Popularity | 10 | 0 | 100 | 1 |
| Base arrival attempt rate | 1 group/min | 0 | 10 | 0.1 |
| Popularity impact on visit probability | 1.0x | 0.1 | 3.0 | 0.05 |
| Base visit probability | 50% | 0 | 100% | 1% |
| Arrival randomness | 30% | 0 | 100% | 1% |
| Popularity impact on client wealth mix | 60% | 0 | 100% | 1% |
| Maximum active groups | 30 | 1 | 100 | 1 |

Popularity трябва да влияе върху вероятността за посещение и wealth mix. **Не добавяй Popularity multiplier към stay duration.**

### 8.3. Guest Segments & Budgets

Започни с пет сегмента, но реализирай данните като конфигурируем масив/списък, за да може да се добавят нови сегменти.

| Сегмент | Среден бюджет | Примерен диапазон | Настройваем диапазон на средния бюджет |
|---|---:|---:|---:|
| Poor | 10 | 5–15 | 1–500 |
| Low | 25 | 12–38 | 1–1,000 |
| Medium | 50 | 25–75 | 1–2,000 |
| Wealthy | 100 | 50–150 | 1–5,000 |
| VIP / Special | 200 | 100–300 | 1–10,000 |

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Budget variation | ±25% | 0% | 100% | 1% |
| Poor weight at low Popularity | 70% | 0% | 100% | 1% |
| Wealthy/VIP weight at low Popularity | 5% | 0% | 100% | 1% |
| Wealthy/VIP weight at high Popularity | 35% | 0% | 100% | 1% |
| Special guest chance | 1% | 0% | 20% | 0.1% |
| Special guest refusal chance at low venue quality | 90% | 0% | 100% | 1% |

Segment weights трябва да се нормализират автоматично. Осигури редактиране на weight за всеки сегмент при ниска и висока Popularity.

### 8.4. Group Size & Preferences

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Group size 1 probability | 25% | 0 | 100% | 1% |
| Group size 2 probability | 35% | 0 | 100% | 1% |
| Group size 3–4 probability | 30% | 0 | 100% | 1% |
| Group size 5+ probability | 10% | 0 | 100% | 1% |
| Bar preference weight | 50 | 0 | 100 | 1 |
| Ordinary table preference weight | 50 | 0 | 100 | 1 |
| VIP preference weight | 50 | 0 | 100 | 1 |
| Seat distance influence | 30% | 0 | 100% | 1% |
| Group size/capacity fit influence | 70% | 0 | 100% | 1% |

Вероятностите за групов размер се нормализират, ако не дават сбор 100%.

### 8.5. Stay Duration & Patience

Начални диапазони за престой:

| Сегмент | Min stay | Max stay |
|---|---:|---:|
| Poor | 4 min | 8 min |
| Low | 5 min | 10 min |
| Medium | 6 min | 12 min |
| Wealthy | 8 min | 16 min |
| VIP / Special | 10 min | 20 min |

Начални диапазони за търпение при чакане:

| Сегмент | Min patience | Max patience |
|---|---:|---:|
| Poor | 240 sec | 420 sec |
| Low | 210 sec | 360 sec |
| Medium | 180 sec | 300 sec |
| Wealthy | 150 sec | 270 sec |
| VIP / Special | 120 sec | 240 sec |

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Stay duration randomness | 35% | 0 | 100% | 1% |
| Waiting time randomness | 50% | 0 | 100% | 1% |
| Additional order chance per interval | 20% | 0 | 100% | 1% |
| Satisfaction loss while waiting | 0.2 / min | 0 | 5 | 0.05 |
| Chance to leave after patience threshold | 50% | 0 | 100% | 1% |

Не прави търпението фиксирано време. Използвай диапазон по сегмент и регулируема вариация. Poor трябва средно да може да чака малко повече от Wealthy/VIP.

### 8.6. Seating & Shared Tables

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Wealth influence on seating | 35% | 0 | 100% | 1% |
| Group size influence | 30% | 0 | 100% | 1% |
| Music/venue quality influence | 20% | 0 | 100% | 1% |
| Distance influence | 15% | 0 | 100% | 1% |
| Seating randomness strength | 50% | 0 | 100% | 1% |
| Prefer separate table over sharing | 50% | 0 | 100% | 1% |
| Refuse VIP if preference is low | 50% | 0 | 100% | 1% |
| Stay at bar when no preferred seat | 50% | 0 | 100% | 1% |
| Leave when no acceptable seat | 50% | 0 | 100% | 1% |
| Shared table chance | **55%** | **40%** | **70%** | 1% |

Shared table chance е регулируем slider с препоръчителен диапазон 40–70%. За debug тестове може да се позволи разширяване до 0–100%.

### 8.7. Service Priority

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Wealth priority weight | 35% | 0 | 100% | 1% |
| Waiting time priority weight | 30% | 0 | 100% | 1% |
| Distance priority weight | 20% | 0 | 100% | 1% |
| Task type/readiness weight | 15% | 0 | 100% | 1% |
| Priority randomness influence | **70%** | 0 | 100% | 1% |
| Waiting priority growth | 1.0x | 0.1 | 5.0 | 0.1 |
| Maximum wait compensation | 2.0x | 1.0 | 10.0 | 0.1 |
| Poor client patience bonus | 20% | 0 | 100% | 1% |

Weights трябва да се нормализират автоматично, така че потребителят да не е длъжен ръчно да поддържа сбор 100. В Inspector показвай всички компоненти на priority score.

### 8.8. Popularity Feedback

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Popularity gain for positive guest experience | +0.05 | 0 | 1.0 | 0.01 |
| Popularity loss for unhappy departure | -0.10 | -1.0 | 0 | 0.01 |
| Popularity gain for special guest visit | +0.10 | 0 | 2.0 | 0.01 |
| Repeated poor service loss multiplier | 1.0x | 0 | 5.0 | 0.1 |
| Feedback marker duration | 2 sec | 0.5 | 10 | 0.5 |

Показвай `+` / `-` текстов маркер над групата. Маркерът е само debug visualization.

### 8.9. Bar & Orders

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Base preparation time | 20 sec | 5 | 60 | 1 |
| Preparation time randomness | 15% | 0 | 100% | 1% |
| Number of bartenders | 1 | 1 | 10 | 1 |
| Parallel slots per bartender | 1 | 1 | 5 | 1 |
| Base order value multiplier | 1.0x | 0.1 | 5.0 | 0.1 |
| Order value randomness | 20% | 0 | 100% | 1% |

### 8.10. Waitresses & Service Upgrades

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Number of waitresses | 1 | 0 | 10 | 1 |
| Pickup Capacity | 1 table | 1 | 5 | 1 |
| Delivery Capacity | 1 order | 1 | 5 | 1 |
| Service Experience Level | 1 | 1 | 5 | 1 |
| Waitress movement speed | 100% | 25% | 300% | 5% |
| Interaction time per table | 3 sec | 0.5 | 15 | 0.5 |
| Service task randomness | 70% | 0 | 100% | 1% |
| Enable Level 2 post-delivery order collection | ON at Level 2 | OFF | ON | toggle |

Number of waitresses, Pickup Capacity, Delivery Capacity и Experience Level са глобални стойности за всички наети сервитьорки. Броят активни сервитьорки е 0 преди отключване на service системата чрез първата обикновена маса.

### 8.11. DJ & Soundtrack

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| DJ Purchased | OFF | OFF | ON | toggle |
| Sound System Level | 0 | 0 | 10 | 1 |
| DJ Equipment Level | 0 | 0 | 10 | 1 |
| DJ Experience Level | 0 | 0 | 10 | 1 |
| Available soundtrack count | 1 after DJ unlock | 1 | 50 | 1 |
| Track rotation interval | 10 min | 1 | 30 | 1 |
| Music quality influence on stay | 10% | 0 | 100% | 1% |
| Music quality influence on visit appeal | 10% | 0 | 100% | 1% |

Когато DJ Purchased е OFF, DJ upgrades не се прилагат. При ON началната soundtrack library е 1 track; upgrade нива могат да увеличават броя и честотата на смяна.

### 8.12. Economy

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Starting money | 0 | 0 | 100,000 | 1 |
| Base upgrade cost multiplier | 1.0x | 0.1 | 10.0 | 0.1 |
| Upgrade cost growth | 1.15x | 1.0 | 3.0 | 0.05 |
| Menu budget influence | 10% | 0 | 100% | 1% |
| Revenue randomness | 15% | 0 | 100% | 1% |
| Revenue display/update interval | 1 sec | 0.1 | 10 | 0.1 |

В този етап не е нужен пълен upgrade shop, но конфигурацията трябва да позволява задаване на текущи upgrade levels и изчисляване на влиянието им върху клиентите, поръчките и приходите.

### 8.13. Navigation & Layout

| Параметър | Default | Min | Max | Step |
|---|---:|---:|---:|---:|
| Navigation grid cell size | 32 px | 8 | 64 | 1 |
| Movement speed multiplier | 1.0x | 0.25 | 3.0 | 0.05 |
| Path recalculation interval | 1 sec | 0.1 | 5 | 0.1 |
| Obstacle clearance | 1 cell | 0 | 3 | 1 |
| Route debug visualization | ON | OFF | ON | toggle |
| Allow diagonal movement | ON | OFF | ON | toggle |

Използвай grid-based navigation с A* (`AStarGrid2D` или съвместим native подход за текущата Godot версия). Обектите имат blocking footprint и валидни access points. Сервитьорът трябва да стига до access point, а не до блокиращата клетка на самия обект.

## 9. Debug, Telemetry и Inspector

### 9.1. Live статистики

Показвай поне:

**Посещения**
- potential groups;
- visit attempts / accepted visits;
- отказали се преди влизане;
- напуснали поради липса на място;
- active groups/persons;
- arrivals per simulation minute.

**Клиенти**
- брой групи по сегмент;
- среден и медианен бюджет;
- среден престой по сегмент;
- средно чакане по сегмент;
- брой happy/unhappy departures.

**Настаняване**
- заетост на бара;
- заетост на обикновени маси;
- заетост на VIP;
- брой споделени маси;
- откази от VIP/настаняване;
- средно време за намиране на място.

**Обслужване**
- активни и чакащи поръчки;
- bar queue length;
- average preparation time;
- активни/idle сервитьорки;
- средно време от order request до delivery;
- blocked/unreachable tasks.

**Икономика и популярност**
- текущи пари;
- приходи за simulation minute;
- общи приходи;
- Popularity и последните промени;
- средна стойност на поръчка.

### 9.2. Object inspector

При избиране на клиентска група, маса, поръчка или сервитьорка показвай:

- ID и текущ state;
- основни характеристики;
- текуща задача/място/маршрут;
- натрупано време на чакане или престой;
- бюджет и поръчки;
- последното решение на алгоритъма и неговите фактори.

### 9.3. Decision/event log

Записвай важните решения, например:

- group generated / visited / refused;
- segment and budget roll;
- seating candidates and scores;
- selected table/bar/VIP or leave decision;
- shared table roll;
- waitress task candidates and priority scores;
- path found / path blocked;
- order created / prepared / delivered / paid;
- popularity change.

Log-ът трябва да има timestamp по simulation time, entity ID, decision type, избран резултат и кратка причина. Добави филтър по категория и entity ID. Не логвай всеки render frame.

## 10. Тестове и сценарии за проверка

Изгради автоматизирани тестове за чистите алгоритми и повторяеми ръчни сценарии в Developer Mode. Ако repository-то няма test framework, започни с прост headless test runner и не добавяй тежка зависимост без нужда.

Задължително покрий следните сценарии:

1. **Начален старт:** няма DJ, няма маси и няма сервитьорки; поставя се барът; симулацията започва; клиенти могат да стоят прави и да поръчват.
2. **DJ unlock:** при `DJ Purchased = OFF` soundtrack modifiers не работят; след ON се появява 1 soundtrack и следващите нива влияят на count/rotation.
3. **Специален гост:** при ниска Popularity все пак може да се генерира богат/специален гост; може да откаже и да си тръгне според вероятността, без да блокира системата.
4. **Popularity изолация:** промяната на Popularity влияе на visit chance и segment mix, но не променя директно вече генерираното време за престой.
5. **Бюджети:** бюджетите се генерират в коректните диапазони и са променяеми през Developer Mode.
6. **Споделена маса:** маса с капацитет 4 и двама души допуска нова група до 2 души само ако shared-table roll и валидните условия го позволят; капацитетът никога не се надвишава.
7. **Избор на място:** по-близката маса не печели винаги; weights и randomness променят резултатите.
8. **VIP отказ:** група с ниско предпочитание/бюджет може да откаже VIP и да избере бар/друг вариант/напускане.
9. **Приоритет:** богатството повишава приоритета, чакането компенсира, разстоянието има отрицателно влияние; 70% randomness е регулируема и видима в логовете.
10. **Patience:** Poor има по-дълъг базов диапазон от Wealthy/VIP, но индивидуалните времена варират.
11. **Service unlock:** без обикновена маса няма активни сервитьорки; след поставяне на първа обикновена маса се активират според конфигурацията.
12. **Service Level 1:** сервитьорка взима поръчка, връща се до бара, регистрира я, чака готовност, доставя я и събира плащането.
13. **Service Experience Level 2:** след доставяне на цялата текуща batch сервитьорката може да вземе нови поръчки от чакащи маси; не може да го прави, докато носи недоставени поръчки.
14. **Pickup vs Delivery:** капацитетите са независими; промяна на единия не променя другия.
15. **Multiple bartenders:** броят бармани увеличава едновременните подготовки; скоростта влияе отделно върху времето за всяка поръчка.
16. **Pathfinding:** препятствията удължават маршрута; недостъпен маршрут се отчита като blocked, без безкрайно движение.
17. **Popularity feedback:** unhappy departure намалява Popularity леко и показва `-`; положително събитие може да покаже `+`.
18. **Repeatability:** еднакъв seed, config и sequence от действия дават еднакъв резултат след Reset.
19. **Live tuning:** промяна на slider се прилага без restart и се вижда в следващите подходящи решения.
20. **Config profiles:** save/load/import/export възстановяват настройките; невалидни стойности се валидират и не чупят симулацията.

## 11. Етапи на имплементация

Изпълнявай ги последователно. Не започвай визуална полировка преди завършване на алгоритмите и debug инструментите.

### Milestone 0 — Repository audit и техническа основа

- Провери repository, Godot version и текущата архитектура.
- Направи кратък план в `PROGRESS.md`.
- Подготви/потвърди минималния Godot project и стартовата сцена.
- Настрой typed GDScript conventions и базов headless run/test process.

**Done when:** проектът се отваря и стартира без грешки, а структурата е описана в `PROGRESS.md`.

### Milestone 1 — Config schema и Developer Mode shell

- Създай default config и централен schema за настройки.
- Имплементирай ConfigManager с валидация, defaults и live updates.
- Изгради Developer Mode основния layout: simulation toolbar, settings categories, stats/debug panel.
- Генерирай slider/SpinBox/toggle controls от schema-то.
- Добави Reset Section / Reset All.
- Добави Save/Load/Import/Export профили в `user://`.

**Done when:** всички тестови параметри могат да се редактират през UI; стойностите се валидират и се запазват/зареждат.

### Milestone 2 — Venue layout editor и прототипна визуализация

- Създай помещение, grid и граници.
- Имплементирай Place/Move/Delete за Bar, Table, VIP и DJ zone.
- Добави footprint, overlap validation, access points и entrance.
- Визуализирай обектите само с outline форми и етикети.
- Въведи bar placement gate преди стартиране на симулацията.
- Покажи клиенти като цветни точки по segment.

**Done when:** може да се постави бар и да се изгради тестов layout без невалидни припокривания; навигационните клетки се обновяват при промяна.

### Milestone 3 — Simulation core, RNG и клиентски поток

- Fixed-step SimulationClock, pause/resume/step/speed/reset.
- Seeded RNG service.
- GuestGroup и segment data models.
- Arrival/visit probability и Popularity effects.
- Segment weights, group size, budget, preferences, patience и stay duration.
- Guest group state machine и базова визуализация.

**Done when:** клиентите пристигат с повторяеми данни; Popularity променя visit chance и wealth mix, но не директно stay duration.

### Milestone 4 — Seating, tables, VIP и waiting

- Seating candidate generation.
- Suitability score + weighted random.
- Bar standing spots, ordinary tables, VIP.
- Shared table logic и capacity validation.
- Refuse / wait / leave decisions.
- Patience, unhappy departure и Popularity feedback.

**Done when:** всички тестове за капацитет, споделяне, VIP отказ, random choice и patience минават.

### Milestone 5 — Orders, bar и economy

- Order model и states.
- Bar queue и parallel bartender slots.
- Preparation time и randomness.
- Budget-based order values, payment и revenue counters.
- Повторни поръчки според престой и бюджет.

**Done when:** директните бар поръчки и поръчките от маси могат да се създават, приготвят и отчитат без дублирани плащания.

### Milestone 6 — Waitress system и navigation

- Grid pathfinding и access points.
- Waitress state machine.
- Task candidate generation и priority score.
- Pickup Capacity и Delivery Capacity.
- Service Experience Level 1 и Level 2 behavior.
- Debug routes, blocked path handling и service telemetry.

**Done when:** сервитьорките изпълняват Level 1 и Level 2 flow точно според спецификацията; не носят и не приемат нови поръчки едновременно.

### Milestone 7 — DJ, soundtrack simulation и upgrade tuning

- DJ Purchased toggle и нива.
- Sound System, Equipment, Experience effects.
- Soundtrack count и rotation timer, без реален audio playback.
- Ефектите върху attraction/stay/segment mix да са отделно конфигурируеми.

**Done when:** DJ off не дава upgrade ефекти; DJ on започва с 1 track; нивата променят count/rotation и подходящите simulation modifiers.

### Milestone 8 — Telemetry, decision inspector и calibration pass

- Завърши статистиките.
- Добави inspector за групи, маси, поръчки и сервитьорки.
- Добави decision log с фактори и score breakdown.
- Добави test scenarios/presets за ключовите edge cases.
- Провери всички acceptance tests и поправи откритите проблеми.

**Done when:** разработчикът може да обясни защо даден клиент е дошъл/отказал/избрал място, защо сервитьорка е избрала задача и къде се губи време в обслужването.

### Milestone 9 — Documentation и handoff

- README с prerequisites, старт, controls, config profiles и test instructions.
- Документация на архитектурата и основните state machines.
- Обновен `PROGRESS.md`.
- Отчет за завършени/незавършени функции и известни ограничения.

**Done when:** друг agent/developer може да клонира repository-то, да стартира прототипа, да промени баланса и да повтори тестов сценарий само по документацията.

## 12. Общи критерии за приемане

Прототипът се счита за завършен само когато:

- стартира директно в Developer Mode;
- симулацията не може да започне без валиден поставен бар;
- сцената показва само обекти с outlines и клиенти като цветни точки;
- всички ключови балансови стойности са конфигурируеми през UI, не чрез промяна на код;
- config profiles работят;
- random seed осигурява повторяеми тестове;
- Popularity има правилното ограничено влияние;
- настаняването е weighted-random, без твърд избор по прагове и без винаги да печели най-близкото място;
- споделянето на маси спазва свободния капацитет и регулируемия шанс;
- бедните клиенти имат по-дълги базови диапазони на търпение, но всички времена са вариращи;
- богатство, чакане, разстояние и randomness участват в приоритета на обслужване;
- бар, order queue, бармани и сервитьорки работят като отделни системи;
- Level 2 сервитьорките спазват правилото да не взимат нови поръчки, преди да доставят цялата текуща batch;
- pathfinding отчита препятствия и недостъпни точки;
- statistics и decision log позволяват да се анализира поведението;
- критичните сценарии от секция 10 имат автоматизирани тестове или ясно описани repeatable manual tests.

## 13. Финална бележка за приоритетите

**Приоритетът е коректна, наблюдаема и настройваема симулация — не визуална красота.** Не инвестирай време в assets, текстури, glow или финални анимации. Ако трябва да се избира между допълнителен декоративен елемент и по-добър debug контрол/тест за алгоритъм, избери debug контрола и теста.

Не започвай Етап 2 от основния Game Concept. Тази задача приключва, когато Developer Mode прототипът е достатъчно стабилен, за да може разработчикът да балансира алгоритмите чрез конфигурации и повторяеми тестове.
