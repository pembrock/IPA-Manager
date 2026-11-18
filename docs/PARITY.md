# Original → GUI → status

Актуальное live-подтверждение пользователя: [v0.1.0-functional](FUNCTIONAL_BASELINE.md). PASS подтверждены только для шести сценариев в этом документе. Матрица ниже сохраняет подробный исторический статус реализации и прежние ограничения; UNVERIFIED для подтверждённых сценариев заменён новым baseline, без распространения PASS на остальные операции строки.

WIRED = реализовано и подключено; LIVE UNVERIFIED = требуется пользовательское действие с аккаунтом/устройством. Локальная сборка не означает подтверждённую работоспособность Apple endpoints.

| Original 4.4.0 | GUI | Status |
|---|---|---|
| Connect-AppleAccount / auth login | Apple Account, PTY email/password/2FA | WIRED; LIVE UNVERIFIED |
| auth info, restore, add/switch, logout selected/all | Apple Account + Keychain snapshots | WIRED; LIVE UNVERIFIED; shared ~/.ipatool |
| kbsync --refresh | Автоматически после login и отдельная кнопка | WIRED; LIVE UNVERIFIED |
| Cookies/account persistence | Original CLI files + Keychain | WIRED; LIVE UNVERIFIED |
| Optional automatic relogin | Explicit opt-in before operations | PARTIAL: binary has no no-relogin mode |
| Search-Apps, multiple IDs, local/remote | Поиск приложений | WIRED; local parser tested; remote UNVERIFIED |
| Get-Account-Apps, Get-Purchased-Apps, Save-Account-List | Мои приложения | Original extracted PS functions; fixture tests passed; LIVE UNVERIFIED |
| list-purchases --all | Полная история по умолчанию | Mock verified; LIVE UNVERIFIED |
| Incremental/cache/error fallback | Мои приложения, freshness label | Mock verified; Unicode retained |
| Purchase / Save-Purchased-App | Free license + account ledger | CLI WIRED; native ledger; LIVE UNVERIFIED |
| Popular/not-script-purchased | Популярные + ledger filter | WIRED; pinned initial data |
| Custom list/edit/import/export | Мои списки | WIRED; GUI interaction UNVERIFIED |
| IPA-Download | Latest row button / batch | Direct original download; no metadata requests; LIVE UNVERIFIED |
| IPA-Download-With-Version | Choose version / metadata / download | WIRED; LIVE UNVERIFIED |
| Progress/cancel | Загрузки | PTY/cancel fixture passed; live progress UNVERIFIED |
| Move-IPA-Files / Get-IPA-Metadata | User folder / native metadata | Fixture verified; safe symlink handling; ZIP64 unsupported |
| Apps folder / cleanup | IPA library/import/export/Trash | WIRED; metadata fixtures passed; GUI flows UNVERIFIED |
| idevice_id / ideviceinfo | Устройства, USB/Wi-Fi | WIRED; bundled 4.4.0 help smoke passed; discovery UNVERIFIED |
| ideviceinstaller install/upgrade | IPA library, minOS, batch apps | WIRED; actual installed CLI argv + live install UNVERIFIED |
| Installer mode | First run/settings | WIRED; no account prerequisite |
| Setup/language/mode/airinstall | First run/settings RU/EN | WIRED; visual verification blocked by Computer Use |
| Settings/purchase ledger reset | Settings/account scoped clear | WIRED; confirmation before mutation |
| Remote lists/warnings/update check | Home/settings | WIRED; pinned list revision; no binary replacement |
| Legacy lists/history/ledger/IPA | Legacy import | WIRED; source preserved; legacy auth folders copied to Keychain |
| System info/credits/tips | Home/settings | WIRED |
| Hidden debug HTTP mode | No GUI equivalent | OMITTED explicitly: can expose session secrets |
| Multi-device batch installer | One or all discovered devices, batch IPA | WIRED; LIVE UNVERIFIED |
| Every batch item after failure | Continues and aggregates failures; cancel stops batch | WIRED; LIVE UNVERIFIED |
