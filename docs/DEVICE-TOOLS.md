# USB-инструменты для IPA Manager 0.2.0 (4)

Исходная база приложения — 417a251. Неизменённый ipatool-cpp 1.3.8 берётся из IPA Downloader 4.6.5 по UPSTREAM.lock.json. Инструменты iPhone собираются независимо из восьми архивов, перечисленных в [sources.json](../macos/Tools/device-tools/sources.json). На машине сборки нужны Apple Silicon, Xcode с SDK macOS 27, Python 3.9+, GNU Autoconf, Automake, GNU Libtool (glibtoolize), pkg-config и CMake. Проверенные версии перечислены в [toolchain-reference.txt](../macos/Tools/device-tools/toolchain-reference.txt). Используйте путь без пробелов для Autotools и среду с доступом к sysctl kern.argmax.

## Сборка из чистого клона

Команды выполняются в macos. Выходной каталог USB-сборки должен быть новым. При наличии локальных архивов добавьте к build.py параметр --cache с путём к каталогу archives. Для локального архива IPA Downloader передайте путь к ZIP первым аргументом prepare-device-tools.py.

```sh
Tools/prepare-sparkle.sh
Tools/prepare-runtime.sh
python3 Tools/device-tools/build.py build/arm64 --arch arm64
python3 Tools/device-tools/recovery/check-patches.py build/arm64/archives
python3 Tools/prepare-device-tools.py --arm-build build/arm64
xcodebuild -project 'IPA Manager.xcodeproj' -scheme 'IPA Manager' -configuration Debug -derivedDataPath .DerivedData build
python3 Tools/check-bundle.py '.DerivedData/Build/Products/Debug/IPA Manager.app'
Tools/check-local.sh
Tools/build-app.sh
Tools/device-tools/check-arm64.sh build/arm64 'build/IPA Manager.app/Contents/Resources/MainApp/macOS_arm64'
```

Без --arm-build подготовка сама вызывает build.py во временном каталоге. Вариант выше сохраняет заголовки для теста и архивы для упаковки. Для автономного комплекта исходников USB используйте Tools/device-tools/package-source.sh build/arm64 device-sources.tar.gz. Хеши отдельных Mach-O после повторной компиляции могут меняться. Для каждой сборки stage.py формирует новый DEVICE-02-runtime.json. Эталонный снимок этой сборки хранится в docs/RECOVERY-03-runtime.json. Проверка сверяет конкретный комплект с его собственным манифестом и закреплёнными хешами исходников и CLI.

## История и ограничения

Скрипт recovery/check-patches.py воспроизводит оба патча DEVICE-01.1 в одноразовой копии и сверяет SHA-256.

Только для USBMUXD на порту 62078 патчи разрешают пустой issuer в текущем потоке на время операции и требуют совпадения публичного ключа с DeviceCertificate существующей пары. Синтетическая проверка использует временный сокет и тестовые сертификаты. Не запускайте lockdown-probe напрямую для офлайн-теста. Для Release выключен внешний путь к CLI. В Debug разработчик может явно задать IPA_MANAGER_DEVICE_TOOLS_DIR.

Лицензии из исходных деревьев добавляются при подготовке приложения. Mbed TLS используется по варианту GPL-2.0-or-later. Исходные данные для сборки и замены библиотек описаны в Tools/device-tools/README.md. Локальная ad hoc сборка не публикуется.
