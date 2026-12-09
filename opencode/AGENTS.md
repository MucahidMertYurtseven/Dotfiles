# AGENTS.md

## Repo / workspace
- Active project is the dotfiles git repo at `~/dotfiles` (remote `MucahidMertYurtseven/Dotfiles`). `~/.config/hypr` and `~/.config/quickshell` are symlinks into it; edit repo files, not the symlink targets.
- Feature work is on branch `configv3` (calendar / Dynamic Island). Keep commits scoped per popup/feature; the user wants to revert individual popups independently.
- Root `fix_*.py`, `fit_*.py`, `reverse_fix.py`, `stretch_*.py` are uncommitted one-off leftovers, not project tooling. Do not treat them as build scripts.
- `hyprland/.config/hypr/scripts/` is untracked but `autostart.lua` calls `toggle-touchpad.sh`; do not delete it.

## Environment
- Hyprland **0.57.2** with **Lua config** (`hyprland.lua` + `modules/*.lua`), not `hyprland.conf`.
- `quickshell` and `qs` are the same **noctalia-qs 0.0.12** fork, not upstream Quickshell. It bundles native `Quickshell.Networking` and `Quickshell.Bluetooth` plugins.
- `noctalia-qs` was built against Qt 6.11.2 while the system has Qt 6.12.1; startup prints a “must be rebuilt / may crash” warning. Treat crashes as a package/Qt mismatch until proven otherwise.
- Two outputs: `HDMI-A-1` (workspaces 1-5) and `eDP-1` (6-10). The user frequently unplugs HDMI and uses the laptop alone: never hardcode monitor count/names or assume both are present.

## Hyprland quirks
- `hyprctl dispatch` is evaluated as Lua here. Use e.g. `hyprctl dispatch 'hl.dsp.focus({ workspace = "2" })'`; legacy `hyprctl dispatch workspace 2` fails.
- Add binds with `hl.bind(..., hl.dsp.*)` in `modules/binds.lua`. Launcher/wallpaper/layout use `qs ipc call ...`, not `/tmp` files.
- `modules/decorations.lua` reads `/tmp/qs_theme.json` for the active border on reload. No reload means the border stays stale.

## Quickshell structure
- `shell.qml` is the main shell root. `bar/` widgets, `popups/`, and singleton services in `services/` (`qmldir` module `qs.services`). New singletons must be added to `services/qmldir`.
- `control-center/` is an unused standalone shell. `lockscreen/` and `HyprQuickFrame/` are separate `qs -p` configs launched independently; do not assume they run inside the main shell.
- Use `Quickshell.Networking` / `Quickshell.Bluetooth` (wrapped by `NetworkService.qml`), not `nmcli`/`bluetoothctl` parsing. Parsing caused stale lists, missing password/pairing flows, and localization bugs.
- Popups are one full-screen layer window per screen, but `mask: Region` limits input to the popup rectangle and `AppState.popupScreen` selects the monitor. New popups must be added to `popupWidth`/`popupHeight`, the `Variants` loader, and the mask (plus city-search region if it extends outside).
- Calendar, island media and launcher are **not** in the normal popup loader; they live inside `bar/DynamicIsland.qml` in the `quickshell:island` overlay. Only open them through the island (`onClockClicked` / `onMediaClicked` / `qs ipc call shell toggleLauncher`); do not re-add old separate Calendar/IslandMedia/AppLauncher popup loaders.
- The island overlay is a 1400 px-wide, 640 px-tall transparent `PanelWindow` with `mask: Region` over the morphing body. Its `margins.top` is negative (`-44`) to cancel the bar's exclusive zone; the body is anchored top + 6 px and shifted with `anchorShift` (150 px) when the calendar's side panel opens. Changing calendar width/height requires updating `DynamicIsland.targetWidth`/`targetHeight`, the panel x, the island window max width and `/tmp/qs_island_rect`.
- Do not re-add a full-screen click-catcher: outside clicks must reach the window underneath. Closing is handled by hover exit + Hyprland active-toplevel/workspace changes.
- Bars are per-monitor via `Hyprland.monitors.values`; workspace dots filter by the bar’s monitor. Fullscreen windows auto-hide the bar via `activeWorkspace.hasFullscreen`.

## Calendar (configv3)
- `popups/CalendarPopup.qml` is the 520×300 headerless calendar (Daily/Week/Month). The right add/edit sheet expands the island to 820 px; the base calendar stays at x=0..520.
- Daily/Week show a **24-hour** grid in `dailyFlick` / `weekFlick`; default `contentY = 9 * rowH` (09:00–18:00 visible). The thin scrollbar is required; don't replace the grid with a fixed 09–18 list. All-day events use a fixed 20 px strip and reduce `rowH`.
- Event schema in `services/CalendarService.qml`: `id,date,time,endTime,allDay,repeat,alarm,remindBefore,lastReminded`. `eventsFor(date)` expands daily/weekly/monthly repeats; add/update/remove go through `addEvent`, `updateEvent`, `removeEvent`.
- Event ids come from `Date.now()` and exceed QML `int` (32-bit). Always store ids in `property var` (or double); `property int editingId` silently truncates and makes edit/delete no-ops. This already caused a real bug.
- Event cards open the right edit sheet; delete is intentionally two-click (`deleteArmed`). Week overlapping events collapse to a `N etkinlik` card that switches to Daily. Keep the hover affordance and hand cursor.
- Time fields are `Tumbler`s; drag works and mouse-wheel steps are handled by the panel-level `WheelHandler` in `CalendarPopup.qml`. Re-test wheel after changing the panel coordinates.

## Fresh machine / bootstrap
- Target is CachyOS/Arch Linux. The repo is a partial home backup: only `hyprland/.config/hypr` and `quickshell/.config/quickshell` are tracked; shell/editor/terminal configs under `~/.config` are home-only and are not restored by a clone.
- Run `./bootstrap-arch.sh` on the new machine. It installs the pacman core, tries `noctalia-qs` (the required fork; do not substitute upstream `quickshell` unless its Networking/Bluetooth plugins are present), copies the touchpad udev rule, enables NetworkManager/BlueZ/UPower/power-profiles-daemon, and links the two config dirs.
- Symlink layout: `~/.config/hypr -> ~/dotfiles/hyprland/.config/hypr` and `~/.config/quickshell -> ~/dotfiles/quickshell/.config/quickshell`. GNU Stow can do the same with `stow -d ~/dotfiles -t ~ hyprland quickshell`.
- Fonts are required: `inter-font` and `ttf-material-symbols-variable` (plus Noto/emoji); Inter is the theme font, Material Symbols is used by weather/city-search popups. Run `fc-cache -f`.
- This config requires the **Lua-enabled Hyprland** (`hyprland.lua` + `modules/*.lua`); use the CachyOS 0.57.2 package or convert to `.conf` on a build without Lua.
- Manual edits after cloning: `/home/mert` hardcoded paths, `/run/user/1000` in `autostart.lua`, monitor names in `modules/monitors.lua`, and browser/terminal/file-manager names in `modules/binds.lua`. Put wallpapers in `~/Resimler/Wallpapers`; `lock.sh`/`generate_theme.py` expect `dark_skulls.png` as fallback.
- Clickwatch/touchpad read `/dev/input/event*`; if they fail, add the user to the `input` group and re-login. `ddcutil` is optional (external monitor brightness) and `kdeconnect` is optional (HyprQuickFrame share).
- `bootstrap-arch.sh` is the intended root installer; the other root `fix_*.py` / `fit_*.py` / `stretch_*.py` files are one-off leftovers and must not be treated as setup tooling.

## Theme
- `bar/Theme.qml` and `lockscreen/Theme.qml` are autogenerated. `scripts/generate_theme.py` writes `bar/Theme.qml`, `bar/Theme.qml.next`, the lockscreen theme, and `/tmp/qs_theme.json`.
- Font is **Inter** everywhere. Inter is installed user-local at `~/.local/share/fonts/Inter` (static TTFs, `fc-cache` done); the generator, themes, `shell.qml` and QML fallbacks must stay `Inter`. Do not reintroduce `JetBrainsMono Nerd Font`/`monospace`.
- Live updates: `shell.qml` watches `/tmp/qs_theme.json` with `FileView`; no inotify process. Boot autostart runs `generate_theme.py --auto --live`, then copies `Theme.qml.next` over `Theme.qml`.
- Do not hand-edit theme colors expecting persistence; change the generator or `.next`. The user likes the current translucent/blurred “frosted glass” look and the weather design; avoid wholesale redesigns without confirmation.

## Verification
- Live shell: `pgrep -af '^quickshell$'`. Logs: `ls -t /run/user/1000/quickshell/by-id/*/log.qslog | head -1`; tail it for QML errors.
- IPC: `qs ipc call shell toggleLauncher`, `qs ipc call shell toggleWallpaper`, `qs ipc call shell popup wifi`, `qs ipc call shell close`, `qs ipc call layout next`.
- Never run a second full shell while the live one runs (NotificationServer conflict, duplicate bars). For non-visual probes use `qs -p /tmp/probe --allow-duplicate` with no `PanelWindow`, then stop it.
- Restart live shell: `pkill -x quickshell` then `hyprctl dispatch 'hl.dsp.exec_cmd("QT_QPA_PLATFORMTHEME= quickshell")'`.
- `qmllint` is unreliable here (often exits 255 with no output because of custom import resolution). Trust the live shell’s `Configuration Loaded` log plus `grim` screenshots and `hyprctl layers -j`.
- Useful probes: `grim /tmp/shot.png`; `hyprctl layers -j` to confirm bar/popup visibility and masking.
- Outside-click closing is `scripts/click_outside.py`, run as the transient user unit `quickshell-clickwatch`. It must read **both** `/tmp/qs_popup_rect` and `/tmp/qs_island_rect` (checking only the popup rect made calendar outside-click silently fail) and it rescans `/dev/input/event*` every 5 s so a reconnecting wireless mouse keeps working. Restart the unit after editing the script: `systemctl --user stop quickshell-clickwatch` then `systemd-run --user --unit=quickshell-clickwatch --collect --service-type=simple --property=Restart=on-failure /usr/bin/python3 "$HOME/.config/quickshell/scripts/click_outside.py"`.

## Environment gotchas
- `ddcutil` is **not installed**, so external-monitor brightness (HDMI MSI) does not work even though `SUPER+F5/F6` reference it. Install/configure before building monitor-brightness UI.
- `hypridle` is installed but inactive/disabled. `hypridle.conf` only locks/dpms; there is no sleep timer. `BAT0` exposes no `charge_control_end_threshold`, `health`, or IdeaPad `conservation_mode` here; verify hardware support before building charge-limit UI.
- `qrencode` is installed (Wi-Fi QR is feasible). `qt6ct`, `qt5ct`, `nwg-look` are installed; session has `QT_QPA_PLATFORMTHEME=qt6ct`, but autostart deliberately clears it for the quickshell process. App-theme work should start there.
- MPRIS can expose browser/WhatsApp players; `findBestPlayer` currently prefers any Playing player. The user has complained WhatsApp appears instead of music; filter/prefer music players or add a selector.
