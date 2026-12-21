# App Store: страница TrainingLoop Coach

Тексты для App Store Connect на двух языках, как у TrainingLoop ([../APPSTORE.md](../APPSTORE.md)). Лимиты Apple: название и подзаголовок — 30 символов, промотекст — 170, ключевые слова — 100 байт (кириллица — 2 байта на букву, через запятую без пробелов, без слов из названия и подзаголовка), описание — 4000. Все тексты в лимитах (проверено скриптом 17.12.2026).

Название проверено 17.12.2026 поиском App Store (iTunes Search API) в 13 странах (US, RU, GB, DE, FR, ES, IT, KZ, UA, BY, PL, BR, JP): «TrainingLoop Coach» не занято. Заняты похожие «CoachLoop», «Loop Coach», «CoachLoopApp» — поэтому не CoachLoop (решение 13). Окончательно — при создании приложения в App Store Connect. Под иконкой — «Coach» (`CFBundleDisplayName`): это часть названия в App Store, под иконкой помещается целиком.

## Общее

| Поле | Значение |
|---|---|
| Название | TrainingLoop Coach |
| Bundle ID | io.github.personan1.trainingloop.coach |
| Основная категория | Health & Fitness / Здоровье и фитнес |
| Дополнительная категория | Sports / Спорт |
| Возрастной рейтинг | 4+ (все ответы анкеты — «нет», как у TrainingLoop) |
| Цена | Бесплатно (решение 39) |
| Приватность | Data Not Collected |
| Privacy Policy URL | https://personan1.github.io/TrainingLoop/coach/privacy/ |
| Support URL | https://personan1.github.io/TrainingLoop/coach/support/ |
| Marketing URL | https://personan1.github.io/TrainingLoop/coach/ |
| Copyright | 2026 Aleksandr Vasilev (как у TrainingLoop) |
| Устройства | только iPhone (`TARGETED_DEVICE_FAMILY: 1`), iOS 17+ |

### Анкета возрастного рейтинга

Во всех разделах — «нет» / «None». Общения пользователей внутри приложения нет: ссылку тренер отправляет сам через Telegram или меню «Поделиться». Medical or Wellness Topics — «нет»: приложение хранит планы тренировок, которые составляет сам тренер, и не даёт советов.

### Приватность (App Privacy)

«Do you or your third-party partners collect data from this app?» — **No, we do not collect data from this app.** Итог: **Data Not Collected**.

Основание: нет аккаунтов, аналитики, рекламы, сторонних SDK и сетевых запросов к разработчику. Ученики, шаблоны, занятия и настройки — на устройстве (SwiftData) и в личном iCloud тренера (CloudKit, свой контейнер `iCloud.io.github.personan1.trainingloop.coach`). Контакты — через системный `CNContactPickerViewController`, без разрешения: копируются только имя и телефон выбранного контакта. Ссылку отправляет сам тренер; данные в ней — после `#` и на сервер не уходят. Манифест `Coach/PrivacyInfo.xcprivacy` объявляет только UserDefaults (CA92.1).

### Шифрование

`ITSAppUsesNonExemptEncryption: false` уже в `project.yml` — вопрос об экспорте шифрования при загрузке не задаётся.

## Русский

**Название:** TrainingLoop Coach

**Подзаголовок:** Тренировки для учеников

**Промотекст:**

Ученики, их шаблоны и занятия на неделю — в одном месте. Отправьте неделю тренировок одной ссылкой в Telegram. Бесплатно, без подписок и рекламы.

**Ключевые слова:**

тренер,клиент,программа,расписание,план,зал,фитнес

**Описание:**

TrainingLoop Coach — приложение для персональных тренеров. Ведите учеников, составляйте им шаблоны, ставьте занятия на неделю и отправляйте их одной ссылкой. Ученик нажимает ссылку — и тренировки появляются в его TrainingLoop на нужных днях.

УЧЕНИКИ
• Имя, Telegram, телефон и заметка; добавляйте вручную или из Контактов.
• Сортировка по имени или по ближайшему занятию: видно, кто тренируется сегодня и завтра.
• Позвонить или написать в Telegram — прямо из карточки.
• Архив для тех, кто на паузе.

БИБЛИОТЕКА И ШАБЛОНЫ
• Ваши шаблоны с суперсетами, пирамидами и разминочными подходами.
• 126 встроенных упражнений на русском и английском, а также ваши собственные.
• Шаблон из Библиотеки копируется ученику — подстройте его под ученика, Библиотека останется прежней.

ЗАНЯТИЯ
• Полоса недели в карточке ученика: занятия на нужные дни, со временем или без.
• Повтор по дням недели на несколько недель.
• Тренировка для занятия — из шаблонов ученика, из Библиотеки или новая прямо в листе занятия.

ОТПРАВКА
• Выберите занятия — шаблоны, которые в них нужны, добавятся сами.
• Комментарий к отправке, кнопки «Telegram» и «Поделиться…».
• Полоса подскажет, если ссылка становится слишком длинной: удобнее отправлять по неделе.
• Шаблон без занятий отправляется со своего экрана.
• У каждого занятия видно: не отправлено, отправлено или изменено после отправки. «Все неотправленные» выбирают, что нужно отправить.

У УЧЕНИКА
Ученику нужен бесплатный TrainingLoop 1.5 или новее на iPhone. Ссылка открывает экран «От тренера»: ваше имя, комментарий, шаблоны и занятия. Одно нажатие «Принять» — и тренировки в его календаре. Пришлёте изменённый шаблон — TrainingLoop покажет, что тренер его изменил. Тренировки ученик записывает как обычно: прошлый раз, таймер отдыха, рекорды и графики.

Бесплатно и без ограничений: все функции доступны сразу — без подписок, платных дополнений, рекламы и регистрации, и для вас, и для учеников. Данные хранятся на вашем iPhone и в вашем iCloud, синхронизируются между вашими устройствами.

Вопросы и предложения: t.me/setnewloop

## English

**Name:** TrainingLoop Coach

**Subtitle:** Workouts for Your Clients

**Promotional text:**

Your clients, their templates and this week's sessions in one place. Send a week of workouts as one link in Telegram. Free, no subscriptions, no ads.

**Keywords:**

personal,trainer,pt,program,plan,schedule,training,gym,fitness,exercise,coaching,athlete

**Description:**

TrainingLoop Coach is an app for personal trainers. Keep your clients, build templates for them, put sessions on the week and send them as one link. Your client taps the link, and the workouts land in their TrainingLoop on the right days.

CLIENTS
• Name, Telegram, phone and a note; add them by hand or from Contacts.
• Sort by name or by the next session: see who trains today and tomorrow.
• Call or message in Telegram right from the card.
• An archive for clients who paused.

LIBRARY AND TEMPLATES
• Your own templates with supersets, pyramids and warm-up sets.
• 126 built-in exercises in English and Russian, plus your own.
• Copy a template from the Library to a client and adjust it for them; the Library stays as it was.

SESSIONS
• A week strip in each client's card: sessions on the days you want, with or without a time.
• Repeat on chosen weekdays for several weeks.
• A session's workout: one of the client's templates, one from the Library, or a new one made right there.

SENDING
• Pick sessions; the templates they need come along by themselves.
• A comment for the client, with Telegram and Share… buttons.
• A bar shows when the link gets too long: sending a week at a time works best.
• Send a template without sessions from its own screen.
• Every session shows whether it is not sent, sent, or changed after sending. All Unsent picks what needs sending.

FOR YOUR CLIENT
Your client needs the free TrainingLoop 1.5 or later on iPhone. The link opens a From Coach screen: your name, your comment, the templates and sessions. One tap on Accept and the workouts are in their calendar. Send a changed template, and TrainingLoop shows that the coach changed it. Your client logs workouts as usual: last time's numbers, the rest timer, records and charts.

Free, no limits: every feature is available right away — no subscriptions, paid extras, ads or sign-up, for you or your clients. Your data stays on your iPhone and in your iCloud, and syncs between your devices.

Questions and suggestions: t.me/setnewloop

## Notes for App Review

English, в поле App Review Information → Notes:

> TrainingLoop Coach is for personal trainers. It needs no account or sign-in. Data stays on the device and, if the user is signed in to iCloud, syncs through the user's private CloudKit database. Nothing is sent to the developer.
>
> The coach sends workouts to a client as a link (https://personan1.github.io/TrainingLoop/s#…) through Telegram or the share sheet. The client opens it in our other app, TrainingLoop (id6837618686), which accepts the templates and sessions. Without TrainingLoop the link opens a web page that shows the workout and offers TrainingLoop on the App Store. The workout data is in the URL fragment and is decoded in the app or in the browser; there is no server.
>
> How to test:
> 1. On the Clients tab, tap + and add a client (a name is enough; "From Contacts" uses the system contact picker, no permission is needed).
> 2. Open the client, tap Add Template → From Library and pick a template, or → New Template to create one.
> 3. In the week strip, pick a day and tap "Session on …". Tap Workout and pick one (the client's, from the Library, or New Workout); optionally turn on Repeat for weekdays.
> 4. Tap Select, then All Unsent, then Send. The Send screen shows the sessions and the templates that come along. Tap Share… and choose Copy to get the link.
> 5. Open the link in Safari to see the web page; with TrainingLoop installed it opens the From Coach screen there.
> 6. Back in Coach, the sessions show "Sent" in green. Change a session's time: it shows "Changed" in amber.

## Иконка и скриншоты

- Иконка — гусь-тренер в коралловой кепке с планшетом на наклонной коралловой C, фон морской (решение 42), в стиле гуся-бегуна TrainingLoop. Исходник и сборка — `docs/coach/icon/` (`make_icon.py` → `AppIcon.svg`, `build.sh` пишет `AppIcon.png` 1024 без альфы и `site/coach/icon.png` 512). На сайте — `<img>` в шапке и favicon страниц `site/coach/`.
- Скриншоты — 6 на язык. Исходные 1320×2868 (PNG без прозрачности) — в `docs/coach/appstore/en/` и `docs/coach/appstore/ru/`; для App Store Connect (слот iPhone 6,3″ принимает только 1206×2622 или 1179×2556) — копии ровно 1206×2622 в `docs/coach/appstore/en-upload/` и `ru-upload/`. В том же порядке:
  1. `1-clients.png` — Ученики по дню ближайшего Занятия.
  2. `2-client.png` — карточка Ученика: неделя, статусы «отправлено» и «изменено после отправки», Шаблоны.
  3. `3-template.png` — Шаблон Ученика с суперсетом и кнопкой «Отправить Шаблон».
  4. `4-session.png` — лист «Новое Занятие» с повтором Вт+Чт на 4 недели.
  5. `5-send.png` — лист «Отправка»: три Занятия, Шаблоны идут сами, полоса длины, сообщение со ссылкой. В русском — с комментарием, в английском поле пустое (симулятор не дал набрать текст).
  6. `6-from-coach.png` — экран «От тренера» в TrainingLoop после открытия ссылки.

  Как сняты: симулятор iPhone 18 Pro Max (iOS 27), светлая тема, статус-бар 9:41 (`xcrun simctl status_bar … override --time 9:41 --batteryState charged --batteryLevel 100`), Coach на чистой установке (Debug, подписанная — без подписи CloudKit роняет приложение) с аргументами `-SampleCoach YES -AppleLanguages "(ru)" -AppleLocale ru_RU` (или `(en)`/`en_US`); данные — `Coach/App/SampleCoach.swift`, даты считаются от сегодняшнего дня. Снимок 6: «Поделиться… → Скопировать» на листе «Отправка», `xcrun simctl pbpaste`, затем TrainingLoop (Debug) с `-UITesting YES -OpenShipment <ссылка>`. Уменьшенные JPG для сайта — в `site/coach/screens/`.
