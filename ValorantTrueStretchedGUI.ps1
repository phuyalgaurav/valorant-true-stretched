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

$presets = @(
    @{ Label = '1280 x 960  (Recommended)'; Width = 1280; Height = 960 }
    @{ Label = '1440 x 1080 (Sharp 4:3)';   Width = 1440; Height = 1080 }
    @{ Label = '1280 x 1024 (5:4)';         Width = 1280; Height = 1024 }
    @{ Label = '1152 x 864  (4:3)';         Width = 1152; Height = 864 }
    @{ Label = '1024 x 768  (4:3)';         Width = 1024; Height = 768 }
    @{ Label = 'Custom...';                 Width = 0;    Height = 0 }
)

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="VALORANT True Stretched"
        Width="430" SizeToContent="Height" ResizeMode="CanMinimize"
        WindowStartupLocation="CenterScreen"
        Background="#0F1923" Foreground="#ECE8E1"
        FontFamily="Segoe UI">
    <Window.Resources>
        <Style x:Key="PrimaryButton" TargetType="Button">
            <Setter Property="Background" Value="#FF4655"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="Height" Value="42"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="6">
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
            <Setter Property="Background" Value="#1E2D3D"/>
            <Setter Property="Foreground" Value="#D4E0EC"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Height" Value="36"/>
            <Setter Property="BorderBrush" Value="#2F4358"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#293C50"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="LinkButton" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#8FA3B8"/>
            <Setter Property="FontSize" Value="11.5"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <TextBlock x:Name="Txt" Text="{TemplateBinding Content}" Foreground="{TemplateBinding Foreground}"/>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Txt" Property="Foreground" Value="#ECE8E1"/>
                                <Setter TargetName="Txt" Property="TextDecorations" Value="Underline"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <StackPanel Margin="24,22,24,20">
        <!-- Title -->
        <TextBlock Text="VALORANT TRUE STRETCHED" FontSize="19" FontWeight="Bold" Foreground="#FF4655" HorizontalAlignment="Center"/>

        <!-- Simple Status Pill -->
        <Border x:Name="StatusPill" Background="#1A2634" BorderBrush="#2A3B4D" BorderThickness="1" CornerRadius="14"
                Padding="14,6" Margin="0,12,0,6" HorizontalAlignment="Center">
            <TextBlock x:Name="StatusBadgeText" Text="Checking status..." FontSize="12.5" FontWeight="SemiBold"/>
        </Border>
        <TextBlock x:Name="DisplayInfoText" Text="Detecting primary display..." FontSize="11.5" Foreground="#9FB0C2"
                   HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,0,0,18"/>

        <!-- Controls Card -->
        <Border Background="#1A2634" BorderBrush="#2A3B4D" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,16">
            <StackPanel>
                <TextBlock Text="Stretched Resolution" FontSize="12" FontWeight="SemiBold" Foreground="#C4D1DE" Margin="0,0,0,6"/>
                <ComboBox x:Name="PresetCombo" Height="34" Padding="10,6" Background="#ECE8E1" Foreground="#0F1923" FontSize="13"/>

                <!-- Hidden unless "Custom..." is selected -->
                <Grid x:Name="CustomResGrid" Visibility="Collapsed" Margin="0,10,0,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="10"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel Grid.Column="0">
                        <TextBlock Text="Width" FontSize="11.5" Foreground="#9FB0C2" Margin="0,0,0,3"/>
                        <TextBox x:Name="WidthBox" Height="30" Padding="8,4" Background="#ECE8E1" Foreground="#0F1923" FontSize="13"/>
                    </StackPanel>
                    <StackPanel Grid.Column="2">
                        <TextBlock Text="Height" FontSize="11.5" Foreground="#9FB0C2" Margin="0,0,0,3"/>
                        <TextBox x:Name="HeightBox" Height="30" Padding="8,4" Background="#ECE8E1" Foreground="#0F1923" FontSize="13"/>
                    </StackPanel>
                </Grid>

                <CheckBox x:Name="RunAtStartupCheck" Content="Run automatically on Windows startup"
                          Foreground="#ECE8E1" FontSize="12.5" Margin="0,14,0,0"/>
            </StackPanel>
        </Border>

        <!-- Primary & Secondary Actions -->
        <Button x:Name="EnableBtn" Content="Enable True Stretched" Style="{StaticResource PrimaryButton}" Margin="0,0,0,8"/>
        <Button x:Name="DisableBtn" Content="Turn Off &amp; Uninstall" Style="{StaticResource SecondaryButton}"/>

        <!-- Feedback Line -->
        <TextBlock x:Name="FeedbackText" Text="Switches automatically when VALORANT opens and restores on exit."
                   FontSize="11.5" Foreground="#9FB0C2" TextWrapping="Wrap" TextAlignment="Center" Margin="0,14,0,10"/>

        <!-- Subtle Footer Links -->
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Center">
            <Button x:Name="RestoreDesktopLink" Content="Restore Desktop" Style="{StaticResource LinkButton}"/>
            <TextBlock Text="  •  " Foreground="#4A5D70" FontSize="11.5"/>
            <Button x:Name="OpenLogsLink" Content="Open Logs" Style="{StaticResource LinkButton}"/>
            <TextBlock Text="  •  " Foreground="#4A5D70" FontSize="11.5"/>
            <Button x:Name="RefreshLink" Content="Refresh" Style="{StaticResource LinkButton}"/>
        </StackPanel>
    </StackPanel>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$StatusBadgeText    = $window.FindName('StatusBadgeText')
$DisplayInfoText    = $window.FindName('DisplayInfoText')
$PresetCombo        = $window.FindName('PresetCombo')
$CustomResGrid      = $window.FindName('CustomResGrid')
$WidthBox           = $window.FindName('WidthBox')
$HeightBox          = $window.FindName('HeightBox')
$RunAtStartupCheck  = $window.FindName('RunAtStartupCheck')
$EnableBtn          = $window.FindName('EnableBtn')
$DisableBtn         = $window.FindName('DisableBtn')
$FeedbackText       = $window.FindName('FeedbackText')
$RestoreDesktopLink = $window.FindName('RestoreDesktopLink')
$OpenLogsLink       = $window.FindName('OpenLogsLink')
$RefreshLink        = $window.FindName('RefreshLink')

foreach ($p in $presets) { $PresetCombo.Items.Add($p.Label) | Out-Null }

function New-Brush([string]$hex) {
    return ([System.Windows.Media.BrushConverter]::new()).ConvertFromString($hex)
}

function Set-Feedback([string]$text, [string]$color = '#9FB0C2') {
    $FeedbackText.Text = $text
    $FeedbackText.Foreground = New-Brush $color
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

function Test-StartupEnabled {
    try {
        $t = Get-ScheduledTask -TaskName 'VALORANT True Stretched' -ErrorAction SilentlyContinue
        if ($t -and $t.State -ne 'Disabled') { return $true }
    } catch {}
    $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'VALORANT True Stretched.lnk'
    return (Test-Path -LiteralPath $lnk)
}

function Read-UiConfig {
    $existing = Get-ValorantConfig
    $w = 0; $h = 0
    if (![int]::TryParse($WidthBox.Text.Trim(), [ref]$w) -or $w -lt 320 -or $w -gt 7680) {
        throw 'Enter a valid width between 320 and 7680.'
    }
    if (![int]::TryParse($HeightBox.Text.Trim(), [ref]$h) -or $h -lt 240 -or $h -gt 4320) {
        throw 'Enter a valid height between 240 and 4320.'
    }
    return [pscustomobject]@{
        TargetWidth         = $w
        TargetHeight        = $h
        GuideWidth          = $existing.GuideWidth
        GuideHeight         = $existing.GuideHeight
        UseStartupGuide     = [bool]$existing.UseStartupGuide
        MaxRefreshHz        = [int]$existing.MaxRefreshHz
        SyncAccountSettings = [bool]$existing.SyncAccountSettings
        RunAtStartup        = [bool]$RunAtStartupCheck.IsChecked
    }
}

function Load-ConfigIntoUi {
    $cfg = Get-ValorantConfig
    $WidthBox.Text = [string]$cfg.TargetWidth
    $HeightBox.Text = [string]$cfg.TargetHeight
    $RunAtStartupCheck.IsChecked = [bool]$cfg.RunAtStartup

    $matched = $presets.Count - 1
    for ($i = 0; $i -lt $presets.Count; $i++) {
        if ($presets[$i].Width -eq $cfg.TargetWidth -and $presets[$i].Height -eq $cfg.TargetHeight) {
            $matched = $i
            break
        }
    }
    $PresetCombo.SelectedIndex = $matched
}

function Refresh-Status {
    $running = Test-WatcherRunning
    $startup = Test-StartupEnabled

    if ($running) {
        $startupNote = if ($startup) { 'Auto-startup ON' } else { 'Auto-startup OFF' }
        $StatusBadgeText.Text = "●  Active  •  $startupNote"
        $StatusBadgeText.Foreground = New-Brush '#4ADE80'
        $EnableBtn.Content = 'Apply & Restart'
    } else {
        $StatusBadgeText.Text = '●  Not Running'
        $StatusBadgeText.Foreground = New-Brush '#9FB0C2'
        $EnableBtn.Content = 'Enable True Stretched'
    }

    try { $cfg = Read-UiConfig } catch { $cfg = Get-ValorantConfig }

    try {
        $plan = [ValorantResolutionMode]::GetPlan(
            [uint32]$cfg.TargetWidth, [uint32]$cfg.TargetHeight,
            [uint32]$cfg.GuideWidth, [uint32]$cfg.GuideHeight,
            [bool]$cfg.UseStartupGuide, [uint32]$cfg.MaxRefreshHz
        )
        if ($plan.Target) {
            $DisplayInfoText.Text = "Display ready: $($plan.Desktop)  →  $($plan.Target)"
            $DisplayInfoText.Foreground = New-Brush '#9FB0C2'
        } else {
            $DisplayInfoText.Text = "$($cfg.TargetWidth)x$($cfg.TargetHeight) not found — add it in NVIDIA / AMD / CRU first."
            $DisplayInfoText.Foreground = New-Brush '#FBBF24'
        }
    } catch {
        $DisplayInfoText.Text = $_.Exception.Message
        $DisplayInfoText.Foreground = New-Brush '#F87171'
    }
}

$PresetCombo.Add_SelectionChanged({
    $idx = $PresetCombo.SelectedIndex
    if ($idx -ge 0 -and $idx -lt $presets.Count) {
        $p = $presets[$idx]
        if ($p.Width -gt 0 -and $p.Height -gt 0) {
            $WidthBox.Text = [string]$p.Width
            $HeightBox.Text = [string]$p.Height
            $CustomResGrid.Visibility = 'Collapsed'
        } else {
            $CustomResGrid.Visibility = 'Visible'
        }
        Refresh-Status
    }
})

$EnableBtn.Add_Click({
    try {
        $cfg = Read-UiConfig
        Save-ValorantConfig -Config $cfg -Path $localConfigPath
        $installer = Join-Path $PSScriptRoot 'Install-ValorantResolution.ps1'
        $installParams = @{ ConfigPath = $localConfigPath }
        if (!$cfg.RunAtStartup) { $installParams['NoStartup'] = $true }
        $out = & $installer @installParams 2>&1
        $summary = (@($out) | Select-Object -Last 1)
        Set-Feedback ([string]$summary) '#4ADE80'
        Refresh-Status
    } catch {
        Set-Feedback $_.Exception.Message '#F87171'
        [System.Windows.MessageBox]::Show($_.Exception.Message, 'Could Not Enable', 'OK', 'Warning') | Out-Null
    }
})

$DisableBtn.Add_Click({
    try {
        $uninstaller = Join-Path $PSScriptRoot 'Remove-ValorantResolution.ps1'
        & $uninstaller | Out-Null
        Set-Feedback 'Stopped watcher and disabled Windows startup.' '#ECE8E1'
        Refresh-Status
    } catch {
        Set-Feedback $_.Exception.Message '#F87171'
        [System.Windows.MessageBox]::Show($_.Exception.Message, 'Could Not Uninstall', 'OK', 'Error') | Out-Null
    }
})

$RestoreDesktopLink.Add_Click({
    try {
        $results = @(Restore-ValorantDesktopRecords $installDir)
        if ($results.Count -eq 0) {
            Set-Feedback 'Desktop is already at its normal resolution.' '#9FB0C2'
        } else {
            Set-Feedback 'Desktop resolution restored.' '#4ADE80'
        }
        Refresh-Status
    } catch {
        Set-Feedback $_.Exception.Message '#F87171'
    }
})

$OpenLogsLink.Add_Click({
    try {
        New-Item -ItemType Directory -Path $installDir -Force | Out-Null
        Start-Process explorer.exe $installDir
    } catch {
        Set-Feedback $_.Exception.Message '#F87171'
    }
})

$RefreshLink.Add_Click({
    Refresh-Status
    Set-Feedback 'Status refreshed.' '#9FB0C2'
})

Load-ConfigIntoUi
Refresh-Status
[void]$window.ShowDialog()
