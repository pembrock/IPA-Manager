# IPA Manager

**IPA Manager 0.2.0 (4)** для macOS использует IPA Downloader 4.6.5 и ipatool-cpp 1.3.8. [Ручная приёмка PASS 7/7 · v0.2.0-build4-functional](docs/FUNCTIONAL_BASELINE.md)

IPA Manager — приложение для macOS для работы с библиотекой IPA, историей приложений Apple Account и установкой IPA на iPhone.

- macOS — сборка для Apple Silicon, macOS 27.0 или новее.
- Windows — в разработке.
- Apple Account нужен для функций, использующих историю и загрузки аккаунта. Для импорта локальных IPA доступен режим Installer.
- Для установки IPA подключите разблокированный iPhone по USB, подтвердите доверие Mac и выберите совместимый IPA в библиотеке.

Публичного установщика пока нет. Для локальной сборки нужны Xcode с macOS SDK 27 или новее, Python 3 и доступ к официальным архивам зависимостей. Команды сборки приведены в [инструкции macOS](macos/README.md).

Приложение использует [IPA Downloader 4.6.5](https://github.com/kda2495/IPA_Downloader/releases/tag/4.6.5). Разработчик — [pembrock](https://github.com/pembrock). Сведения о лицензиях и происхождении компонентов собраны в [уведомлениях](macos/Resources/ThirdPartyNotices/README.md).

[Воспроизводимая сборка USB-инструментов и офлайн-тесты](docs/DEVICE-TOOLS.md)

Публикуются только исходники. Право на распространение бинарника ipatool-cpp 1.3.8 в составе приложения пока не подтверждено. См. [открытые вопросы](macos/Resources/ThirdPartyNotices/README.md#ipatool-cpp-138).
