# Features & Settings

The window shows all settings on one page, in cards. You can search them, hide what Windows already has, and read what a setting does in the strip below. Some cards have drop-downs with *No change* as the first choice.

Only settings that most people do not miss are ticked at the start. Everything is recorded before it is changed and can be undone, except where noted. See [[Reverting-Changes|Reverting Changes]].

Settings of the PC (policies, scheduled tasks) are skipped if you choose **Current User**. For other people who already have an account on the PC, personal settings are not changed in any scope.

---

## 1. Privacy & search

- **Diagnostic data:** sets the `AllowTelemetry` policy to the lowest level your edition supports. Home and Pro still send required diagnostic data.
- **Web search in Start:** turns off Bing results and search box suggestions.
- **Advertising ID** and **tailored experiences** off.
- **Activity history** off.
- **Telemetry tasks:** turns off the Consolidator, Compatibility Appraiser and ProgramDataUpdater tasks, where they exist. Without the Appraiser, the information whether the next feature update fits your PC can be missing or old.

---

Not ticked: typing and pen data, online speech recognition (voice typing stops working), languages sent to websites, recently opened files, Find my device, and location for the whole PC (maps, weather and the automatic time zone lose it).

---

## 2. AI features

- **Copilot sidebar:** turns off the older Copilot sidebar and taskbar button. The current Copilot app is only affected if you also choose to remove it.
- **Recall and Click to Do:** turned off by policy. **Windows then deletes saved Recall snapshots for good. Undo cannot bring them back.** Microsoft documents the Click to Do policy for Insider builds only.
- **Edge:** turns off the sidebar and Compose. The Copilot icon can stay.
- **Paint and Notepad:** turns off their AI features by policy, on Windows and app versions that support it.
- **Chrome (not ticked):** turns off its AI features by policy. Chrome then says it is managed by your organisation.

---

## 3. Taskbar, Start & File Explorer

- Classic right-click menu of Windows 10
- Taskbar on the left, "End task" in the taskbar menu, hide Chat
- Widgets: for All Users the whole Widgets feature is turned off. In other scopes only the taskbar button. Newer Windows versions can refuse both changes; the result page then says where to switch Widgets off yourself
- Search highlights off
- Hide the Recommended section in Start. This also stops Windows from recording which apps you start, so "most used" stays empty
- Remove pinned Start tiles, with a backup of your layout first
- Hide OneDrive or Gallery in File Explorer, hide 3D Objects (Windows 10)
- Open File Explorer at This PC, show file extensions, show hidden files, compact view
- Snap suggestions off. This also turns off snap groups and the snap bar. The layout popup on the maximize button has its own option
- Drop-downs: search on the taskbar, grouping of windows, taskbar on several screens, list of all apps in Start, where File Explorer opens, drive letters, browser tabs in Alt+Tab
- Also possible: hide Task View, seconds in the clock, last used window on click, full path in the title, hide Home, USB drives listed once, and three entries of the full right-click menu

---

## 4. Gaming & performance

- **Game DVR:** turns off background recording and the Game Bar recording features. Not ticked by Recommended in the window, but part of `-Silent` and text menu option 4.
- **Update sharing:** Windows no longer uploads updates to other PCs.
- **Mouse acceleration** off, **Sticky Keys prompt** (Shift five times) off.
- **Edge background mode** and Startup Boost off. Chrome in the background can be turned off too.

---

## 5. Extras

- **Suggested apps:** stops Windows from installing promoted apps by itself. Home and Pro ignore the policy; the per-user values do the work there.
- **Lock screen tips**, **suggested content in Settings**, **Spotlight** and **Edge promotions** off. The Home page in Settings stays.
- **Background apps:** Store apps no longer run in the background. Closed apps such as mail, messengers or alarms can then miss notifications.
- **Storage Sense** off.
- **Prompts:** no feedback questions, no 'finish setting up your PC' page, no offers in File Explorer.
- **Look:** dark colours, no transparency, fewer animations.
- **System (not ticked):** all notifications off, Fast Startup off, no start delay for programs, no lock screen picture, no network during modern standby, Num Lock at sign-in.
- **BitLocker (not ticked):** stops the automatic encryption of new PCs. Drives that are already encrypted stay encrypted.
- **Windows Update (not ticked):** no restart while someone is signed in, no early features, no drivers, no apps of connected devices. Security updates still arrive.
- **Brave (not ticked):** Rewards, Wallet, VPN and AI off.

---

## 6. Not included

The window and the text menu do not turn off Windows Update or Microsoft Defender, do not remove Edge, and do not change Windows services, power plans or installed drivers.

---

## 7. New accounts

Windows copies the Default profile for every new account. In the scopes **All Users** and **Default User** the tool writes the same settings into that profile, so accounts created later start with them. Only the settings you ticked are written, never your other personal settings. The right-click menu and File Explorer entries that Windows stores per user cannot be set this way.

**Default User** leaves your own account alone, but policies of the PC still apply to everybody.

---

## 8. Before you apply

The review page shows scope, settings and a safety rating. You can preview every change there, ask for a Windows restore point and choose whether Explorer restarts.
