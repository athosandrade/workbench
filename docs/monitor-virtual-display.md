# Virtual display of MonitorBar

This page covers the virtual display for a
[Moonlight](https://moonlight-stream.org) stream, on macOS.
[monitor.md](monitor.md) covers the commands, MonitorBar and Linux.

- [Use it with Moonlight](#use-it-with-moonlight)
- [When the displays change](#when-the-displays-change)
- [Windows on the virtual display](#windows-on-the-virtual-display)
- [Settings](#settings)
- [Limits](#limits)

## Use it with Moonlight

MonitorBar can add a display that has no screen. macOS extends the desktop onto
it, and nothing shows it. It is a place for a Moonlight stream, which shows and
controls a remote machine.

- *Turn On Virtual Display* creates it beside the external monitor, or beside
  the built-in panel when there is no monitor. It goes past any other display
  on that side.
- *Open Moonlight on Virtual Display* starts a borderless stream with the size
  of that display.
- When Moonlight already runs, the menu has *Move Moonlight to Virtual Display*
  instead. The open window moves there, and the stream stays connected.
- *Move Moonlight to Main Display* puts the window back in its place from before
  the move. The title bar must be in reach there. With no such place, the window
  goes to the middle of the external monitor, or of the built-in panel when
  there is no monitor. A window that is on a real display stays there.

Move the pointer past the edge of the monitor, on the side of the virtual
display. It enters the stream and controls the remote machine, while you look at
the screen of that machine. MonitorBar starts the stream with Moonlight's
absolute mouse mode (`--absolute-mouse`). That mode does not capture the pointer,
so the pointer returns to the Mac when you move it back out. A stream that
already runs keeps its own mouse mode. The keyboard goes to the machine whose
window has the focus: click once inside the stream.

You cannot see the display, so the menu shows its size and position. It exists
only inside MonitorBar. When you quit the app or choose *Turn Off Virtual
Display*, the display goes away, and macOS moves its windows back.

## When the displays change

**No real display.** When no real display is active and no real display is in a
mirror with the virtual one, MonitorBar removes the virtual display. It adds it
again when a real display comes back, for example when you open the lid or after
a wake. Until then, the menu says *waiting for macOS*, and *Turn Off Virtual
Display* cancels the return.

**Limit of the automatic creations.** MonitorBar makes the display by itself at
most 8 times with no successful placement. Then it waits until the Mac wakes or
you choose *Turn On Virtual Display*. If there is no display then, the menu says
*stopped after 8 tries*.

**Mirroring.** While the virtual display and a real one mirror each other, in
either direction, MonitorBar leaves the virtual display where it is. It places
the display again when the mirror ends.

**A monitor that you plug in or out.** The virtual display moves to its new
place by itself. macOS can move the Moonlight window off the virtual display
then. MonitorBar does not move the window back by itself. For a window that it
opened or moved there, the icon gets a warning badge and the menu says
*Moonlight left the virtual display*. Use *Move Moonlight to Virtual Display*.
This check needs the Accessibility permission. Without it, the icon also gets
the badge, and the menu shows *Allow Accessibility for Window Checks*.

## Windows on the virtual display

Only Moonlight belongs on the virtual display, but other windows can land there.
macOS moves the windows of an unplugged monitor, an app opens a new window on
the display under the pointer, or an app restores its last place.

While the virtual display is on, MonitorBar moves these windows to the main
display, the one with the menu bar. If the virtual display is the main one, they
go to the display that it sits beside.

- A window counts when it is on screen, visible, on the normal window level, and
  its middle is on the virtual display. Windows of Moonlight and of MonitorBar
  do not count. A Moonlight window moves only when you choose it in the menu.
- The window keeps its size when it fits. If not, it shrinks to the usable area.
- It keeps its relative place: a window in the top left corner goes to the top
  left corner. A window as wide or as tall as the virtual display is centered on
  that axis.
- A full screen window leaves full screen and comes back as a plain window.

MonitorBar looks every 2 seconds and when an app comes to the front, because no
system event tells that a window opened. The timer does not run while its menu
is open, and no automatic move starts while a mouse button is down. While the
virtual display mirrors a real one, or their areas overlap, MonitorBar starts no
move.

Each window gets 3 automatic attempts, and a move that worked also counts. A
window that stays there, or that its app puts back, then waits for one of these:

- you choose *Move Other Windows to Main Display*;
- you turn the virtual display on again;
- a display is added, removed, enabled or disabled.

*Turn Off Virtual Display*, a wake and any change of the displays cancel the
moves that still run. A change of the arrangement, the resolution or the
mirroring also counts.

While a window is there, the icon has the warning badge. The menu says
*N windows on the virtual display* and has *Move Other Windows to Main Display*.
The move needs the Accessibility permission. Without it, the windows only get
the badge, and the menu shows *Allow Accessibility for Window Checks*.

`monitor off`, `on`, `hdmi` and `status` do not count the virtual display as an
external display.

## Settings

The settings are in `~/.config/terminal-tools/monitor.conf`:

```ini
# Required for Open Moonlight: a host that is already paired in Moonlight.
moonlight_host=my-linux-box
# The app to stream. Default: Desktop, the one Sunshine defines.
moonlight_app=Desktop
# Default 1920x1080. It is also the stream resolution.
# From 320x200 to 7680x4320.
virtual_size=1920x1080
# right (default) or left of the monitor.
virtual_side=right
# Points below the monitor's top edge; a negative value is above.
# Default 0. From -10000 to 10000.
virtual_y=0
```

A comment goes on its own line: the text after `=` is the value, to the end of
the line. When a key repeats, the last valid line wins. MonitorBar ignores a
value that is not valid.

## Limits

- It uses the private `CGVirtualDisplay` classes, found at run time. On a macOS
  without them, the menu says so and the rest of MonitorBar works. If macOS
  changed a method that MonitorBar calls, *Turn On Virtual Display* shows an
  error.
- The Dock and the menu bar can land on a display that you cannot see. So can a
  window that MonitorBar cannot move or cannot see. It sees only the windows on
  the Space that the virtual display shows. While Moonlight is in full screen
  there, the windows on the desktop Space of that display are hidden behind it.
  *Move Moonlight to Main Display* shows that Space again. When you turn the
  virtual display off, macOS moves the windows back.
- MonitorBar places a new stream with Qt's `-qwindowgeometry +x+y`, at a point
  100 points inside the top left corner of the display. The option cannot name a
  negative coordinate. Coordinates start at the top left of the main display, so
  this can happen with `virtual_side=left` or with a display above the main one.
  Moonlight then opens where it was last. Use *Move Moonlight to Virtual
  Display*.
- The *Move* items need the Accessibility permission (System Settings >
  Privacy & Security > Accessibility). macOS asks on the first use. The grant
  belongs to one build. After `monitor app`, remove MonitorBar from that list and
  add it again, or run
  `tccutil reset Accessibility com.athosmartinez.terminal-tools.monitorbar`.
- *Move Moonlight to Virtual Display* always asks for full screen, so that the
  video covers the display and the pointer maps 1:1. When *Move Moonlight to
  Main Display* uses the remembered place, the window also becomes full screen
  or a plain window again, as it was. A window in full screen leaves it and
  moves. It enters full screen again when that is its final state. This takes
  some seconds, and the stream stays connected.
- *Turn Off Virtual Display* clears the remembered places. So does the end of
  the Moonlight process, for its own window.
- When a move does nothing, the steps are in the log:
  `/usr/bin/log show --last 5m --predicate 'subsystem == "com.athosmartinez.terminal-tools.monitorbar"'`.
- The *Move* items move the main window of Moonlight, also when it shows the
  host list and not a stream.
- The Mac still decodes the video that nobody watches. A lower bitrate in
  Moonlight can reduce that work.
