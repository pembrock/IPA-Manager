# IPA Manager for macOS

Выполните команды из каталога `macos/`:

```sh
python3 Tools/prepare-device-tools.py
Tools/prepare-runtime.sh
Tools/prepare-sparkle.sh
xcodebuild -project 'IPA Manager.xcodeproj' -scheme 'IPA Manager' -configuration Debug -derivedDataPath .DerivedData build
Tools/build-app.sh
Tools/check-local.sh
```

Зависимости загружаются с официальных страниц релизов и проверяются по SHA-256. Они остаются локально. Xcode-проект уже включён в исходники.


Активный backend обновлён до **4.4.3**; [отчёт и ручная проверка](../docs/UPDATE-4.4.3.md). Исторический functional baseline ниже сохранён без изменений.

Текущая подтверждённая пользователем рабочая версия: **v0.1.0-functional**, runtime 4.4.0. [Подтверждённые live-сценарии и сохранённая сборка](../docs/FUNCTIONAL_BASELINE.md). Ниже сохранена история реализации и проверок; старые UNVERIFIED-записи для шести перечисленных сценариев заменены подтверждением пользователя в этом baseline. Остальные функции не получают статус PASS автоматически.

Нативный SwiftUI/Xcode проект, использующий **неизменённые ipatool binaries из IPA Downloader 4.4.3**. Прямых Apple API запросов и собственной установки IPA нет. Deployment target 27.0; фактическая среда сборки: macOS 27.2, Xcode 27.2, Apple Silicon. Совместимость с более старыми macOS или Intel не заявляется.

## Сборка и запуск

```sh
# Только для свежего checkout: переносимый runtime в папку проекта, без brew/sudo.
./Tools/prepare-runtime.sh
./Tools/build-app.sh
open 'build/IPA Manager.app'
```

Можно открыть `IPA Manager.xcodeproj` и собрать схему `IPA Manager` в Xcode. Runtime должен находиться в `Runtime/pwsh`; он включается в Resources приложения. Signing — локальный ad hoc, без notarization. Python нужен для генерации проекта/fixtures; не для работы приложения.

В текущем workspace runtime уже подготовлен. Это одно приложение с одним обычным способом запуска. Build scripts — инструменты разработки, не launchers отдельных функций.

## Зафиксированные зависимости

[IPA Downloader 4.4.3](https://github.com/kda2495/IPA_Downloader/releases/tag/4.4.3), commit `83246aeb8a790548eef7ece1bb8d2bc808a3c1bf`. Точные SHA-256 binaries и portable PowerShell 7.5.4 записаны в `UPSTREAM.lock.json`. Binaries и PS script взяты из официального ZIP релиза с проверенным SHA256; они не пересобирались и не патчились. Смена upstream не выполняется автоматически. Sparkle предлагает скачать и установить доступное обновление после подтверждения.

Оригинальный PS-скрипт и macOS launcher сохранены в `Vendor/` для сверки, не запускаются при старте. `Tools/extract-core.ps1` через PowerShell AST извлекает девять исходных функций в `Resources/DownloaderCore.psm1`; top-level и терминальное меню не выполняются. `HistoryBridge.ps1` подключает их к GUI. GUI-адаптации: нормализация имён сохраняет обычный Unicode, full refresh сохраняет старые удалённые записи, отдельный Fresh-флаг отличает кэш от нового ответа. Purchase/download/auth/kbsync остаются оригинальными CLI-командами. Native code выполняет UI, хранение и оркестрацию.

Device tools и их dylib включены в bundle; Homebrew и Terminal пользователю не нужны. Обычная сборка использует только `Contents/Resources/MainApp/<architecture>/`. Для разработчиков сохранён явный override `IPA_MANAGER_DEVICE_TOOLS_DIR` (каталог с тремя CLI), без неявного поиска в Homebrew. Отсутствующий/повреждённый компонент требует повторной загрузки приложения.

Installer определяет прежний flag-based или subcommand-based CLI по `--help`. Команды установки и USB protocol сохранены. Панель показывает приложение, устройство, реальные проценты installer или indeterminate progress, итог и отмену. Оформление выбирается в настройках и сохраняется между запусками.

`Tools/build-app.sh` проверяет весь Mach-O runtime, относительные dylib dependencies, права и подпись, запускает offline help с контролируемым PATH и `DYLD_PRINT_LIBRARIES`. Подробности и ограничения (чистая macOS, физическая установка, публичное распространение) — в [UI-06.md](../docs/UI-06.md). Сборка сейчас проверяется на Apple Silicon/macOS 27.2; Intel PowerShell runtime не включён.

## Использование

- Apple Account: открыть нативную форму Email / Apple ID и пароля, нажать «Войти»; при запросе появится отдельный ввод 2FA. Ответы автоматически передаются исходному CLI через PTY, включая prompts без newline. Технический transcript входа не сохраняется и не выводится. Пароль/код отправляются в PTY/stdin, не в argv. После входа выполняется оригинальный `kbsync --refresh`. Можно принять существующую сессию через «Статус», восстановить Keychain snapshot, переключить аккаунт, повторить вход, выйти из текущего, сохранённого или всех аккаунтов.
- Поиск: название с локальным/remote поиском; один или несколько IDs через запятую. Строки с IDs создаются без App Store lookup — это позволяет работать с удалёнными приложениями.
- Latest: кнопка в строке или batch action. Только `download -i APP_ID -o FILE`; при явном включении режима добавляется `--purchase`. Запросов list-versions/get-version-metadata для latest нет.
- Выбранная версия: отдельное окно list-versions, запрос metadata для выбранного ID, затем download с `--external-version-id`. ID не трактуется как номер версии.
- История: полная по умолчанию, incremental refresh отдельной кнопкой, offline cache, поиск/сортировка. Ошибки обновления явно маркируют старый кэш. Удалённые записи сохраняются.
- Лицензии: отдельное действие с подтверждением, batch и account-scoped ledger. Фильтр «не получены» отражает локальный ledger, а не все возможные лицензии Apple.
- Библиотека: импорт, metadata из реального Info.plist, поиск/сортировка, multi-select, экспорт копий, Finder, удаление в Корзину с подтверждением. Архив не распаковывается и не исполняется; Unix symlinks внутри корректного IPA допустимы. Сам Info.plist должен быть обычным файлом. ZIP64 пока не поддерживается.
- Установка: обнаружить USB/Wi-Fi устройства, выбрать устройство (или все обнаруженные) и IPA в библиотеке, явно подтвердить install/upgrade. Есть minOS precheck. Installer работает без Apple Account.
- Мои списки: создание, редактирование, удаление с подтверждением, импорт/экспорт `.txt`, добавление выбранных приложений. Legacy import копирует IPA и читает custom/history/ledger, не удаляя источник.
- Настройки: RU/EN, Downloader/Installer, папка IPA, Wi-Fi, очистка ledger, обновление pinned popular/warning lists, update check, tool status, авторские ссылки и tips.

## Данные и учётные записи

- `~/Library/Application Support/IPA Manager`: настройки, списки, JSON cache, оригинальные текстовые history cache.
- `~/Library/Caches/IPA Manager`: рабочая директория процессов.
- `~/Downloads/IPA Manager` по умолчанию: IPA; папку можно выбрать.
- macOS Keychain: snapshots исходных account/cookies/login для нескольких аккаунтов.
- Оригинальный CLI продолжает использовать `~/.ipatool` для активной сессии. Его account-файл зашифрован исходным CLI; cookies остаются в исходном формате. После snapshot применяются права 0700/0600. Не запускайте оригинальный Downloader одновременно с GUI: они используют одну активную сессию.

**Ограничение upstream:** binary сохраняет пароль в своём encrypted account и может выполнить silent relogin. Отдельного no-relogin флага нет. Приложение по умолчанию не разрешает такое поведение и требует явного opt-in перед download/purchase/version operations. Сам login не блокируется этой настройкой; форма честно сообщает о неизбежном хранении пароля оригинальным CLI. Вариант «вход с сохранённой сессией, но гарантированно без silent relogin» не реализован: для него требуется upstream-поддержка/изменение binary. Это расхождение с полным ТЗ, а не проверенная возможность.

Keychain restore материализует исходные файлы в `~/.ipatool`, как и оригинальный switch flow. Неудачный новый login восстанавливает прежние файлы. Автоматический вход при старте GUI не выполняется. Logout all удаляет сессии, принадлежащие GUI, но не legacy backup folders оригинала.

## Проверка

```sh
./Tools/check-local.sh
```

Проверены: сборка Debug/Release; запуск процесса `.app`; запуск portable PowerShell из app bundle; pinned binary hashes; Unicode и parsing; literal argv; PTY input/cancel; чтение metadata IPA; допустимый framework symlink и отклонение symlink Info.plist; исходные Get-Account-Apps/Get-Purchased-Apps/Save-Account-List с full default/incremental/error cache; bridge с mock CLI. Fixtures не содержат реальных аккаунтов.

**UNVERIFIED:** видимая навигация/все взаимодействия GUI — сервис Computer Use разорвал native pipe, несмотря на успешный запуск процесса; live login/2FA/restore/reauth/logout, Apple history, purchase, download/version metadata, device discovery/install/upgrade. Эти live действия не запускались без разрешения пользователя. Bundled device tools проверены offline через --help. Не проверены Intel, более старые macOS, Developer ID/signing/notarization.

Batch download/purchase/install продолжается после ошибки элемента и показывает общий список ошибок; отмена останавливает batch. Установка поддерживает одно выбранное или все найденные устройства. Дополнительные пределы: progress отображается по процентам CLI, при их отсутствии indeterminate. Отмена отправляет terminate активному Process; отдельная проверка завершения дочерних процессов PowerShell во время сетевой истории остаётся UNVERIFIED. Debug HTTP traces исходного CLI не выводятся через GUI, чтобы не раскрывать session headers. ZIP64 IPA не поддерживаются. Legacy auth folders импортируются отдельной кнопкой Apple Account в Keychain без изменения источника; существующую активную сессию можно принять через «Статус».

Вывод kbsync скрывается из GUI-лога, чтобы не раскрывать FairPlay blob.

Краткая матрица original → GUI → status находится в [PARITY.md](../docs/PARITY.md). Полная готовность по всем пунктам исходного ТЗ **не заявляется** до устранения перечисленных ограничений и live проверки.

## Исправление нативного login (после baseline a960b4e)

Форма проверена в реальном GUI без отправки credentials: поля Apple ID и SecureField, доступность кнопки после фиктивного ввода, закрытие без входа. Targeted fixture tests проверяют split prompts/ANSI/no-newline, автоматические PTY-ответы, повторный запрос 2FA и отсутствие transcript даже при echo от процесса. `status=204` в тексте ошибки обрабатывается отдельно от exit code; причина UNKNOWN, live воспроизведение не выполнялось. Debug/Release собраны. Реальные login/2FA/kbsync по-прежнему UNVERIFIED и требуют отдельного разрешения.

## Диагностика зависания login (после 6ae7940)

Причина реального зависания **UNKNOWN**: без нового разрешённого live-входа нельзя установить, был ли это prompt, запись ввода, сетевое ожидание или завершение CLI. В baseline отсутствовали сведения о стадиях, timeout и эскалация отмены. Это подтверждённые дефекты обработки зависания, но не доказательство причины сбоя Apple login.

Исправлено в существующем Process/PTY adapter: poll с ограниченным ожиданием, общий timeout auth login **120 секунд (включая ожидание ввода 2FA)**, SIGTERM с SIGKILL через секунду при необходимости. Сигнал группе отправляется только если child имеет собственную группу; иначе завершается сам child. Ответы email/password записываются на reader-потоке после соответствующего prompt, без зависимости от планирования SwiftUI; UI получает только события. `send` сообщает факт успешной/неуспешной записи, что не доказывает потребление ввода CLI. Для последующих auth info и kbsync также заданы пределы 15/120 секунд. Вывод auth info во время login не добавляется в общий GUI transcript.

В форме доступна раскрываемая диагностика последних 64 событий в оперативной памяти: process.started, read.received, email.prompt/email.sent, password.prompt/password.sent, code.prompt/code.sent, input.failed, process.eof, process.exit.N, process.timeout/cancelled, стадии auth info/kbsync. Никакие значения email/password/2FA, tokens/cookies или PTY transcript туда не записываются. Метка ожидания ipatool после записи пароля не утверждает, что запрос достиг Apple. `status=204` остаётся UNKNOWN и отдельно от exit code.

Offline fixtures проверяют ANSI/partial/no-newline/CR prompts, повторный 2FA, PTY с отключённым echo, EOF, status=204 одновременно с exit 7, timeout и отмену процесса, игнорирующего SIGTERM. Все regression checks проходят; Debug и Release собраны. GUI smoke: новая Debug-сборка, переход в Apple Account, открытие и закрытие формы, без нажатия «Войти». **Реальный login, 2FA и kbsync не объявляются PASS; новых Apple requests не выполнялось.**

## Обновление runtime до 4.4.0

Официальный ZIP: `7b905fbe05e9bec12ed7ee589333a53081ed41e36ac021c4497945263070f768` (SHA256 совпал). Активный runtime: `Resources/MainApp/macOS_arm64` / `macOS_amd64`, включая исходные dylibs и device tools; старые root ipatool resources удалены. Portable PowerShell остаётся 7.5.4: это host исходных PS-функций, а не версия Downloader. Модуль истории заново извлечён из PS 4.4.0; девять используемых функций не изменились. Все runtime payload hashes зафиксированы в lock.

Help ipatool 4.2.3 и 4.4.0 совпадает побайтно. Подтверждены неизменные prompt literals email/password/2FA и ключи metadata; PS 4.4.0 использует те же `apps`, `displayVersion`, `minimumOSVersion`, `externalVersionIdentifiers`. Поэтому форма и response parser сохранены; live response compatibility до реальной проверки не утверждается. Upstream PS добавил выбор по bundle ID, расширил multi-account и device workflows; этот upgrade не расширяет GUI сверх имеющихся функций. Никаких новых Apple API/CLI overlays нет.

Откат: Git baseline `9f60ee278d60a4b6f8b5a10b1e919e3292ec30b2`; предыдущая локальная сборка сохранена в `build/Rollback-9f60ee2/IPA Manager.app`. Откат не требует миграции пользовательских данных. При обновлении не мигрировались и не изменялись аккаунты, Keychain, ~/.ipatool, cache или library. Live login/download/purchase/install не выполнялись.

Проверка 4.4.0 завершена: Debug/Release, offline regression/help smoke, запуск финального .app, версия и пути инструментов в GUI, открытие формы без входа. Все macOS binaries/dylibs внутри итогового bundle совпадают с официальным ZIP; старых root CLI в нём нет. Реальная авторизация остаётся UNVERIFIED: приложение готово к одной разрешённой проверке входа.
