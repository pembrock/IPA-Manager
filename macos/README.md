# IPA Manager for macOS

**IPA Manager 0.2.0 (4)** для macOS использует IPA Downloader 4.6.5 и ipatool-cpp 1.3.8. [Ручная приёмка PASS 7/7 · v0.2.0-build4-functional](../docs/FUNCTIONAL_BASELINE.md)

Для сборки на Apple Silicon с macOS 27 и Xcode 27 следуйте [пошаговой инструкции](../docs/DEVICE-TOOLS.md). Она включает подготовку Sparkle и PowerShell, сборку USB-инструментов, Debug, Release и офлайн-тесты. Команды выполняются из каталога `macos/`. Готовое приложение находится в `build/IPA Manager.app`. Подпись локальная ad hoc. Публичных бинарных выпусков нет.

Зависимости загружаются с официальных страниц релизов и проверяются по SHA-256. Они остаются локально. Xcode-проект уже включён в исходники.

[Отчёт о переходе на 4.6.5](../BACKEND-UPDATE-4.6.5.md)

## История реализации и проверок

Нативный SwiftUI/Xcode проект, использующий **неизменённые ipatool binaries из IPA Downloader 4.6.5**. Прямых Apple API запросов и собственной установки IPA нет. Deployment target 27.0; фактическая среда сборки: macOS 27.2, Xcode 27.2, Apple Silicon. Совместимость с более старыми macOS или Intel не заявляется.

## Сборка и запуск

```sh
# После подготовки зависимостей по инструкции выше
open 'build/IPA Manager.app'
```

Можно открыть `IPA Manager.xcodeproj` и собрать схему `IPA Manager` в Xcode. Runtime должен находиться в `Runtime/pwsh`; он включается в Resources приложения. Signing — локальный ad hoc, без notarization. Python нужен для генерации проекта/fixtures; не для работы приложения.

## Зафиксированные зависимости

[IPA Downloader 4.6.5](https://github.com/kda2495/IPA_Downloader/releases/tag/4.6.5), commit `3c31038ebb54ed761f00a934df1ea70fe852d0ba`. Точные SHA-256 binaries и portable PowerShell 7.5.4 записаны в `UPSTREAM.lock.json`. Binaries и PS script взяты из официального ZIP релиза с проверенным SHA256; они не пересобирались и не патчились. Смена upstream не выполняется автоматически. Sparkle предлагает скачать и установить доступное обновление после подтверждения.

Оригинальный PS-скрипт и macOS launcher сохранены в `Vendor/` для сверки, не запускаются при старте. `Tools/extract-core.ps1` через PowerShell AST извлекает девять исходных функций в `Resources/DownloaderCore.psm1`; top-level и терминальное меню не выполняются. `HistoryBridge.ps1` подключает их к GUI. GUI-адаптации: нормализация имён сохраняет обычный Unicode, full refresh сохраняет старые удалённые записи, отдельный Fresh-флаг отличает кэш от нового ответа. Purchase/download/auth/kbsync остаются оригинальными CLI-командами. Native code выполняет UI, хранение и оркестрацию.

USB-инструменты arm64 собраны из закреплённых исходников с исправлениями DEVICE-01.1. Release использует только встроенный комплект. В Debug доступен явный путь IPA_MANAGER_DEVICE_TOOLS_DIR. См. [рецепт и проверки](../docs/DEVICE-TOOLS.md).

Installer определяет прежний flag-based или subcommand-based CLI по `--help`. Команды установки и USB protocol сохранены. Панель показывает приложение, устройство, реальные проценты installer или indeterminate progress, итог и отмену. Оформление выбирается в настройках и сохраняется между запусками.

`Tools/build-app.sh` проверяет весь Mach-O runtime, относительные dylib dependencies, права и подпись, запускает offline help с контролируемым PATH и `DYLD_PRINT_LIBRARIES`. Подробности и ограничения (чистая macOS, физическая установка, публичное распространение) — в [UI-06.md](../docs/UI-06.md). Сборка сейчас проверяется на Apple Silicon/macOS 27.2; Intel PowerShell runtime не включён.

## Использование

- Apple Account: открыть нативную форму Email / Apple ID и пароля, нажать «Войти»; при запросе появится отдельный ввод 2FA. Ответы автоматически передаются исходному CLI через PTY, включая prompts без newline. Технический transcript входа не сохраняется и не выводится. Пароль/код отправляются в PTY/stdin, не в argv. Команда `kbsync` запускается вручную. Можно принять существующую сессию через «Статус», восстановить Keychain snapshot, переключить аккаунт, повторить вход, выйти из текущего, сохранённого или всех аккаунтов.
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
- macOS Keychain: снимки account/adi-state/cookies/login/storefront/name для нескольких аккаунтов.
- Оригинальный CLI продолжает использовать `~/.ipatool` для активной сессии. Его account-файл зашифрован исходным CLI; cookies остаются в исходном формате. После snapshot применяются права 0700/0600. Не запускайте оригинальный Downloader одновременно с GUI: они используют одну активную сессию.

**Ограничение upstream:** binary сохраняет пароль в своём encrypted account и может выполнить silent relogin. Отдельного no-relogin флага нет. Приложение по умолчанию не разрешает такое поведение и требует явного opt-in перед download/purchase/version operations. Сам login не блокируется этой настройкой; форма честно сообщает о неизбежном хранении пароля оригинальным CLI. Вариант «вход с сохранённой сессией, но гарантированно без silent relogin» не реализован: для него требуется upstream-поддержка/изменение binary. Это расхождение с полным ТЗ, а не проверенная возможность.

Keychain restore материализует исходные файлы в `~/.ipatool`, как и оригинальный switch flow. Неудачный новый login восстанавливает прежние файлы. Автоматический вход при старте GUI не выполняется. Logout all удаляет сессии, принадлежащие GUI, но не legacy backup folders оригинала.

## Проверка

```sh
./Tools/check-local.sh
```

Проверены: сборка Debug/Release; запуск процесса `.app`; запуск portable PowerShell из app bundle; pinned binary hashes; Unicode и parsing; literal argv; PTY input/cancel; чтение metadata IPA; допустимый framework symlink и отклонение symlink Info.plist; исходные Get-Account-Apps/Get-Purchased-Apps/Save-Account-List с full default/incremental/error cache; bridge с mock CLI. Fixtures не содержат реальных аккаунтов.

Результаты ручной приёмки перечислены в [таблице сценариев](../docs/FUNCTIONAL_BASELINE.md). Intel и более ранние macOS не поддерживаются. Developer ID и нотариализация не проверены.
