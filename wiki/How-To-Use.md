# How To Use NH Win Debloater

This guide covers running NH Win Debloater with the one-line launcher, with switches, from a downloaded copy, and with saved profiles.

---

## Method 1: One-line launcher

1. Open **Windows PowerShell**.
2. Paste this command:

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

### What happens
- Windows asks once for administrator rights. If you choose No, nothing is downloaded or changed.
- The elevated window downloads the current `main` branch from GitHub over HTTPS. There is no published hash or signature yet; use Method 2 if you want to read the code first.
- The files go into a new folder `C:\ProgramData\NHWinDebloater_...` that only administrators can change. It is deleted when you close the program.
- Undo data and logs stay in `%LOCALAPPDATA%\NHWinDebloater`.

Use your own account in the Windows prompt. With another person's administrator password the tool runs as that person, and personal settings are changed there instead of in your account.

---

## Switches

### Text menu (`-CLI`)

```powershell
& ([ScriptBlock]::Create((irm https://nhdigital.shop/debloat))) -CLI
```

For remote sessions, start it from a session that already has administrator rights, because nobody can answer the Windows prompt there.

| Option | What it does |
| :---: | :--- |
| G | Opens the window |
| 1 | Shows what options 2, 3, 4 and 8 would change |
| 2 | Privacy and telemetry settings |
| 3 | Taskbar and File Explorer settings, then restarts Explorer |
| 4 | System and gaming settings |
| 5 | Lists installed apps |
| 6 | Undoes an earlier run, with preview |
| 7 | Repairs the basic Windows apps you choose, if their files are still on the PC |
| 8 | Turns off AI features. Saved Recall snapshots are then deleted by Windows for good |
| 9 | Reinstalls Windows apps, or Store apps that this tool removed |

Options 2, 3, 4 and 8 apply to the signed-in account, the PC and accounts created later. Before the first change they save undo data and ask Windows for a restore point.

### Preview (`-DryRun`)

Shows the settings that the text menu would change, and changes nothing. Needs no administrator rights. The preview for your own selection, including apps, is in the window.

```powershell
& ([ScriptBlock]::Create((irm https://nhdigital.shop/debloat))) -DryRun
```

### Unattended (`-Silent`)

```powershell
& ([ScriptBlock]::Create((irm https://nhdigital.shop/debloat))) -Silent
```

Applies options 2 and 4 without questions. It removes **no apps** and is not the same as the Recommended button in the window. It never shows the Windows prompt: without administrator rights it stops with exit code 5. Run it as the person whose personal settings should change; under the SYSTEM account only the settings for the PC and for new accounts are useful.

| Exit code | Meaning |
| :---: | :--- |
| 0 | Done |
| 1 | Finished, but at least one change failed or was only partly made. See the log |
| 2 | Stopped before any change |
| 5 | No administrator rights |

---

## Method 2: Download and run offline

1. Download the ZIP file from [GitHub](https://github.com/nadeemhaaju143/nh-win-debloater) and extract all of it, for example to `C:\Tools\NH-Win-Debloater`.
2. Double-click `Run.bat`. It asks for administrator rights.
3. Or use PowerShell:
   ```powershell
   Set-Location "C:\Tools\NH-Win-Debloater"
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\run.ps1
   ```

Reinstalling apps needs an internet connection.

---

## Profiles (`.json`)

A profile stores your selection so that you can use it on another PC.

- **Save:** open the menu (`☰`), choose **Save this selection** and pick what to include: apps, settings, scope.
- **Load:** open the menu (`☰`), choose **Load a saved selection** and select the file. Check the ticked items before you apply them.

---

## If PowerShell blocks the script

Start it with `-ExecutionPolicy Bypass` as shown in Method 2. This applies to that one run only and does not change the setting of the PC.
