# IPA Manager

IPA Manager для macOS и Windows работает с историей покупок Apple Account и локальной библиотекой IPA. Можно выбрать версию приложения, скачать IPA и установить совместимый файл на iPhone.

| Платформа | Принятая версия | Сборка |
|---|---|---|
| macOS 27.0+ · Apple Silicon | [0.2.0 (4) · PASS 7/7](docs/FUNCTIONAL_BASELINE.md) | [macOS](macos/README.md) |
| Windows 11 24H2+ · x64 | [0.2.0 R1 · PASS 8/8](windows/docs/WINDOWS_FUNCTIONAL_BASELINE.md) | [Windows](windows/README.md) |

Обе версии используют [IPA Downloader 4.6.5](https://github.com/kda2495/IPA_Downloader/releases/tag/4.6.5) и ipatool-cpp 1.3.8. Для истории и загрузок нужен Apple Account. Локальные IPA можно импортировать в режиме Installer. Для установки подключите разблокированный iPhone по USB и подтвердите доверие компьютеру.

## Локальная сборка

- Для macOS нужны Xcode с macOS SDK 27 или новее и Python 3. См. [сборку USB-инструментов и офлайн-тесты](docs/DEVICE-TOOLS.md).
- Для Windows нужны .NET SDK 10.0.301, Windows SDK и PowerShell 7.4+. В каталоге `windows/` выполните `./tools/Get-Backend.ps1`, затем следуйте [инструкции](windows/docs/WINDOWS_FUNCTIONAL_BASELINE.md#сборка).

Публикуются только исходники. Разрешение на распространение ipatool-cpp в составе приложения пока не подтверждено. Условия и открытые вопросы описаны отдельно для [macOS](macos/Resources/ThirdPartyNotices/README.md#ipatool-cpp-138) и [Windows](windows/README.md#права-на-распространение).

Разработчик — [pembrock](https://github.com/pembrock).
