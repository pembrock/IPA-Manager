# IPA Manager для Windows

**0.2.0 R1 · EXE 0.2.0.1 · Windows 11 24H2+ x64**

[Инструкция по сборке и ограничения](docs/WINDOWS_FUNCTIONAL_BASELINE.md)

## Подготовка зависимостей

Из каталога `windows/` в PowerShell 7.4+ выполните `./tools/Get-Backend.ps1`. Для уже загруженного архива можно указать `-Archive C:\Downloads\IPA_Downloader_4.6.5.zip`.

Скрипт получает [официальный ZIP 4.6.5](https://github.com/kda2495/IPA_Downloader/releases/tag/4.6.5), проверяет SHA-256 архива и [каждого из шести файлов](docs/backend-hashes.json) до записи в vendor/windows_amd64. Для ipatool-cpp-1.3.8-windows-amd64.exe используется стабильное имя ipatool-cpp-windows-amd64.exe. Содержимое не меняется. Скрипт не запускает код из архива. Проверить импорты PE можно командой `./tools/Audit-PE.ps1`.

Версии NuGet закреплены в packages.lock.json. Инструкции для .NET, WinUI и WiX приведены в [порядке сборки](docs/WINDOWS_FUNCTIONAL_BASELINE.md#сборка). Запускайте IPA Manager.exe из полной папки публикации. Apple Devices и драйверы Apple не включены.

## Данные и тестирование

Данные размещаются в `%LOCALAPPDATA%\IPA Manager`. Для проверки запуска закройте приложение и выполните `./tools/Test-Startup.ps1 -Exe 'artifacts/publish/IPA Manager.exe'`. Параметр `-ExistingProfile "$env:LOCALAPPDATA/IPA Manager"` позволяет проверить восстановление на временной копии под тем же пользователем DPAPI. Не добавляйте в Git профиль, снимки, IPA, архивы или результаты сборки.

## Права на распространение

[Уведомления](vendor/Notices/) и [происхождение Windows-файлов](vendor/Notices/WINDOWS-PROVENANCE.txt) входят в дерево исходников. Точные версии компонентов проверяются по зафиксированным хешам backend 4.6.5.

- MIT для скрипта IPA Downloader не подтверждает право распространять отдельный ipatool-cpp 1.3.8. Требуются проверка лицензии конкретной сборки, соответствующей ревизии и встроенных компонентов.
- Утилиты USB используют GPL-2.0-or-later, библиотеки libimobiledevice и libplist — LGPL-2.1-or-later. Перед распространением бинарников нужны точные исходники соответствующих сборок, проверка условий линковки, требуемые материалы для перелинковки и уведомления. Рецепт USB для macOS не воспроизводит Windows DLL.
- Комплект содержит уведомления .NET и Windows App SDK. Локальная сборка получает готовые сторонние Windows-инструменты. Воспроизводимая пересборка этих шести файлов из исходников не подтверждена. Публикация бинарных пакетов остаётся ограниченной.
