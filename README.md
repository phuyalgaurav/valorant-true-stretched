# VALORANT True Stretched

Automatic Windows display-resolution switcher for playing **VALORANT in True Stretched** (default `1280x960`, or any custom resolution like `1440x1080`, `1280x1024`, `1152x864`, `1024x768`) with a **built-in GUI**, **automatic Windows startup**, and **safe desktop recovery** when the game closes.

- **Works on Windows 10 & Windows 11** — zero external dependencies (uses built-in Windows PowerShell + WPF + Win32 display APIs).
- **No game memory editing or DLL injection** — only changes Windows display mode via standard `ChangeDisplaySettingsExW` and syncs standard `GameUserSettings.ini` display settings while VALORANT is closed.
- **Zero console flashes** — installs a hidden native launcher (`.NET` winexe with automatic `wscript` VBScript fallback).

---

## Quick Start (GUI — Easiest)

1. Click **Code → Download ZIP** (or `git clone https://github.com/phuyalgaurav/valorant-true-stretched.git`) and extract the folder anywhere you like.
2. Make sure **VALORANT is closed**.
3. Double-click **`Start-GUI.bat`**.
   > If Windows SmartScreen asks *"Windows protected your PC"*, click **More info → Run anyway**.
4. In the GUI:
   - Pick your stretched resolution preset (e.g. **`1280 x 960`**) or choose **Custom...**.
   - Click **Preview Display Modes** to verify Windows detects the resolution and refresh rate on your primary monitor.
   - Keep **`Run automatically on every Windows startup`** checked.
   - Click **Install & Start**.

![VALORANT True Stretched GUI](docs/images/gui-setup.jpg)

That's it — you can close the GUI. The background watcher now starts automatically every time you sign in to Windows, switches to true stretched whenever you launch VALORANT, and restores your normal desktop resolution as soon as VALORANT exits.

---

## Step 1: GPU Scaling & Custom Resolution Setup (All GPUs)

This tool switches Windows to an existing display mode on your **primary monitor** (it does not create driver timings itself). To avoid black bars and make sure `1280x960` (or your chosen resolution) is available:

![NVIDIA Control Panel and AMD Adrenalin GPU Scaling Settings](docs/images/gpu-scaling-guide.jpg)

### NVIDIA
1. Open **NVIDIA Control Panel**.
2. Go to **Display → Adjust desktop size and position**:
   - Select your gaming monitor.
   - Scaling mode: **Full-screen**.
   - Perform scaling on: **GPU**.
   - Check **Override the scaling mode set by games and programs**.
   - Click **Apply**.
3. If `1280x960` is not listed when you click **Preview Display Modes** in the GUI:
   - Go to **Display → Change resolution → Customize... → Create Custom Resolution...**
   - Enter **Horizontal pixels:** `1280`, **Vertical lines:** `960`, and your monitor's refresh rate → **Test** → **Save**.

### AMD
1. Open **AMD Software: Adrenalin Edition**.
2. Go to **Gaming → Display**:
   - Turn **GPU Scaling** → **Enabled**.
   - Set **Scaling Mode** → **Full Panel**.
3. If `1280x960` is not listed:
   - Click **Custom Resolutions → Create New**, set `1280 x 960` (and optionally `1280 x 882` for the startup guide) at your monitor's refresh rate, and save.

### Intel (Laptops / Integrated Graphics)
1. Open **Intel Graphics Command Center** (or **Intel Graphics Software**).
2. Go to **Display → General**:
   - Set **Scale** → **Stretched**.
3. If your resolution isn't listed, create it in **Custom** resolution settings (or use CRU below).

### Laptops / Monitors Missing `1280x960` (CRU)
If your GPU control panel hides custom resolutions (common on some laptops or HDMI monitors):
1. Download **CRU (Custom Resolution Utility)**, select your primary monitor, and add `1280x960` under **Detailed resolutions** or **Standard resolutions**.
2. Run `restart64.exe` (included with CRU) or reboot Windows.
3. Click **Preview Display Modes** in `Start-GUI.bat` to confirm Windows now lists `1280x960`.

---

## Step 2: Running Automatically on Every Windows Startup

![Launching Start-GUI.bat and Verifying Automatic Windows Startup](docs/images/windows-startup-guide.jpg)

### Method 1: Automatic Setup (Recommended — Built In)
When you check **`Run automatically on every Windows startup`** in `Start-GUI.bat` and click **Install & Start** (or double-click `Install.bat`):

1. Scripts are installed to `%LOCALAPPDATA%\ValorantTrueStretched` and automatically unblocked (`Unblock-File`).
2. A silent launcher is created (`ValorantResolutionLauncher.exe` via Windows' built-in `.NET` compiler, or `Launch-Hidden.vbs` via `wscript.exe` as an automatic fallback) so **no black PowerShell window flashes**.
3. A per-user Windows Scheduled Task named **`VALORANT True Stretched`** is registered (**no Administrator rights required**):
   - **At sign-in:** Starts automatically whenever you log in to Windows.
   - **1-minute watchdog recovery:** Checks every minute and restarts the watcher if it ever crashed or was terminated (`IgnoreNew` + a named mutex ensure only one instance ever runs).
4. If Task Scheduler is disabled or restricted by policy on your PC, the installer **automatically falls back** to creating a shortcut in your Windows Startup folder (`%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\VALORANT True Stretched.lnk`).

### Method 2: Manual Startup Setup (Optional)

If you prefer to configure startup yourself:

#### Option A — Windows Startup Folder
1. Install the files without startup:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Install-ValorantResolution.ps1 -NoStartup
   ```
2. Press **`Win + R`**, type `shell:startup`, and press **Enter**.
3. Right-click inside the Startup folder → **New → Shortcut**.
4. For the location, enter:
   ```text
   wscript.exe //B //Nologo "%LOCALAPPDATA%\ValorantTrueStretched\Launch-Hidden.vbs"
   ```
   *(Or point directly to `%LOCALAPPDATA%\ValorantTrueStretched\ValorantResolutionLauncher.exe` if compiled.)*
5. Name it `VALORANT True Stretched` and click **Finish**.

#### Option B — Windows Task Scheduler (`taskschd.msc`)
1. Press **`Win + R`**, type `taskschd.msc`, and press **Enter**.
2. Click **Create Task...** (General tab: Name = `VALORANT True Stretched`, select **Run only when user is logged on**).
3. **Triggers tab → New...** → Begin the task: **At log on** (Specific user: your account).
4. **Actions tab → New...** → Action: **Start a program**:
   - Program/script: `wscript.exe`
   - Add arguments: `//B //Nologo "%LOCALAPPDATA%\ValorantTrueStretched\Launch-Hidden.vbs"`
5. **Settings tab**: Uncheck *Stop the task if it runs longer than...*, and set *If the task is already running* to **Do not start a new instance**.
6. Click **OK**.

### Verifying Startup After Reboot
- Open **`Start-GUI.bat`** → check that **WATCHER STATUS** says **`Running`** and **WINDOWS STARTUP** says **`Enabled (Task Scheduler)`** or **`Enabled (Startup Folder)`**.
- Or open `%LOCALAPPDATA%\ValorantTrueStretched\status.log` to see the timestamped startup and switch events.

---

## Uninstalling / Disabling Startup

- **Via GUI:** Double-click **`Start-GUI.bat`** → click **Stop & Uninstall** (or **Restore VALORANT Backups** to also restore your original `GameUserSettings.ini` files).
- **Via One-Click Batch File:** Double-click **`Uninstall.bat`**.
- **Via PowerShell (complete cleanup including logs & backups):**
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\Remove-ValorantResolution.ps1 -RestoreAccountBackups -PurgeData
  ```

---

## CLI / PowerShell Usage (Advanced)

All scripts work directly from PowerShell without opening the GUI:

```powershell
# Preview detected display, supported modes, and refresh rate without changing anything
powershell -ExecutionPolicy Bypass -File .\ValorantResolution.ps1 -CheckOnly

# Install with default 1280x960 + auto-startup
powershell -ExecutionPolicy Bypass -File .\Install-ValorantResolution.ps1

# Install with a custom resolution and refresh rate limit (e.g. 1440x1080 capped at 144 Hz)
powershell -ExecutionPolicy Bypass -File .\Install-ValorantResolution.ps1 -TargetWidth 1440 -TargetHeight 1080 -MaxRefreshHz 144

# Install without Windows startup registration
powershell -ExecutionPolicy Bypass -File .\Install-ValorantResolution.ps1 -NoStartup

# Manually restore desktop resolution from any pending recovery record
powershell -ExecutionPolicy Bypass -File .\ValorantResolution.ps1 -RestoreNow

# Uninstall and restore original VALORANT GameUserSettings.ini backups
powershell -ExecutionPolicy Bypass -File .\Remove-ValorantResolution.ps1 -RestoreAccountBackups
```

### Configuration File (`config.json`)
Settings are stored in `%LOCALAPPDATA%\ValorantTrueStretched\config.json`:

```json
{
  "TargetWidth": 1280,
  "TargetHeight": 960,
  "GuideWidth": 1280,
  "GuideHeight": 882,
  "UseStartupGuide": true,
  "MaxRefreshHz": 0,
  "SyncAccountSettings": true,
  "RunAtStartup": true
}
```

- `MaxRefreshHz: 0` automatically picks the highest refresh rate Windows validates for the chosen resolution (with a built-in 60 Hz safety cap for Dell SE2417HG and unidentified 60 Hz-only displays).

---

## How It Works

1. **Primary display detection:** Always targets your current Windows main display at launch (secondary displays are left untouched, and `Alt+Tab` does not trigger switches).
2. **Startup guide transition:** If `UseStartupGuide` is enabled and Windows validates `1280x882` on your monitor, the watcher starts VALORANT in `1280x882` and switches to your final stretched resolution (`1280x960`) 5 seconds after `ShooterGame.log` enters `MainMenu` or `InGame`. If `1280x882` isn't available, it applies your target resolution directly and re-verifies once the game loads.
3. **Automatic `GameUserSettings.ini` sync:** While VALORANT is closed, backs up original configs to `%LOCALAPPDATA%\ValorantTrueStretched\AccountBackups` and sets `FullscreenMode=1` (Windowed Fullscreen), `bShouldLetterbox=False` (Fill), and the startup resolution across all Riot account profiles—without altering sensitivity, crosshair, or graphics settings.
4. **Crash-safe desktop recovery:** Before switching, saves your original display mode (resolution, color depth, refresh rate, display identity) to `pending-desktop-*.json` and restores it automatically when VALORANT exits—even if you switched primary displays or the watcher restarted mid-session.

---

## Files

| File | Purpose |
| --- | --- |
| `Start-GUI.bat` | Double-click launcher for the dark-mode WPF GUI (bypasses ExecutionPolicy) |
| `Install.bat` / `Uninstall.bat` | One-click CLI install and uninstall wrappers |
| `ValorantTrueStretchedGUI.ps1` | WPF graphical interface for configuration, startup management, display checks, and logs |
| `Install-ValorantResolution.ps1` | Copies scripts to `%LOCALAPPDATA%\ValorantTrueStretched`, builds hidden launcher, registers startup |
| `Remove-ValorantResolution.ps1` | Removes startup task/shortcut, stops watcher, restores desktop & optional config backups |
| `ValorantResolution.ps1` | Main background watcher daemon (`-CheckOnly`, `-DeferCurrentGame`, `-RestoreNow`) |
| `ValorantConfig.ps1` | Shared `config.json` loader/saver with safe defaults |
| `ValorantDisplayMode.ps1` | Win32 display enumeration, validation (`CDS_TEST`), and mode switching |
| `ValorantAccountSettings.ps1` | Atomic `GameUserSettings.ini` sync and backup/restore across Riot accounts |
| `ValorantDesktopRecovery.ps1` | Persists and restores original desktop modes per display identity |
| `ValorantGameFlow.ps1` | Incremental bounded reader for VALORANT's `ShooterGame.log` |
| `ValorantLaunchSequence.ps1` | Launch, guide-window, target-recheck, and exit confirmation state machine |
| `ValorantResolutionLauncher.cs` | Native silent `.NET` launcher source compiled automatically on install |
| `Launch-Hidden.vbs` | Zero-flash VBScript launcher fallback when `csc.exe` is unavailable |

---

## Troubleshooting

- **I still see black bars:** Verify **GPU Scaling = On** and **Scaling Mode = Full-screen / Full Panel / Stretched** in your GPU driver (see Step 1), and check that VALORANT Video settings show **Windowed Fullscreen** + **Fill** (restart VALORANT once if it was a brand-new Riot account).
- **Resolution shows as "not listed by Windows":** Add the resolution (e.g. `1280x960`) in NVIDIA Control Panel, AMD Adrenalin, Intel Graphics Command Center, or CRU, then click **Preview Display Modes** again.
- **VALORANT runs as Administrator:** Supported — the watcher handles access-denied `StartTime` checks gracefully while running as a standard user.
- **Desktop stuck on stretched after a crash/BSOD:** Open `Start-GUI.bat` and click **Restore Desktop Now**, or run `.\ValorantResolution.ps1 -RestoreNow`.
- **Multiple monitors:** Set the monitor you play VALORANT on as your **Windows Main Display** in *Settings → System → Display* before launching the game.
- **PowerShell says running scripts is disabled:** Always launch via `Start-GUI.bat`, `Install.bat`, or `powershell -ExecutionPolicy Bypass -File ...`.
