<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/cover-dark.png">
  <img src=".github/assets/cover-light.png" alt="terminal-tools: Small terminal tools for macOS and Linux" width="1280">
</picture>

# terminal-tools

Small terminal tools for macOS and Linux, for people who work with Kubernetes, external displays, Bluetooth devices, dictation, or several GitHub and AI agent accounts.

## Status

The tools run from a clone of this repository. `install.sh` links them, and the Swift parts are compiled on your Mac. Some tools run on one system only: see [Requirements](#requirements).

Nothing here is tied to one machine. A value that depends on the machine, such as the HDMI input number of a monitor, stays outside the repository, in `~/.config/terminal-tools/` or in an environment variable.

## Demo

`ports` with demo data: the list of processes that listen on TCP ports, and the details of the selected one.

![The ports picker in a terminal. The list on the left has the port, process, PID and user. The pane on the right has the PID, user, uptime, command and ports of the selected process.](docs/ports.png)

## Tools

| Tool | What it does | Reference |
|------|--------------|-----------|
| `kube` | Shows a Kubernetes cluster in seven views, with the problems on top of the first one. It has metrics and actions such as restart, scale, exec and port-forward. | [kube](docs/fzf-tools.md#kube) |
| `logs` | Follows the logs of Deployments, StatefulSets, DaemonSets and standalone Jobs in all namespaces, and connects again when the stream ends. | [logs](docs/fzf-tools.md#logs) |
| `ports` | Shows the processes that listen on TCP ports and stops them after a confirmation. | [ports](docs/fzf-tools.md#ports) |
| `monitor` | Turns the external display off and on without unplugging it. On macOS, a USB-C monitor with Power Delivery keeps charging the Mac. The menu bar app, MonitorBar, can also add a [virtual display](docs/monitor-virtual-display.md) for a [Moonlight](https://moonlight-stream.org) stream. On Linux with Hyprland, it also has a pause and an Omarchy bar widget. | [monitor](docs/monitor.md) |
| `vox` | Keeps the last 15 [Voxtype](https://github.com/peteonrails/voxtype) dictations, so that you can copy one again. The menu bar app, VoxBar (macOS), also shows the state of Voxtype and can restart it. | [vox](docs/vox.md) |
| `battery` | Shows the battery of connected Bluetooth devices that have the standard GATT Battery Service, also of keyboards that macOS shows no battery for. The menu bar app is BatteryBar. | [battery](docs/battery.md) |
| `gh-shim` | Runs as `gh`. With several GitHub accounts, it uses the account that git uses for the current repository. | [gh-shim](docs/gh-shim.md) |
| `agent-account` | Keeps several [Claude Code](https://docs.anthropic.com/en/docs/claude-code), [Codex](https://github.com/openai/codex) and Cursor CLI accounts, with optional labels and tags. You choose the one that the next session uses. A running session keeps its account. | [agent-account](docs/agent-account.md) |

## Quick start

### Requirements

| Tool | System | What it needs |
|------|--------|---------------|
| `kube`, `logs` | macOS, Linux, WSL2 | `zsh`, [fzf](https://github.com/junegunn/fzf) 0.74 or later, and [kubectl](https://kubernetes.io/docs/tasks/tools/) with a context. CPU and memory need `metrics-server` |
| `ports` | macOS, Linux, WSL2 | `zsh`, `lsof` (macOS has it; on Debian or Ubuntu, `apt install lsof`), and fzf 0.74 or later for the picker |
| `monitor` | macOS | `zsh` and `swiftc`. The HDMI switch needs Apple Silicon |
| `monitor` | Linux with Hyprland | `bash` 4 or later and `jq`. The bar widget needs Omarchy |
| `vox` | macOS, Linux | `zsh` and Voxtype. VoxBar needs macOS and `swiftc` |
| `battery` | macOS | `zsh`, `swiftc` and the Bluetooth permission |
| `gh-shim` | macOS, Linux | `bash`, `git` and the [GitHub CLI](https://cli.github.com) |
| `agent-account` | macOS, Linux | `bash`, `jq`, and at least one of Claude Code, Codex or the Cursor CLI |

`swiftc` comes with the Xcode Command Line Tools (`xcode-select --install`). The menu bar apps need macOS 13 or later. The copy and "open URL" actions use a [tool of your system](docs/fzf-tools.md#system-notes).

### Install

```bash
git clone https://github.com/athosmartinez/terminal-tools.git
cd terminal-tools
./install.sh
```

`install.sh` prints one `linked` line for each link that it makes:

- `kube`, `logs`, `ports`, `monitor`, `vox`, `battery` and `agent-account` go in `~/.local/bin`. Put this folder on your `PATH`.
- The shims `gh`, `claude`, `codex`, `cursor-agent` and `agent` go in `~/.local/share/terminal-tools/shims`. They work only when this folder comes **first** on your `PATH`. Read [gh-shim](docs/gh-shim.md#installation-on-path) and [agent-account](docs/agent-account.md#put-the-shims-first-on-path) before you change it.

**`install.sh` replaces a link with the same name.** It skips a file or folder that is not a link. To use other folders, set `BIN` and `SHIMS`, for example `BIN=~/bin ./install.sh`.

Keep the clone, because the links point to it. A change in the clone is live at once, except in the menu bar apps and the Omarchy widget: build or install those again. Most tools need `lib/` next to them.

## Usage

```bash
kube                 # open the cluster views
logs <query>         # follow the only match, or choose one
ports 3000           # list the matches of 3000: port, PID or name
ports kill 3000      # stop all the matches, after a confirmation
monitor off          # turn the external display off
monitor on           # turn it back on
monitor app          # build and open MonitorBar (macOS)
vox copy             # copy the newest dictation
battery              # show the batteries (macOS)
agent-account list   # list the accounts
```

Press `?` in the main list of `kube`, `logs` or `ports` for its keys. These three tools, `monitor`, `vox`, `battery` and `agent-account` show their help with `-h`. The reference pages in the [Tools](#tools) table have all the commands, keys, settings and limits.

## Architecture

Each tool is a script in the root folder. `kube` and `logs` share zsh code in `lib/`, and `ports` is one self-contained file. The macOS `monitor` and `battery` compile Swift code from `lib/`, and the menu bar apps are also there. `monitor-linux` shares no code with the macOS version. [docs/development.md](docs/development.md) has the layout, the design decisions and the build.

## Limits

- **Cluster:** `kube` and `logs` use your **current** `kubectl` context. Changes in `kube` ask for confirmation first. `exec` and port-forward do not.
- **Drain:** it deletes the data in the `emptyDir` volumes of the pods that it evicts. [Actions menu](docs/fzf-tools.md#actions-menu) has the exact command.
- **Private macOS calls:** `monitor`, its HDMI switch and the virtual display use them, so a future macOS can break them.
- **No screen:** on macOS, `monitor off` and `monitor hdmi` refuse when the built-in display is inactive, but `monitor input` has no such check. On Linux, `monitor off` has a similar check, but `monitor pause` also runs with the lid closed.
- **Virtual display:** you cannot see it, and the Dock, the menu bar or a window can land there. Window moves need the Accessibility permission. Read [its limits](docs/monitor-virtual-display.md#limits).
- **Dictations:** `vox` saves them in plain text, in a file that only your user can read (mode 600). `vox clear` does not ask for confirmation.
- **Battery:** a device that uses only a vendor protocol, or Bluetooth Classic without BLE, does not show.
- **Accounts:** the `agent-account` folder holds logins and API keys. Do not put it in a repository. At a start, the shared definition of an MCP server replaces a different one in a Claude Code account, with no backup. `remove` deletes the home of an account, and you cannot undo it.
- **WSL2:** `ports` sees only the WSL network namespace, not the ports of Windows processes.

## Development and tests

```bash
bash tests/agent-account.test.sh
bash tests/gh-shim.test.sh
bash tests/monitor-linux.test.sh   # Linux
bash tests/monitor.test.sh         # macOS
bash tests/battery.test.sh         # macOS
```

The tests use fakes. They touch no real display, Bluetooth device, login, keychain, network or cluster. The menu bar apps, the Hyprland widget, the fzf screens and the real hardware need a manual check. `kube`, `logs`, `ports` and `vox` have only a syntax check (`zsh -n`). GitHub Actions runs the tests and the syntax checks on each pull request and on each push to `main`. [Test](docs/development.md#test) has what each test needs.

## License

MIT, see [LICENSE](LICENSE).
