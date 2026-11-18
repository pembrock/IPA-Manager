# IPA Manager

IPA Manager — приложение для macOS для работы с библиотекой IPA, историей приложений Apple Account и установкой IPA на iPhone.

- macOS — сборка для Apple Silicon, macOS 27.0 или новее.
- Windows — в разработке.
- Apple Account нужен для функций, использующих историю и загрузки аккаунта. Для импорта локальных IPA доступен режим Installer.
- Для установки IPA подключите разблокированный iPhone по USB, подтвердите доверие Mac и выберите совместимый IPA в библиотеке.

Публичного установщика пока нет. Для локальной сборки нужны Xcode с macOS SDK 27 или новее, Python 3 и доступ к официальным архивам зависимостей. Команды сборки приведены в [инструкции macOS](macos/README.md).

Приложение использует [IPA Downloader 4.4.3](https://github.com/kda2495/IPA_Downloader/releases/tag/4.4.3). Разработчик — [pembrock](https://github.com/pembrock). Сведения о лицензиях и происхождении компонентов собраны в [уведомлениях](macos/Resources/ThirdPartyNotices/README.md).
