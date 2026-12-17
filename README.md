# Oma_HUD Control — bar widget for the Oma_HUD companion

Bar control panel for the [Oma_HUD companion](https://github.com/bjorksander-netizen/Oma_HUD)
overlay plugin for Omarchy.

Adds a bar icon that opens a scrollable popup with live settings, grouped into
clean sections (header with **Reset Defaults** and close button):

- HUD name (default `Oma_HUD`, up to 16 characters) and presets:
  Compact / Normal / Show-off
- Appearance: layer (`top` / `normal` / `bottom`), size, opacity, glow
  intensity, follow theme and reduce motion
- Behavior: all workspaces, center on empty workspace, auto assemble, agent
  effects, opt-in external internet check and weather lookup
- Stats & sound: system stats, system stat text & icons (rings stay active
  when hidden), sound effects and sound volume
- Companion & status: show companion, reset position, plus live agent status
  (working/idle, approval, error)

## Screenshots

| Top | Lower sections |
|---|---|
| ![Oma_HUD Control top](docs/panel-top.png) | ![Oma_HUD Control sections](docs/panel-sections.png) |

## Requirements

- The **Oma_HUD companion** overlay plugin (`bjorn.oma-hud`) installed and enabled:
  <https://github.com/bjorksander-netizen/Oma_HUD>
- Its helper CLIs `oma-hud-settings` and `oma-hud-agent` in `~/.local/bin` (installed
  by the companion's `install.sh`) and `~/.local/bin` available in the
  Omarchy shell's `PATH` (the widget calls `oma-hud-settings` by name).

## Install

```bash
omarchy plugin add https://github.com/bjorksander-netizen/Oma_HUD-control.git --enable
```

Then place **Oma_HUD Control** on the bar when prompted (default section: right).

### Updating

```bash
omarchy plugin update bjorn.oma-hud-control
omarchy restart shell
```

## Usage

Click the Oma_HUD bar icon to open the control popup. Slider writes are coalesced
while dragging and always go through `oma-hud-settings`, so the settings file
stays consistent with changes made by dragging or clicking the HUD. Mouse wheel
scrolls the panel even over a slider; **Reset Defaults** restores every HUD
setting to its default.

## Removal

```bash
omarchy plugin remove bjorn.oma-hud-control
```

If you no longer need the companion, remove Oma_HUD as described in its
[README](https://github.com/bjorksander-netizen/Oma_HUD#removal).

## License

MIT — see [LICENSE](LICENSE).
