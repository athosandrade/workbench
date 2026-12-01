# vox

`vox` keeps the last [Voxtype](https://github.com/peteonrails/voxtype)
dictations, so that you can copy one again. The [README](../README.md) has the
requirements and the installation. [development.md](development.md) explains how
the tool works.

## Commands

| Command | What it does |
|---------|--------------|
| `vox` | Lists the saved dictations, newest first |
| `vox copy [n]` | Copies entry `n` to the clipboard (1 = newest, the default) |
| `vox clear` | Deletes the history. **It does not ask first** |
| `vox status` | Prints `ready`, `recording`, `transcribing` or `not running` |
| `vox hook` | Prints the Voxtype config that saves each dictation |
| `vox record` | The hook: it prints its input unchanged, then saves it |
| `vox app` | Builds and opens VoxBar, the menu bar app (macOS) |

## History

Voxtype types each dictation and keeps no copy, so a dictation that it types
into the wrong window is lost. `vox record` is a Voxtype post-process hook.
Voxtype sends it the text on stdin and types what it prints. It prints the text
unchanged, and then saves it. It does not save a text that has only spaces. If
the hook fails, Voxtype types the original text.

1. Run `vox hook`.
2. Add the lines that it prints to the Voxtype `config.toml`. The file is
   `~/Library/Application Support/voxtype/config.toml` on macOS and
   `~/.config/voxtype/config.toml` on Linux.
3. Restart the daemon. On macOS:
   `launchctl kickstart -k gui/$(id -u)/io.voxtype.daemon`.

The lines look like this:

```toml
[output.post_process]
command = "/path/to/terminal-tools/vox record"
timeout_ms = 2000
```

The path is absolute because the daemon does not see `~/.local/bin`.

**The history is plain text.** The last 15 dictations stay in
`~/.local/share/terminal-tools/vox-history` with mode 600, so only your user can
read the file. With `XDG_DATA_HOME`, the file is in
`$XDG_DATA_HOME/terminal-tools/`.

| Variable | Default | Effect |
|----------|---------|--------|
| `VOX_HISTORY_MAX` | `15` | The number of dictations that `vox record` keeps. Set it where the daemon runs the hook |
| `VOX_HISTORY_FILE` | the path above | The history file |
| `VOX_STATE_DIR` | `/tmp/voxtype` | The folder that `vox status` reads. VoxBar does not use it |

`vox` and VoxBar must use the same history file. A menu bar app does not get the
variables of your shell.

## VoxBar

`vox app` builds **VoxBar** into `~/Applications/VoxBar.app` and opens it. It
replaces a copy that runs. The icon shows the state of the daemon:

| Icon | State |
|------|-------|
| `mic` | Ready |
| `mic.fill`, red | Recording |
| `hourglass` | Transcribing |
| Triangle, orange | A transcription that takes 90 seconds or more, which VoxBar shows as stuck |
| `mic.slash` | The daemon is not running |

The menu has:

- *Restart Voxtype*, or *Start Voxtype* when the daemon is not running. Both run
  `launchctl kickstart -k`.
- *Open Log*, which opens `~/Library/Logs/voxtype/stdout.log` in Console.
- The recent dictations with the date and time. A click copies the full text,
  and the tooltip shows it.
- *Clear History…*, which asks first.
- *Launch at Login*, which the first launch enables, and *Quit VoxBar*.

VoxBar has no Dock icon. It reads `/tmp/voxtype/state` and `/tmp/voxtype/pid`
once a second, and the history when the menu opens. The daemon writes these
files with `state_file = "auto"` in its config.
