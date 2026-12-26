# NH Win Debloater

<p align="center">
  <a href="https://github.com/nadeemhaaju143/nh-win-debloater/releases/tag/v1.4.10"><img src="https://img.shields.io/badge/version-1.4.10-0EA5E9.svg" alt="Version 1.4.10"></a>
  <a href="https://microsoft.com/powershell"><img src="https://img.shields.io/badge/PowerShell-5.1%20%7C%207%2B-blue.svg" alt="PowerShell 5.1/7+"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow.svg" alt="License: MIT"></a>
  <a href="https://github.com/nadeemhaaju143/nh-win-debloater/wiki"><img src="https://img.shields.io/badge/docs-GitHub%20Wiki-10B981.svg" alt="GitHub Wiki"></a>
  <a href="https://nhdigital.shop"><img src="https://img.shields.io/badge/website-nhdigital.shop-38BDF8.svg" alt="nhdigital.shop"></a>
  <a href="https://rzp.io/rzp/nh-win-debloater"><img src="https://img.shields.io/badge/Support-One--Time%20Tip-F59E0B.svg" alt="One-Time Tip"></a>
  <a href="https://rzp.io/rzp/j9CGaaRR"><img src="https://img.shields.io/badge/Sponsor-₹199%2Fmo-EC4899.svg" alt="Monthly Supporter"></a>
</p>

<p align="center">
  <strong>Less Bloat. Better Windows. Built for pure performance, privacy, and full control.</strong><br>
  A modern, lightweight Windows 10 & 11 optimization assistant crafted with native Material Design 3 and Windows 11 Fluent UI.
</p>

---

## Overview

**NH Win Debloater** is an advanced open-source utility designed, architected, and maintained by **Mohammed Nadeem BM** (**NH Digital**). It removes pre-installed apps you choose, reduces diagnostic data, and turns off AI features, ads and suggestions in Windows. It installs no service, scheduled task or startup program of its own; only logs and undo data stay on the PC.

- 📖 **Comprehensive Documentation:** Full technical specifications, package lists, and rollback guides are available on the **[GitHub Wiki](https://github.com/nadeemhaaju143/nh-win-debloater/wiki)**.
- ☕ **Support Open-Source Engineering:** Support ongoing Windows update parity research, cloud test matrices, and development via **[One-Time Support Tip](https://rzp.io/rzp/nh-win-debloater)** or become a **[Monthly Supporter (₹199/mo)](https://rzp.io/rzp/j9CGaaRR)**.

---

## Performance & Resource Benchmarks

Measured with `v1.0.0` to `v1.2.0` on one clean Windows 11 Enterprise (x64) test machine. These numbers were not repeated with the current version, and your PC will give other results. The test compared resource use before debloating, after standard debloat (`v1.0.0`), after deep optimization (`v1.1.0`), and after **`v1.2.0`** (`Recommended Setup` with Event-Batching, Sysprep Hive & Zero-Leak Host):

| Benchmark Metric | Stock Windows Baseline (Before) | After v1.0.0 (`main`) | After v1.1.0 | After v1.2.0 (`Recommended Setup`) | Improvement (v1.1.0 → v1.2.0) | Total Optimization vs. Baseline |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **RAM In-Use (MB)** | **9,905.8 MB** | **9,225.8 MB** | **8,620.8 MB** | **8,565.8 MB** | **-55.0 MB RAM** | **-1,340.0 MB RAM** |
| **Memory Utilization (%)** | **61.5%** | **57.3%** | **53.5%** | **53.2%** | **-0.3%** | **-8.3%** |
| **Total RAM Freed (MB)** | — | +680.0 MB | +1,285.0 MB | **+1,340.0 MB** | **+55.0 MB extra** | **+1,340.0 MB reclaimed** |
| **Idle CPU Utilization (%)** | **10.5%** | **7.6%** | **4.6%** | **4.0%** | **-0.6% CPU** | **-6.5% CPU** |
| **Active Running Services** | **137** | **131** | **123** | **122** | **-1 services** | **-15 services** |
| **Running Background Processes** | **276** | **260** | **244** | **240** | **-4 processes** | **-36 background tasks** |

> Complete benchmark breakdowns and hardware configuration notes are available in **[docs/BENCHMARKS.md](docs/BENCHMARKS.md)**.

---

## User Interface & Experience

Built with Windows Presentation Foundation (WPF), without third-party files. Dark and light colours, English and Hindi; Kannada, Spanish and German cover the first page only. App names in the pictures are examples.

### 1. Start
Choose who it is for (everyone on this PC, only your account, only new accounts) and whether you want the **Recommended** selection or **Custom**.
![Start page](assets/screenshots/main-window.png)

### 2. Choose apps
Every app has a label (Safe, Your choice, Careful) and says what you lose with it. Only apps that are really on the PC can be ticked.
![List of apps](assets/screenshots/stage2-app-selection.png)

### 3. Choose settings
All settings are on one page, with search and drop-downs. The strip below says what a setting does and whether it changes the whole PC or an account. What Windows already has is marked **on**.
![Settings](assets/screenshots/tweak-dropdowns.png)

### 4. Review
Lists every app and setting before anything is changed. Items that need a second look come first. A trial run that changes nothing is possible here.
![Review page](assets/screenshots/review.png)

### 5. Undo and reinstall
Undo an earlier run completely or in part, with preview, and install removed apps again from the Microsoft Store.
![Undo page](assets/screenshots/restore-manager.png)

### 6. Preferences
![Preferences](assets/screenshots/preferences-modal.png)

---

## Usage

Works on Windows 10 and 11 with Windows PowerShell 5.1, which is part of Windows.

### Method 1: One-line launcher

Open **Windows PowerShell** and paste:

```powershell
irm https://nhdigital.shop/debloat | iex
```

*Short alias:*
```powershell
irm https://nhdigital.shop/w | iex
```

*Directly from GitHub:*
```powershell
irm https://raw.githubusercontent.com/nadeemhaaju143/nh-win-debloater/main/Get-NHWinDebloater.ps1 | iex
```

Always type `https://`. Without it, Windows PowerShell makes the first request unencrypted.

What happens:

1. Windows asks once for administrator rights. If you choose No, nothing is downloaded or changed.
2. The elevated window downloads the current `main` branch from GitHub into a new folder in `C:\ProgramData` that only administrators can change, and starts it.
3. When you close the program, that folder is deleted.

> [!NOTE]
> There is no published hash or signature for the download yet. It is protected by HTTPS only. If you want to read the code first, use Method 2.

> [!IMPORTANT]
> Say Yes with **your own** account. If another person's administrator password is typed into the Windows prompt, the tool runs as that person, and personal settings are changed there instead of in your account. The tool shows a warning in this case.

> [!TIP]
> **Undo:** every settings change is recorded with its old value *before* it is made, in `%LOCALAPPDATA%\NHWinDebloater\Sessions`. Open **Undo and reinstall** in the menu (`☰`) to undo a run. Removed apps are not reinstalled by undo; see [Reverting Changes](https://github.com/nadeemhaaju143/nh-win-debloater/wiki/Reverting-Changes).

#### Switches

```powershell
# Text menu instead of the window
& ([ScriptBlock]::Create((irm https://nhdigital.shop/debloat))) -CLI

# Preview only: shows the settings that the text menu would change. Needs no administrator rights
& ([ScriptBlock]::Create((irm https://nhdigital.shop/debloat))) -DryRun

# Unattended, from an administrator PowerShell window
& ([ScriptBlock]::Create((irm https://nhdigital.shop/debloat))) -Silent
```

`-Silent` applies the privacy settings and the system settings (suggested apps, lock screen tips, Game DVR, update sharing, Edge background mode, telemetry tasks, snap suggestions) for the signed-in account, the PC and new accounts. It **removes no apps**, asks nothing and does not restart Explorer. Sign out afterwards so that everything takes effect. If Windows cannot make a restore point, that is logged and the run continues, because all changes are recorded for undo.

| Exit code | Meaning |
| :---: | :--- |
| 0 | Done |
| 1 | Finished, but at least one change failed or was only partly made. See the log |
| 2 | Stopped before any change, for example no download or undo data could not be saved |
| 5 | No administrator rights |

In a deployment script, use the downloaded copy and read the exit code:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 -Silent
$LASTEXITCODE
```

### Method 2: Download and run offline

1. Download the repository as a ZIP file and extract all of it.
2. Double-click `Run.bat`. It asks for administrator rights.
3. Or start it from PowerShell; `-CLI`, `-DryRun` and `-Silent` work here too:
   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\run.ps1
   ```

Reinstalling apps needs an internet connection.

---

## What's New

See the [changelog](CHANGELOG.md).

---

## Features Overview

Details are in the **[GitHub Wiki](https://github.com/nadeemhaaju143/nh-win-debloater/wiki)**:

- **[Privacy](https://github.com/nadeemhaaju143/nh-win-debloater/wiki/Features):** diagnostic data at the lowest level your Windows edition allows, advertising ID, tailored experiences, activity history, web search in Start, telemetry tasks.
- **[AI features](https://github.com/nadeemhaaju143/nh-win-debloater/wiki/Features):** Copilot sidebar and app, Recall, Click to Do, AI in Edge, Paint and Notepad.
- **[Taskbar and File Explorer](https://github.com/nadeemhaaju143/nh-win-debloater/wiki/Features):** classic right-click menu, taskbar alignment, Widgets, Gallery, file extensions, compact view and more.
- **[Gaming and system](https://github.com/nadeemhaaju143/nh-win-debloater/wiki/Features):** Game DVR, update sharing, mouse acceleration, Sticky Keys prompt, Edge background mode, suggested apps, lock screen tips.
- **[App removal](https://github.com/nadeemhaaju143/nh-win-debloater/wiki/App-Removal):** Store apps, OneDrive and Copilot, for you, for everyone, or only for accounts created later. Every removal is checked afterwards. Normal desktop programs are not covered.
- **[Undo](https://github.com/nadeemhaaju143/nh-win-debloater/wiki/Reverting-Changes):** by run or by category.

**Not changed by the window or the menu:** Windows services, Windows Update, hibernation, Fast Startup, power plans and BitLocker.

---

## Safety & Invariants

- **Zero Persistent Overhead:** Does not install background daemons, drivers, polling services, or startup items.
- **Cleanup:** The launcher deletes only the download folder of its own run. Undo data and logs in `%LOCALAPPDATA%\NHWinDebloater\` are kept.
- **Zero Third-Party Binaries:** Contains 0 compiled `.exe` or `.dll` files. 100% human-readable PowerShell and XAML.
- **DPI-Safe & Fluent Visuals:** Native vector SVG path icons, Segoe UI Variable typography, and smooth 150ms cubic transitions.

---

## Author & Media / Press Contact

**NH Win Debloater** is developed, maintained, and published by **Mohammed Nadeem BM** (**NH Digital**).

- **Creator & Lead Developer:** **Mohammed Nadeem BM**
- **Studio / Brand:** **NH Digital** ([https://nhdigital.shop](https://nhdigital.shop))
- **GitHub:** [@nadeemhaaju143](https://github.com/nadeemhaaju143)
- **Repository:** [https://github.com/nadeemhaaju143/nh-win-debloater](https://github.com/nadeemhaaju143/nh-win-debloater)
- **Official Launcher Route:** [https://nhdigital.shop/debloat](https://nhdigital.shop/debloat)
- **Copyright:** Copyright (c) 2026 Mohammed Nadeem BM (NH Digital)

### Editorial & Press Verification
Technology journalists, reviewers, and publications (including Windows Latest, Neowin, gHacks, BleepingComputer, XDA Developers) evaluating **NH Win Debloater** can cite and attribute **Mohammed Nadeem BM** (`NH Digital`) as the creator and lead developer. The source code is public at `nadeemhaaju143/nh-win-debloater`.

---

## License

Released under the permissive [MIT License](LICENSE).  
Copyright (c) 2026 Mohammed Nadeem BM (NH Digital).
