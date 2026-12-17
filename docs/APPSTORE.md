# App Store: страница приложения

Тексты для App Store Connect на двух языках, как у SetLoop. Лимиты Apple: название и подзаголовок — 30 символов, промотекст — 170, ключевые слова — 100 байт (кириллица — 2 байта на букву, через запятую без пробелов, без слов из названия и подзаголовка), описание — 4000. Все тексты в лимитах.

## Общее

| Поле | Значение |
|---|---|
| Основная категория | Health & Fitness / Здоровье и фитнес |
| Дополнительная категория | Sports / Спорт |
| Возрастной рейтинг | 4+ (все ответы анкеты — «нет», см. ниже) |
| Цена | Бесплатно |
| Приватность | Data Not Collected (D14) |
| Privacy Policy URL | https://personan1.github.io/TrainingLoop/privacy/ |
| Support URL | https://personan1.github.io/TrainingLoop/support/ |
| Marketing URL | https://personan1.github.io/TrainingLoop/ |
| Copyright | 2026 Aleksandr Vasilev (написание — как в аккаунте разработчика) |

Ссылку на донаты в тексты App Store не ставим (App Review 3.1.1): она только в README, на главной сайта и в канале.

### Анкета возрастного рейтинга

Во всех разделах — «нет» / «None»: насилия, страшного, взрослых тем, азартных игр, алкоголя и табака нет; нет неограниченного доступа в интернет, общения пользователей, пользовательского контента, рекламы, покупок, родительского контроля и ИИ-чата. Вопрос о медицине и здоровье (Medical or Wellness Topics) — тоже «нет»: приложение записывает тренировки пользователя и не даёт медицинских, диетических или тренерских советов. Расчётный 1ПМ — справочная формула, а не рекомендация.

### Приватность (App Privacy)

«Do you or your third-party partners collect data from this app?» — **No, we do not collect data from this app.** Итог на странице: **Data Not Collected**.

Основание: нет аккаунтов, аналитики, рекламы, сторонних SDK и сетевых запросов; тренировки, шаблоны и настройки хранятся только на устройстве (SwiftData). Уведомление «Отдых окончен» — локальное, с устройства не уходит. Манифест `TrainingLoop/PrivacyInfo.xcprivacy` объявляет только UserDefaults (CA92.1) для настроек.

## Русский

**Название:** TrainingLoop

**Подзаголовок:** Дневник силовых тренировок

**Промотекст** (можно менять без ревью):

Планируйте занятия в календаре, засекайте подходы на время и следите за прогрессом по графикам и рекордам. Бесплатно, без подписок и рекламы.

**Ключевые слова:**

зал,качалка,штанга,подходы,повторы,рекорды,прогресс

**Описание:**

TrainingLoop — дневник силовых тренировок для iPhone. Составляйте шаблоны тренировок или импровизируйте на ходу. В зале просто отмечайте подходы. Сохраняйте выполненные тренировки и добавляйте забытые. Планируйте занятия в календаре. Следите за прогрессом тренировок и каждого упражнения по графикам и рекордам, обновляйте шаблоны и делитесь тренировками с кем угодно.

ШАБЛОНЫ ТРЕНИРОВОК
• Расставляйте упражнения в нужном порядке.
• Суперсеты: соседние упражнения выполняются по кругу.
• Пирамиды и разминочные подходы задаются отдельными строками.
• Можно тренироваться и без плана — в свободной тренировке.
• Для начала есть готовые примеры.

ВО ВРЕМЯ ТРЕНИРОВКИ
• Рядом с каждым подходом — результат прошлого раза, поля заполняются сами.
• Отметили подход — начался отдых. Сигналы звуком, голосом и вибрацией.
• Отдых и текущий подход на экране блокировки и в Dynamic Island.
• Новый рекорд отмечается прямо у подхода.
• Упражнения на две стороны отмечены «Л+П»: вес указывается на одну сторону, а если руки сделали по-разному, подход делится на левую и правую.
• Таймер подхода для упражнений на время: ▶ у подхода запускает отсчёт, время записывается само.
• Тип «Повторы и время» — например, отжимания за минуту: таймер отсчитывает время, потом вы вводите повторы.
• Комментарий к упражнению: техника, самочувствие, настройка тренажёра.

КАЛЕНДАРЬ
• Ставьте занятия на нужные дни — по шаблону или без него, со временем или без.
• Повтор по дням недели на срок до 12 недель.
• Видно, что проведено, что пропущено и что перенесено на другой день.
• Неделя с отметками — вверху вкладки «Тренировки», её можно убрать в Настройках.

ИСТОРИЯ И ПРОГРЕСС
• Личные рекорды: максимальный вес, лучший вес на 1, 3, 5, 8 и 10 повторов, повторы, время, повторы за заданное время и тоннаж.
• График по каждому упражнению: лучший вес, тоннаж, повторы или время — за неделю, месяц, три месяца, год или всё время.
• Сводка за неделю, месяц и год: тренировки, время, тоннаж, подходы по группам мышц и серия недель.
• Забыли записать тренировку — добавьте её задним числом или исправьте прошлую: рекорды и графики пересчитаются.
• Можно поделиться тренировкой с кем угодно в виде текста.

УПРАЖНЕНИЯ И НАСТРОЙКИ
• 126 встроенных упражнений на русском и английском, а также ваши собственные.
• Поиск и фильтры по группе мышц и оборудованию.
• Завели своё упражнение, а потом нашли такое же в каталоге? Объедините их: история, шаблоны и рекорды соберутся в одном.
• Килограммы или фунты, светлая и тёмная тема.
• Подсказки при первом запуске; показать их снова можно в Настройках.
• Синхронизация через iCloud: шаблоны, упражнения, календарь, история и настройки на всех ваших iPhone.

Бесплатно и без ограничений: все функции доступны сразу — без подписок, платных дополнений, рекламы и регистрации. Данные хранятся на вашем iPhone и в вашем iCloud.

Вопросы и предложения: t.me/setnewloop

**Что нового в 1.5** (поле «Что нового»; 1.4 была только в TestFlight):

• Тренировки от тренера. Тренер в приложении TrainingLoop Coach присылает ссылку — нажмите на неё, и его шаблоны и занятия появятся у вас: занятия в календаре на нужных днях, готовые к старту.
• Новая иконка.
• Язык приложения можно выбрать в Настройках.
• Исправлена сетка месяца в календаре.

**Что нового в 1.3** (поле «Что нового»):

• Календарь. Планируйте занятия по дням — по шаблону или свободные, с повтором по дням недели. Видно, что проведено, пропущено или перенесено. Неделя с отметками — вверху вкладки «Тренировки».
• Таймер подхода. У упражнений на время ▶ у подхода запускает отсчёт, время записывается само.
• Новый тип упражнения «Повторы и время» — например, отжимания за минуту: таймер отсчитывает время, потом вы вводите повторы. Рекорды и график — для каждого времени отдельно.
• Комментарий к упражнению в тренировке.
• Соседние суперсеты в списке больше не сливаются в один.

Если на другом iPhone с той же учётной записью iCloud стоит прежняя версия, обновите и её: там упражнения «Повторы и время» показываются без времени.

**Что нового в 1.2**:

• Синхронизация iCloud. Шаблоны, упражнения, история тренировок и настройки теперь одинаковые на всех ваших устройствах с одной учётной записью iCloud. Ничего включать не нужно.

**Что нового в 1.1**:

• Объединение упражнений. Завели своё, а потом нашли такое же в каталоге — выберите оба в «Упражнениях» и объедините: тренировки, шаблоны и рекорды перейдут в одно.
• Подсказки при первом запуске: как начать с примера, где спрятаны действия с шаблоном, как поделиться тренировками. Показать их снова — в Настройках.

## English

**Name:** TrainingLoop

**Subtitle:** Strength Workout Log

**Promotional text:**

Plan sessions in a calendar, time your sets and follow your progress with charts and records. Free, no subscriptions, no ads.

**Keywords:**

gym,tracker,lifting,weightlifting,bodybuilding,sets,reps,progress,records,planner,fitness,exercise

**Description:**

TrainingLoop is a strength training log for iPhone. Plan workout templates or improvise as you go. At the gym, simply tick off your sets. Save finished workouts and add the ones you forgot to log. Plan sessions in a calendar. Follow the progress of your workouts and of every exercise with charts and records, update your templates and share your workouts with anyone.

TEMPLATES
• Arrange exercises in the order you want.
• Supersets: neighbouring exercises are done in rounds.
• Pyramids and warm-up sets are simply separate rows.
• Or train without a plan in a free workout.
• Ready-made examples to get you started.

DURING THE WORKOUT
• Next to every set you see last time's result; the fields fill in by themselves.
• Tick off a set and the rest begins, with sounds, voice cues and vibration.
• Rest and the current set on the Lock Screen and in the Dynamic Island.
• A new record is marked right next to the set.
• Exercises for both sides are marked L+R: enter the weight for one side, and if your sides differed, split the set into left and right.
• A set timer for timed exercises: tap ▶ on a set to start the countdown, and the time is recorded for you.
• Reps and Time exercises, such as push-ups in a minute: the timer counts down, then you enter your reps.
• A comment on each exercise: technique, how it felt, machine settings.

CALENDAR
• Put sessions on the days you want — from a template or without one, with or without a time.
• Repeat on chosen weekdays for up to 12 weeks.
• See what was done, what was missed and what moved to another day.
• The week with its dots sits at the top of the Workouts tab; hide it in Settings.

HISTORY AND PROGRESS
• Personal records: heaviest weight, best weight for 1, 3, 5, 8 and 10 reps, reps, time, reps in a set time and volume.
• A chart for every exercise: best weight, volume, reps or time over a week, a month, three months, a year or all time.
• Weekly, monthly and yearly summaries: workouts, time, volume, sets by muscle group and your week streak.
• Forgot to log a workout? Add it afterwards or correct a past one — records and charts are recalculated.
• Share your workouts with anyone as text.

EXERCISES AND SETTINGS
• 126 built-in exercises in English and Russian, plus your own.
• Search and filters by muscle group and equipment.
• Made your own exercise and then found the same one in the catalog? Merge them: history, templates and records come together in one.
• Kilograms or pounds, light and dark theme.
• Tips on first use; bring them back any time in Settings.
• iCloud sync: templates, exercises, calendar, history and settings on all your iPhones.

Free, no limits: every feature is available right away — no subscriptions, paid extras, ads or sign-up. Your data stays on your iPhone and in your iCloud.

Questions and suggestions: t.me/setnewloop

**What's New in 1.5** (1.4 was TestFlight only):

• Workouts from your coach. Your coach sends a link from the TrainingLoop Coach app — tap it, and their templates and sessions land in your app: the sessions on the right days in your calendar, ready to start.
• A new icon.
• Choose the app's language in Settings.
• The calendar's month grid is fixed.

**What's New in 1.3:**

• Calendar. Plan sessions by day — from a template or free, repeating on chosen weekdays. See what was done, missed or moved. The week with its dots sits at the top of the Workouts tab.
• Set timer. For timed exercises, tap ▶ on a set to start the countdown; the time is recorded for you.
• New exercise type, Reps and Time — such as push-ups in a minute: the timer counts down, then you enter your reps. Records and charts are kept for each time separately.
• A comment on each exercise in a workout.
• Neighbouring supersets no longer look like one in the list.

If another iPhone on the same iCloud account still has the previous version, update it too: there, Reps and Time exercises show without their time.

**What's New in 1.2:**

• iCloud sync. Templates, exercises, workout history and settings are now the same on all your devices signed in to one iCloud account. Nothing to turn on.

**What's New in 1.1:**

• Merge exercises. Made your own and then found the same one in the catalog? Select both in Exercises and merge them: workouts, templates and records move into one.
• Tips on first use: starting from an example, the hidden template actions, sharing your workouts. Bring them back any time in Settings.

## Notes for App Review

English, в поле App Review Information → Notes:

> TrainingLoop needs no account or sign-in. Data stays on the device and, if the user is signed in to iCloud, syncs through the user's private CloudKit database (templates, exercises, calendar sessions, workout history, settings). Nothing is sent to the developer.
>
> How to test:
> 1. On the Workouts tab, tap the play button next to "Full Body" (an example template). The workout screen opens with the planned sets.
> 2. Enter a weight in the first set and tap its circle. The set is marked done and the rest timer starts.
> 3. Lock the phone. The rest countdown appears on the Lock Screen (Live Activity) and in the Dynamic Island, with +10 and Skip. When the rest ends, the card shows the next set with a Done button that marks it from the Lock Screen.
> 4. Tap Finish to see the summary and save the workout to History. Open Exercises → Barbell Back Squat to see its chart and records (they appear from the second workout with the exercise).
> 5. To merge two exercises (for example, a custom one and the same one from the catalog), open Exercises, tap Select, tick two exercises and tap Merge.
> 6. Calendar: open the Calendar tab, pick a day, tap Add Session and choose a template (optionally Repeat on weekdays). Start it from the day; once the workout is saved, the session shows as done.
> 7. Set timer: in a free workout add Plank (a timed exercise) and tap the play button on its set. The countdown runs in the sea-blue panel and on the Lock Screen; Stop records the time and starts the rest.
>
> Background audio: the audio background mode plays the rest-end sounds and voice prompts while the screen is locked during a workout; without it the cues stop when the phone locks. The audio session is active only during a workout. Music from other apps keeps playing and is only lowered briefly around each cue.
> If sounds and voice are off, or Silent Mode is not ignored, the end of rest is announced with a local notification instead; permission is asked the first time it is needed.

## Заголовок страницы продукта

`docs/appstore/header-3840x1646.png` — 3840×1646, PNG без альфы. Вкладка **Заголовок**. Вкладку **Результаты поиска** оставить пустой.

## Скриншоты

Исходные снимки 1320×2868 (PNG без прозрачности) лежат в `docs/appstore/en/` и `docs/appstore/ru/`. В App Store Connect слот «iPhone с Dynamic Island (средний дисплей)» принимает только 1206×2622 или 1179×2556, поэтому загружать копии из `docs/appstore/en-upload/` и `docs/appstore/ru-upload/` (ровно 1206×2622, PNG без альфы). В том же порядке:

1. `1-templates.png` — шаблоны тренировок с суперсетами.
2. `2-workout.png` — тренировка: прошлый раз, рекорд 🏆 у подхода, таймер отдыха.
3. `3-lock.png` — Live Activity на экране блокировки: отдых с «+10» и «Пропустить».
4. `4-chart.png` — график упражнения и рекорды.
5. `5-history.png` — история тренировок с числом рекордов.
6. `6-summary.png` — сводка за месяц: тоннаж по неделям, календарь.
7. `7-from-coach.png` — «От тренера»: ссылка тренера открыта в TrainingLoop, шаблоны и занятия перед принятием (с 1.5; тот же снимок, что `6-from-coach.png` в `docs/coach/appstore/`, как его снять — в `docs/coach/APPSTORE.md`).

Сняты в симуляторе iPhone 18 Pro Max (iOS 27), время в статус-баре 9:41, язык системы совпадает с языком снимков. Данные — отладочная история за 10 недель: Debug-сборка с аргументом запуска `-SampleHistory YES` на чистой установке (`TrainingLoop/Models/SampleHistory.swift`). Подсказки (D25) на снимках не нужны: аргумент `-hideTips` прячет их все, `-showAllTips` — показывает все сразу. Уменьшенные JPG для сайта и README — в `site/screens/`.
