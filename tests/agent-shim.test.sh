#!/usr/bin/env bash
# Git metadata fixtures and a fake Codex: no real account or Codex is used.
set -uo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd -P)
WORK=$(mktemp -d "$REPO/.agent-shim-test.XXXXXX") || exit 1
trap 'rm -rf "$WORK"' EXIT
unset CLAUDE_CONFIG_DIR CODEX_HOME AGENT_ACCOUNT
export HOME=$WORK/home
export AGENT_ACCOUNTS_HOME=$WORK/accounts
export XDG_CONFIG_HOME=$WORK/config
mkdir -p "$WORK/shims" "$HOME/.codex" "$WORK/main/.git/objects" "$WORK/main/.git/refs"
ln -s "$REPO/agent-shim" "$WORK/shims/codex"
cat >"$WORK/fake-codex" <<'EOF'
#!/usr/bin/env bash
printf '%s\0' "$@"
EOF
chmod +x "$WORK/fake-codex"
export AGENT_ACCOUNT_REAL_CODEX=$WORK/fake-codex
export AGENT_ACCOUNT=default
export PATH=$WORK/shims:$PATH
GD=$WORK/main/.git/worktrees/linked
WT=$WORK/linked
mkdir -p "$GD" "$WT/sub"
printf '[core]\nrepositoryformatversion = 0\nbare = false\n' >"$WORK/main/.git/config"
printf 'ref: refs/heads/main\n' >"$WORK/main/.git/HEAD"
printf 'ref: refs/heads/main\n' >"$GD/HEAD"
printf '../..\n' >"$GD/commondir"
printf '%s/.git\n' "$WT" >"$GD/gitdir"
printf 'gitdir: %s\n' "$GD" >"$WT/.git"
# Quotes, backslashes and Unicode must survive the TOML override unchanged.
python3 -I - "$HOME/.codex/config.toml" "$WORK/main/.git/objects" <<'PY'
import json, sys
from pathlib import Path
Path(sys.argv[1]).write_text('[sandbox_workspace_write]\nwritable_roots = ' +
    json.dumps([sys.argv[2], '/extra/"quoted"/\\path/🌱/\x7f'], ensure_ascii=False).replace('\x7f', '\\u007f') + '\n')
PY
passed=0
failed=0
check() {
  local name=$1
  shift
  if "$@"; then
    echo "ok   $name"
    passed=$((passed + 1))
  else
    echo "FAIL $name"
    failed=$((failed + 1))
  fi
}
run_shim() {
  (cd "$1" && shift && codex "$@") >"$WORK/argv"
}
grant() {
  python3 -I - "$WORK/argv" "$HOME/.codex/config.toml" "$GD" "$@" <<'PY'
import sys, tomllib
from pathlib import Path
args = Path(sys.argv[1]).read_bytes().decode().split('\0')[:-1]
assert args[:1] == ['-c'], args
original = tomllib.loads(Path(sys.argv[2]).read_text())['sandbox_workspace_write']['writable_roots']
actual = tomllib.loads(args[1])['sandbox_workspace_write']['writable_roots']
assert actual == original + [sys.argv[3]], actual
assert args[2:] == sys.argv[4:], args
PY
}
unchanged() {
  python3 -I - "$WORK/argv" "$@" <<'PY'
import sys
from pathlib import Path
actual = Path(sys.argv[1]).read_bytes().decode().split('\0')[:-1]
assert actual == sys.argv[2:], actual
PY
}
run_shim "$WT" app-server
check 'trusted worktree preserves roots and adds only its exact git dir' grant app-server
run_shim "$WT/sub" app-server
check 'subdirectory finds worktree top level' grant app-server
run_shim "$WORK/main" app-server
check 'main clone gets no grant' unchanged app-server
run_shim "$WORK/main" -C "$WT" app-server
check '-C selects the worktree' grant -C "$WT" app-server
run_shim "$WORK/main" --cd="$WT" app-server
check '--cd selects the worktree' grant --cd="$WT" app-server
run_shim "$WT" -c 'sandbox_workspace_write.writable_roots=["/chosen"]' app-server
check 'explicit user roots stay unchanged' unchanged -c 'sandbox_workspace_write.writable_roots=["/chosen"]' app-server
run_shim "$WT" --config='sandbox_workspace_write.writable_roots = []' app-server
check 'long config option stays unchanged' unchanged --config='sandbox_workspace_write.writable_roots = []' app-server
CODEX_HOME=$HOME/.codex run_shim "$WT" app-server
check 'CODEX_HOME early path gets the grant' grant app-server
mkdir -p "$AGENT_ACCOUNTS_HOME/codex/work"
AGENT_ACCOUNT=work run_shim "$WT" app-server
check 'selected account gets the grant after its config is linked' grant app-server
mkdir -p "$WORK/other-home"
printf '[sandbox_workspace_write]\nwritable_roots = []\n' >"$WORK/other-home/config.toml"
CODEX_HOME=$WORK/other-home run_shim "$WT" app-server
check 'untrusted clone gets no grant from another account' unchanged app-server
printf '\n[extensions]\nworktreeConfig = true\n' >>"$WORK/main/.git/config"
run_shim "$WT" app-server
check 'worktreeConfig enabled blocks the grant' unchanged app-server
printf '[core]\nrepositoryformatversion = 0\n' >"$WORK/main/.git/config"
printf '[extensions]\nworktreeConfig = true\n' >"$WORK/included-config"
printf '\n[include]\npath = %s\n' "$WORK/included-config" >>"$WORK/main/.git/config"
run_shim "$WT" app-server
check 'included config can block the grant' unchanged app-server
printf '[core]\nrepositoryformatversion = 0\n' >"$WORK/main/.git/config"
printf '\n[includeIf "gitdir:%s/"]\npath = %s\n' "$GD" "$WORK/included-config" >>"$WORK/main/.git/config"
run_shim "$WT" app-server
check 'conditional include uses the linked git dir' unchanged app-server
printf '\357\273\277[include]\npath = %s\n' "$WORK/plain-config" >"$WORK/main/.git/config"
printf '[core]\nbare = false\n' >"$WORK/plain-config"
run_shim "$WT" app-server
check 'include after a UTF-8 BOM blocks the grant' unchanged app-server
printf '[core]\nrepositoryformatversion = 0\n' >"$WORK/main/.git/config"
: >"$GD/config.worktree"
run_shim "$WT" app-server
check 'config.worktree blocks the grant even without extension' unchanged app-server
rm "$GD/config.worktree"
mkdir "$WORK/forged"
cp "$WT/.git" "$WORK/forged/.git"
run_shim "$WORK/forged" app-server
check 'forged marker fails the round trip' unchanged app-server
# An untrusted clone must not borrow trust through a symlink to trusted objects.
EGD=$WORK/evil/.git/worktrees/w
mkdir -p "$EGD" "$WORK/evil/.git/refs" "$WORK/evil-wt"
ln -s "$WORK/main/.git/objects" "$WORK/evil/.git/objects"
printf '[core]\nrepositoryformatversion = 0\n' >"$WORK/evil/.git/config"
printf 'ref: refs/heads/main\n' >"$EGD/HEAD"
printf '../..\n' >"$EGD/commondir"
printf '%s/.git\n' "$WORK/evil-wt" >"$EGD/gitdir"
printf 'gitdir: %s\n' "$EGD" >"$WORK/evil-wt/.git"
run_shim "$WORK/evil-wt" app-server
check 'symlinked objects of another clone get no grant' unchanged app-server
# A folder whose .git is a symlink to a trusted worktree's .git gets nothing.
mkdir "$WORK/borrow"
ln -s "$WT/.git" "$WORK/borrow/.git"
run_shim "$WORK/borrow" app-server
check '.git symlink to another worktree gets no grant' unchanged app-server
# A FIFO in the git metadata must not hold the start.
mv "$GD/commondir" "$WORK/commondir.saved"
mkfifo "$GD/commondir"
start=$SECONDS
run_shim "$WT" app-server
check 'FIFO commondir starts unchanged' unchanged app-server
check 'FIFO commondir does not block the start' test $((SECONDS - start)) -lt 8
rm "$GD/commondir"
mv "$WORK/commondir.saved" "$GD/commondir"
ln -s "$WT" "$WORK/link"
run_shim "$WORK/main" -C "$WORK/link/sub/.." app-server
check 'real paths resolve symlinks and parent components' grant -C "$WORK/link/sub/.." app-server
printf 'not valid TOML' >"$WORK/other-home/config.toml"
CODEX_HOME=$WORK/other-home run_shim "$WT" app-server
check 'invalid TOML starts unchanged' unchanged app-server
AGENT_SHIM_DEBUG=1 CODEX_HOME=$WORK/other-home run_shim "$WT" app-server 2>"$WORK/debug"
check 'debug does not enter stdout' unchanged app-server
check 'debug explains failure on stderr' test -s "$WORK/debug"
# A second run supplies the requested proof without running the real Codex.
run_shim "$WT" app-server
check 'proof: Git recognizes the fixture as a linked worktree' \
  test "$(git -C "$WT" rev-parse --absolute-git-dir)" = "$GD"
check 'proof: fake Codex receives the validated argv' grant app-server
python3 -I - "$WORK/argv" <<'PY'
import json, sys
from pathlib import Path
print('Proof argv: ' + json.dumps(Path(sys.argv[1]).read_bytes().decode().split('\0')[:-1], ensure_ascii=False))
PY
echo "$passed passed, $failed failed"
((failed == 0))
