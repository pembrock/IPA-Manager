# macOS: компоненты и сборка

Ветка macOS IPA Manager 0.2.0 (4) рассчитана на Apple Silicon (arm64). Используются IPA Downloader 4.6.5, ipatool-cpp 1.3.8 и Sparkle 2.

Приложение предоставляет работу с Apple Account, историей покупок, скачиванием текущих и исторических версий IPA, локальной библиотекой и установкой IPA на iPhone через USB.

Версии backend закреплены в [UPSTREAM.lock.json](../macos/UPSTREAM.lock.json). Рецепты сборки и проверок USB-инструментов находятся в [DEVICE-TOOLS.md](DEVICE-TOOLS.md), описание macOS-проекта — в [macos/README.md](../macos/README.md).

В GitHub публикуются исходники. Двоичные релизы пока не опубликованы из-за неурегулированных вопросов по условиям распространения сторонних компонентов. См. [уведомления о зависимостях](../macos/Resources/ThirdPartyNotices/README.md).
