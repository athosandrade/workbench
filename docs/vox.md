# vox

`vox` keeps the last [Voxtype](https://github.com/peteonrails/voxtype)
dictations, so that you can copy one again. It is for Linux. The [README](../README.md) has the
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

## History

Voxtype types each dictation and keeps no copy, so a dictation that it types
into the wrong window is lost. `vox record` is a Voxtype post-process hook.
Voxtype sends it the text on stdin and types what it prints. It prints the text
unchanged, and then saves it. It does not save a text that has only spaces. If
the hook fails, Voxtype types the original text.

1. Run `vox hook`.
2. Add the lines that it prints to the Voxtype config file,
   `~/.config/voxtype/config.toml`.
3. Restart the daemon.

The lines look like this:

```toml
[output.post_process]
command = "/path/to/workbench/vox record"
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
| `VOX_STATE_DIR` | `$XDG_RUNTIME_DIR/voxtype`, or `/tmp/voxtype` without that variable | The folder that `vox status` reads. The daemon writes there with `state_file = "auto"` in its config |
