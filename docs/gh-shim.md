# gh-shim

`gh-shim` is a wrapper for the [GitHub CLI](https://cli.github.com) that
`install.sh` installs as `gh`. The [README](../README.md) has the requirements
and the installation. [development.md](development.md) explains how the tool
works.

`gh` can hold several logged-in accounts (run `gh auth login` once for each
account), but each command uses the active one. git can already pick an account
for each repository with `credential.https://github.com.username`. For example,
a file that an `includeIf "hasconfig:remote.*.url:https://github.com/<org>/**"`
loads can set it. `gh-shim` reads that same value. It runs the real `gh` with
the token of that account (`GH_TOKEN`).

## How it chooses the account

The first rule that matches decides:

1. The shim does nothing, and the real `gh` runs unchanged, in these cases:
   - `GH_TOKEN` or `GITHUB_TOKEN` has a value;
   - the command is `gh auth …`;
   - `GH_HOST` names a host other than `github.com`.
2. `GH_ACCOUNT=<login>` selects that account.
3. The command names a repository: `-R/--repo <owner>/<repo>`, or
   `gh repo <command> <owner>/<repo>` (clone, view, fork and others). The shim
   takes the login for `<owner>` from
   `~/.config/terminal-tools/gh-shim.conf`. If the file has no line for that
   owner, it uses the active account, **not** the git setting of the current
   folder.
4. Inside a git work tree, it uses
   `git config credential.https://github.com.username`. If this has no value,
   it uses the active account.
5. Otherwise, it uses the active account.

If the chosen account is not logged in, the shim stops with an error. It does
not use another account.

`gh-shim.conf` has one `<owner> <login>` per line. A line that starts with `#`
is a comment. The owner must have the same upper and lower case as in the
command:

```text
# <owner> <login>
example-org example-login
```

## Installation on PATH

`install.sh` links the shim as `~/.local/share/terminal-tools/shims/gh`. That
directory must come **before** the real `gh` on `PATH`, in every shell that runs
`gh`. On macOS, `brew shellenv` in `~/.zprofile` puts Homebrew first. Put the
shim directory first again after that line.

Check the choice with `GH_SHIM_DEBUG=1 gh api user --jq .login`. A tool that
calls the real `gh` by its full path skips the shim.

| Variable | Effect |
|----------|--------|
| `GH_ACCOUNT` | Selects an account (rule 2) |
| `GH_SHIM_DEBUG` | `1` prints the chosen account to stderr |
| `GH_SHIM_REAL` | The path of the real `gh`. By default, it is the next `gh` on `PATH` |
| `GH_SHIM_CONF` | Another config file. By default, it is `gh-shim.conf` in `$XDG_CONFIG_HOME/terminal-tools/`, or in `~/.config/terminal-tools/` |
