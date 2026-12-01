# battery

`battery` shows the battery of the connected Bluetooth devices on macOS. The
[README](../README.md) has the requirements and the installation.
[development.md](development.md) explains how the tool works.

macOS shows the battery of some Bluetooth devices and not of others. Many BLE
(Bluetooth Low Energy) keyboards report it only through the standard GATT
Battery Service (`0x180F`, Battery Level `0x2A19`), and macOS does not show it.
`battery` asks each connected device for that value with CoreBluetooth. It does
not scan. It lists the devices with this service that are already connected to
the Mac, and it opens its own link over each existing connection.

## Commands

| Command | What it does |
|---------|--------------|
| `battery` or `battery status` | One line for each device: name, label and percent |
| `battery -a` or `battery --all` | The same, with the devices that `show=` hides |
| `battery app` | Builds and opens BatteryBar, the menu bar app |

An example with two devices:

```console
$ battery
My Keyboard  KB   94%
My Mouse     MS  100%
```

A value at or below `low=` ends with `low`. The command waits at most 6 seconds.
A device with no value then shows `--`.

The wrapper compiles `lib/battery/` on the first run and when a source changes.
The binary is in `~/.cache/terminal-tools/`, or in
`$XDG_CACHE_HOME/terminal-tools/` when that variable is set.

## Configuration

The labels and the other options are in
`~/.config/terminal-tools/battery.conf`. `BATTERY_CONFIG` sets another file. An
example:

```ini
My Keyboard=KB
My Mouse=MS
# optional: only these devices (name or label), in this order
show=KB,MS
# optional: mark a value at or below this percent (default 20, from 0 to 100)
low=20
# optional: seconds between two reads of every device (default 1800, 10 or more)
interval=1800
# optional: the menu bar title, two lines per column (default) or one line
layout=stacked
```

- The name on the left is the one that `battery -a` prints. It can have an `=`:
  the label is the text after the last one.
- A comment goes on its own line.
- A device with no label shows the first two letters or digits of its name, in
  upper case.
- With no `show=` line, every device shows, sorted by name. With one, only the
  devices in the list show, in that order.
- `layout` is `stacked` or `inline`. A value of `low`, `interval` or `layout`
  that is not valid is ignored.

## BatteryBar

`battery app` builds **BatteryBar** into `~/Applications/BatteryBar.app` and
opens it. It replaces a copy that runs.

With two or more devices, the title shows the labels and percents in small type,
two lines per column: `KB 94%` over `MS 100%`. A third device starts a second
column. One device uses one line. `layout=inline` puts all of them on one line:
`KB 94%  MS 100%`. A value at or below `low=` gets a warning sign and turns
orange. When no device can be shown, the item is a battery icon alone.

The menu has:

- each device, with its full name and percent, and the number of devices that
  `show=` hides;
- *Refresh Now*, with the time of the last value;
- *Open Config…*, which writes a commented template when the file is missing;
- *Launch at Login*, which the first launch enables, and *Quit BatteryBar*.

BatteryBar has no Dock icon. It reads every device again each `interval=`
seconds (30 minutes by default) and 5 seconds after a wake. A device that sends
notifications also updates when its value changes. When a BLE keyboard or mouse
connects or disconnects, BatteryBar starts a new read 2 seconds later. Other new
devices show on the next read or on *Refresh Now*.

BatteryBar reads the config again when the menu opens, on *Refresh Now* and at
each timed read.

## Limits

- A device that reports its battery only through a vendor protocol has no
  Battery Service and does not show. An example is a Logitech mouse on a Logi
  Bolt or Unifying receiver, which uses HID++.
- Bluetooth Classic devices without BLE do not show.
- The first run asks for the Bluetooth permission: for your terminal app
  (`battery`) and for BatteryBar (`battery app`).
- The ad hoc signature changes with each build, so macOS can ignore an earlier
  grant of BatteryBar. [Build](development.md#build) has the reset command.
