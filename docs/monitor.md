# monitor

`monitor` turns the external display off and on without unplugging it. The
[README](../README.md) has the requirements and the installation.
[development.md](development.md) explains how the tool works. The virtual
display for Moonlight has its own page:
[monitor-virtual-display.md](monitor-virtual-display.md).

- [Commands](#commands)
- [macOS](#macos)
  - [MonitorBar](#monitorbar)
  - [Switch the monitor to HDMI](#switch-the-monitor-to-hdmi)
- [Linux with Hyprland](#linux-with-hyprland)
  - [Omarchy bar widget](#omarchy-bar-widget)
  - [Virtual outputs](#virtual-outputs)

## Commands

| Command | System | What it does |
|---------|--------|--------------|
| `monitor` or `monitor status` | both | Shows the state. Linux prints `on`, `off`, `streaming` or `absent` |
| `monitor off` | both | Turns the external display off. On macOS, the USB-C link stays up, so a monitor with Power Delivery keeps charging the Mac |
| `monitor on` | both | Brings the display back |
| `monitor hdmi` | macOS | Switches the monitor to its HDMI input over DDC, then turns the display off |
| `monitor input <n>` | macOS | Sends a raw DDC input value, to find the numbers of your monitor |
| `monitor app` | macOS | Builds and opens MonitorBar, the menu bar app |
| `monitor pause [s]` | Linux | Turns the display off for `s` seconds (default 15), then back on |
| `monitor auto` | Linux | Turns a disabled external display back on when the lid is closed |
| `monitor outputs` | Linux | Prints every output as JSON, with its kind, state and mode, and the reason it is off when one is known |
| `monitor bar` | Linux | Installs the Omarchy bar widget |

`monitor -h` shows the help of the system that it runs on.

## macOS

`monitor` uses a private CoreGraphics call (`CGSConfigureDisplayEnabled`), so a
future macOS can break it. It refuses `off` and `hdmi` while the built-in
display is inactive, for example with the lid closed, because the Mac would have
no screen. A Mac with no built-in display gets the same refusal. The check runs
only when you turn the display off. `monitor input` does not have this check.

The wrapper compiles `lib/monitor/` on the first run and when a source changes.
The binary is in `~/.cache/terminal-tools/`, or in
`$XDG_CACHE_HOME/terminal-tools/` when that variable is set. The ids of the
displays that are off are in `~/.config/terminal-tools/monitor-disabled`.

### MonitorBar

`monitor app` builds **MonitorBar** into `~/Applications/MonitorBar.app`, signs
it ad hoc and opens it. It replaces a copy that runs. Run `monitor app` again
after you change the Swift sources.

MonitorBar is a menu bar icon. It is `display` when the external display is on
and `tv.slash` when it is off. With no external display, the icon is dimmed. The
menu has *Turn Off Display* or *Turn On Display*, and *Launch at Login*, which
the first launch enables. It has no Dock icon and no Cmd-Tab entry. Display
events update the icon, with no polling. The only repeating timer is for the
[window check](monitor-virtual-display.md#windows-on-the-virtual-display): it
reads a window list every 2 seconds, from *Turn On Virtual Display* to *Turn Off
Virtual Display*.

While MonitorBar runs, it turns a display that is off back on when a USB-C cable
with video connects. A plain charger does not trigger it. A display that you
leave off stays off after a relaunch, a login or a wake.

MonitorBar tries 2 seconds after the cable connects. It skips the attempt within
10 seconds of a display off or on, and within 15 seconds of a wake. So a cable
that you plug in during sleep or just after a wake can have no effect. Use the
menu then.

### Switch the monitor to HDMI

A display that is off keeps its link, so the auto source switch of a monitor
does not see the Mac leave or come back. `monitor hdmi` and the menu item
*Turn Off & Switch to HDMI* first ask for the HDMI input over DDC/CI, the
control channel inside the video link. This needs Apple Silicon, and so does
`monitor input`. The request goes to the first external display service that
the Mac lists. It uses private calls (`IOAVService*`) that a future macOS can
remove.

The input numbers depend on the vendor. The MCCS standard uses 17 for HDMI-1,
and Samsung uses 5. The default is 17. Set yours in
`~/.config/terminal-tools/monitor.conf`:

```ini
hdmi_input=5
```

To find the number, run `monitor input <n>` and look at the screen. Some monitors
have no DDC value for their USB-C input. For those, the switch *back* to the Mac
is a manual step.

## Linux with Hyprland

On Linux, `install.sh` links `monitor` to `monitor-linux`, a bash script for
Hyprland. It shares no code with the macOS version.

- `off` disables every active external output with
  `hyprctl eval 'hl.monitor({ output = …, disabled = true })'`, so the windows
  move to the built-in display. It refuses when the lid is closed or when no
  built-in display is active.
- `on` runs `hyprctl reload`, which applies your monitor rules again (mode and
  position). For an output that is enabled but asleep, it turns the picture on
  with DPMS, the display power signal.
- `pause` disables the outputs, waits, and reloads. **It also runs with the lid
  closed, so there can be no screen until it ends.** If you stop `pause` early,
  it does not reload: run `monitor on`.
- `auto` acts only when the lid is closed, and it leaves a running pause alone.

An output whose name starts with `eDP`, `LVDS` or `DSI` is a built-in display.

### Omarchy bar widget

`monitor bar` copies `lib/monitor/omarchy/` into
`~/.config/omarchy/plugins/terminal-tools.monitor/` and enables the widget on
the right side of the bar. With `XDG_CONFIG_HOME`, the folder is in
`$XDG_CONFIG_HOME/omarchy/plugins/`. Run `monitor bar` again after you change
the widget.

The widget is an icon that opens a menu. The menu has *Turn off* and *Turn off
for 15 s* when the display is on, and *Turn on* when it is off. In the
`streaming` and `absent` states, it has no action. The widget runs `monitor` by
name, so the command must be on the `PATH` of the bar. It shows an error with
`notify-send`.

It refreshes every 5 seconds and after a monitor event. Each refresh also runs
`monitor auto`: when the lid is closed, a disabled external display comes back
on by itself, unless a pause runs or the state is `streaming`.

### Virtual outputs

A virtual output is a headless display with no make and no model. A
game-streaming server (Sunshine, for example) can create one for a remote
client. It never counts as an external display, so `off` and `pause` never
touch it.

When no external display is on and a virtual output is enabled,
`monitor status` prints `streaming`. `auto` then does nothing, because a reload
would start a loop when your monitor rules turn the external display off. The
widget shows a cast icon. Its menu lists every output with its state, for
example `off · streaming`, `off · lid closed` or `on · 1920×1080`.
