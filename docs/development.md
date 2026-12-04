# Development

How the tools are built and tested, and the limits that their design depends
on. For usage, see the [README](../README.md).

## Layout

| Path | What it is |
|------|------------|
| `kube`, `logs` | zsh + fzf. They share `lib/kubetui.zsh`; `kube` also uses `lib/kube-actions.zsh` (actions) and `lib/kube-data.zsh` (feeds) |
| `ports` | zsh + fzf, one self-contained file: it sources no `lib/` |
| `monitor` | zsh wrapper for macOS. `lib/monitor/*.swift` is the core; `cli/` and `app/` hold the two `main.swift` files |
| `monitor-linux` | bash + jq for Hyprland. It shares no code with the macOS version. `lib/monitor/omarchy/` is its bar widget |
| `battery` | zsh wrapper for macOS. `lib/battery/Battery.swift` has the pure rules, `BLE.swift` reads CoreBluetooth |
| `vox` | zsh script; `lib/vox/app/main.swift` is VoxBar |
| `agent-account`, `agent-shim` | bash 3.2, shared code in `lib/agent-account.sh` |
| `gh-shim` | bash 3.2 |

`install.sh` links the tools, so an edit in the clone is live at once. Each
entry point resolves its own link before it looks for `lib/`.

- A value that depends on the machine goes in
  `~/.config/terminal-tools/<tool>.conf` or an environment variable, with a
  default. It never goes in the repository.
- Script messages, help and comments are in English.

## Build

The `monitor` and `battery` wrappers compile their CLI into
`~/.cache/terminal-tools/` when a source is newer than the binary. The menu bar
apps are not live: run `monitor app`, `battery app` or `vox app` after a change.
Each command builds the app into `~/Applications`, signs it ad hoc and starts it
again. To check only that the sources compile, build into a temporary folder:

```sh
out=$(mktemp -d)
swiftc -swift-version 5 lib/monitor/*.swift lib/monitor/app/main.swift -o "$out/MonitorBar"
swiftc -swift-version 5 lib/battery/*.swift lib/battery/app/main.swift -o "$out/BatteryBar"
swiftc -swift-version 5 lib/vox/app/main.swift -o "$out/VoxBar"
rm -rf "$out"
```

An ad hoc signature changes with every build, so macOS can ignore a permission
that an earlier build got (Accessibility for MonitorBar, Bluetooth for
BatteryBar). Reset it with `tccutil reset Accessibility <bundle id>` or
`tccutil reset BluetoothAlways <bundle id>`, and allow it again.

## Test

| Command | Runs on | What it uses |
|---------|---------|--------------|
| `bash tests/agent-account.test.sh` | macOS, Linux | fake homes and binaries; needs `jq` |
| `bash tests/gh-shim.test.sh` | macOS, Linux | a fake `gh` and temporary git repositories |
| `bash tests/monitor-linux.test.sh` | Linux | a fake `hyprctl` and a fake lid; needs bash 4 and `jq` |
| `bash tests/monitor.test.sh` | macOS | fake displays; needs `swiftc` |
| `bash tests/battery.test.sh` | macOS | fake devices; needs `swiftc` |
| `zsh -n <file>` | any | syntax only: `kube`, `logs`, `ports`, `monitor`, `vox`, `battery`, `lib/*.zsh` |

- No test touches a real display, a Bluetooth device, a login, a keychain, the
  network or a cluster. Keep it that way. `tests/monitor.test.sh` builds the
  `CGVirtualDisplay` descriptor and settings, but never a display.
- Displays, Bluetooth, the menu bar apps, the Hyprland widget and the fzf
  screens need a manual check on real hardware. `monitor off` and the virtual
  display change the arrangement of the displays.
- `KUBETUI_DRYRUN=1` prints a kubectl mutation and does not run it. For `vox`,
  set `VOX_HISTORY_FILE` and `VOX_STATE_DIR` to temporary paths.
- Call a child command of the fzf tools directly, with a temporary state
  folder: `ST=$(mktemp -d); echo overview > $ST/view; KUBE_STATE=$ST ./kube --nav next`.
- fzf under a pseudo-terminal is not reliable to read. Check the state files.

## fzf tools (`kube`, `logs`, `ports`)

- One fzf runs until the tool exits. Its bindings call the script again
  (`transform`, `execute`, `reload`). The state is files in a temporary folder
  (`KUBE_STATE`, `LOGS_STATE`, `PORTS_STATE`) that an exit trap removes.
- The headers have 2 or 3 lines, and `change-header` replaces all of them. A
  multi-line `change-header` needs fzf 0.74, the minimum version. A lower
  version was not tested, and below 0.45 there is no `transform`.
- A fzf action argument cannot hold a parenthesis: keep the headers, key bars
  and labels free of them.
- `kube` refreshes heavy views from a cache with a longer limit, so the refresh
  timer does not load the cluster. Rows hold hidden fields after a `\037` byte.
- `ip_index` (`lib/kubetui.zsh`) builds one table of pod, Service, node and
  ingress addresses for the `ips` view and `logs <ip>`. `ip_lookup` filters it
  in the order node, pod, Service, ingress. `_ip_rows` reads only files, so it
  can run on fixtures with no cluster.
- Colors must be readable on light and dark backgrounds. Secondary text uses
  the fixed gray `38;5;243`, not the dim attribute. The palette is `36 32 35 34 31`,
  with no bright colors and no yellow.
- Every mutation asks first, reads the answer from `/dev/tty`, and prints the
  real command. The kubectl ones act on the current context.
- Commands that differ between systems go through the helpers `mtime`, `clip`,
  `url_opener` and `port_busy` in `lib/kubetui.zsh`.

## `monitor` on macOS

- `CGSConfigureDisplayEnabled`, the DDC calls (`IOAVService*`) and the
  `CGVirtualDisplay` classes are private. They are found at run time, and the
  signature of each `CGVirtualDisplay` method that takes arguments is checked
  before the call. A new object with no `displayID` is refused.
- A disabled display leaves the active list, so its id is kept in
  `~/.config/terminal-tools/monitor-disabled`. `off` refuses when the built-in
  panel is inactive. A DDC read is not reliable: check a write on the screen.
- The cable restore listens for a new `IOPortTransportStateDisplayPort`,
  because a disabled display sends no add event. It runs once after 2 s. It is
  skipped for 10 s after an off or on, and for 15 s after a wake.

The virtual display:

- It lives as long as its object, so only MonitorBar owns one. A fixed vendor
  and product id keep it out of the external displays.
- `place` runs 1 s after a wake, the end of a mirror, or a display that is
  added, removed, enabled or disabled. It moves the display past every real
  one. Its own "moved" events schedule nothing. A failed placement or creation
  gets 8 attempts, 1 s apart. An event that schedules a placement starts the
  attempts again.
- Two limits stay until a placement succeeds, the user turns the display on, or
  the Mac wakes. After 8 failed placements the app makes the display again only
  once, and it makes the display at most 8 times without the user, failed
  creations included. A display event does not reset these limits, because the
  events of a new or refused display would start a cycle.
- In a mirror set, in either direction, `place` changes nothing: a new origin
  would take the display out of the set. This is not a success (no limit is
  reset) and not a failure (it uses no attempt). The end of the mirror starts a
  placement. `place` never moves a mirrored display, so it does not cause that
  event, and the placements cannot loop.
- The set counts only when the virtual display and a real one are online and
  one mirrors the other (`CGDisplayMirrorsDisplay`). Another online real display
  can show no picture, so it does not keep the virtual display. The call answers
  0 for a display that mirrors none, and -1 for one that macOS does not list.
  `CGDisplayPrimaryDisplay` knows only hardware mirror sets.
- A mirror answer can be old after a change. It is read at most 8 times, 1 s
  apart, until the next event that schedules a placement. These reads change
  nothing while the answer is a mirror. They have their own count: a failure
  after them still gets its attempts before the display is made again.
- With no real display active and no mirror, the app removes the virtual display
  and adds it again when a real one returns, within the limit above. Without a
  mirror, the placement that follows resets the limit. In a mirror, it does not,
  so the 8 creations can end until a wake or *Turn On*. *Turn Off Virtual
  Display* cancels the return.
- The app never moves a Moonlight window without a click. It only shows a
  warning when the window is not on the virtual display.

The window rescue:

- A 2 s timer runs only while the virtual display is wanted, because no system
  event tells that a window opened. It takes windows from the on-screen window
  list (layer 0, visible, middle on the virtual display), not of Moonlight or
  MonitorBar. The full window list also holds hidden helper windows, so it
  only tells which windows still exist.
- No window counts while the virtual display is inactive, is in a mirror set or
  overlaps a real display: the window can be in view.
- Each window gets 3 automatic attempts, and a move that worked also counts: an
  app that puts its window back must not cause a loop. The counts are reset when
  a display is added, removed, enabled or disabled, by Turn On and by the menu
  item.
- A window can leave the virtual display after the list is read. Its frame at
  rest is checked again before the exit from full screen and before the move. A
  window that is back on a real display stays there, and that is not a failure.
  If no Accessibility window has the listed frame, the list is read again, and
  the window number finds the window. One that is not in that list, or whose
  middle is not on the virtual display, is not a failure. If the list cannot be
  read, the error stays.
- Moves run on a serial queue. Turn Off, a wake and every display event (also a
  new arrangement, mode or mirror) cancel them, because a pass keeps the
  positions from its start. The cancel is read before each write and in each
  wait. A cancelled pass uses an attempt only of the windows that it reached,
  because a move can cause a display event. The windows that it did not reach
  get theirs back at its end. A reset of the counts during the pass wins.
  `place` causes a display event too, so it starts no pass. The next one starts
  with the timer, which does not run while a menu or an alert is open, or with
  an app that comes to the front.

Moving a window with the Accessibility API:

- A full screen window refuses a position, so it leaves full screen first. A
  window in a transition can ignore a request and report success, so the frame
  is read back and the request is sent again, at most 6 times.
- A read that fails is never a frame of zeros. The waits for a settled frame
  and for the exit from full screen have a limit of attempts and of time,
  because a call to an app that does not answer waits for its timeout.
- An alert that starts in a block of the main queue stops that queue until it
  closes. Use `showErrorLater` there.
- Qt's `-qwindowgeometry` cannot name a negative coordinate, so Moonlight gets
  none on the left of or above the main display. Moonlight starts through
  `NSWorkspace`, so it keeps its own privacy permissions.

## `monitor-linux`

- `off` runs `hyprctl eval`, because a Lua configuration rejects
  `hyprctl keyword`. `on` runs `hyprctl reload`, so the monitor rules of the
  user apply again.
- An output with no make and no model is virtual and is never turned off. With
  the external display off and a virtual one on, the state is `streaming`, and
  `auto` does nothing: a reload would start a loop.
- `pause` keeps its PID in `$XDG_RUNTIME_DIR/terminal-tools-monitor.pause`, and
  `auto` leaves a running pause alone.
- Keep the jq code valid for jq 1.7: an object value that uses `//` needs
  parentheses.
- `monitor bar` copies the widget, because Omarchy rejects a linked plugin. Run
  it again after a change. If the bar shows the old widget, restart the shell.

## `battery`

- `retrieveConnectedPeripherals` is empty before `.poweredOn`. Keep a strong
  reference to each peripheral, or its link drops. `.unauthorized` must not
  look like "no device".
- macOS sends no "device connected" event through CoreBluetooth. The app
  watches for an `IOHIDDevice` with the transport `Bluetooth Low Energy` and
  reads 2 s later. Other devices show on the timer, after a wake or on refresh.
- The order is the `show=` order or the name, never the discovery order. Use
  fake device names in the code and the tests.
- The stacked title is a template image, so the menu bar colors it. With a low
  value it has its own colors, and an appearance change draws it again.

## `vox`

- `vox record` must print its input unchanged: Voxtype types that output.
  It must stay fast, so it sources nothing.
- The history file has mode 600. It holds `<epoch>\t<text>` records, with a
  `U+001E` byte between them, and is replaced with a rename.
- VoxBar reads the state file and the PID each second, because the daemon sends
  no event when it stops.

## `agent-account`, `agent-shim` and `gh-shim`

- They must work with bash 3.2, the version that macOS has. The shims need a
  folder of their own that comes first on `PATH`; each one starts the next
  program with its name.
- Build an account home only as `<root>/<provider>/<id>`, and never resolve it.
  Claude Code names its macOS Keychain item after that exact text.
- Links go to `~/.claude/<entry>` or `~/.codex/<entry>`, not to the target of
  that entry. Use `ln -sn`: without `-n`, a link to a folder gets the new link
  inside the shared folder. Only `settings.json` and `plugins` replace an
  existing entry, which moves to a backup first.
- A running program can write `.claude.json` at any time. The merge works on a
  copy and renames it only when `cmp` finds the file unchanged, at most 3 times.
- `aa_refresh` holds a lock file with the PID of its owner. The shell creates it
  with noclobber (`set -C`), because `mkdir` is not exclusive with uutils
  coreutils. A lock whose owner has ended (`kill -0` says "No such process") is
  taken over, and takeovers take turns through `.agent-account.lock.break`. A
  lock without a PID, or with the PID of a live process of another user, is
  never taken over. Exit 1 means that the home is not ready. Exit 2 means that only the MCP servers are not merged;
  the shim warns and continues. `check` only reads; `sync` changes the homes.
- Never print a login file or an API key. The Codex token is decoded inside jq,
  and only the email, the account id and the plan leave it. The Cursor key goes
  only into the environment of the started program.
- `list --json` keeps `name` equal to `id` for older readers, and `label` is
  never null.
- `gh-shim` passes `gh auth` and a preset token through unchanged. It finds the real `gh` with `-ef`, so a link to the shim in any folder on `PATH` is skipped. Two copies (not links) would exec each other, so `GH_SHIM_DEPTH` in the environment stops the chain at 8 levels. It never prints a token: the token goes only into `GH_TOKEN` of the real `gh`.
