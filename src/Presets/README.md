# Presets

- `DefaultApps.json`: apps of the Recommended list.
- `MinimalApps.json`: the short list.
- `DeepDebloatApps.json`: the long list, including apps of PC makers.
- `ProtectedApps.json`: apps that are never removed. A rule without `*` is an exact name. Keep it the same as `$script:ProtectedSystemPackages` in `src/Core/AppManager.psm1`.

Each app has `AppId`, `DisplayName`, `Description`, `Recommendation`, `RemovalMethod` and, if known, `StoreId` (needed to reinstall it).
