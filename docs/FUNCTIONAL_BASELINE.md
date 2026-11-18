# v0.1.0-functional

Первый функциональный baseline, подтверждённый пользователем 10 ноября 2026 года. Runtime: оригинальный IPA Downloader **4.4.0**.

| Live-сценарий | Статус | Основание |
|---|---|---|
| Apple Account login | PASS | Подтверждение пользователя |
| Relogin | PASS | Подтверждение пользователя |
| История приложений | PASS | Подтверждение пользователя |
| Скачивание IPA | PASS | Подтверждение пользователя |
| Обнаружение iPhone | PASS | Подтверждение пользователя |
| Установка IPA на iPhone | PASS | Подтверждение пользователя |

Это подтверждение именно перечисленных сценариев, не всех вариантов каждого flow. Отдельные purchase, selected-version download, 2FA, multi-account, Wi-Fi, batch, logout и другие не перечисленные возможности не отмечаются как PASS. Исторические ограничения сохранены в README и PARITY.

Production-код: commit `095ddd2a00227714f612c8104bf31c738c36c268`. Фиксирующий тег указывает на последующий документационный commit с теми же production-исходниками. При фиксации исходное рабочее дерево было чистым; инкрементальная Release-сборка завершилась без SwiftCompile/SwiftEmitModule. Проверено побайтовое соответствие текущей `build/IPA Manager.app` результату Release и хэшей macOS runtime исходному lock-файлу. Повторные live-операции и полная регрессия не запускались.

Сохранённая рабочая копия вне обычного build-каталога:

`Releases/v0.1.0-functional/IPA Manager.app`

Копия побайтно сверена с рабочей .app, включая targets symlinks. Рядом находятся `app-files.sha256.json` и `baseline.json` с provenance сборки и Git commit/tag. Каталог Releases исключён из Git: это локальный архив приложения, следующие обычные сборки его не перезаписывают. Исходники, lock и документация фиксируются Git-тегом `v0.1.0-functional`.

Сообщение аннотированного тега:

> IPA Manager macOS — first live-verified functional baseline
