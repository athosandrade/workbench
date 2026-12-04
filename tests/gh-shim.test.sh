#!/usr/bin/env bash
# Tests for gh-shim. A fake gh on PATH logs which token it got, so no test
# touches GitHub or a real keyring.
set -uo pipefail

SHIM=$(cd "$(dirname "$0")/.." && pwd -P)/gh-shim
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/real" "$WORK/shims" "$WORK/home"
ln -s "$SHIM" "$WORK/shims/gh"

# Fake gh: "auth token -u <login>" prints token-<login> for the logins in
# FAKE_LOGINS (default: work-login home-login); any other call prints the token
# it received in GH_TOKEN. "stdin" echoes its input; "fail" writes to stderr
# and exits 3.
cat >"$WORK/real/gh" <<'EOF'
#!/usr/bin/env bash
if [[ $1 == auth && $2 == token ]]; then
  while [[ $# -gt 0 ]]; do
    if [[ $1 == -u ]]; then
      case " ${FAKE_LOGINS-work-login home-login} " in
        *" $2 "*) echo "token-$2"; exit 0 ;;
      esac
      exit 1
    fi
    shift
  done
  exit 1
fi
case $1 in
  stdin) echo "token=${GH_TOKEN:-<active>} stdin=$(cat)"; exit 0 ;;
  fail) echo "boom" >&2; exit 3 ;;
esac
echo "token=${GH_TOKEN:-<active>} args=$*"
EOF
chmod +x "$WORK/real/gh"

export PATH=$WORK/shims:$WORK/real:$PATH
export HOME=$WORK/home
export GIT_CONFIG_GLOBAL=$WORK/gitconfig GIT_CONFIG_NOSYSTEM=1
export GH_SHIM_CONF=$WORK/gh-shim.conf
unset GH_TOKEN GITHUB_TOKEN GH_ACCOUNT GH_HOST GH_SHIM_REAL

cat >"$GIT_CONFIG_GLOBAL" <<EOF
[credential "https://github.com"]
	username = home-login
[includeIf "hasconfig:remote.*.url:https://github.com/work-org/**"]
	path = $WORK/work.gitconfig
EOF
printf '[credential "https://github.com"]\n\tusername = work-login\n' >"$WORK/work.gitconfig"
printf '# owner login\nwork-org work-login\n' >"$GH_SHIM_CONF"

git init -q "$WORK/work-repo" && git -C "$WORK/work-repo" remote add origin https://github.com/work-org/app.git
git init -q "$WORK/home-repo" && git -C "$WORK/home-repo" remote add origin https://github.com/me/notes.git
mkdir -p "$WORK/plain"

passed=0
failed=0
check() {
  local name=$1 expected=$2 actual=$3
  if [[ $actual == *"$expected"* ]]; then
    echo "ok   $name"
    passed=$((passed + 1))
  else
    echo "FAIL $name: expected '$expected', got '$actual'"
    failed=$((failed + 1))
  fi
}

check "work repo uses the work account" "token=token-work-login args=pr list" \
  "$(cd "$WORK/work-repo" && gh pr list)"
check "personal repo uses the default account" "token=token-home-login" \
  "$(cd "$WORK/home-repo" && gh pr list)"
check "outside a repo uses the active account" "token=<active>" \
  "$(cd "$WORK/plain" && gh api user)"
check "--repo owner from the conf" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh pr view 1 --repo work-org/app)"
check "-R with a URL" "token=token-work-login" \
  "$(cd "$WORK/home-repo" && gh pr view 1 -R https://github.com/work-org/app.git)"
check "--repo=owner/repo form" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh issue list --repo=work-org/app)"
check "gh repo clone owner/repo uses the conf" "token=token-work-login args=repo clone work-org/app dir" \
  "$(cd "$WORK/plain" && gh repo clone work-org/app dir)"
check "gh repo view with a URL uses the conf" "token=token-work-login" \
  "$(cd "$WORK/home-repo" && gh repo view https://github.com/work-org/app)"
check "gh repo create name keeps the repo rule" "token=token-home-login" \
  "$(cd "$WORK/home-repo" && gh repo create notes2 --private)"
check "unknown --repo owner falls back to the active account" "token=<active>" \
  "$(cd "$WORK/work-repo" && gh pr list -R someone/else)"
check "GH_ACCOUNT wins over the repo" "token=token-home-login" \
  "$(cd "$WORK/work-repo" && GH_ACCOUNT=home-login gh pr list)"
check "GH_TOKEN passes through" "token=preset" \
  "$(cd "$WORK/work-repo" && GH_TOKEN=preset gh pr list)"
check "auth commands pass through" "token=<active> args=auth status" \
  "$(cd "$WORK/work-repo" && gh auth status)"
check "other host passes through" "token=<active>" \
  "$(cd "$WORK/work-repo" && GH_HOST=ghe.example.com gh pr list)"
check "arguments with spaces survive" "args=pr create --title a b c" \
  "$(cd "$WORK/work-repo" && gh pr create --title "a b c")"
check "a login that is not in gh fails loudly" "is not logged in" \
  "$(cd "$WORK/work-repo" && GH_ACCOUNT=missing gh pr list 2>&1)"
check "the shim never runs itself" "token=<active>" \
  "$(cd "$WORK/plain" && "$WORK/shims/gh" version)"

# The owner from more command forms.
check "gh api repos/<owner>/... names the owner" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh api repos/work-org/app)"
check "gh api /repos/<owner>/... after a flag" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh api -X GET /repos/work-org/app/pulls)"
check "gh api orgs/<owner>/... names the owner" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh api orgs/work-org/members)"
check "gh api user outside a repo uses the active account" "token=<active>" \
  "$(cd "$WORK/plain" && gh api user)"
check "gh api {owner} placeholder uses the repository" "token=token-work-login" \
  "$(cd "$WORK/work-repo" && gh api 'repos/{owner}/{repo}/pulls')"
check "owners match without regard to case" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh pr list -R Work-Org/app)"

# The "*" default line, and the conf over the git setting.
printf '# owner logins\nwork-org work-login # work\n*  new-login home-login\n' >"$WORK/default.conf"
git init -q "$WORK/ssh-repo" && git -C "$WORK/ssh-repo" remote add origin git@github.com:work-org/app.git
check "the origin owner of an ssh remote uses the conf" "token=token-work-login" \
  "$(cd "$WORK/ssh-repo" && GH_SHIM_CONF=$WORK/default.conf gh pr list)"
check "the default line wins over the git setting" "token=token-new-login" \
  "$(cd "$WORK/home-repo" && GH_SHIM_CONF=$WORK/default.conf FAKE_LOGINS="new-login home-login" gh pr list)"
check "the default line covers an unknown --repo owner" "token=token-new-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf FAKE_LOGINS="new-login home-login" gh pr list -R someone/else)"
check "a default login that is not logged in falls to the next one" "token=token-home-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf gh pr list -R someone/else)"
check "an owner login that is not logged in falls to the default line" "token=token-new-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf FAKE_LOGINS="new-login" gh pr list -R work-org/app)"
check "no logged-in login fails loudly" "none of the accounts work-login new-login home-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf FAKE_LOGINS="" gh pr list -R work-org/app 2>&1)"
check "a failed token lookup exits 1" "exit=1" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf FAKE_LOGINS="" gh pr list -R work-org/app 2>/dev/null; echo "exit=$?")"
check "the default line does not apply outside a repo" "token=<active>" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf FAKE_LOGINS="new-login" gh api user)"

# One conf per machine: the same command picks each machine's login.
printf 'org-a login-a\n* login-home\n' >"$WORK/machine-a.conf"
printf 'org-b login-b\n* login-home\n' >"$WORK/machine-b.conf"
export FAKE_LOGINS="login-a login-b login-home"
check "machine A maps org-a" "token=token-login-a" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/machine-a.conf gh pr list -R org-a/x)"
check "machine B has no org-a line and uses its default" "token=token-login-home" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/machine-b.conf gh pr list -R org-a/x)"
check "machine B maps org-b" "token=token-login-b" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/machine-b.conf gh pr list -R org-b/x)"
unset FAKE_LOGINS

# The real gh keeps its stdin, stderr and exit code.
check "stdin reaches the real gh" "token=token-work-login stdin=hello" \
  "$(cd "$WORK/work-repo" && echo hello | gh stdin)"
check "stderr and the exit code of the real gh survive" $'boom\nexit=3' \
  "$(cd "$WORK/work-repo" && gh fail 2>&1; echo "exit=$?")"

# The shim linked in a second directory on PATH still finds the real gh.
mkdir -p "$WORK/shims2"
ln -s "$SHIM" "$WORK/shims2/gh"
check "a second link to the shim is skipped" "token=token-work-login" \
  "$(cd "$WORK/work-repo" && PATH=$WORK/shims2:$PATH gh pr list)"
check "GH_SHIM_REAL that names the shim fails" "points to this shim" \
  "$(cd "$WORK/plain" && GH_SHIM_REAL=$WORK/shims2/gh gh version 2>&1)"

# Two copies (not links) of the shim on PATH stop instead of looping.
mkdir -p "$WORK/copy1" "$WORK/copy2"
cp "$SHIM" "$WORK/copy1/gh"
cp "$SHIM" "$WORK/copy2/gh"
check "two copies of the shim stop with an error" "remove the extra copies" \
  "$(cd "$WORK/plain" && PATH=$WORK/copy1:$WORK/copy2:$WORK/real:$PATH gh version 2>&1)"
check "a gh call from inside gh still works" "token=<active>" \
  "$(cd "$WORK/plain" && GH_SHIM_DEPTH=3 gh version)"

# Text that looks like -R does not choose the account.
check "-R inside --body is text" "token=token-home-login" \
  "$(cd "$WORK/home-repo" && gh issue create --body '-Rwork-org/app')"
check "--repo= inside --title is text" "token=token-home-login" \
  "$(cd "$WORK/home-repo" && gh issue create --title '--repo=work-org/app')"
check "-R inside a gh api header is text" "token=token-home-login" \
  "$(cd "$WORK/home-repo" && GH_SHIM_CONF=$WORK/default.conf gh api -H '-Rwork-org/app' repos/me/notes)"
check "the real -R after a text value wins" "token=token-home-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf gh issue create --body '-Rwork-org/app' -R me/notes)"

# GH_REPO and gh repo <command> <owner>/<repo>.
check "GH_REPO names the owner" "token=token-work-login" \
  "$(cd "$WORK/home-repo" && GH_REPO=work-org/app gh pr list)"
check "-R wins over GH_REPO" "token=token-home-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf GH_REPO=work-org/app gh pr list -R me/notes)"
check "gh repo clone with an scp URL" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh repo clone git@github.com:work-org/app.git)"

# Another host passes through, also in -R, GH_REPO and gh api --hostname.
check "-R with another host passes through" "token=<active>" \
  "$(cd "$WORK/work-repo" && FAKE_LOGINS="" gh pr list -R ghe.example.com/work-org/app)"
check "-R with a URL of another host passes through" "token=<active>" \
  "$(cd "$WORK/work-repo" && gh pr list -R https://ghe.example.com/work-org/app)"
check "GH_REPO with another host passes through" "token=<active>" \
  "$(cd "$WORK/work-repo" && GH_REPO=ghe.example.com/work-org/app gh pr list)"
check "gh api --hostname of another host passes through" "token=<active>" \
  "$(cd "$WORK/plain" && FAKE_LOGINS="" gh api --hostname ghe.example.com repos/work-org/app)"
check "gh api --hostname github.com keeps the owner" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh api --hostname github.com repos/work-org/app)"

# A conf with CRLF line ends.
printf 'work-org work-login\r\n* home-login\r\n' >"$WORK/crlf.conf"
check "a CRLF conf works" "token=token-work-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/crlf.conf gh pr list -R work-org/app)"

git init -q "$WORK/upper-repo" && git -C "$WORK/upper-repo" remote add origin HTTPS://GITHUB.COM/work-org/app.git

# A flag that takes a value in one command is a boolean in another.
check "pr merge -m is a boolean before -R" "token=token-work-login" \
  "$(cd "$WORK/home-repo" && gh pr merge -m -R work-org/app 1)"
check "pr create -f is a boolean before -R" "token=token-work-login" \
  "$(cd "$WORK/home-repo" && gh pr create -f -R work-org/app)"
check "pr review --comment is a boolean before -R" "token=token-work-login" \
  "$(cd "$WORK/home-repo" && gh pr review --comment -R work-org/app 1 -b ok)"
check "-R right after a text flag is still -R" "token=token-work-login" \
  "$(cd "$WORK/home-repo" && gh issue create --body -R work-org/app)"
check "-R inside --add-label is text" "token=token-home-login" \
  "$(cd "$WORK/home-repo" && gh pr edit 1 --add-label '-Rwork-org/app')"

# The command's own repository wins over GH_REPO.
check "a gh api endpoint wins over GH_REPO" "token=token-work-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf GH_REPO=me/notes gh api repos/work-org/app)"
check "gh repo clone owner/repo wins over GH_REPO" "token=token-work-login" \
  "$(cd "$WORK/plain" && GH_SHIM_CONF=$WORK/default.conf GH_REPO=me/notes gh repo clone work-org/app)"
check "GH_REPO fills a gh api {owner} placeholder" "token=token-work-login" \
  "$(cd "$WORK/home-repo" && GH_REPO=work-org/app gh api 'repos/{owner}/{repo}/pulls')"
check "a URL argument does not choose the account" "token=token-home-login" \
  "$(cd "$WORK/home-repo" && gh pr view https://github.com/work-org/app/pull/1)"

# gh api --hostname anywhere, and hosts without regard to case.
check "gh api --hostname after the endpoint passes through" "token=<active>" \
  "$(cd "$WORK/plain" && FAKE_LOGINS="" gh api repos/work-org/app --hostname ghe.example.com)"
check "gh api --hostname= of another host passes through" "token=<active>" \
  "$(cd "$WORK/plain" && FAKE_LOGINS="" gh api --hostname=ghe.example.com repos/work-org/app)"
check "gh api --hostname wins over GH_REPO" "token=<active>" \
  "$(cd "$WORK/plain" && FAKE_LOGINS="" GH_REPO=work-org/app gh api --hostname ghe.example.com repos/other/app)"
check "-R with GitHub.com in another case" "token=token-work-login" \
  "$(cd "$WORK/plain" && gh pr list -R GitHub.com/work-org/app)"
check "GH_HOST GitHub.com does not pass through" "token=token-work-login" \
  "$(cd "$WORK/plain" && GH_HOST=GitHub.com gh pr list -R work-org/app)"
check "an HTTPS://GITHUB.COM origin is read" "token=token-work-login" \
  "$(cd "$WORK/upper-repo" && gh pr list)"

# Two copies of the shim, when the account lookup runs through the copy.
check "two copies stop with the copies message in a repo" "remove the extra copies" \
  "$(cd "$WORK/work-repo" && PATH=$WORK/copy1:$WORK/copy2:$WORK/real:$PATH gh pr list 2>&1)"

echo
echo "$passed passed, $failed failed"
((failed == 0))
