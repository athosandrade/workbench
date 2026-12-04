# gh-shim

`gh-shim` is a wrapper for the [GitHub CLI](https://cli.github.com) that
`install.sh` installs as `gh`. The [README](../README.md) has the requirements
and the installation. [development.md](development.md) explains how the tool
works.

`gh` can hold several logged-in accounts (run `gh auth login` once for each
account), but each command uses the active one. `gh-shim` finds the owner of
the repository that the command works on, and takes the login for that owner
from `~/.config/terminal-tools/gh-shim.conf`. It runs the real `gh` with the
token of that account (`GH_TOKEN`). It never changes the active account.

## How it chooses the account

The first rule that matches decides:

1. The shim does nothing, and the real `gh` runs unchanged, in these cases:
   - `GH_TOKEN` or `GITHUB_TOKEN` has a value;
   - the command is `gh auth …`;
   - `GH_HOST` names a host other than `github.com`.
2. `GH_ACCOUNT=<login>` selects that account.
3. The command names an owner. The first of these that the command has wins:
   - `-R/--repo <owner>/<repo>` (also `host/owner/repo` and a URL). The value
     of a text flag (`--body '-Rorg/repo'`, `--add-label …` and others) is not
     read as `-R`;
   - the endpoint of `gh api repos/<owner>/…` or `gh api orgs/<owner>/…` (also
     with a leading `/`);
   - `gh repo <command> <owner>/<repo>` (clone, view, fork and others), with
     the repository right after the command (also a `github.com` URL);
   - `GH_REPO`, which `gh` reads in place of `-R`.

   A `github.com` URL in another argument, for example
   `gh pr view https://github.com/<owner>/<repo>/pull/1`, does not count: add
   `-R <owner>/<repo>` to such a command, or run it in a clone of the
   repository. The shim takes the logins from the config file. If the file has
   no login for that owner, it uses the active account, **not** the repository
   of the current folder. When `-R`, `GH_REPO` or `gh api --hostname` (anywhere
   in the arguments) names a host other than `github.com`, the shim does
   nothing. Host names match without regard to case.
4. Inside a git work tree, the owner of the `origin` remote, with the logins
   from the config file. If the remote is not on `github.com`, or the file has
   no login for it, the shim uses
   `git config credential.https://github.com.username`. If this has no value,
   it uses the active account.
5. Otherwise (no repository), it uses the active account.

### The config file

`gh-shim.conf` has one line for each owner, and an optional `*` line for any
other owner:

```text
# <owner> <login> [<login>…]
example-org example-login
*           personal-login old-personal-login
```

- The candidates are the logins of the owner's line, then the logins of the `*`
  line. The first one that is logged in to `gh` wins. So a line can name a new
  login first and an old one after it.
- If no candidate is logged in, the shim stops with an error and exit code 1.
  It does not use the active account.
- Owners match without regard to upper and lower case, as on GitHub.
- `#` starts a comment, also at the end of a line.
- Each machine has its own file, so the same command can use another login on
  another machine.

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
