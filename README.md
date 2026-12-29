<p align="left">
  <img width="200" height="200" alt="screen-zoom-logo" src="https://github.com/user-attachments/assets/d4d9274c-cf3c-4917-bfd7-03b7d42c175d" />
</p>

# Screen Zoom

Live screen zoom for Windows that works separately on every monitor. Zoom one screen and keep
working normally on the other.

## Screenshot
<img width="402" height="407" alt="image" src="https://github.com/user-attachments/assets/f250db2f-b325-4183-9c17-badef540a91a" />

<p align="center">
  <img src="./assets/screenshot-zoom.png" alt="Screen Zoom live view" width="720" />
</p>

*Optional: Settings window ya locked zoom pointer ka screenshot yahan neeche add kar sakte ho.*

## Features

- Live zoom of the whole monitor under the mouse (no lens window)
- Smooth zoom with the scroll wheel, up to 16x
- Lock the zoomed area and move the mouse to another screen
- A lens-shaped pointer shows that zoom is on (red with a padlock when locked)
- All buttons can be changed in the settings window
- Lives in the tray and can start with Windows

## Controls (default)

| Action         | Buttons                  |
|----------------|--------------------------|
| Zoom on / off  | Middle click             |
| Zoom in / out  | Scroll up / down         |
| Lock / unlock  | Left click + Right click |

## Install

Download `ScreenZoom-Setup.exe` from the Releases page and run it. No AutoHotkey install is needed.

## Build from source

Install [NSIS](https://nsis.sourceforge.io), then run in PowerShell:

    powershell -ExecutionPolicy Bypass -File .\build.ps1

The installer is written to `build\ScreenZoom-Setup.exe`. GitHub Actions builds the same file on every push.

## Known limitations

- Zoom on the main monitor is not visible to screen recorders or screen sharing.
- On Windows 11 some system menus (for example Start or the network flyout) can appear above the zoom.
- The installer is not signed, so Windows or an antivirus program may warn about it.

## Files

    src/ScreenZoom.ahk           the whole application (AutoHotkey v2)
    assets/ScreenZoom.ico        app icon
    installer/setup.nsi          installer script (NSIS)
    build.ps1                    build script
    .github/workflows/build.yml  automatic build

## License

GPL-2.0 (see `LICENSE`). The program is built with [AutoHotkey](https://github.com/AutoHotkey/AutoHotkey), which is GPL-2.0.
