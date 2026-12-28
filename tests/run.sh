#!/bin/sh
# Tries the plugin in the real Yazi, in a home of its own, which a tmux shows: tests/run.sh [yazi]
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
home=$(mktemp -d)
export HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME/themespace"
hub="$home/hub"
step() { echo "- $1"; }
fail() { tmux capture-pane -pe | grep -v "^ *$" >&2 || true; echo "FAILED: $1" >&2; exit 1; }
same() { [ "$1" = "$2" ] || fail "\"$1\" is not \"$2\""; }
# Up to 5 seconds, for what an app does in its own time.
until_so() {
  what=$1; shift
  for _ in $(seq 50); do if "$@"; then return; fi; sleep 0.1; done
  fail "$what"
}
app=$(readlink -f "$(command -v "${1:-yazi}")")
unset TMUX
export TERM=xterm-256color COLORTERM=truecolor TMUX_TMPDIR="$home"
trap 'tmux kill-server 2>/dev/null || true; sleep 0.3; rm -rf "$home" || true' EXIT
tmux -f /dev/null new-session -d -x 110 -y 36 "sleep 1000"
tmux set -g remain-on-exit on; tmux set -g escape-time 10; tmux set -ga terminal-features ",*:RGB"
shows() { tmux capture-pane -p | grep -qF "$1"; }
hides() { ! shows "$1"; }
# A color as the terminal is told, behind the text or in it.
colored() { tmux capture-pane -pe | grep -qE "[34]8;2;$1"; }
uncolored() { ! colored "$1"; }
# Yazi asks whether the terminal is light or dark, and this one only knows if it is told.
tmux set -g window-style "bg=#101010,fg=#eeeeee"
config="$XDG_CONFIG_HOME/yazi"
mkdir -p "$config/plugins" "$config/flavors/mine.yazi" "$home/files"
ln -s "$here" "$config/plugins/themespace.yazi"
printf '[mgr]\ncwd = { fg = "#abcdef" }\n[status]\noverall = { bg = "#123456" }\n' >"$config/flavors/mine.yazi/flavor.toml"
printf '# My theme\n[mgr]\nmarker_symbol = "|"\n\n[flavor]\ndark = "mine"\nlight = "mine"\n' >"$config/theme.toml"
cp "$config/theme.toml" "$home/before"
printf '[[mgr.prepend_keymap]]\non = "T"\nrun = "plugin themespace"\n' >"$config/keymap.toml"
echo hi >"$home/files/hi.txt"
start() { tmux respawn-pane -k "exec '$app' '$home/files'"; until_so "Yazi didn't start" shows "hi.txt"; sleep 0.5; }
menu() { tmux send-keys T; until_so "no list" shows "Enter puts on"; }
find_theme() { tmux send-keys /; until_so "no question" shows "Find a theme"; tmux send-keys -l "$1"; until_so "not found: $1" shows "$2"; sleep 0.3; tmux send-keys Enter; until_so "still asking" hides "Find a theme"; }

step "nothing changes until a pick"
start; until_so "theirs isn't on" colored "171;205;239"
menu
shows "installed" || fail "one that was installed isn't there"
hides "My own settings" || fail "there's nothing to go back from"
[ -z "${LOOK:-}" ] || tmux capture-pane -pe >"$LOOK"
tmux send-keys q; until_so "still open" hides "Enter puts on"
cmp "$config/theme.toml" "$home/before" || fail "listing changed something"

step "a pick puts it on"
menu; find_theme dracula "Dracula"; tmux send-keys Enter
until_so "not put on" colored "40;42;54"

step "it stays when Yazi starts again"
start; until_so "not kept" colored "40;42;54"

step "one for light mode leaves the dark one"
menu; shows "● Dracula" || fail "it isn't marked"
tmux send-keys Tab; until_so "no mode" shows "Tab: for light "; until_so "no mode" hides "light and dark"
hides "installed" || fail "one that Yazi had is for a mode"
find_theme catppuccin "Catppuccin"; tmux send-keys Enter; sleep 0.5
grep -q "#eff1f5" "$config/flavors/themespace-light.yazi/flavor.toml" || fail "the light one isn't there"
colored "40;42;54" || fail "the dark one is gone"

step "one that Yazi had, and the way back"
menu; find_theme mine "installed"; tmux send-keys Enter; until_so "not put on" colored "171;205;239"
menu; find_theme "my own" "My own settings"; tmux send-keys Enter; until_so "still open" hides "Enter puts on"
until_so "their settings aren't as they were" cmp -s "$config/theme.toml" "$home/before"

step "with the hub, it's the hub's"
menu; find_theme nord "Nord"; tmux send-keys Enter; until_so "not put on" colored "46;52;64"
cat >"$hub" <<'END'
#!/bin/sh
[ "$3" = yazi ] || exit 1
[ "$4" = --json ] && echo '{"others":["Zed"],"light":null,"dark":null,"themes":[{"id":"x","name":"From the hub","light":null,"dark":{"background":"#010203","foreground":"#ffffff","surface":"#111111","hover":"#222222","muted":"#888888","accent":"#ff00ff","syntaxString":"#00ff00","syntaxKeyword":"#0000ff","syntaxNumber":"#ff0000"}}]}'
[ "$4" = x ] && printf '[flavor]\ndark = "mine"\nlight = "mine"\n' >"$XDG_CONFIG_HOME/yazi/theme.toml"
exit 0
END
chmod +x "$hub"; echo "$hub" >"$XDG_DATA_HOME/themespace/program"
menu
shows "Also changes Zed" || fail "it doesn't say what else changes"
hides Comfy || fail "the plugin's own themes are there too"
find_theme "from the" "From the hub"; tmux send-keys Enter
until_so "not put on" colored "171;205;239"
until_so "the old pick is kept" [ ! -e "$XDG_STATE_HOME/themespace/yazi.json" ]

step "a hub without Yazi, none, and one that fails"
printf '#!/bin/sh\nexit 3\n' >"$hub"; menu; find_theme dracula "Dracula"; tmux send-keys Enter; until_so "not put on" colored "40;42;54"
rm "$hub"; menu; tmux send-keys q; until_so "still open" hides "Enter puts on"
printf '#!/bin/sh\necho "It broke." >&2; exit 1\n' >"$hub"; chmod +x "$hub"
tmux send-keys T; until_so "it says nothing" shows "It broke."
echo "All passed, in $("$app" --version | sed -n 2p)."
