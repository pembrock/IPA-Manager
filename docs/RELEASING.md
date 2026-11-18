# Публикация обновления IPA Manager

1. Убедитесь, что создан `pembrock/IPA-Manager`, доступен Keychain account `ru.pembrock.IPAManager`, а публичный ключ в Config/Info.plist соответствует ему. Не экспортируйте ключ в проект. Не меняйте ключ очередным запуском генератора с другим account.
2. Выполните `Tools/prepare-sparkle.sh`, если Vendor/Sparkle отсутствует, и подготовьте runtime штатным способом. Проверьте production URL в Config/Updates.xcconfig.
3. Увеличьте CURRENT_PROJECT_VERSION в обеих конфигурациях Xcode относительно последнего опубликованного sparkle:version; при необходимости измените MARKETING_VERSION. Сборка UPDATE-01 использует 0.2.0 (3).
4. Соберите Debug и `Tools/build-app.sh`, выполните `Tools/check-local.sh`, аудит bundle и полноценное A → B испытание с отдельной установкой. Не используйте реальные Apple-аккаунты в тесте.
5. Подготовьте assets (пример для будущего build 4, предыдущий опубликованный build 3):

   ```sh
   python3 Tools/prepare-update.py 'build/IPA Manager.app' build/update-assets-4 --repository pembrock/IPA-Manager --tag v0.2.1 --previous-build 3
   ```

   Каталог output должен быть новым. Просмотрите appcast.xml: HTTPS, tag/build, Ed25519 signature, minimum macOS и архитектура. Скрипт использует официальные sign_update и generate_appcast, ключ остаётся в Keychain. Для этого ad hoc проекта используются только полные ZIP; не включайте дельты без отдельной проверки.
6. При необходимости соберите DMG: `Tools/Build-DMG.sh`. Для отдельного проверочного каталога: `IPA_DMG_OUTPUT_DIR="$PWD/dist/UPDATE-01" Tools/Build-DMG.sh`. Существующий образ не перезаписывается.
7. Только после явного разрешения на публикацию создайте НОВЫЙ GitHub Release с выбранным новым тегом и прикрепите ZIP, appcast.xml и при необходимости DMG. Существующие теги и assets не изменяйте. Убедитесь, что GitHub latest указывает на этот стабильный релиз.
8. Проверьте production feed и загрузку ZIP по HTTPS. На отдельной установленной предыдущей версии выполните проверку, установку и перезапуск, проверьте настройки. Локальный тест не заменяет эту production-проверку после появления репозитория.

Первые пользователи версии 0.2.0 (2) должны один раз установить сборку со Sparkle вручную. Дальнейшие релизы будут доступны через Настройки → О приложении → Проверить обновления.
