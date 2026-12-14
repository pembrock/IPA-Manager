# Принятая версия IPA Manager для macOS

**0.2.0 (4) · Apple Silicon · ручная приёмка PASS 7/7**

Пользователь подтвердил все семь сценариев. Результат зафиксирован 14 декабря 2026 года.

| Сценарий | Результат |
|---|---|
| Запуск SwiftUI и открытие настроек | PASS |
| Вход в Apple Account и восстановление сессии | PASS |
| Загрузка истории покупок | PASS |
| Скачивание последней версии IPA | PASS |
| Выбор и скачивание старых версий IPA | PASS |
| Обнаружение iPhone по USB | PASS |
| Установка IPA на iPhone | PASS |

Локальный тег `v0.2.0-build4-functional` указывает на `aebf7ba01010e1879c294bf974a3c6cd9c584d06` в ветке `codex/backend-4.6.5`. Версии компонентов закреплены в [UPSTREAM.lock.json](../macos/UPSTREAM.lock.json) — IPA Downloader 4.6.5 и ipatool-cpp 1.3.8. См. также [рецепт сборки USB](DEVICE-TOOLS.md), [манифест принятой сборки](RECOVERY-03-runtime.json). Ручная приёмка проведена после RECOVERY-03.
