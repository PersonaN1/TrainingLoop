# TrainingLoop Coach

Приложение тренера, парное к TrainingLoop: тренер собирает **Шаблоны**, ставит **Занятия** своим **Ученикам** и
отправляет их ссылкой; Ученик принимает её в TrainingLoop. Термины — в общем
[глоссарии](../../CONTEXT.md), раздел «Термины Coach».

Код — в этом же репозитории: таргет `Coach` в `project.yml`, папки `Coach/` и `CoachTests/`; общий код —
`Packages/TrainingLoopCore`, общие модели и экраны берутся из `TrainingLoop/`
([ADR 0004](../adr/0004-coach-app-in-trainingloop-repo.md)). Собирается scheme `Coach`.

Запускать Coach в симуляторе — обычной сборкой с подписью: она даёт entitlements iCloud. Сборка с
`CODE_SIGNING_ALLOWED=NO` (как в CI) годится только для тестов: без entitlements CloudKit останавливает приложение
при открытии хранилища.

## Документы

| Файл | О чём |
|---|---|
| [PLAN.md](PLAN.md) | План Coach v1: решения, этапы, что позже |
| [DESIGN.md](DESIGN.md) | Экраны Coach (V1–V6), макеты — [design/screens.html](design/screens.html) |
| [SHIPMENT-FORMAT.md](SHIPMENT-FORMAT.md) | Формат ссылки Отправки — общий контракт с TrainingLoop |
| [CONTEXT.md](../../CONTEXT.md) | Общий глоссарий; термины стороны тренера — раздел «Термины Coach» |
| [ADR 0003](../adr/0003-shipment-in-link-no-server.md) | Отправка внутри ссылки, без сервера |
| [ADR 0004](../adr/0004-coach-app-in-trainingloop-repo.md) | Coach живёт в репозитории TrainingLoop |

### Исследование (октябрь 2026)

Сопоставление надиктованного тренером текста с каталогом упражнений; в Coach v1 не входит.

| Файл | О чём |
|---|---|
| [RESULTS.md](RESULTS.md) | Что проверили и какие цифры получили |
| [MATCHER-TECH.md](MATCHER-TECH.md) | Как устроен сопоставитель: словарь, e5, токенизатор, Core ML |
| [USE-CASES.md](USE-CASES.md) | Для чего подходит сопоставитель, а для чего нет |
| [NEXT.md](NEXT.md) | Чего не хватало до полного сценария, открытые вопросы |
| [PLATFORM-NOTES.md](PLATFORM-NOTES.md) | Распознавание речи на iOS, LLM и бэкенд с учётом России |

Прототипы (`prototypes/`) и скрипты (`tools/`) исследования остались в отдельной папке coach-research вне
репозитория; документы ссылаются на них путями `coach-research/…`.
