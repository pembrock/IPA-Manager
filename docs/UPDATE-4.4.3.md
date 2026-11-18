# Обновление backend до 4.4.3

Официальный релиз: https://github.com/kda2495/IPA_Downloader/releases/tag/4.4.3
Commit: `83246aeb8a790548eef7ece1bb8d2bc808a3c1bf`.
Точные SHA-256 архива и поставляемых компонентов — в UPSTREAM.lock.json.

Обновлены оба оригинальных ipatool-cpp (upstream 1.3.2), Vendor PowerShell script, macOS launcher, README, bundled AppsList и заново извлечённые функции истории. Все macOS payload-файлы скопированы из нового ZIP после сравнения: device tools и обе dylibs для arm64/amd64 побайтно неизменны. Warning также неизменён. Portable PowerShell 7.5.4 оставлен: это отдельный host runtime; новый macOS launcher использует pwsh и не требует иной версии.

Swift: версия/commit в диагностике и dashboard, источник обновления списков закреплён на новом commit. Набор файлов сессии дополнен `adi-state`, как в оригинале, для snapshot/import/restore/изоляции входа. Существующая очистка активных account/cookies/login перед явным входом с восстановлением предыдущих файлов при неудаче сохранена. Официальный новый CLI не патчился: исправление HTTP 401 и его очистка cookies перед авторизацией сохранены. UI-01/UI-02 и механизмы CLI не перерабатывались.

PowerShell: Convert-PurchaseDate переименована upstream в Convert-DateText; extraction обновлён, включая ISO 8601. Существующая GUI-адаптация сохранения Unicode/RTL в HistoryBridge сохранена.

Проверено:
- Debug и Release — BUILD SUCCEEDED (вне sandbox для SwiftUI macro plugin).
- Все существующие local/history/login/PTY/smoke проверки PASS; добавлена одна проверка ISO purchase date и проверка payload-хешей в существующие тесты.
- Help старого и нового arm64 ipatool совпадает побайтно; существующие CLI flags и auth prompt literals присутствуют.
- Итоговый bundle: все 12 macOS binaries/dylibs побайтно совпадают с официальным ZIP; bundled arm64 CLI/device tools запускают --help без ошибок dyld; PowerShell 7.5.4 загружает новый модуль и преобразует ISO дату.
- Финальное приложение запущено из build; все десять разделов открываются, история показывается из сохранённого кэша без запроса; диагностика отображает 4.4.3 и путь нового runtime.
- Intel binaries включены и сверены по SHA-256; запуск на Intel не проверен.
- diff --check сообщает исходные CRLF/trailing whitespace в неизменённом upstream payload; оригинальные байты сохранены.

Вручную пользователю: вход/2FA, повторный вход (в том числе сценарий прежнего HTTP 401), восстановление/переключение старой и новой сессии, свежая/полная история, скачивание latest/выбранной версии, установка на iPhone. Реальные операции Apple Account, покупки, скачивания и установка автоматически не выполнялись. Содержимое Keychain, cookies, история и пользовательские IPA не изменялись этой работой.

Откат: `build/Rollback-before-4.4.3/IPA Manager.app` — копия рабочей сборки перед обновлением. Исходный HEAD: `6a23d36a0e7f3ccacac2e37c9eb3c8fc811b8013`, ветка feature/ui-polish, рабочее дерево до обновления чистое. Тег v0.1.0-functional остаётся `18a061e73a9d002333f5490e4ad98579892b8236`; FUNCTIONAL_BASELINE.md не изменён. Новый runtime требует ручного подтверждения live-сценариев.
