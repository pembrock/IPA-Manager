# Windows: сборка из исходников

IPA Manager 0.2.0 R1 (EXE 0.2.0.1) для Windows x64 использует WinUI 3, .NET 10, IPA Downloader 4.6.5 и ipatool-cpp 1.3.8.

В исходном дереве находятся приложение, тесты, сценарии подготовки зависимостей и упаковки. Готовые MSI и ZIP не опубликованы. Сценарий `tools/Get-Backend.ps1` загружает upstream-архив и сверяет зафиксированные контрольные суммы.

## Сборка

Выполняйте команды из каталога решения в PowerShell 7.4+ на Windows x64 с SDK .NET 10.0.301, Windows SDK 10.0.26100 и доступом к NuGet. В общем репозитории сначала выполните `./tools/Get-Backend.ps1`. При восстановлении локального тега из bundle шесть файлов уже есть в vendor/windows_amd64.

~~~powershell
dotnet restore IPA_Manager.sln --locked-mode
foreach ($config in 'Debug','Release') {
    dotnet build IPA_Manager.sln -c $config --no-restore
    dotnet run --project tests/IPA_Manager.Tests -c $config --no-build
}
dotnet publish src/IPA_Manager.Windows -c Release --no-restore -o artifacts/publish -p:DebugType=None
~~~

Для локальной упаковки в новом каталоге сборки выполните следующие команды.

~~~powershell
dotnet tool install wix --tool-path artifacts/tools --version 6.0.2
./artifacts/tools/wix.exe extension add WixToolset.UI.wixext/6.0.2
./tools/Build-Installer.ps1
[IO.Compression.ZipFile]::CreateFromDirectory("$PWD/artifacts/publish","$PWD/artifacts/IPA-Manager-0.2.0-R1-win-x64-portable.zip")
~~~

## Ограничения

- CLI использует системный прокси. Отдельная приёмка всех схем прокси и PAC не зафиксирована.
- Снимки DPAPI привязаны к пользователю Windows. Для iPhone могут потребоваться Apple Devices, драйвер Apple USB и доверие компьютеру. Установка зависит от совместимости, подписи и прав на приложение.
- Готовые пакеты не подписаны; совместимость на всех поддерживаемых конфигурациях Windows не гарантируется.
- Публично распространяются только исходники. Права на распространение ipatool-cpp и полнота соответствующих исходников и материалов для перелинковки USB-компонентов не подтверждены. См. [происхождение зависимостей](../vendor/Notices/WINDOWS-PROVENANCE.txt).
