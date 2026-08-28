# Win11 Window Tiling dependencies

Reproducible source and build metadata for dependencies patched specifically for Win11 Window Tiling. This is not a WWT product-release repository.

The current asset is YASB 2.0.6 with native shortcut-guide and popup-coordination overlays. Build it locally on Windows with Python 3.14:

```powershell
.\scripts\build-yasb.ps1 -PythonPath C:\Path\To\python.exe
```

The script verifies upstream source, transitive revisions, and overlay hashes before building. `release.json` records the expected MSI name, checksum, source revision, and build metadata. Publishing an asset is a manual owner action.

