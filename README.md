# VALORANT True Stretched (`1280x960`)

Automatic Windows display-mode watcher for running VALORANT at **1280×960 true stretched** on your primary monitor, with automatic desktop restoration when the game exits.

## How It Works

- **Automatic switching on launch:** Detects `VALORANT-Win64-Shipping` and selects the highest refresh rate Windows validates at `1280x960` on the primary display (skipping the launch if `1280x960` is unavailable).
- **Startup guide transition:** On displays where Windows validates `1280x882`, starts at `1280x882` and switches to `1280x960` 5 seconds after VALORANT's log reports `MainMenu` or `InGame`. Otherwise applies `1280x960` directly and re-verifies once the game settles.
- **Monitor safety:** Caps Dell SE2417HG (and unidentified 60 Hz-only displays) at 60 Hz so invalid 75 Hz timings are not applied. Ignores secondary monitors and does not switch on `Alt+Tab`.
- **Automatic desktop restoration:** Persists the original desktop mode per display identity and restores it automatically when VALORANT exits (even if you changed primary displays mid-session).
- **Account config sync:** While VALORANT is closed, updates `GameUserSettings.ini` across Riot account profiles (backing up original files first) to use Fill (`bShouldLetterbox=False`) and the startup resolution without touching sensitivity, crosshair, or graphics settings.

## Files

| File | Description |
| --- | --- |
| `Install-ValorantResolution.ps1` | Installs scripts to `%LOCALAPPDATA%\Codex\ValorantResolution` and registers the per-user scheduled task |
| `Remove-ValorantResolution.ps1` | Unregisters the scheduled task and gracefully stops the watcher (restoring desktop resolution) |
| `ValorantResolution.ps1` | Main watcher loop (`-CheckOnly` previews display plan without changing modes) |
| `ValorantDisplayMode.ps1` | Win32 `EnumDisplaySettingsW` / `ChangeDisplaySettingsExW` / `QueryDisplayConfig` mode selection and application |
| `ValorantAccountSettings.ps1` | Safe atomic `GameUserSettings.ini` updates and backups across Riot profiles |
| `ValorantDesktopRecovery.ps1` | Persists and restores pending original desktop display modes |
| `ValorantGameFlow.ps1` | Incremental reader for `ShooterGame.log` (`LogGameFlowStateManager`) |
| `ValorantLaunchSequence.ps1` | Launch, guide-window, target-check, and exit state machine |
| `ValorantResolutionLauncher.cs` | Optional C# wrapper source for launching the watcher without a console window |

## Installation

1. Make sure your gaming monitor is set as the **Windows main display** and your GPU driver has **GPU scaling / Full panel** enabled with `1280x960` available.
2. Close VALORANT.
3. From a standard Windows PowerShell window in this directory, run:

```powershell
.\Install-ValorantResolution.ps1
```

This installs the watcher into `%LOCALAPPDATA%\Codex\ValorantResolution` and registers the `Codex VALORANT Resolution` scheduled task (starts at sign-in with 1-minute recovery and `IgnoreNew` duplicate protection).

## Preview Mode (Dry Run)

To see which display, refresh rate, and startup guide mode the watcher will choose without changing your screen:

```powershell
.\ValorantResolution.ps1 -CheckOnly
```

## Uninstall

To disable automatic switching and restore your desktop resolution:

```powershell
.\Remove-ValorantResolution.ps1
```

Installed files, logs (`status.log`), and config backups (`AccountBackups`) remain in `%LOCALAPPDATA%\Codex\ValorantResolution` for inspection.
