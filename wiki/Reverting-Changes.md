# Reverting Changes

Every run that changes something is saved as a session in:

```
%LOCALAPPDATA%\NHWinDebloater\Sessions
```

Before each settings change the tool writes down the old value, or that there was none. Undo uses exactly this list.

---

## 1. Undo in the window

Open the menu (`☰`) and choose **Undo and reinstall**. Select a run and undo all of it, or only some groups of settings. **Preview** shows what would happen and changes nothing.

## 2. Undo in the text menu

```powershell
& ([ScriptBlock]::Create((irm https://nhdigital.shop/debloat))) -CLI
```

Option 6 lists your earlier runs, newest first. Enter the number to undo a run, `P1` to only preview run 1, or `A` to undo everything.

---

## 3. What undo does

| Situation | Result |
| :--- | :--- |
| The value existed before | The old value is written back |
| The value did not exist before | It is deleted again |
| You or a program changed it after the run | It is left alone and reported as a conflict |
| A scheduled task was turned off by the tool | It is set back to its earlier state |
| Settings for new accounts | Also undone |
| Something cannot be restored | It is listed as an error, and the run stays open so that you can try again |

Undo needs administrator rights. Use the same Windows account that made the changes, because sessions belong to that account.

**Not covered:**

- **Removed apps.** They are not reinstalled by undo. See [[App-Removal|App Removal]], section 4.
- **Data of removed apps** and **saved Recall snapshots.** They cannot be brought back.
- **Existing accounts** that got a new setting copied when they were created after a run. Undo changes the template for new accounts, not accounts that already exist.

---

## 4. Snapshots of older versions

Earlier versions saved files named `RegistrySnapshot_<date>.json` in `%LOCALAPPDATA%\NHWinDebloater\Backups`. They can still be restored (in the window under **Undo and reinstall**, or text menu option 6, then `S`). These files only hold values that existed at that time, so settings that the older version *added* stay. Use a Windows restore point if you need to remove those as well.

---

## 5. Start menu layout

If you choose to clear the pinned Start tiles, the tool first copies the layout files to `%LOCALAPPDATA%\NHWinDebloater\Backups\StartMenu`. To put them back, open **Undo and reinstall**, then **Start menu pins and backups of older versions**, and choose **Restore Start menu pins**.

---

## 6. Windows restore points

The tool can ask Windows for a restore point before it starts and checks whether one was really made. Windows makes at most one per day by default, so an earlier point from the last 24 hours may be used instead. If System Protection is off, there is none, and the tool says so.

To use one: press `Win + R`, enter `rstrui.exe` and choose the point whose name starts with **NH Win Debloater**.
