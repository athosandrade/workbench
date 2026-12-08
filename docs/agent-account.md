# agent-account

`agent-account` keeps several logged-in accounts of Claude Code, Codex and the
Cursor CLI (`cursor-agent`). You choose the account that the next session uses.
The [README](../README.md) has the requirements and the installation.
[development.md](development.md) explains how the tool works.

- [How accounts work](#how-accounts-work)
- [Files and account names](#files-and-account-names)
- [What the accounts share](#what-the-accounts-share)
- [Commands](#commands)
- [Add an account](#add-an-account)
- [Check and sync](#check-and-sync)
- [Remove an account](#remove-an-account)
- [How the shim chooses the account](#how-the-shim-chooses-the-account)
- [Put the shims first on PATH](#put-the-shims-first-on-path)

## How accounts work

Each account other than `default` has its own home folder.

- For Claude Code and Codex, the folder becomes the `CLAUDE_CONFIG_DIR` or the
  `CODEX_HOME` of its sessions. It links the entries of `~/.claude` or
  `~/.codex`, such as settings, skills, hooks, plugins and sessions. It keeps
  its own login. [What the accounts share](#what-the-accounts-share) has the
  exceptions.
- For Cursor, the folder holds only an API key.

The account `default` is the normal setup: `~/.claude` (with `~/.claude.json`),
`~/.codex`, or Cursor's own login. You choose the active account by hand. The
next session uses it, and a running session keeps its own.

## Files and account names

The registry is in `$AGENT_ACCOUNTS_HOME`. The default is
`~/.local/share/agent-accounts`, or `$XDG_DATA_HOME/agent-accounts` when that
variable is set. **It holds logins and API keys: never put it in a repository.**

```text
~/.local/share/agent-accounts/
  claude/active         one line: the id of the active account (missing = default)
  claude/accounts.json  {"<id>": {"label": "...", "tag": "..."}}, optional
  claude/work/          the home of account "work" = its CLAUDE_CONFIG_DIR
  codex/work/           = its CODEX_HOME
  cursor/work/api-key   the API key of Cursor account "work" (mode 600)
```

- An account **id** has lowercase letters, digits, `.`, `_` and `-`, at most 32
  characters. It starts with a letter or a digit. It cannot be `active` or
  `accounts.json`, and `default` is the normal setup. The folder name is the id.
- A **label** (what people read, for example the short part of the email) and a
  **tag** (free text, for example `work` or `personal`) are optional. Without a
  label, the id is shown.

## What the accounts share

### Claude Code

- **Links.** The home links the entries of `~/.claude` except `.claude.json` and
  `.credentials.json`. At each start, the shim links the entries that are new in
  `~/.claude`. It keeps an entry that already exists in the home, except
  `settings.json` and `plugins`.
- **`.claude.json`.** The first one is a copy of `~/.claude.json` without these
  keys, which hold the account identity, API key data and account state:
  `oauthAccount`, `userID`, `primaryApiKey`, `customApiKeyResponses`,
  `orgModelDefaultCache` and `penguinModeOrgEnabled`. Other keys are copied.
- **MCP servers.** At each start, the shim merges the user-scope MCP servers
  (`mcpServers` of `~/.claude.json`) into the `.claude.json` of the account. A
  missing or different server takes the shared definition. **This replaces the
  account's own definition of that name, with no backup.** A server that only
  the account has stays, and `check` lists it.
- **A running session can write the same file.** The merge works on a copy. It
  compares the file with that copy just before it replaces the file. If the file
  changed, the merge starts again, at most 3 times in total. Then it stops with
  a message and does not change the file. A write between the comparison and the
  replacement can still be lost.
- **`settings.json` and `plugins` always link to `~/.claude`**, when they exist
  there. Claude Code can write its own copy into a new home before the links
  exist (at the first login, or with `/config`). That account then runs without
  your hooks, env and plugins. The shim and the `add`, `use`, `login` and `sync`
  commands move such a copy to `<name>.bak.<date-time>.<pid>` in the home. Then
  they put the link in its place. They never delete the copy.
- **Keychain.** On macOS, Claude Code keeps the login in the Keychain, in an item
  named after the home path. If you move a home, log in again.
- **Without `jq`,** the shim still makes the links and starts Claude Code. It
  shows a message and does not update `.claude.json`.

### Codex

The home links the entries of `~/.codex` except `auth.json`, `auth.json.lock`
and `auth.lock`. It keeps an entry that already exists in the home. The sessions
are shared, so `codex resume` works in every account when `sessions` is a link.

### Cursor

On macOS, `cursor-agent` keeps its login in Keychain items with fixed names, so
a second config folder does not give a second login. A Cursor account other than
`default` is an API key. The shim passes it as `CURSOR_API_KEY`. The config
stays the normal one.

### Several starts at the same time

Starts of the same Claude Code or Codex account take turns. They use a lock
file, `.agent-account.lock`, in the home. A start waits up to about
10 seconds, and then it stops with an error. The message names the process that
holds the lock. A lock whose process has ended is taken over. This also applies
to a lock folder from an older version. A lock with no process in it is never
taken over: the start waits, and the message says `pid unknown`.

Takeovers take turns through a second file, `.agent-account.lock.break`. A
start that stops in the middle of a takeover can leave this file. The next
takeover then waits, and the message names both files. If no start runs, remove
both files.

## Commands

`<provider>` is `claude`, `codex` or `cursor`.

```sh
agent-account list                      # the accounts: label, tag, email, login state, id; * = active
agent-account list --json               # as JSON: id, label, tag, email, logged_in, account_id, plan (Codex)
agent-account add <provider> <id> [--label <text>] [--tag <text>]
agent-account set <provider> <id> [--label <text>] [--tag <text>]   # "" clears it
agent-account login <provider> <id>     # log in to it (interactive)
agent-account use <provider> <id|label> # new sessions use it; "default" goes back
agent-account env <provider> [<id|label>] # CLAUDE_CONFIG_DIR=... / CODEX_HOME=... / CURSOR_API_KEY_FILE=...
agent-account remove <provider> <id> [--yes]
agent-account sync [<provider> [<id|label>]]  # update the homes now, as the shim does at a start
agent-account check [claude [<id|label>]]     # what each Claude account lacks from ~/.claude
```

A label works only when it names one account. If it names several, use the id.

`list` and `env` never print a token or a key. For Cursor, `env` prints the path
of the key file.

## Add an account

1. Create its home: `agent-account add claude work --label alice --tag work`.
2. Log in, in your own terminal: `agent-account login claude work`. This is the
   same as `CLAUDE_CONFIG_DIR=<home> claude auth login`.
   - For Codex, `agent-account login codex work` runs
     `CODEX_HOME=<home> codex login`. You can also copy an `auth.json` that you
     already have into the home.
   - For Cursor, `agent-account login cursor work` reads the API key without
     showing it and saves it in the home with mode 600. The key never goes to
     the shell history or the screen.
3. Use it: `agent-account use claude work`, or the label:
   `agent-account use claude alice`.
4. Check it with `agent-account list`.

`add` also works on a home that already exists. It updates the home as a start
does: it adds the missing links, and for Claude Code it also applies the rules
for `settings.json`, `plugins` and the MCP servers. It keeps the other files,
and it does not create `.claude.json` again.

## Check and sync

A session that sets `CLAUDE_CONFIG_DIR` itself does not get the update at the
start. Run `agent-account check claude` to see the drift (the differences) of
each account:

- A `DRIFT` line needs a sync. Run `agent-account sync claude`.
- An `info` line needs no sync.
- An `ERROR` line is a `.claude.json` that you must repair by hand.

`check` only reads. It exits with 0 when all is in sync, 1 for drift or an error
line, and 2 for a bad provider or account. It also exits with 1 when `jq` is
missing.

`sync` with no provider updates Claude Code and Codex. It exits with 1 when it
cannot prepare a home or merge its MCP servers. At a start, these two failures
are different:

- If the shim cannot merge the MCP servers, it says why and starts the agent.
- If the shim cannot prepare the home, it stops with an error and **does not
  start the agent**.

## Remove an account

`agent-account remove <provider> <id>` deletes the home of the account with
its login or API key file. **You cannot undo this.** It asks first, and `--yes`
skips the question. It refuses `default` and the active account.

- **Claude Code on macOS:** the login stays in the Keychain. The command prints
  the name of the item and the command that deletes it.
- **Cursor:** the API key stays valid until you revoke it in Cursor.

## How the shim chooses the account

The shim is `agent-shim`. `install.sh` links it as `claude`, `codex`,
`cursor-agent` and `agent` into `~/.local/share/terminal-tools/shims`. It picks
the account at each start, with the first rule that matches:

1. It runs the real binary unchanged when the variable of its provider
   (`CLAUDE_CONFIG_DIR`, `CODEX_HOME` or `CURSOR_API_KEY`) is already set, even
   to an empty value. It does the same when `AGENT_ACCOUNT=` is set and empty.
2. `AGENT_ACCOUNT=<id>` selects that account, for this run only.
3. Otherwise, it uses the active account.

The account `default` runs the real binary unchanged.

An account without a home, or a Cursor account without a key, stops with an
error. The shim never falls back to another account. But an `active` file that
is missing, empty or has an id that is not valid means `default`.

### The git dir of a Codex worktree

Codex in `workspace-write` mode protects the git dir that the `.git` file of a
linked worktree points to (`<clone>/.git/worktrees/<name>`, with `index` and
`HEAD`), even when its parent folder is a writable root. So a Codex session in a
worktree cannot commit. Before it starts `codex`, on every path above, the shim
adds that exact folder to `sandbox_workspace_write.writable_roots` with a `-c`
option, but only when all of these are true:

- The `.git` file points to `<common>/worktrees/<name>`, the `commondir` file
  names `<common>`, and the `gitdir` file of that folder points back to the
  same `.git` file (real paths, symlinks resolved).
- `<common>/objects` is already in `writable_roots` of the Codex config
  (`$CODEX_HOME/config.toml`, else `~/.codex/config.toml`). The list of trusted
  clones stays in that config.
- The clone config has no `include` or `includeIf` section, does not turn on
  `extensions.worktreeConfig`, and the git dir has no `config.worktree`.

The new list keeps every root of the config. The shim adds nothing when a
`-c sandbox_workspace_write.writable_roots=` option is already in the
arguments, and it starts `codex` unchanged on any doubt or error.
`AGENT_SHIM_DEBUG=1` prints the reason to stderr.

`AGENT_ACCOUNT_REAL_CLAUDE`, `AGENT_ACCOUNT_REAL_CODEX` and
`AGENT_ACCOUNT_REAL_CURSOR` set the path of the real binary. By default, the
shim uses the next one with the same name on `PATH`.

## Put the shims first on PATH

The shim directory must come **before** the real binaries on `PATH`, in every
shell and every app that starts an agent. Check it with
`command -v claude codex cursor-agent agent`. Each line must be in
`~/.local/share/terminal-tools/shims`.

The Cursor installer puts `cursor-agent` and `agent` in `~/.local/bin` and
updates them there, so do not replace them. If `~/.local/bin` comes first, put
the shim directory in front of it again. Use the last `PATH` line of your shell
profile (`~/.zprofile`, or `~/.zshrc` when that file also changes `PATH`):

```sh
export PATH="$HOME/.local/share/terminal-tools/shims:$PATH"
```

An app that starts agents in its own terminals gets its `PATH` from the login
shell or from its own settings. Check there with the same `command -v`.
