# TDP Control (KDE Plasma applet)

A KDE Plasma system tray applet for the performance profile, TDP limit, GPU
clock and battery charge limit of SteamOS-style handhelds (ASUS ROG Xbox Ally
X and friends). It is the KDE counterpart of
[gnome-shell-extension-tdp-control](https://github.com/OpenGamingCollective/gnome-shell-extension-tdp-control),
and it drives the same `steamos-manager` D-Bus interfaces that the Steam side
menu (QAM) uses.

Tested on: ASUS ROG Xbox Ally X (RC73XA), CachyOS Handheld, Plasma 6.8.4,
kernel 7.3.8-cachyos-deckify.

## What it does

- **Three power modes** straight from `steamos-manager`
  (`PerformanceProfile1`): power saver, balanced, performance - the same modes
  the Steam side menu shows.
- **TDP limit** with a slider, presets and a numeric field. The write path is
  the one Steam uses, in order of preference:
  1. `steamos-manager` `TdpLimit1` (same D-Bus mechanism as the Steam QAM),
  2. `steamos-manager` `RootManager.SetTdpLimit` (the root daemon, when
     `TdpLimit1` is not exported - e.g. on the Ally X under CachyOS),
  3. the `asus-armoury` firmware attribute `ppt_pl1_spl` through a small
     `pkexec` helper (the exact attribute `steamos-manager` is configured to
     write for the Ally X),
  4. `amdgpu` hwmon `power1_cap` or `ryzenadj` on other devices.
- **Manual GPU clock** (`GpuPerformanceLevel1`, 600-2900 MHz on the Ally X).
- **Battery charge limit** (`BatteryChargeLimit1`).

Every backend is optional and auto-detected: sections that the device does not
support are simply hidden. `tdpctl probe` prints what was detected.

## Install

```bash
git clone https://github.com/Dragonk/plasma-tdp-control
cd plasma-tdp-control
./install.sh
```

The installer copies the applet to
`~/.local/share/plasma/plasmoids/org.deck.tdpcontrol`, the CLI to
`~/.local/bin/tdpctl`, registers the applet in the system tray and restarts
Plasma. Uninstall with `./install.sh uninstall`.

## CLI

The applet is a thin UI over `tdpctl`, which also works on its own:

```bash
tdpctl json                 # full state as JSON
tdpctl probe                # detected backends
tdpctl set-profile performance
tdpctl set-tdp 15
tdpctl enable-tdp 12        # manual limit on (12 W) or back to automatic
tdpctl disable-tdp
tdpctl set-gpu-level manual
tdpctl set-gpu-clock 1800
tdpctl set-charge-limit 80   # or: off
tdpctl sync                 # align PPD, steamos-manager and Steam's stored profile
tdpctl steam-get            # profile Steam keeps for Gaming Mode
tdpctl tray-add             # register the applet in the system tray
```

## Two-way profile sync

The Steam side menu and the KDE applet write to different layers, so the
applet keeps them aligned:

- **KDE → Steam**: after a profile change (and every 30 s) `tdpctl sync`
  writes the active profile into Steam's `config.vdf`
  (`SteamOS/PerformanceProfile`), so Gaming Mode shows the same mode.
- **Steam → KDE**: the Steam QAM writes the profile to `steamos-manager`,
  which the applet polls and displays; `sync` then pushes it to
  power-profiles-daemon, which actually owns `platform_profile`.

If the stored Steam profile differs from the active one, the popup shows a
`Steam: <profile>` row with a **Sync** button.

## How it works

The applet is a QML plasmoid (`org.deck.tdpcontrol`) that polls
`tdpctl json` through Plasma's executable data source and calls the same CLI
for every write. All system access lives in `tdpctl`:

| Feature | Backend, in order of preference |
|---|---|
| profiles | `power-profiles-daemon` (when running) → `steamos-manager` `PerformanceProfile1` |
| TDP read | `steamos-manager` `TdpLimit1` → `asus-armoury` `ppt_pl1_spl` → `amdgpu` hwmon |
| TDP write | `steamos-manager` `TdpLimit1` → `steamos-manager` `RootManager.SetTdpLimit` → `asus-armoury` (pkexec) → `amdgpu` hwmon / `ryzenadj` |
| GPU clock | `steamos-manager` `GpuPerformanceLevel1` |
| charge limit | `steamos-manager` `BatteryChargeLimit1` |

On the ROG Xbox Ally X under CachyOS, `steamos-manager` does not export
`TdpLimit1` (the device config only defines a firmware-attribute TDP source),
so the applet falls through to the root daemon and finally to the
`ppt_pl1_spl` firmware attribute - the same value the daemon itself writes.
Writes through `pkexec` show the normal polkit password prompt.

## License

MIT. See [LICENSE](LICENSE).
