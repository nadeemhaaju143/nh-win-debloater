# App Removal

NH Win Debloater removes Windows and Store apps that you tick, plus OneDrive and Copilot. Normal desktop programs (installed with a setup file) are not in the list. Remove those in Windows Settings > Apps.

---

## Who is affected

| Scope | Your account | Other existing accounts | Accounts created later |
| :--- | :--- | :--- | :--- |
| **Everyone on this PC** (All Users) | removed | removed | do not get the app |
| **Only my account** (Current User) | removed | keep it | still get the app |
| **Only new accounts** (Default User) | keeps it | keep it | do not get the app |

- All Users and Default User need administrator rights.
- Removing an app deletes its local data. Reinstalling does not bring that data back.
- A later Windows feature update, a PC maker's tool or a person using the Store can still install an app again.

After each removal the tool looks again what is really on the PC. The log says **Success** only if nothing is left in the chosen scope, **Partial** or **Failed** with the reason if something stayed, and **Skipped** if the app was not there or is protected.

---

## 1. Protected Core System Applications

These and other system packages are never removed, whatever you tick:

| Protected Package Identifier | Component Name | Why It Is Protected |
| :--- | :--- | :--- |
| `Microsoft.WindowsStore` | **Microsoft Store** | Required for installing, updating, and servicing legitimate software |
| `Microsoft.SecHealthUI` | **Windows Security** | Core antivirus, firewall, and device security management dashboard |
| `Microsoft.DesktopAppInstaller` | **App Installer (WinGet)** | Required for package management and CLI winget deployments |
| `Microsoft.WindowsTerminal` | **Windows Terminal** | Essential administrative console and shell host |
| `Microsoft.WindowsNotepad` | **Notepad** | Essential native text editor |
| `Microsoft.ScreenSketch` | **Snipping Tool** | Essential screen capture utility |
| `Microsoft.Paint` / `MSPaint` | **Paint** | Essential graphic editor |
| `Microsoft.WindowsCalculator` | **Calculator** | Essential numerical calculation tool |
| `Microsoft.WindowsCamera` | **Camera** | Essential video input and conferencing tool |
| `Microsoft.ZuneMusic` | **Media Player** | Plays audio and video. The old Movies & TV app (`Microsoft.ZuneVideo`) is not protected |
| `Microsoft.Windows.Photos` | **Photos** | Essential image viewing utility |
| `Microsoft.VCLibs.*` | **VC++ Runtimes** | Core C++ shared libraries required by desktop applications |
| `Microsoft.UI.Xaml.*` | **WinUI Framework** | Required for modern Windows UI rendering |
| `Microsoft.NET.Native.*` | **.NET Native Framework** | Critical runtime engine for UWP applications |

Microsoft Edge and WebView2 are protected too, because many programs use them. So are codecs and driver tools of the common hardware makers. The full list is in [`ProtectedApps.json`](https://github.com/nadeemhaaju143/nh-win-debloater/blob/main/src/Presets/ProtectedApps.json).

---

## 2. Lists you can choose

The page lists only what came with Windows or was put there by the PC maker. Programs that you installed yourself are not listed; remove them in Windows Settings. Apps such as Spotify, Netflix or WhatsApp are listed only when Windows also gives them to new accounts, because then they came with the PC. All lists are shown at first. **Select all** in the list menu also ticks every app shown.

- **Recommended:** Microsoft extras such as News, Weather, Solitaire and Feedback Hub, and promoted apps such as games, Teams, To Do and Quick Assist, and the advertising and registration apps of PC makers. Outlook, Mail and Calendar, OneNote, WhatsApp, Get Help, Family and the phone link are in the lists but **not ticked**, because removing them can cost you mail, notes or a function. The tool cannot know which apps you use, so check the ticks.
- **Minimal:** 11 apps, mostly promotions.
- **Deep:** the long list. It also contains Xbox apps, Phone Link, the new Outlook and tools of PC makers.
- **PC makers:** apps of HP, Dell, Lenovo, Acer, ASUS, MSI, Samsung and LG that are on the PC, recognised by their publisher. Welcome pages, registration, offers and similar extras are ticked. Some of the other tools control battery limits, hotkeys, or driver and BIOS updates. Check each one before you remove it.
- **Xbox:** leave this off if you play Game Pass games.
- **Copilot and OneDrive:** not ticked by default. If your Desktop, Documents or Pictures folder is inside OneDrive, files that exist only online stay in the OneDrive cloud and are no longer visible on the PC. Download them first.

OneDrive that another person installed in their own profile can only be removed while that person is signed in. The result is then **Partial** and names the account.

---

## 3. Labels

- 🟢 **Safe:** ticked by default; most people do not miss these apps.
- 🟡 **Your choice:** depends on what you use, never ticked by itself.
- 🔴 **Careful:** something you may need can stop working.

---

## 4. Get apps back

- **Reinstall Built-in Apps** in the menu (`☰`) offers Microsoft Store, Calculator, Notepad, Paint, Photos and Windows Terminal.
- Text menu option 9 also lists apps that this tool removed and that have a Store entry.

Apps are installed from the Microsoft Store through `winget`, for the signed-in account only, and need an internet connection. Apps without a Store entry must be installed by hand.
