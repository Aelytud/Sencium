# QuarksSplashDark

A **Plasma 6 port** of the original [QuarksSplashDark](https://www.pling.com/p/1304256/) animated splash screen by [adhe](https://www.opencode.net/adhe/neve4plasma) — the near-black variant, updated to work with KDE Plasma 6 / Qt6.

[![screen](https://git.opendesktop.org/adhe/neve4plasma/raw/master/images/splash.png)](https://www.pling.com/p/1304256/)

---

## What changed from the original

The original theme was written for Plasma 5 / Qt5 and breaks silently on Plasma 6:

| Issue | Plasma 5 (original) | Plasma 6 (this port) |
|---|---|---|
| Qt imports | `import QtQuick 2.5` | `import QtQuick` (unversioned) |
| Qt Window import | `import QtQuick.Window 2.2` | `import QtQuick.Window` (unversioned) |
| `metadata.json` Id | `"Id": "adhe"` | matches folder name exactly |
| `KPackageStructure` | `Plasma/LookAndFeel/Splash` | `Plasma/LookAndFeel` |

Everything else — the `#0a0a0a` near-black background, the animated GIF, the KDE logo, and the spinner — is unchanged.

---

## Variants

| Theme | Background | Link |
|---|---|---|
| **QuarksSplashDark** (this one) | `#0a0a0a` near-black | [Pling](https://www.pling.com/p/1304256/) |
| QuarksSplashDarkMod | `#313131` dark grey | see sibling repo |
| QuarksLight | Light | [Pling](https://www.pling.com/p/1304258/) |

---

## Installation

1. Download or clone this repository
2. Copy the theme folder to your local Plasma look-and-feel directory:

```bash
cp -r QuarksSplashDark ~/.local/share/plasma/look-and-feel/
```

3. Verify the folder structure looks like this:

```
~/.local/share/plasma/look-and-feel/QuarksSplashDark/
├── metadata.json
└── contents/
    └── splash/
        ├── Splash.qml
        └── images/
            ├── plasma_d.gif
            ├── busywidget.svgz
            └── kde.svgz
```

4. Apply via **System Settings → Appearance → Splash Screen**, select `QuarksSplashDark`, and click Apply.

---

## Testing & Debugging

**Test without rebooting:**
```bash
ksplashqml --test QuarksSplashDark
```

**Get verbose QML errors** (must use the Qt6 binary — the default `qml` on most distros is Qt5 and will give a false "Library import requires a version" error):
```bash
# Find the Qt6 qml binary
find /usr -name "qml*" 2>/dev/null

# Run it — prints all missing files and QML errors to terminal
/usr/lib64/qt6/bin/qml ~/.local/share/plasma/look-and-feel/QuarksSplashDark/contents/splash/Splash.qml
```

**Check KDE can see the theme:**
```bash
plasma-apply-lookandfeel --list | grep Quarks
```

**Watch logs during boot:**
```bash
journalctl -b | grep -i "ksplash\|splash"
```

---

## Original Theme

All credit for the artwork and concept goes to **adhe**.

- Original dark splash → [QuarksDark on Pling](https://www.pling.com/p/1304256/)
- Original light splash → [QuarksLight on Pling](https://www.pling.com/p/1304258/)
- Full Neve4Plasma theme → [opencode.net/adhe](https://www.opencode.net/adhe/neve4plasma)

---

## License

GPLv3 — same as the original.
