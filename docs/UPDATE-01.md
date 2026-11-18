# UPDATE-01 — Sparkle 2 / GitHub Releases

Дата проверки: 18 ноября 2026. Ветка: feature/ui-polish.

## Реализация

Официальный Sparkle **2.10.1**, стабильный релиз на дату проверки, подключён поддерживаемым способом manual framework integration: link + Embed & Sign в Xcode. `Tools/prepare-sparkle.sh` получает официальный архив по HTTPS, сверяет зафиксированный SHA-256 и проверяет подпись framework. Каталог Vendor/Sparkle не хранится в Git; перед первой сборкой выполните скрипт. Его bin содержит оригинальные generate_keys, sign_update, generate_appcast. Лицензия включена в приложение.

`UpdateService` использует SPUStandardUpdaterController и стандартный интерфейс Sparkle. Sparkle отвечает за обнаружение, скачивание, Ed25519-проверку до распаковки, замену приложения и перезапуск. Собственного установщика нет. В Настройки → О приложении остаётся кнопка ручной проверки на русском и английском. Автопроверки включены по умолчанию; ранее отключённые проверки снова включаются через API Sparkle. Проверки выполняются по расписанию Sparkle. Скачивание и установка требуют подтверждения. Ошибки фоновых проверок Sparkle обрабатывает без диалога, а ошибки ручной проверки показывает в стандартном окне. Стандартные диалоги локализуются самим Sparkle по языку macOS.

При активном `AppModel.busy` ручная кнопка недоступна; delegate запрещает новые проверки/предложения обновления. Если операция началась после обнаружения обновления, delegate откладывает перезапуск до её завершения, затем сохраняет состояние. Работающие операции автоматически не отменяются. Проверка с read-only тома запрещена с предложением скопировать приложение в Applications; собственная защита Sparkle также остаётся включённой.

Итоговая версия: **0.2.0 (3)**. Существующая 0.2.0 (2) не содержит Sparkle и сама получить это первое обновление не сможет: сборку (3) необходимо один раз установить обычным способом. Последующие обновления устанавливаются из приложения.

## Подписи и macOS

Приложение остаётся ad hoc, Hardened Runtime выключен, sandbox выключен. Library Validation, препятствующая загрузке framework с другой Team ID, здесь не включена. Никаких Gatekeeper/xattr обходов не добавлено. Framework копируется Xcode с CodeSignOnCopy; вложенные официальные Updater.app, Autoupdate, Installer.xpc и Downloader.xpc сохраняются. Финальная проверка `codesign --verify --deep --strict` и аудит всех Mach-O зависимостей проходят. Нельзя впоследствии включить Hardened Runtime/Library Validation без повторной проверки политики подписей.

Ключ Ed25519 создан **официальным generate_keys** в пользовательском macOS Keychain, account `ru.pembrock.IPAManager`. Приватный ключ не экспортировался, не включён в приложение, Git, отчёт или логи. `SUPublicEDKey` содержит только публичный ключ. `SUVerifyUpdateBeforeExtraction=true` требует проверки архива до распаковки. Без Developer ID безопасная ротация потерянного Ed25519-ключа через старую установку не гарантируется; резервную копию Keychain следует хранить безопасно. Не генерируйте другой ключ для очередного релиза.

Feed и URL архива должны быть HTTPS; ATS не отключён. Тестовый сертификат localhost временно доверялся только для локального теста, без отключения TLS-проверки.

Ad hoc подпись и Ed25519 не заменяют Developer ID/notarization: Gatekeeper при первой установке скачанного из интернета приложения может потребовать действия пользователя. Успешный локальный тест не доказывает поведение quarantined-загрузки на другом Mac. Запуск и обновление непосредственно в /Applications отдельно не проверялись; локальный тест использовал отдельный доступный на запись каталог Installed с тем же механизмом Sparkle. Для /Applications нужны обычные права установки, а Sparkle может запросить авторизацию. Рабочая установка не изменялась.

## Источник обновлений

Согласованный, пока не созданный репозиторий: **pembrock/IPA-Manager**.

Настройка: `Config/Updates.xcconfig` (локальное переопределение — игнорируемый `Config/Updates.local.xcconfig`). URL содержит `$()` исключительно для экранирования `//` в синтаксисе xcconfig.

Ожидаемый URL appcast:

`https://github.com/pembrock/IPA-Manager/releases/latest/download/appcast.xml`

После создания репозитория помещайте `appcast.xml` в assets каждого нового стабильного GitHub Release. ZIP должен иметь неизменяемый version-specific URL `https://github.com/pembrock/IPA-Manager/releases/download/TAG/IPA-Manager-BUILD.zip`. Не удаляйте ZIP старых опубликованных версий. Latest должен указывать на правильный стабильный релиз, не prerelease/draft. Пока репозиторий отсутствует, production URL закономерно возвращает ошибку. Git remote не добавлялся; релизы/теги не создавались и не менялись.

`Tools/prepare-update.py` создаёт новый каталог с ZIP и appcast, проверяет увеличение числового build относительно обязательного `--previous-build`, подпись bundle, соответствие публичного ключа Keychain, вызывает sign_update и generate_appcast. Ничего не загружает на GitHub. Входной previous-build надо брать из актуального опубликованного appcast; скрипт не проверяет удалённый GitHub и не заменяет проверку release manager. Дельты отключены; используем полные подписанные архивы.

## Проверки

- Debug и Release: успешная сборка вне sandbox (sandbox мешает запуску SwiftUI macro plugin).
- `Tools/check-local.sh`: существующие тесты моделей, истории, login prompts/PTY, отмены, установки, настроек, состояний интерфейса и upstream smoke пройдены. Реальный Apple login/download/install не выполнялся.
- `Tools/check-bundle.py`: runtime closure, архитектуры, относительные rpath, встроенные CLI и PowerShell в ограниченном PATH, Unicode/JSON/RSA/globalization, подписи — PASS.
- Реальное обновление **A (20001) → B (20002): PASS**. A и B — Debug, отдельный bundle ID `ru.pembrock.IPAManager.UpdateTest`, отдельные данные `/tmp/ipa-manager-update-test-data`. A установлена в `UpdateTest/Installed/IPA Manager.app`, B упакована официальным ditto и подписана generate_appcast. HTTPS на 127.0.0.1:18443 с валидируемым временным сертификатом localhost. Через GUI выполнены обнаружение, Install Update, скачивание, Ready to Install, Install and Relaunch. GUI перезапущенного приложения показал 20002; Info.plist установленной копии тоже 20002; codesign verify прошёл.
- JSON состояния до/после совпал семантически (порядок ключей JSONEncoder может меняться); Installer=true, firstRun=false сохранены. Реальные Apple-сессии и IPA не использовались; их сохранность основана на неизменных внешних путях и отсутствии операций над ними, а не на испытании с реальными аккаунтами.
- Повреждённая Ed25519-подпись: архив скачан, Sparkle показал `improperly signed`, установка отклонена, A осталась 20001.
- Отмена предложения: окно закрыто, A продолжила работу.
- Нет обновлений: после установки B Sparkle показал `You're up to date`.
- Недоступный appcast (HTTP 404 через HTTPS): стандартная ошибка, приложение продолжило работать.
- Недоступное соединение: локальный сервер остановлен, стандартная ошибка, приложение продолжило работать. Полное отключение интернета/DNS на машине не выполнялось.
- Активная загрузка: существующая синтетическая загрузка без Apple-сетевых действий; кнопка обновления disabled, пояснение RU/EN, прогресс продолжался. Ветка отсрочки перезапуска при старте новой операции уже после скачивания отдельно не испытана.

Дополнительные итоговые проверки:

- DMG: PASS — hdiutil verify, полное совпадение .app (байты, права, symlinks), runtime и подписи. GUI Finder подтвердил фон и расположение значков. Исправлено создание окна Finder; finalize-dmg-layout.py закрепляет два существующих фиксированных Iloc-record в .DS_Store после закрытия окна. verify-dmg.py проверяет их координаты в финальном образе.
- Подготовка production ZIP/appcast: PASS — sign_update и generate_appcast, публичный ключ соответствует приложению. Повторяющийся build отклоняется до упаковки. Проверочные assets с тегом update-01-validation не предназначены для публикации: подготовьте их заново с реальным тегом.
- Read-only DMG: PASS — тестовая B запущена из отдельного образа; проверка отказала с предложением скопировать приложение в Applications.
- Синтетическая загрузка завершилась самостоятельно; кнопка обновления снова стала доступна. Операция не отменялась.
- Тестовый HTTPS-сервер остановлен, временный сертификат localhost и доверие к нему удалены из Keychain.

Артефакты: `build/IPA Manager.app`, `dist/UPDATE-01/IPA-Manager-0.2.0-macOS.dmg`, `build/UpdateAssets/appcast.xml`. Существующий `dist/IPA-Manager-0.2.0-macOS.dmg` не изменялся. Тестовая установленная B осталась в игнорируемом `UpdateTest/Installed/IPA Manager.app`, данные — `/tmp/ipa-manager-update-test-data`.

Критерий фактической замены и перезапуска выполнен локально. Production-проверка GitHub ожидает создания репозитория; публикации в рамках UPDATE-01 нет.

## Данные

Рабочие пути не менялись: `~/Library/Application Support/IPA Manager/state.json`, `~/Library/Caches/IPA Manager`, `~/.ipatool`, выбранная пользователем папка IPA (по умолчанию Downloads/IPA Manager). Sparkle заменяет .app, не эти каталоги. Изоляция тестовых путей активна только в DEBUG и только для отдельного тестового bundle ID; Release не принимает такой override.

## Официальные источники

- https://sparkle-project.org/documentation/ — framework embedding, подписи, ad hoc/Library Validation.
- https://sparkle-project.org/documentation/programmatic-setup/ — SwiftUI и SPUStandardUpdaterController.
- https://sparkle-project.org/documentation/publishing/ — appcast и публикация.
- https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1 — официальный релиз и инструменты.

Краткая инструкция будущих публикаций: `RELEASING.md`.
