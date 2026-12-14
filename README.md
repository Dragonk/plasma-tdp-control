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
- **TDP limit** with a slider, presets and a numeric field, available only
  while `steamos-manager` exports `TdpLimit1` - exactly like the TDP control in
  the Steam side menu. On the Ally X that interface is active only in the
  performance profile (the device config sets `performance_profile =
  "performance"`), so the TDP section is hidden in the other two profiles.
- **Manual GPU clock** (`GpuPerformanceLevel1`, available in every profile
  like in Steam). The slider range is read from the amdgpu `OD_RANGE` table
  (`pp_od_clk_voltage`, 600-2900 MHz on the Ally X), so it stays stable after
  setting a clock (steamos-manager's own min/max collapse to the applied
  clock), with 100 MHz steps like Steam.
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

- **KDE → Steam**: after a profile or TDP change (and every 30 s) `tdpctl`
  writes the active profile into Steam's `config.vdf`
  (`SteamOS/PerformanceProfile`) and the manual TDP state into
  `SteamOS/TDPLimitEnabled` / `SteamOS/TDPLimit` (`Enabled=1` + watts for a
  manual limit below the maximum; blocks removed for automatic TDP), the
  manual GPU clock into `ManualGPUClockEnabled` / `ManualGPUClockHz`, and the
  charge limit into `ChargeLimitEnabled` / `ChargeLimit`, so Gaming Mode reads
  and applies the same settings.
- **Leaving Performance**: like Steam, choosing Balanced or Power Saver
  first restores the hardware TDP limit to the profile maximum and clears
  Steam's stored manual TDP keys; the applet then hides the TDP section
  until Performance is selected again.
- **Steam → KDE**: the Steam QAM writes the profile to `steamos-manager`,
  which the applet polls and displays; `sync` then pushes it to
  power-profiles-daemon, which actually owns `platform_profile`.

- **Restart persistence**: `tdpctl` saves the desired profile, TDP, GPU
  clock and charge limit in `~/.config/tdpctl/state` (kept up to date by the
  applet commands and a small systemd user timer, so changes made in Steam
  are captured too). At login, a `tdpctl-restore.service` runs before the
  Steam launcher in both sessions - `steam-launcher.service` in Gamescope
  (CachyOS Handheld default) and `app-steam@autostart.service` in KDE - and
  applies the saved settings to hardware and writes them into Steam's
  `config.vdf`, so a stale `config.vdf` overwritten by a running Steam client
  on shutdown cannot revert the user's choices.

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

On the ROG Xbox Ally X the upstream `steamos-manager` config clears
`TdpLimit1` unless the active `platform_profile` is `performance`, and it only
re-evaluates that condition when the profile is changed through its own D-Bus
setter. `tdpctl set-profile` therefore sets the profile in
power-profiles-daemon (which owns `platform_profile` on KDE) and then in
`steamos-manager` with the same value, which keeps both providers aligned and
makes the daemon register or drop `TdpLimit1` exactly as Steam's side menu
does. `tdpctl sync` repeats that evaluation once after any profile change
made elsewhere (Steam QAM, PPD applet).

## License

MIT. See [LICENSE](LICENSE).
