using System.Diagnostics;
using IPA_Manager.Domain;
using IPA_Manager.Infrastructure;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Storage.Pickers;
using WinRT.Interop;
namespace IPA_Manager.Windows;

public sealed partial class MainWindow : Window
{
    private DispatcherTimer? terminalTimer; private WindowChrome? chrome; private readonly MainViewModel vm = new(); private CancellationTokenSource? operation; private int route; private string filter = ""; private TextBlock? tableCount; private ListView? table; private ComboBox? devicePicker; private bool network, upgrade, descending; private string sort = "name"; private List<Device> devices = []; private DateTime lastProgress; private bool closing; private int modalDepth;
    private string T(string ru, string en) => vm.Storage.State.Settings.Language == "en" ? en : ru;
    public MainWindow()
    {
        InitializeComponent();
        vm.Backend.CodePrompt = PromptBackendCode;
        Root.ActualThemeChanged += (_, _) => { if (Root.XamlRoot != null) DispatcherQueue.TryEnqueue(Render); };
        chrome = new WindowChrome(this, Root);
        AppWindow.SetIcon(System.IO.Path.Combine(AppContext.BaseDirectory, "Assets", "AppArchive.ico"));
        AppWindow.Resize(new(1160, 800));
        AppWindow.Title = "IPA Manager";
        AppWindow.Closing += async (_, e) => { if (operation != null && !closing) { e.Cancel = true; if (modalDepth > 0) { operation.Cancel(); return; } if (await Confirm(T("Остановить операцию и закрыть приложение? Изменения на iPhone могут сохраниться.", "Stop the operation and close? Changes on iPhone may remain."))) { closing = true; operation.Cancel(); } } };
        Root.Loaded += async (_, _) => { ApplyTheme(); Render(); if (vm.Storage.LoadError != null && await Confirm(vm.Storage.LoadError + T(" Создать новое состояние, сохранив исходный файл отдельной копией?", " Create a new state while preserving the original file as a separate copy?"))) vm.Storage.RecoverToDefault(); if (vm.Storage.State.Settings.FirstRun) { var language = new ComboBox { ItemsSource = new[] { "Русский", "English" }, SelectedIndex = 0 }; var installer = new CheckBox { Content = "Только установка / Installer only" }; var content = new StackPanel { Spacing = 14 }; content.Children.Add(Text("IPA Manager", 20)); content.Children.Add(Text("Для установки подключите разблокированный iPhone и подтвердите доверие компьютеру. Apple Devices устанавливается отдельно при необходимости.", 13)); content.Children.Add(language); content.Children.Add(installer); await Dialog("Добро пожаловать / Welcome", content, "Начать / Get started"); vm.Storage.State.Settings.Language = language.SelectedIndex == 1 ? "en" : "ru"; vm.Storage.State.Settings.InstallerOnly = installer.IsChecked == true; vm.Storage.State.Settings.FirstRun = false; vm.Storage.Save(); Render(); }
            if (vm.Storage.State.Current.Length > 0)
            {
                // WaitForExitAsync can pump messages on the STA. Leave WinUI's
                // reentrancy-protected Loaded callback before starting auth info.
                await Task.Yield();
                await Run(T("Восстановление сессии", "Restoring session"), vm.Auth.Restore);
            }
        };
    }
    private async Task SafeAction(Func<Task> action)
    {
        try
        {
            await action();
        }
        catch (Exception ex) { await Error(ex); }
    }
    private static TextBlock Text(string text, double size = 13) => new() { Text = text, FontSize = size, TextWrapping = TextWrapping.Wrap };
    private Button Button(string title, Func<Task> action)
    {
        var b = new Button { Content = title };
        b.Click += async (_, _) => { try { await action(); } catch (Exception ex) { await Error(ex); } };
        return b;
    }
    private StackPanel Row(params UIElement[] children)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        foreach (var child in children)
            row.Children.Add(child);
        return row;
    }
    private StackPanel Column(params UIElement[] children)
    {
        var col = new StackPanel { Spacing = 14 };
        foreach (var child in children)
            col.Children.Add(child);
        return col;
    }
    private Border Card(UIElement content) => new() { Padding = new(18), CornerRadius = new(12), BorderThickness = new(1), BorderBrush = new SolidColorBrush(Root.ActualTheme == ElementTheme.Dark ? global::Windows.UI.Color.FromArgb(24, 255, 255, 255) : global::Windows.UI.Color.FromArgb(24, 0, 0, 0)), Background = new SolidColorBrush(Root.ActualTheme == ElementTheme.Dark ? global::Windows.UI.Color.FromArgb(255, 40, 40, 40) : Microsoft.UI.Colors.White), Child = content };
    private async Task<ContentDialogResult> Dialog(string title, UIElement content, string primary = "OK", string close = "")
    {
        var d = new ContentDialog { XamlRoot = Root.XamlRoot, Title = title, Content = content, PrimaryButtonText = primary, CloseButtonText = close, RequestedTheme = Root.RequestedTheme };
        return await Show(d);
    }
    private async Task<ContentDialogResult> Show(ContentDialog dialog)
    {
        modalDepth++;
        try
        {
            return await dialog.ShowAsync();
        }
        finally { modalDepth--; }
    }
    private Task Error(Exception ex) => modalDepth > 0 ? Task.CompletedTask : Dialog(T("Ошибка", "Error"), Text(ex is OperationCanceledException ? T("Операция отменена.", "Operation cancelled.") : ProcessRunner.Safe(ex.Message))).AsTask();
    private async Task<bool> Confirm(string text) => await Dialog(T("Подтверждение", "Confirmation"), Text(text), T("Продолжить", "Continue"), T("Отмена", "Cancel")) == ContentDialogResult.Primary;
    private async Task Run(string title, Func<CancellationToken, Task> action)
    {
        if (operation != null)
        {
            OperationDetail.Text = T("Дождитесь завершения или нажмите «Отмена».", "Wait for completion or cancel.");
            return;
        }
        terminalTimer?.Stop();
        operation = new();
        vm.Busy = true;
        OperationText.Text = title;
        OperationDetail.Text = "";
        Progress.Visibility = Visibility.Visible;
        Progress.IsIndeterminate = true;
        CancelButton.Visibility = Visibility.Visible;
        CancelButton.Content = T("Отмена", "Cancel");
        var token = operation.Token;
        try
        {
            await action(token);
            token.ThrowIfCancellationRequested();
            OperationText.Text = title + T(" — завершено", " — completed");
        }
        catch (OperationCanceledException) { OperationText.Text = T("Операция отменена", "Operation cancelled"); }
        catch (Exception ex) { OperationText.Text = title + T(" — ошибка", " — failed"); OperationDetail.Text = ProcessRunner.Safe(ex.Message); await Error(ex); }
        finally { operation.Cancel(); operation.Dispose(); operation = null; vm.Busy = false; Progress.Visibility = Visibility.Collapsed; CancelButton.Visibility = Visibility.Visible; CancelButton.Content = T("Скрыть", "Dismiss"); Render(); if (title == T("Загрузка IPA", "Downloading IPA")) { var text = OperationText.Text; terminalTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(4) }; terminalTimer.Tick += (_, _) => { terminalTimer.Stop(); if (operation == null && OperationText.Text == text) { OperationText.Text = ""; OperationDetail.Text = ""; CancelButton.Visibility = Visibility.Collapsed; } }; terminalTimer.Start(); } if (closing) Close(); }
    }
    private void Render()
    {
        HistoryNav.Content = T("Мои приложения", "My apps");
        LibraryNav.Content = T("Библиотека IPA", "IPA library");
        SettingsNav.Content = T("⚙  Настройки", "⚙  Settings");
        AccountLabel.Text = vm.Auth.Verified ? vm.Storage.State.Accounts.FirstOrDefault(a => a.Id == vm.Storage.State.Current)?.Label : T("Нет подтверждённой сессии", "No verified session");
        HistoryNav.Background = route == 0 ? new SolidColorBrush(Root.ActualTheme == ElementTheme.Dark ? global::Windows.UI.Color.FromArgb(255, 145, 150, 255) : global::Windows.UI.Color.FromArgb(255, 89, 84, 212)) : new SolidColorBrush(Microsoft.UI.Colors.Transparent);
        LibraryNav.Background = route == 1 ? new SolidColorBrush(Root.ActualTheme == ElementTheme.Dark ? global::Windows.UI.Color.FromArgb(255, 145, 150, 255) : global::Windows.UI.Color.FromArgb(255, 89, 84, 212)) : new SolidColorBrush(Microsoft.UI.Colors.Transparent);
        SettingsNav.Background = route == 2 ? new SolidColorBrush(Root.ActualTheme == ElementTheme.Dark ? global::Windows.UI.Color.FromArgb(255, 145, 150, 255) : global::Windows.UI.Color.FromArgb(255, 89, 84, 212)) : new SolidColorBrush(Microsoft.UI.Colors.Transparent);
        var foreground = new SolidColorBrush(Root.ActualTheme == ElementTheme.Dark ? Microsoft.UI.Colors.Black : Microsoft.UI.Colors.White);
        var normal = new SolidColorBrush(Root.ActualTheme == ElementTheme.Dark ? Microsoft.UI.Colors.White : Microsoft.UI.Colors.Black);
        HistoryNav.Foreground = route == 0 ? foreground : normal;
        LibraryNav.Foreground = route == 1 ? foreground : normal;
        SettingsNav.Foreground = route == 2 ? foreground : normal;
        Page.Children.Clear();
        Heading.Text = route switch
        {
            0 => T("Мои приложения", "My apps"),
            1 => T("Библиотека IPA", "IPA library"),
            _ => T("Настройки", "Settings")
        };
        Subtitle.Text = route switch
        {
            0 => T("Приложения из истории покупок Apple Account", "Apps from your Apple Account purchase history"),
            1 => T("Локальные архивы и установка на iPhone", "Local archives and iPhone installation"),
            _ => T("Аккаунты, внешний вид и информация о приложении", "Accounts, appearance and application information")
        };
        if (route == 0)
            History();
        else if (route == 1)
            LibraryPage();
        else
            Settings();
    }
    private void HistoryClick(object sender, RoutedEventArgs e)
    {
        route = 0;
        filter = "";
        Render();
    }
    private async void LibraryClick(object sender, RoutedEventArgs e)
    {
        route = 1;
        filter = "";
        Render();
        if (devices.Count == 0 && operation == null)
            await Discover(false);
    }
    private void SettingsClick(object sender, RoutedEventArgs e)
    {
        route = 2;
        Render();
    }
    private void CancelClick(object sender, RoutedEventArgs e)
    {
        if (operation != null)
            operation.Cancel();
        else
        {
            terminalTimer?.Stop();
            OperationText.Text = "";
            OperationDetail.Text = "";
            CancelButton.Visibility = Visibility.Collapsed;
        }
    }
    private void Empty(string title, string description, string action, Func<Task> callback)
    {
        var stack = Column(new FontIcon { Glyph = "\uE77B", FontSize = 36 }, Text(title, 20), Text(description), Button(action, callback));
        stack.MaxWidth = 420;
        stack.HorizontalAlignment = HorizontalAlignment.Center;
        stack.VerticalAlignment = VerticalAlignment.Center;
        Page.Children.Add(new ScrollViewer { Content = stack, HorizontalAlignment = HorizontalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Stretch });
    }
    private Grid TablePage(UIElement toolbar)
    {
        var grid = new Grid { RowSpacing = 14 };
        grid.RowDefinitions.Add(new()
        {
            Height = GridLength.Auto
        });
        grid.RowDefinitions.Add(new()
        {
            Height = new(1, GridUnitType.Star)
        });
        grid.RowDefinitions.Add(new()
        {
            Height = GridLength.Auto
        });
        grid.Children.Add(toolbar);
        table = new ListView { SelectionMode = ListViewSelectionMode.Multiple, HorizontalContentAlignment = HorizontalAlignment.Stretch };
        Grid.SetRow(table, 1);
        grid.Children.Add(table);
        grid.RowDefinitions.Add(new()
        {
            Height = GridLength.Auto
        });
        tableCount = Text("", 11);
        var counts = Row(tableCount, Button(T("Снять выбор", "Clear selection"), () => { table.SelectedItems.Clear(); return Task.CompletedTask; }));
        Grid.SetRow(counts, 3);
        grid.Children.Add(counts);
        table.SelectionChanged += (_, _) => UpdateCount();
        Page.Children.Add(grid);
        return grid;
    }
    private TextBox Search()
    {
        var search = new TextBox { PlaceholderText = T("Поиск по имени или ID", "Search by name or ID"), Text = filter, Width = 250 };
        search.TextChanged += (_, _) => { filter = search.Text; FillRows(); };
        return search;
    }
    private void History()
    {
        if (!vm.Auth.Verified && vm.Storage.State.Histories.GetValueOrDefault(vm.Storage.State.Current, []).Count == 0)
        {
            Empty(T("Войдите в Apple Account", "Sign in to Apple Account"), T("Войдите, чтобы получить историю покупок и скачать приобретённые приложения.", "Sign in to load purchase history and download acquired apps."), T("Войти в аккаунт", "Sign in"), Login);
            return;
        }
        var toolbar = Column(Row(Search(), Button(T("Обновить", "Refresh"), () => Refresh(false)), Button(T("Полная история", "Full history"), () => Refresh(true)), Button(T("Войти…", "Sign in…"), Login)), Row(Button(T("Скачать выбранные", "Download selected"), DownloadSelected), Button(T("Поиск App Store…", "App Store search…"), StoreSearch)));
        var grid = TablePage(toolbar);
        var badge = Text(vm.Storage.State.Refreshed.TryGetValue(vm.Storage.State.Current, out var date) ? T("Кэш · обновлён ", "Cache · refreshed ") + date.ToLocalTime().ToString("g") : T("История ещё не загружена. Нажмите «Обновить».", "History has not been loaded. Click Refresh."), 11);
        Grid.SetRow(badge, 2);
        grid.Children.Add(badge);
        FillRows();
    }
    private Task Sort(string column)
    {
        if (sort == column)
            descending = !descending;
        else
        {
            sort = column;
            descending = false;
        }
        FillRows();
        return Task.CompletedTask;
    }
    private void FillRows()
    {
        if (table == null)
            return;
        var selected = Selected<object>().ToHashSet();
        if (route == 0)
        {
            var source = vm.Storage.State.Histories.GetValueOrDefault(vm.Storage.State.Current, []);
            IEnumerable<StoreApp> rows = source.Where(a => Backend.IncludeKind(a.Kind)).Where(a => a.Name.Contains(filter, StringComparison.CurrentCultureIgnoreCase) || a.Id.Contains(filter, StringComparison.OrdinalIgnoreCase));
            rows = sort == "date" ? (descending ? rows.OrderByDescending(a => a.Date) : rows.OrderBy(a => a.Date)) : (descending ? rows.OrderByDescending(a => a.Name) : rows.OrderBy(a => a.Name));
            table.ItemTemplate = (DataTemplate)Microsoft.UI.Xaml.Markup.XamlReader.Load("<DataTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'><Grid Padding='8,10' ColumnSpacing='12'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='110'/><ColumnDefinition Width='80'/><ColumnDefinition Width='140'/></Grid.ColumnDefinitions><StackPanel Spacing='3'><TextBlock Text='{Binding Name}' FontWeight='SemiBold' TextTrimming='CharacterEllipsis'/><TextBlock Text='{Binding Id}' FontFamily='Consolas' FontSize='10' Opacity='0.6'/></StackPanel><TextBlock Grid.Column='1' Text='{Binding Date}' FontSize='12' VerticalAlignment='Center'/><TextBlock Grid.Column='2' Text='{Binding Kind}' FontSize='11' VerticalAlignment='Center'/><StackPanel Grid.Column='3' Orientation='Horizontal' Spacing='0'><Button Content='↓ " + T("Скачать", "Download") + "' Command='{Binding Download}' Background='{ThemeResource AccentSoftBrush}' Foreground='{ThemeResource AccentBrush}' IsEnabled='{Binding Enabled}' Height='30' Padding='9,0' CornerRadius='7,0,0,7'/><DropDownButton IsEnabled='{Binding Enabled}' Width='30' Height='30' Padding='0' CornerRadius='0,7,7,0'><DropDownButton.Flyout><MenuFlyout><MenuFlyoutItem Text='" + T("Выбрать версию…", "Choose version…") + "' Command='{Binding Versions}'/></MenuFlyout></DropDownButton.Flyout></DropDownButton></StackPanel></Grid></DataTemplate>");
            var models = rows.Select(app => new CatalogRow(app, () => SafeAction(() => Download([app])), () => SafeAction(() => Versions(app)), !vm.Storage.State.Settings.InstallerOnly && vm.Auth.Verified)).ToList();
            table.ItemsSource = models;
            foreach (var model in models.Where(m => selected.Contains(m.App)))
                table.SelectedItems.Add(model);
        }
        else if (route == 1)
        {
            IEnumerable<IpaEntry> rows = vm.Storage.State.Library.Where(a => a.Name.Contains(filter, StringComparison.CurrentCultureIgnoreCase) || a.BundleId.Contains(filter, StringComparison.OrdinalIgnoreCase));
            Func<IpaEntry, string> key = sort switch
            {
                "bundle" => a => a.BundleId,
                "version" => a => a.Version,
                "minimum" => a => a.MinimumOS,
                _ => a => a.Name
            };
            rows = descending ? rows.OrderByDescending(key, StringComparer.CurrentCultureIgnoreCase) : rows.OrderBy(key, StringComparer.CurrentCultureIgnoreCase);
            table.ItemTemplate = (DataTemplate)Microsoft.UI.Xaml.Markup.XamlReader.Load("<DataTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation'><Grid Padding='8,10' ColumnSpacing='12'><Grid.ColumnDefinitions><ColumnDefinition Width='*'/><ColumnDefinition Width='180'/><ColumnDefinition Width='65'/><ColumnDefinition Width='65'/><ColumnDefinition Width='80'/></Grid.ColumnDefinitions><TextBlock Text='{Binding Name}' FontWeight='SemiBold' TextTrimming='CharacterEllipsis'/><TextBlock Grid.Column='1' Text='{Binding BundleId}' FontFamily='Consolas' FontSize='11' TextTrimming='CharacterEllipsis'/><TextBlock Grid.Column='2' Text='{Binding Version}' FontSize='12'/><TextBlock Grid.Column='3' Text='{Binding MinimumOS}' FontSize='12'/><TextBlock Grid.Column='4' Text='{Binding Size}' FontSize='12'/></Grid></DataTemplate>");
            var models = rows.ToList();
            table.ItemsSource = models;
            foreach (var model in models.Where(selected.Contains))
                table.SelectedItems.Add(model);
        }
        if (table.Items.Count == 0)
        {
            var title = filter.Length > 0 ? T("Ничего не найдено", "No matches") : route == 1 ? T("Пока нет IPA", "No IPA files yet") : vm.Storage.State.Refreshed.ContainsKey(vm.Storage.State.Current) ? T("История пуста", "History is empty") : T("Загрузите историю покупок", "Load purchase history");
            table.Header = Column(Text(title, 20), Button(filter.Length > 0 ? T("Очистить поиск", "Clear search") : route == 1 ? T("Импорт IPA…", "Import IPA…") : T("Обновить", "Refresh"), async () => { if (filter.Length > 0) { filter = ""; Render(); } else if (route == 1) await Import(); else await Refresh(false); }));
        }
        else
            table.Header = TableHeader();
        UpdateCount();
    }
    private void UpdateCount()
    {
        if (tableCount != null && table != null)
            tableCount.Text = T("Показано: ", "Shown: ") + table.Items.Count + T(" · выбрано: ", " · selected: ") + table.SelectedItems.Count;
    }
    private Grid TableHeader()
    {
        var grid = new Grid { Padding = new(42, 6, 20, 6), ColumnSpacing = 12 };
        var titles = route == 1 ? new[] { T("Приложение", "App"), "Bundle ID", T("Версия", "Version"), "iOS", T("Размер", "Size") } : new[] { T("Приложение", "App"), T("Дата покупки", "Purchase date"), T("Тип", "Kind"), "" };
        var widths = route == 1 ? new[] { -1d, 180d, 65d, 65d, 80d } : new[] { -1d, 110d, 80d, 140d };
        for (int i = 0; i < titles.Length; i++)
        {
            grid.ColumnDefinitions.Add(new()
            {
                Width = widths[i] < 0 ? new GridLength(1, GridUnitType.Star) : new GridLength(widths[i])
            });
            string? key = route == 1 ? (i switch
            {
                0 => "name",
                1 => "bundle",
                2 => "version",
                3 => "minimum",
                _ => null
            }) : (i switch
            {
                0 => "name",
                1 => "date",
                _ => null
            });
            FrameworkElement label = key == null ? Text(titles[i], 11) : Button(titles[i] + " ↕", () => Sort(key));
            if (label is Button sortButton) sortButton.Padding = new Thickness(4, 4, 4, 4);
            Grid.SetColumn(label, i);
            grid.Children.Add(label);
        }
        return grid;
    }
    private List<TModel> Selected<TModel>() => table?.SelectedItems.Select(x => x is CatalogRow row ? (object)row.App : x).OfType<TModel>().ToList() ?? [];
    private Task Refresh(bool full) => Run(T("Загрузка истории покупок", "Loading purchase history"), async token => { var id = vm.Storage.State.Current; var rows = await vm.Backend.Purchases(full, vm.Storage.State.Histories.GetValueOrDefault(id, []), token); vm.Storage.State.Histories[id] = rows; vm.Storage.State.Refreshed[id] = DateTime.UtcNow; vm.Storage.Snapshot(id); vm.Storage.Save(); });
    private async Task<bool> ReauthConsent()
    {
        if (vm.Storage.State.Settings.ReauthConsent)
            return true;
        if (!await Confirm(T("Оригинальный CLI может повторно войти в Apple Account, используя сохранённый зашифрованный пароль, если сессия истекла. Разрешить это для запрошенных операций?", "The original CLI may sign in again with its saved encrypted password when the session expires. Allow this for requested operations?")))
            return false;
        vm.Storage.State.Settings.ReauthConsent = true;
        vm.Storage.Save();
        return true;
    }
    private async Task Download(IEnumerable<StoreApp> apps, string? version = null)
    {
        var items = apps.ToList();
        if (items.Count == 0)
            return;
        if (operation != null)
            return;
        if (!await ReauthConsent())
            return;
        await DownloadCore(items, version);
    }
    private Task DownloadSelected() => Download(Selected<StoreApp>());
    private Task DownloadCore(IEnumerable<StoreApp> apps, string? version = null) => Run(T("Загрузка IPA", "Downloading IPA"), async token =>
    {
        if (vm.Storage.State.Settings.InstallerOnly)
            throw new InvalidOperationException(T("Отключите режим «Только установка» в настройках.", "Disable Installer only in Settings."));
        if (!vm.Auth.Verified)
            throw new InvalidOperationException(T("Выполните вход в Apple Account.", "Sign in to Apple Account."));
        var errors = new List<string>();
        foreach (var app in apps)
        {
            token.ThrowIfCancellationRequested();
            Directory.CreateDirectory(vm.Storage.State.Settings.DownloadDirectory);
            var path = System.IO.Path.Combine(vm.Storage.State.Settings.DownloadDirectory, $"{app.Id}_{Guid.NewGuid():N}.ipa");
            Progress.IsIndeterminate = true;
            OperationDetail.Text = "";
            var parser = new TransferParser();
            var args = new List<string> { "download", "-i", app.Id, "-o", path };
            if (version != null)
                args.AddRange(["--external-version-id", version]);
            OperationText.Text = T("Загрузка: ", "Downloading: ") + app.Name;
            bool registered = false;
            try
            {
                var result = await vm.Backend.Command(args, token, (s, _) => { parser.Consume(s, false); PublishProgress(parser, path); return Task.CompletedTask; }, false, 3600);
                Backend.Require(result);
                token.ThrowIfCancellationRequested();
                if (parser.Error)
                    throw new InvalidOperationException(T("Ошибка загрузки IPA.", "IPA download failed."));
                await vm.Library.Register(path, token);
                registered = true;
                vm.Storage.Snapshot(vm.Storage.State.Current);
            }
            catch (Exception ex) { if (!registered && File.Exists(path)) File.Move(path, path + ".partial", true); if (ex is OperationCanceledException || token.IsCancellationRequested) throw; errors.Add(app.Name + ": " + ProcessRunner.Safe(ex.Message)); }
        }
        if (errors.Count > 0)
            throw new InvalidOperationException(string.Join("\n", errors));
    });
    private void PublishProgress(TransferParser parser, string? path = null)
    {
        var owner = operation;
        if (owner == null)
            return;
        if ((DateTime.UtcNow - lastProgress).TotalMilliseconds < 200)
            return;
        lastProgress = DateTime.UtcNow;
        DispatcherQueue.TryEnqueue(() => { if (!ReferenceEquals(operation, owner)) return; Progress.IsIndeterminate = parser.Fraction == null; if (parser.Fraction is double value) Progress.Value = value * 100; if (path != null && File.Exists(path)) OperationDetail.Text = $"{new FileInfo(path).Length / 1048576d:F1} MB"; });
    }
    private async Task Versions(StoreApp app)
    {
        if (!await ReauthConsent())
            return;
        if (operation != null)
            return;
        var list = new ListView { Width = 220, Height = 280, SelectionMode = ListViewSelectionMode.Single };
        var info = Text(T("Загрузка externalVersionId… Это идентификатор, а не номер версии.", "Loading externalVersionIds… These are identifiers, not display versions."));
        var metadata = Button(T("Метаданные", "Metadata"), async () => { if (list.SelectedItem is not string id) return; await Run(T("Метаданные версии", "Version metadata"), async token => { var result = await vm.Backend.Command(["get-version-metadata", "-i", app.Id, "--external-version-id", id], token); Backend.Require(result); info.Text = ProcessRunner.Safe(result.Output); }); });
        var dialog = new ContentDialog { XamlRoot = Root.XamlRoot, Title = app.Name, Content = Row(list, Column(info, metadata)), PrimaryButtonText = T("Скачать версию", "Download version"), CloseButtonText = T("Закрыть", "Close"), IsPrimaryButtonEnabled = false, RequestedTheme = Root.RequestedTheme };
        list.SelectionChanged += (_, _) => dialog.IsPrimaryButtonEnabled = list.SelectedItem != null;
        var show = Show(dialog);
        dialog.Closing += (_, _) => operation?.Cancel();
        await Run(T("Список версий", "Listing versions"), async token => { try { list.ItemsSource = await vm.Backend.Versions(app.Id, token); info.Text = T("Выберите ID и запросите метаданные.", "Select an ID and request metadata."); } catch (Exception ex) { info.Text = ProcessRunner.Safe(ex.Message); throw; } });
        var resultDialog = await show;
        if (resultDialog == ContentDialogResult.Primary && list.SelectedItem is string selected)
            await Download([app], selected);
    }
    private void LibraryPage()
    {
        devicePicker = new ComboBox { ItemsSource = devices, MaxWidth = 320, PlaceholderText = T("iPhone не выбран", "No iPhone selected") };
        devicePicker.SelectedItem = devices.FirstOrDefault(d => d.Id == vm.Storage.State.Settings.SelectedDevice) ?? devices.FirstOrDefault();
        devicePicker.SelectionChanged += (_, _) => { if (devicePicker.SelectedItem is Device d) { vm.Storage.State.Settings.SelectedDevice = d.Id; vm.Storage.Save(); } };
        var up = new CheckBox { Content = "Upgrade", IsChecked = upgrade };
        up.Checked += (_, _) => upgrade = true;
        up.Unchecked += (_, _) => upgrade = false;
        var wifi = new CheckBox { Content = "Wi-Fi", IsChecked = network };
        wifi.Checked += (_, _) => network = true;
        wifi.Unchecked += (_, _) => network = false;
        var deviceCard = Card(Column(Text(devices.Count == 0 ? T("Подключите и разблокируйте iPhone", "Connect and unlock your iPhone") : T("iPhone подключён", "iPhone connected"), 14), Row(devicePicker, Button(T("Обновить", "Refresh"), () => Discover(true)), up, wifi, Button(T("Установить…", "Install…"), Install))));
        var toolbar = Column(deviceCard, Row(Button(T("Импорт IPA…", "Import IPA…"), Import), Button(T("Экспорт…", "Export…"), Export), Button(T("Показать", "Reveal"), Reveal), Button(T("Удалить…", "Delete…"), Recycle)), Row(Search()));
        var grid = TablePage(toolbar);
        var foot = Text(T("Выберите архивы для экспорта или установки. Удаление перемещает файлы в Корзину.", "Select archives to export or install. Delete moves files to the Recycle Bin."), 11);
        Grid.SetRow(foot, 2);
        grid.Children.Add(foot);
        FillRows();
    }
    private async Task Import()
    {
        var picker = new FileOpenPicker();
        picker.FileTypeFilter.Add(".ipa");
        picker.FileTypeFilter.Add(".zip");
        InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
        var files = await picker.PickMultipleFilesAsync();
        if (files.Count > 0)
            await Run(T("Импорт IPA", "Importing IPA"), async token => { foreach (var file in files) await vm.Library.Import(file.Path, token); });
    }
    private async Task<string?> Folder()
    {
        var picker = new FolderPicker();
        picker.FileTypeFilter.Add("*");
        InitializeWithWindow.Initialize(picker, WindowNative.GetWindowHandle(this));
        return (await picker.PickSingleFolderAsync())?.Path;
    }
    private async Task Export()
    {
        var selected = Selected<IpaEntry>();
        if (selected.Count == 0)
            return;
        var folder = await Folder();
        if (folder != null)
            await Run(T("Экспорт IPA", "Exporting IPA"), _ => Task.Run(() => vm.Library.Export(selected, folder)));
    }
    private Task Reveal()
    {
        foreach (var ipa in Selected<IpaEntry>())
        {
            var info = new ProcessStartInfo("explorer.exe") { UseShellExecute = true };
            info.ArgumentList.Add("/select," + ipa.Path);
            Process.Start(info);
        }
        return Task.CompletedTask;
    }
    private async Task Recycle()
    {
        var selected = Selected<IpaEntry>();
        if (selected.Count > 0 && await Confirm(T("Переместить выбранные IPA в Корзину?", "Move selected IPAs to the Recycle Bin?")))
            await Run(T("Перемещение в Корзину", "Moving to Recycle Bin"), _ => { vm.Library.Recycle(selected); return Task.CompletedTask; });
    }
    private async Task Discover(bool showGuidance)
    {
        CapabilityResult? result = null;
        await Run(T("Проверка подключения Apple", "Checking Apple connection"), async token => { result = await vm.Devices.Check(network, token); if (result.State is DeviceCapability.Ready or DeviceCapability.NoDevice) devices = result.Devices.ToList(); });
        if (result != null && showGuidance)
            await DeviceGuidance(result);
    }
    private async Task DeviceGuidance(CapabilityResult result)
    {
        if (result.State == DeviceCapability.MissingAppleComponents)
        {
            var d = new ContentDialog { XamlRoot = Root.XamlRoot, Title = T("Подключение iPhone", "iPhone connection"), Content = Text("Для установки IPA на iPhone необходимы компоненты подключения Apple."), PrimaryButtonText = "Установить Apple Devices", SecondaryButtonText = "Проверить снова", CloseButtonText = "Отмена", RequestedTheme = Root.RequestedTheme };
            var choice = await Show(d);
            if (choice == ContentDialogResult.Primary)
            {
                if (!await global::Windows.System.Launcher.LaunchUriAsync(new Uri("https://apps.microsoft.com/detail/9np83lwlpz9k")))
                    await Dialog("Apple Devices", Text("Не удалось открыть страницу. https://apps.microsoft.com/detail/9np83lwlpz9k"));
            }
            else if (choice == ContentDialogResult.Secondary)
                await Discover(true);
        }
        else if (result.State != DeviceCapability.Ready)
            await Dialog(T("Подключение iPhone", "iPhone connection"), Text(result.Reason));
    }
    private async Task Install()
    {
        var selected = Selected<IpaEntry>();
        var device = devicePicker?.SelectedItem as Device;
        if (selected.Count == 0)
        {
            await Dialog("IPA", Text(T("Выберите IPA в библиотеке.", "Select IPA files in the library.")));
            return;
        }
        if (device == null)
        {
            await Discover(true);
            return;
        }
        CapabilityResult? check = null;
        await Run(T("Проверка iPhone", "Checking iPhone"), async token => check = await vm.Devices.Check(network, token));
        if (check?.State != DeviceCapability.Ready)
        {
            if (check != null)
                await DeviceGuidance(check);
            return;
        }
        if (!await Confirm(string.Join("\n", selected.Select(a => a.Name)) + "\n→ " + device + "\n" + T("Установка зависит от подписи, лицензии и совместимости. Отмена не гарантирует откат.", "Installation depends on signing, ownership and compatibility. Cancellation does not guarantee rollback.")))
            return;
        await Run(T("Установка IPA", "Installing IPA"), async token => { foreach (var ipa in selected) { var parser = new TransferParser(); OperationText.Text = ipa.Name + " → " + device.Name; await vm.Devices.Install(ipa, device, upgrade, (s, _) => { parser.Consume(s, true); PublishProgress(parser); return Task.CompletedTask; }, token); } });
    }
    private async Task Login()
    {
        if (operation != null)
            return;
        var email = new TextBox { Header = "Apple Account", PlaceholderText = "Email" };
        var password = new PasswordBox { Header = T("Пароль", "Password") };
        var code = new PasswordBox { Header = T("Код 2FA", "2FA code"), Visibility = Visibility.Collapsed };
        var message = Text(T("Оригинальный backend сохраняет зашифрованный пароль. Снимки сессии защищены Windows DPAPI текущего пользователя.", "The original backend stores an encrypted password. Session snapshots are protected with Windows DPAPI for the current user."));
        TaskCompletionSource<string>? pending = null;
        CancellationTokenSource? loginOwner = null;
        var verify = Button(T("Подтвердить код", "Verify code"), () => { pending?.TrySetResult(code.Password); code.Password = ""; return Task.CompletedTask; });
        verify.Visibility = Visibility.Collapsed;
        var dialog = new ContentDialog { XamlRoot = Root.XamlRoot, Title = T("Вход в Apple Account", "Apple Account sign in"), CloseButtonText = T("Закрыть / отменить", "Close / cancel"), RequestedTheme = Root.RequestedTheme };
        Button? sign = null;
        sign = Button(T("Войти", "Sign in"), async () =>
        {
            if (operation != null || string.IsNullOrWhiteSpace(email.Text) || password.Password.Length == 0)
                return;
            string address = email.Text.Trim(), secret = password.Password;
            password.Password = "";
            sign!.IsEnabled = false;
            bool success = false;
            await Run(T("Вход в Apple Account", "Signing in"), async token =>
            {
                loginOwner = operation;
                await vm.Auth.Login(address, secret, async () =>
                {
                    pending = new(TaskCreationOptions.RunContinuationsAsynchronously);
                    DispatcherQueue.TryEnqueue(() => { code.Visibility = Visibility.Visible; verify.Visibility = Visibility.Visible; message.Text = T("Введите код с доверенного устройства.", "Enter the code from your trusted device."); code.Focus(FocusState.Programmatic); });
                    using var reg = token.Register(() => pending.TrySetCanceled(token));
                    return await pending.Task;
                }, token);
                success = true;
            });
            secret = "";
            code.Password = "";
            sign.IsEnabled = true;
            if (success)
            {
                dialog.Hide();
            }
            else
                message.Text = OperationDetail.Text.Length > 0 ? OperationDetail.Text : OperationText.Text;
        });
        dialog.Content = Column(email, password, message, code, verify, sign);
        dialog.Closing += (_, _) => { if (ReferenceEquals(operation, loginOwner)) operation?.Cancel(); pending?.TrySetCanceled(); password.Password = ""; code.Password = ""; };
        await Show(dialog);
    }
    private Task<string> PromptBackendCode(CancellationToken token)
    {
        var completion = new TaskCompletionSource<string>(TaskCreationOptions.RunContinuationsAsynchronously);
        DispatcherQueue.TryEnqueue(async () =>
        {
            try
            {
                if (modalDepth > 0)
                    throw new InvalidOperationException(T("Требуется 2FA. Закройте окно и выполните повторный вход в настройках.", "2FA is required. Close this dialog and sign in again in Settings."));
                var field = new PasswordBox { Header = T("Код 2FA", "2FA code") };
                var dialog = new ContentDialog { XamlRoot = Root.XamlRoot, Title = "Apple Account · 2FA", Content = field, PrimaryButtonText = T("Подтвердить", "Verify"), CloseButtonText = T("Отмена", "Cancel"), RequestedTheme = Root.RequestedTheme };
                using var reg = token.Register(() => DispatcherQueue.TryEnqueue(() => dialog.Hide()));
                var result = await Show(dialog);
                string value = field.Password;
                field.Password = "";
                if (result == ContentDialogResult.Primary && value.Length > 0)
                    completion.TrySetResult(value);
                else
                    completion.TrySetCanceled();
            }
            catch (Exception ex) { completion.TrySetException(ex); }
        });
        return completion.Task;
    }
    private void Settings()
    {
        var state = vm.Storage.State;
        var accounts = new ComboBox { ItemsSource = state.Accounts, SelectedItem = state.Accounts.FirstOrDefault(a => a.Id == state.Current), MinWidth = 250 };
        var account = Card(Column(Text("Apple Account", 18), Text(AccountLabel.Text), Row(Button(T("Войти…", "Sign in…"), Login), Button(T("Выйти…", "Sign out…"), async () => { if (await Confirm(T("Отозвать текущую сессию и выйти? История сохраняется.", "Revoke current session and sign out? History is retained."))) await Run(T("Выход", "Signing out"), vm.Auth.Logout); })), accounts, Button(T("Переключить", "Switch"), async () => { if (accounts.SelectedItem is AccountRef a) await Run(T("Переключение аккаунта", "Switching account"), token => vm.Auth.Switch(a.Id, token)); }), new Expander { Header = T("Дополнительно", "Advanced"), Content = Column(Button(T("Проверить сессию", "Check session"), () => Run("auth info", async token => { await vm.Backend.Identity(token); await vm.Auth.Restore(token); })), Button("kbsync", () => Run("kbsync", async token => { Backend.Require(await vm.Backend.Command(["kbsync"], token, capture: false)); vm.Storage.Snapshot(vm.Storage.State.Current); })), Button(T("Импорт сессии оригинального CLI…", "Import original CLI session…"), ImportSession), Button(T("Удалить неактивную сессию…", "Remove inactive session…"), async () => { if (accounts.SelectedItem is AccountRef saved && await Confirm(T("Удалить локальный защищённый снимок? История сохранится.", "Remove the local protected snapshot? History is retained."))) await Run(T("Удаление снимка", "Removing snapshot"), _ => { vm.Auth.RemoveInactive(saved.Id); return Task.CompletedTask; }); }), Button(T("Выйти и удалить все сессии…", "Sign out and remove all sessions…"), async () => { if (await Confirm(T("Отозвать текущую сессию и удалить все локальные снимки?", "Revoke the current session and remove all local snapshots?"))) await Run(T("Выход", "Signing out"), vm.Auth.LogoutAll); }), Text(T("Импорт не изменяет исходную папку. Восстановление выполняется кнопкой «Переключить».", "Import preserves the source folder. Use Switch to restore it."))) }));
        var theme = new ComboBox { ItemsSource = new[] { T("Системная", "System"), T("Светлая", "Light"), T("Тёмная", "Dark") }, SelectedIndex = state.Settings.Appearance switch { "light" => 1, "dark" => 2, _ => 0 } };
        theme.SelectionChanged += (_, _) => { state.Settings.Appearance = theme.SelectedIndex switch { 1 => "light", 2 => "dark", _ => "system" }; vm.Storage.Save(); ApplyTheme(); DispatcherQueue.TryEnqueue(Render); };
        var language = new ComboBox { ItemsSource = new[] { "Русский", "English" }, SelectedIndex = state.Settings.Language == "en" ? 1 : 0 };
        language.SelectionChanged += (_, _) => { state.Settings.Language = language.SelectedIndex == 1 ? "en" : "ru"; vm.Storage.Save(); if (operation == null) { OperationText.Text = ""; OperationDetail.Text = ""; } Render(); };
        var installer = new CheckBox { Content = T("Только установка", "Installer only"), IsChecked = state.Settings.InstallerOnly };
        installer.Checked += (_, _) => { state.Settings.InstallerOnly = true; vm.Storage.Save(); };
        installer.Unchecked += (_, _) => { state.Settings.InstallerOnly = false; vm.Storage.Save(); };
        var general = Card(Column(Text(T("Общие настройки", "General"), 18), Row(Text(T("Оформление", "Appearance")), theme), Row(Text(T("Язык", "Language")), language), Text(state.Settings.DownloadDirectory, 12), Button(T("Выбрать папку IPA…", "Choose IPA folder…"), async () => { var folder = await Folder(); if (folder != null) { state.Settings.DownloadDirectory = folder; vm.Storage.Save(); Render(); } }), installer));
        var about = Card(Column(Text(T("О приложении", "About"), 18), Text("IPA Manager Windows 0.2.0 · WinUI 3 · .NET 10\nIPA Downloader 4.6.5 · ipatool-cpp 1.3.8"), Button(T("Оригинальный IPA Downloader", "Original IPA Downloader"), async () => { await global::Windows.System.Launcher.LaunchUriAsync(new Uri("https://github.com/kda2495/IPA_Downloader")); }), Button(T("Лицензии", "Licenses"), Licenses), Button(T("Скопировать диагностику", "Copy diagnostics"), () => { var package = new global::Windows.ApplicationModel.DataTransfer.DataPackage(); package.SetText($"IPA Manager 0.2.0\n{Environment.OSVersion}\n.NET {Environment.Version}\nBackend 4.6.5\nArchitecture x64"); global::Windows.ApplicationModel.DataTransfer.Clipboard.SetContent(package); return Task.CompletedTask; })));
        Page.Children.Add(new ScrollViewer { Content = Column(account, general, about) });
    }
    private async Task ImportSession()
    {
        if (operation != null)
            return;
        var folder = await Folder();
        if (folder == null)
            return;
        var label = new TextBox { Header = T("Email аккаунта", "Account email") };
        if (await Dialog(T("Импорт оригинальной сессии", "Import original session"), label, T("Импортировать", "Import"), T("Отмена", "Cancel")) == ContentDialogResult.Primary && !string.IsNullOrWhiteSpace(label.Text))
        {
            vm.Auth.Import(folder, label.Text.Trim());
            Render();
        }
    }
    private async Task StoreSearch()
    {
        if (operation != null)
            return;
        var query = new TextBox { Header = T("Явный запрос App Store или числовой App ID", "Explicit App Store query or numeric App ID") };
        if (await Dialog(T("Поиск App Store", "App Store search"), query, T("Искать", "Search"), T("Отмена", "Cancel")) != ContentDialogResult.Primary)
            return;
        List<StoreApp> apps = [];
        await Run(T("Поиск App Store", "Searching App Store"), async token => { if (System.Text.RegularExpressions.Regex.IsMatch(query.Text, @"^\d+([,;\s]+\d+)*$")) apps = System.Text.RegularExpressions.Regex.Split(query.Text, @"[,;\s]+").Where(id => id.Length > 0).Distinct().Select(id => new StoreApp(id, id)).ToList(); else { var r = await vm.Backend.Command(["search", query.Text, "--limit", "50", "--format", "json"], token, seconds: 30); Backend.Require(r); apps = Backend.ParseApps(r.Output); } });
        if (apps.Count == 0)
            return;
        var list = new ListView { ItemsSource = apps.Select(a => a.Name + " · " + a.Id).ToList(), Height = 300, SelectionMode = ListViewSelectionMode.Single };
        var results = new ContentDialog { XamlRoot = Root.XamlRoot, Title = T("Результаты", "Results"), Content = list, PrimaryButtonText = T("Скачать", "Download"), SecondaryButtonText = T("Бесплатная лицензия…", "Free license…"), CloseButtonText = T("Закрыть", "Close"), RequestedTheme = Root.RequestedTheme };
        var choice = await Show(results);
        if (list.SelectedIndex < 0)
            return;
        var app = apps[list.SelectedIndex];
        if (choice == ContentDialogResult.Primary)
            await Download([app]);
        else if (choice == ContentDialogResult.Secondary && await Confirm(T("Получить бесплатную лицензию для ", "Acquire a free license for ") + app.Name + "?"))
            await Run(T("Получение лицензии", "Acquiring license"), async token => { Backend.Require(await vm.Backend.Command(["purchase", "-i", app.Id], token, capture: false)); var id = vm.Storage.State.Current; vm.Storage.State.Ledger.TryAdd(id, []); if (!vm.Storage.State.Ledger[id].Contains(app.Id)) vm.Storage.State.Ledger[id].Add(app.Id); vm.Storage.Save(); vm.Storage.Snapshot(id); });
    }
    private async Task Licenses()
    {
        var folder = System.IO.Path.Combine(AppContext.BaseDirectory, "Notices");
        var files = Directory.Exists(folder) ? Directory.GetFiles(folder, "*.txt").OrderBy(System.IO.Path.GetFileName).ToList() : [];
        var text = Text("", 11);
        text.IsTextSelectionEnabled = true;
        var choice = new ComboBox { ItemsSource = files.Select(System.IO.Path.GetFileName).ToList(), MinWidth = 300 };
        choice.SelectionChanged += (_, _) => { if (choice.SelectedIndex >= 0) text.Text = File.ReadAllText(files[choice.SelectedIndex]); };
        if (files.Count > 0)
            choice.SelectedIndex = 0;
        else
            text.Text = T("Файлы уведомлений отсутствуют. Переустановите полный комплект приложения.", "Notice files are missing. Reinstall the complete application.");
        await Dialog(T("Лицензии и компоненты", "Licenses and components"), Column(choice, new ScrollViewer { Content = text, MaxHeight = 380 }), T("Закрыть", "Close"));
    }
    private void ApplyTheme() => Root.RequestedTheme = vm.Storage.State.Settings.Appearance switch { "light" => ElementTheme.Light, "dark" => ElementTheme.Dark, _ => ElementTheme.Default };
}
internal static class TaskExtensions
{
    public static async Task AsTask(this Task<ContentDialogResult> task) => await task;
}



















