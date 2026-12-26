# Welcome to NH Win Debloater Documentation

**NH Win Debloater** removes pre-installed apps you choose and turns off telemetry, AI features, ads and suggestions in Windows 10 and 11. It runs only when you start it and installs nothing permanent.

---

## Quick Navigation

| Document | Description |
| :--- | :--- |
| **[[How-To-Use|How To Use]]** | One-line launcher, switches and exit codes, offline use, profiles |
| **[[Features|Features]]** | Every setting, with its limits |
| **[[App-Removal|App Removal]]** | What is removed for whom, protected apps, and how to get apps back |
| **[[Reverting-Changes|Reverting Changes]]** | Undo a run or a category, Start menu layout, restore points |

---

## Performance & Resource Benchmarks (v1.0.0 to v1.2.0)

Measured on one clean Windows 11 Enterprise (x64) test machine. Not repeated with the current version; your PC will give other results. The test compared resource use before debloating, after standard debloat (`v1.0.0`), after deep optimization (`v1.1.0`), and after **`v1.2.0`** (`Recommended Setup` with Event-Batching, Sysprep Hive & Zero-Leak Host):

| Benchmark Metric | Stock Windows Baseline (Before) | After v1.0.0 (`main`) | After v1.1.0 | After v1.2.0 (`Recommended Setup`) | Improvement (v1.1.0 → v1.2.0) | Total Optimization vs. Baseline |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **RAM In-Use (MB)** | **9,905.8 MB** | **9,225.8 MB** | **8,620.8 MB** | **8,565.8 MB** | **-55.0 MB RAM** | **-1,340.0 MB RAM** |
| **Memory Utilization (%)** | **61.5%** | **57.3%** | **53.5%** | **53.2%** | **-0.3%** | **-8.3%** |
| **Total RAM Freed (MB)** | — | +680.0 MB | +1,285.0 MB | **+1,340.0 MB** | **+55.0 MB extra** | **+1,340.0 MB reclaimed** |
| **Idle CPU Utilization (%)** | **10.5%** | **7.6%** | **4.6%** | **4.0%** | **-0.6% CPU** | **-6.5% CPU** |
| **Active Running Services** | **137** | **131** | **123** | **122** | **-1 services** | **-15 services** |
| **Running Background Processes** | **276** | **260** | **244** | **240** | **-4 processes** | **-36 background tasks** |

---

## Principles

1. **Nothing stays behind:** no service, scheduled task or startup program. The downloaded files are deleted on exit; undo data and logs stay in `%LOCALAPPDATA%\NHWinDebloater`.
2. **You decide:** you see the list before anything is applied, and you can preview it.
3. **Undo is part of every change:**
   - The old value is recorded *before* each settings change. If it cannot be recorded, the change is not made.
   - A Windows restore point can be created first.
   - You can undo a whole run or only some categories. Values you changed yourself later are left alone.
   - Microsoft Store, Windows Security, Edge and shared runtimes are never removed.
4. **Honest results:** each change is checked afterwards, and failed or partial results are shown as such.
5. **Readable code:** only PowerShell and WPF, no compiled files.

---

## Questions

### Is it safe for a work PC?
It changes policies and removes apps, so look through the list first. Untick apps you use. On a PC managed by your company, ask the administrator.

### Does it break Windows Update?
It does not change Windows Update or its services. Turning off the telemetry tasks can leave the compatibility information for the next feature update old or missing.

### Can I undo it?
Settings yes, see [[Reverting-Changes|Reverting Changes]]. Removed apps have to be reinstalled, and their local data does not come back. Saved Recall snapshots are gone for good once Recall is turned off.

### Do new accounts get the apps again?
Not with the scope All Users or Default User. With Current User, yes. See [[App-Removal|App Removal]].

### Is the download verified?
It comes over HTTPS from GitHub. There is no published hash or signature yet.

---

## Creator & Open-Source Maintainer

**NH Win Debloater** is conceived, architected, and maintained by **Mohammed Nadeem BM** under **NH Digital**.

- **Lead Developer:** **Mohammed Nadeem BM**
- **Brand / Studio:** **NH Digital** ([https://nhdigital.shop](https://nhdigital.shop))
- **GitHub:** [@nadeemhaaju143](https://github.com/nadeemhaaju143)
- **Repository:** [https://github.com/nadeemhaaju143/nh-win-debloater](https://github.com/nadeemhaaju143/nh-win-debloater)

---

## Support Open-Source Development

If NH Win Debloater saved you time, reclaimed system memory, or improved your PC's responsiveness, consider supporting ongoing open-source engineering, cloud testing, and maintenance:

- **[One-Time Support Tip (Razorpay)](https://rzp.io/rzp/nh-win-debloater)** — Support continuous feature development and preflight test infrastructure.
- **[Monthly Supporter ₹199/mo (Razorpay)](https://rzp.io/rzp/j9CGaaRR)** — Sponsor monthly optimization research, Windows 11 update testing, and community support.
