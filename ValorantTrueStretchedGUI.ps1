#Requires -Version 5.1
# Relaunch automatically in STA mode if invoked from a non-STA PowerShell host.
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    $psExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $argsList = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`"")
    Start-Process -FilePath $psExe -ArgumentList $argsList -WorkingDirectory $PSScriptRoot
    exit 0
}

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

. (Join-Path $PSScriptRoot 'ValorantConfig.ps1')
. (Join-Path $PSScriptRoot 'ValorantDisplayMode.ps1')
. (Join-Path $PSScriptRoot 'ValorantDesktopRecovery.ps1')

$installDir = Get-ValorantInstallDirectory
$localConfigPath = Join-Path $PSScriptRoot 'config.json'
$installConfigPath = Join-Path $installDir 'config.json'
$logPath = Join-Path $installDir 'status.log'

$presets = @(
    @{ Label = '1280 x 960  (4:3 — Recommended)'; Width = 1280; Height = 960 }
    @{ Label = '1440 x 1080 (4:3 — Sharp)';       Width = 1440; Height = 1080 }
    @{ Label = '1280 x 1024 (5:4)';               Width = 1280; Height = 1024 }
    @{ Label = '1152 x 864  (4:3)';               Width = 1152; Height = 864 }
    @{ Label = '1024 x 768  (4:3)';               Width = 1024; Height = 768 }
    @{ Label = '1600 x 1080 (Custom Stretched)';  Width = 1600; Height = 1080 }
    @{ Label = 'Custom...';                       Width = 0;    Height = 0 }
)

$refreshOptions = @(
    @{ Label = 'Auto (Highest Supported)'; Hz = 0 }
    @{ Label = '60 Hz';  Hz = 60 }
    @{ Label = '75 Hz';  Hz = 75 }
    @{ Label = '120 Hz'; Hz = 120 }
    @{ Label = '144 Hz'; Hz = 144 }
    @{ Label = '165 Hz'; Hz = 165 }
    @{ Label = '240 Hz'; Hz = 240 }
    @{ Label = '360 Hz'; Hz = 360 }
)

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="VALORANT True Stretched"
        Width="700" Height="740" MinWidth="640" MinHeight="640"
        WindowStartupLocation="CenterScreen"
        Background="#0F1923" Foreground="#ECE8E1"
        FontFamily="Segoe UI">
    <Window.Resources>
        <Style x:Key="PrimaryButton" TargetType="Button">
            <Setter Property="Background" Value="#FF4655"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Padding" Value="14,9"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="5" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#E03A48"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="Bd" Property="Opacity" Value="0.5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SecondaryButton" TargetType="Button">
            <Setter Property="Background" Value="#243447"/>
            <Setter Property="Foreground" Value="#ECE8E1"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="Padding" Value="12,8"/>
            <Setter Property="BorderBrush" Value="#34495E"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="5" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#2F435A"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="Bd" Property="Opacity" Value="0.5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="DangerButton" TargetType="Button" BasedOn="{StaticResource SecondaryButton}">
            <Setter Property="Background" Value="#3A1D24"/>
            <Setter Property="BorderBrush" Value="#7A2D39"/>
            <Setter Property="Foreground" Value="#FFB3BA"/>
        </Style>
    </Window.Resources>

    <ScrollViewer VerticalScrollBarVisibility="Auto">
        <StackPanel Margin="20">
            <!-- Header -->
            <Grid Margin="0,0,0,14">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel>
                    <TextBlock Text="VALORANT TRUE STRETCHED" FontSize="20" FontWeight="Bold" Foreground="#FF4655"/>
                    <TextBlock Text="Automatic stretched resolution switcher &amp; desktop recovery for Windows"
                               FontSize="12" Foreground="#9FB0C2" Margin="0,2,0,0"/>
                </StackPanel>
                <Button x:Name="RefreshBtn" Grid.Column="1" Content="Refresh Status" Style="{StaticResource SecondaryButton}"
                        VerticalAlignment="Center"/>
            </Grid>

            <!-- Live Status Card -->
            <Border Background="#1A2634" BorderBrush="#2A3B4D" BorderThickness="1" CornerRadius="6" Padding="14" Margin="0,0,0,14">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Grid.RowDefinitions>
                        <RowDefinition Height="Auto"/>
                        <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>

                    <StackPanel Grid.Row="0" Grid.Column="0" Margin="0,0,10,8">
                        <TextBlock Text="WATCHER STATUS" FontSize="10.5" FontWeight="SemiBold" Foreground="#8FA3B8"/>
                        <TextBlock x:Name="WatcherStatusText" Text="Checking..." FontSize="14" FontWeight="Bold" Margin="0,2,0,0"/>
                    </StackPanel>

                    <StackPanel Grid.Row="0" Grid.Column="1" Margin="10,0,0,8">
                        <TextBlock Text="WINDOWS STARTUP" FontSize="10.5" FontWeight="SemiBold" Foreground="#8FA3B8"/>
                        <TextBlock x:Name="StartupStatusText" Text="Checking..." FontSize="14" FontWeight="Bold" Margin="0,2,0,0"/>
                    </StackPanel>

                    <StackPanel Grid.Row="1" Grid.Column="0" Margin="0,4,10,0">
                        <TextBlock Text="PRIMARY DISPLAY" FontSize="10.5" FontWeight="SemiBold" Foreground="#8FA3B8"/>
                        <TextBlock x:Name="DisplayStatusText" Text="Detecting..." FontSize="12.5" Foreground="#ECE8E1" Margin="0,2,0,0" TextWrapping="Wrap"/>
                    </StackPanel>

                    <StackPanel Grid.Row="1" Grid.Column="1" Margin="10,4,0,0">
                        <TextBlock Text="TARGET MODE CHECK" FontSize="10.5" FontWeight="SemiBold" Foreground="#8FA3B8"/>
                        <TextBlock x:Name="TargetStatusText" Text="Checking..." FontSize="12.5" Margin="0,2,0,0" TextWrapping="Wrap"/>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Configuration Card -->
            <Border Background="#1A2634" BorderBrush="#2A3B4D" BorderThickness="1" CornerRadius="6" Padding="14" Margin="0,0,0,14">
                <StackPanel>
                    <TextBlock Text="RESOLUTION &amp; OPTIONS" FontSize="11.5" FontWeight="Bold" Foreground="#FF4655" Margin="0,0,0,10"/>

                    <Grid Margin="0,0,0,10">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="2*"/>
                            <ColumnDefinition Width="12"/>
                            <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>

                        <StackPanel Grid.Column="0">
                            <TextBlock Text="Stretched Resolution Preset" FontSize="12" Foreground="#C4D1DE" Margin="0,0,0,4"/>
                            <ComboBox x:Name="PresetCombo" Height="30" Padding="8,4" Background="#ECE8E1" Foreground="#0F1923" FontSize="12.5"/>
                        </StackPanel>

                        <StackPanel Grid.Column="2">
                            <TextBlock Text="Refresh Rate Limit" FontSize="12" Foreground="#C4D1DE" Margin="0,0,0,4"/>
                            <ComboBox x:Name="RefreshCombo" Height="30" Padding="8,4" Background="#ECE8E1" Foreground="#0F1923" FontSize="12.5"/>
                        </StackPanel>
                    </Grid>

                    <Grid Margin="0,0,0,12">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="12"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="12"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>

                        <StackPanel Grid.Column="0">
                            <TextBlock Text="Custom Width (px)" FontSize="11.5" Foreground="#9FB0C2" Margin="0,0,0,3"/>
                            <TextBox x:Name="WidthBox" Height="28" Padding="6,4" Background="#ECE8E1" Foreground="#0F1923" FontSize="12.5"/>
                        </StackPanel>

                        <StackPanel Grid.Column="2">
                            <TextBlock Text="Custom Height (px)" FontSize="11.5" Foreground="#9FB0C2" Margin="0,0,0,3"/>
                            <TextBox x:Name="HeightBox" Height="28" Padding="6,4" Background="#ECE8E1" Foreground="#0F1923" FontSize="12.5"/>
                        </StackPanel>

                        <Button x:Name="SaveSettingsBtn" Grid.Column="4" Content="Save Settings" Style="{StaticResource SecondaryButton}"
                                VerticalAlignment="Bottom" Height="28" Padding="14,3"/>
                    </Grid>

                    <CheckBox x:Name="RunAtStartupCheck" Content="Run automatically on every Windows startup (recommended)"
                              Foreground="#ECE8E1" FontSize="12.5" Margin="0,2,0,6"/>
                    <CheckBox x:Name="UseGuideCheck" Content="Use 1280x882 startup guide transition (helps prevent black bars when available)"
                              Foreground="#ECE8E1" FontSize="12.5" Margin="0,0,0,6"/>
                    <CheckBox x:Name="SyncAccountsCheck" Content="Auto-sync VALORANT GameUserSettings.ini to Fill + Windowed Fullscreen (backs up originals)"
                              Foreground="#ECE8E1" FontSize="12.5" Margin="0,0,0,2"/>
                </StackPanel>
            </Border>

            <!-- Action Buttons -->
            <Grid Margin="0,0,0,14">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="8"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="8"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="8"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <Button x:Name="InstallBtn" Grid.Row="0" Grid.Column="0" Content="Install &amp; Start" Style="{StaticResource PrimaryButton}"/>
                <Button x:Name="PreviewBtn" Grid.Row="0" Grid.Column="2" Content="Preview Display Modes" Style="{StaticResource SecondaryButton}"/>
                <Button x:Name="UninstallBtn" Grid.Row="0" Grid.Column="4" Content="Stop &amp; Uninstall" Style="{StaticResource DangerButton}"/>

                <Button x:Name="RestoreDesktopBtn" Grid.Row="2" Grid.Column="0" Content="Restore Desktop Now" Style="{StaticResource SecondaryButton}"/>
                <Button x:Name="RestoreBackupsBtn" Grid.Row="2" Grid.Column="2" Content="Restore VALORANT Backups" Style="{StaticResource SecondaryButton}"/>
                <Button x:Name="OpenFolderBtn" Grid.Row="2" Grid.Column="4" Content="Open Logs &amp; Data Folder" Style="{StaticResource SecondaryButton}"/>
            </Grid>

            <!-- Activity / Log Box -->
            <Border Background="#111B26" BorderBrush="#2A3B4D" BorderThickness="1" CornerRadius="6" Padding="12">
                <StackPanel>
                    <TextBlock Text="ACTIVITY &amp; DIAGNOSTICS" FontSize="11" FontWeight="Bold" Foreground="#8FA3B8" Margin="0,0,0,6"/>
                    <TextBox x:Name="LogBox" Height="185" IsReadOnly="True" TextWrapping="Wrap"
                             VerticalScrollBarVisibility="Auto" AcceptsReturn="True"
                             Background="#0B1219" Foreground="#D4E0EC" BorderThickness="0"
                             FontFamily="Consolas" FontSize="11.5" Padding="6"/>
                </StackPanel>
            </Border>
        </StackPanel>
    </ScrollViewer>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$WatcherStatusText = $window.FindName('WatcherStatusText')
$StartupStatusText = $window.FindName('StartupStatusText')
$DisplayStatusText = $window.FindName('DisplayStatusText')
$TargetStatusText  = $window.FindName('TargetStatusText')
$PresetCombo       = $window.FindName('PresetCombo')
$RefreshCombo      = $window.FindName('RefreshCombo')
$WidthBox          = $window.FindName('WidthBox')
$HeightBox         = $window.FindName('HeightBox')
$RunAtStartupCheck = $window.FindName('RunAtStartupCheck')
$UseGuideCheck     = $window.FindName('UseGuideCheck')
$SyncAccountsCheck = $window.FindName('SyncAccountsCheck')
$LogBox            = $window.FindName('LogBox')

$RefreshBtn        = $window.FindName('RefreshBtn')
$SaveSettingsBtn   = $window.FindName('SaveSettingsBtn')
$InstallBtn        = $window.FindName('InstallBtn')
$PreviewBtn        = $window.FindName('PreviewBtn')
$UninstallBtn      = $window.FindName('UninstallBtn')
$RestoreDesktopBtn = $window.FindName('RestoreDesktopBtn')
$RestoreBackupsBtn = $window.FindName('RestoreBackupsBtn')
$OpenFolderBtn     = $window.FindName('OpenFolderBtn')

foreach ($p in $presets) { $PresetCombo.Items.Add($p.Label) | Out-Null }
foreach ($r in $refreshOptions) { $RefreshCombo.Items.Add($r.Label) | Out-Null }

function Append-Log([string]$text) {
    $stamp = Get-Date -Format 'HH:mm:ss'
    $LogBox.AppendText("[$stamp] $text`r`n")
    $LogBox.ScrollToEnd()
}

function Test-WatcherRunning {
    foreach ($name in @('Local\ValorantTrueStretchedMonitor', 'Local\CodexValorantResolutionMonitor')) {
        try {
            $m = [Threading.Mutex]::OpenExisting($name)
            $m.Dispose()
            return $true
        } catch [Threading.WaitHandleCannotBeOpenedException] {}
    }
    return $false
}

function Get-StartupRegistrationStatus {
    try {
        $t = Get-ScheduledTask -TaskName 'VALORANT True Stretched' -ErrorAction SilentlyContinue
        if ($t -and $t.State -ne 'Disabled') { return 'Enabled (Task Scheduler)' }
    } catch {}
    $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'VALORANT True Stretched.lnk'
    if (Test-Path -LiteralPath $lnk) { return 'Enabled (Startup Folder)' }
    try {
        $legacy = Get-ScheduledTask -TaskName 'Codex VALORANT Resolution' -ErrorAction SilentlyContinue
        if ($legacy -and $legacy.State -ne 'Disabled') { return 'Enabled (Legacy Task)' }
    } catch {}
    return 'Disabled'
}

function Read-UiConfig {
    $w = 0; $h = 0
    if (![int]::TryParse($WidthBox.Text.Trim(), [ref]$w) -or $w -lt 320 -or $w -gt 7680) {
        throw 'Please enter a valid Width between 320 and 7680.'
    }
    if (![int]::TryParse($HeightBox.Text.Trim(), [ref]$h) -or $h -lt 240 -or $h -gt 4320) {
        throw 'Please enter a valid Height between 240 and 4320.'
    }
    $hzIndex = [Math]::Max(0, $RefreshCombo.SelectedIndex)
    $maxHz = $refreshOptions[$hzIndex].Hz
    return [pscustomobject]@{
        TargetWidth         = $w
        TargetHeight        = $h
        GuideWidth          = 1280
        GuideHeight         = 882
        UseStartupGuide     = [bool]$UseGuideCheck.IsChecked
        MaxRefreshHz        = [int]$maxHz
        SyncAccountSettings = [bool]$SyncAccountsCheck.IsChecked
        RunAtStartup        = [bool]$RunAtStartupCheck.IsChecked
    }
}

function Load-ConfigIntoUi {
    $cfg = Get-ValorantConfig
    $WidthBox.Text = [string]$cfg.TargetWidth
    $HeightBox.Text = [string]$cfg.TargetHeight
    $RunAtStartupCheck.IsChecked = [bool]$cfg.RunAtStartup
    $UseGuideCheck.IsChecked = [bool]$cfg.UseStartupGuide
    $SyncAccountsCheck.IsChecked = [bool]$cfg.SyncAccountSettings

    $matchedPreset = $presets.Count - 1
    for ($i = 0; $i -lt $presets.Count; $i++) {
        if ($presets[$i].Width -eq $cfg.TargetWidth -and $presets[$i].Height -eq $cfg.TargetHeight) {
            $matchedPreset = $i
            break
        }
    }
    $PresetCombo.SelectedIndex = $matchedPreset

    $matchedHz = 0
    for ($i = 0; $i -lt $refreshOptions.Count; $i++) {
        if ($refreshOptions[$i].Hz -eq $cfg.MaxRefreshHz) {
            $matchedHz = $i
            break
        }
    }
    $RefreshCombo.SelectedIndex = $matchedHz
}

function New-Brush([string]$hex) {
    return ([System.Windows.Media.BrushConverter]::new()).ConvertFromString($hex)
}

function Refresh-Status {
    $running = Test-WatcherRunning
    if ($running) {
        $WatcherStatusText.Text = 'Running'
        $WatcherStatusText.Foreground = New-Brush '#4ADE80'
    } else {
        $WatcherStatusText.Text = 'Stopped'
        $WatcherStatusText.Foreground = New-Brush '#F87171'
    }

    $startup = Get-StartupRegistrationStatus
    $StartupStatusText.Text = $startup
    $StartupStatusText.Foreground = if ($startup.StartsWith('Enabled')) { New-Brush '#4ADE80' } else { New-Brush '#FBBF24' }

    try {
        $cfg = Read-UiConfig
    } catch {
        $cfg = Get-ValorantConfig
    }

    try {
        $plan = [ValorantResolutionMode]::GetPlan(
            [uint32]$cfg.TargetWidth, [uint32]$cfg.TargetHeight,
            [uint32]$cfg.GuideWidth, [uint32]$cfg.GuideHeight,
            [bool]$cfg.UseStartupGuide, [uint32]$cfg.MaxRefreshHz
        )
        $DisplayStatusText.Text = "$($plan.Device) — $($plan.Desktop)"
        if ($plan.Target) {
            $guideNote = if ($plan.Guide) { " (guide: $($plan.Guide))" } else { '' }
            $TargetStatusText.Text = "Ready: $($plan.Target)$guideNote"
            $TargetStatusText.Foreground = New-Brush '#4ADE80'
        } else {
            $TargetStatusText.Text = "$($cfg.TargetWidth)x$($cfg.TargetHeight) not listed by Windows"
            $TargetStatusText.Foreground = New-Brush '#FBBF24'
        }
    } catch {
        $DisplayStatusText.Text = 'Unavailable'
        $TargetStatusText.Text = $_.Exception.Message
        $TargetStatusText.Foreground = New-Brush '#F87171'
    }
}

$PresetCombo.Add_SelectionChanged({
    $idx = $PresetCombo.SelectedIndex
    if ($idx -ge 0 -and $idx -lt $presets.Count) {
        $p = $presets[$idx]
        if ($p.Width -gt 0 -and $p.Height -gt 0) {
            $WidthBox.Text = [string]$p.Width
            $HeightBox.Text = [string]$p.Height
            $WidthBox.IsEnabled = $false
            $HeightBox.IsEnabled = $false
        } else {
            $WidthBox.IsEnabled = $true
            $HeightBox.IsEnabled = $true
        }
    }
})

$RefreshBtn.Add_Click({
    Refresh-Status
    if (Test-Path -LiteralPath $logPath) {
        $tail = Get-Content -LiteralPath $logPath -Tail 8 -ErrorAction SilentlyContinue
        if ($tail) {
            Append-Log ('--- Recent watcher log ---' + "`r`n" + ($tail -join "`r`n"))
        }
    } else {
        Append-Log 'Status refreshed.'
    }
})

$SaveSettingsBtn.Add_Click({
    try {
        $cfg = Read-UiConfig
        Save-ValorantConfig -Config $cfg -Path $localConfigPath
        if (Test-Path -LiteralPath $installDir) {
            Save-ValorantConfig -Config $cfg -Path $installConfigPath
        }
        Append-Log "Saved settings: $($cfg.TargetWidth)x$($cfg.TargetHeight), MaxHz=$($cfg.MaxRefreshHz), Startup=$($cfg.RunAtStartup), Guide=$($cfg.UseStartupGuide), Sync=$($cfg.SyncAccountSettings)."
        if (Test-WatcherRunning) {
            Append-Log 'Note: Click "Install & Start" to restart the running watcher with the updated settings.'
        }
        Refresh-Status
    } catch {
        Append-Log "ERROR: $($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, 'Invalid Settings', 'OK', 'Warning') | Out-Null
    }
})

$PreviewBtn.Add_Click({
    try {
        $cfg = Read-UiConfig
        $plan = [ValorantResolutionMode]::GetPlan(
            [uint32]$cfg.TargetWidth, [uint32]$cfg.TargetHeight,
            [uint32]$cfg.GuideWidth, [uint32]$cfg.GuideHeight,
            [bool]$cfg.UseStartupGuide, [uint32]$cfg.MaxRefreshHz
        )
        Append-Log "Primary display: $($plan.Device) | Current: $($plan.Desktop)"
        if ($plan.Monitors -and $plan.Monitors.Length -gt 0) {
            Append-Log ('Monitors: ' + ($plan.Monitors -join ', '))
        }
        if ($plan.Target) {
            Append-Log "Selected game mode: $($plan.Target)"
            if ($plan.Guide) { Append-Log "Startup guide mode: $($plan.Guide)" }
        } else {
            Append-Log "WARNING: $($cfg.TargetWidth)x$($cfg.TargetHeight) is not exposed by Windows on $($plan.Device)."
            Append-Log 'Add it in NVIDIA Control Panel / AMD Adrenalin / CRU and enable GPU Scaling (Full Panel).'
        }
        $avail = [ValorantResolutionMode]::ListSupportedResolutions([uint32]$cfg.MaxRefreshHz)
        if ($avail -and $avail.Length -gt 0) {
            Append-Log ('Available Windows modes: ' + ($avail -join ', '))
        }
        Refresh-Status
    } catch {
        Append-Log "ERROR: $($_.Exception.Message)"
    }
})

$InstallBtn.Add_Click({
    try {
        $cfg = Read-UiConfig
        Save-ValorantConfig -Config $cfg -Path $localConfigPath
        Append-Log "Installing VALORANT True Stretched ($($cfg.TargetWidth)x$($cfg.TargetHeight))..."
        $installer = Join-Path $PSScriptRoot 'Install-ValorantResolution.ps1'
        $installParams = @{ ConfigPath = $localConfigPath }
        if (!$cfg.RunAtStartup) { $installParams['NoStartup'] = $true }
        $out = & $installer @installParams 2>&1
        foreach ($line in @($out)) { Append-Log ([string]$line) }
        Refresh-Status
    } catch {
        Append-Log "INSTALL ERROR: $($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, 'Install Failed', 'OK', 'Error') | Out-Null
    }
})

$UninstallBtn.Add_Click({
    try {
        Append-Log 'Stopping watcher and removing startup registration...'
        $uninstaller = Join-Path $PSScriptRoot 'Remove-ValorantResolution.ps1'
        $out = & $uninstaller 2>&1
        foreach ($line in @($out)) { Append-Log ([string]$line) }
        Refresh-Status
    } catch {
        Append-Log "UNINSTALL ERROR: $($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, 'Uninstall Failed', 'OK', 'Error') | Out-Null
    }
})

$RestoreDesktopBtn.Add_Click({
    try {
        $results = @(Restore-ValorantDesktopRecords $installDir)
        if ($results.Count -eq 0) {
            Append-Log 'No pending desktop resolution records to restore.'
        } else {
            foreach ($r in $results) {
                if (!$r.Error) { Append-Log "Restored $($r.Device) to $($r.Desktop)." }
                else { Append-Log "Could not restore $($r.Device): $($r.Error)" }
            }
        }
        Refresh-Status
    } catch {
        Append-Log "RESTORE ERROR: $($_.Exception.Message)"
    }
})

$RestoreBackupsBtn.Add_Click({
    try {
        $confirm = [System.Windows.MessageBox]::Show(
            'This will stop the watcher, remove auto-startup, and restore your original backed-up VALORANT GameUserSettings.ini files. Make sure VALORANT is closed. Continue?',
            'Restore VALORANT Backups', 'YesNo', 'Question'
        )
        if ($confirm -ne 'Yes') { return }
        $uninstaller = Join-Path $PSScriptRoot 'Remove-ValorantResolution.ps1'
        $out = & $uninstaller -RestoreAccountBackups 2>&1
        foreach ($line in @($out)) { Append-Log ([string]$line) }
        Refresh-Status
    } catch {
        Append-Log "BACKUP RESTORE ERROR: $($_.Exception.Message)"
    }
})

$OpenFolderBtn.Add_Click({
    try {
        New-Item -ItemType Directory -Path $installDir -Force | Out-Null
        Start-Process explorer.exe $installDir
    } catch {
        Append-Log "Could not open folder: $($_.Exception.Message)"
    }
})

Load-ConfigIntoUi
Refresh-Status
Append-Log 'Ready. Choose your resolution, enable startup if desired, and click "Install & Start".'
[void]$window.ShowDialog()
