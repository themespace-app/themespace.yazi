#!/bin/sh
# Tries the plugin in the real Yazi, in a home of its own, which a tmux shows: tests/run.sh [yazi]
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
home=$(mktemp -d)
export HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" XDG_STATE_HOME="$home/.local/state" XDG_CACHE_HOME="$home/.cache"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME/themespace"
hub="$home/hub"
# Nothing here can reach the real website.
export http_proxy=http://127.0.0.1:1 https_proxy=http://127.0.0.1:1 no_proxy=127.0.0.1 THEMESPACE_SERVER=http://127.0.0.1:1
site=""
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
# Yazi can outlive its terminal, so each one that was started is ended.
pids=""
ours() { [ "$(readlink "/proc/$1/cwd" 2>/dev/null | cut -c1-${#home})" = "$home" ]; }
end_ours() { for one in $pids; do if ours "$one"; then kill -9 "$one" 2>/dev/null || true; fi; done; }
trap '[ -z "$site" ] || kill "$site"; end_ours; tmux kill-server 2>/dev/null || true; sleep 0.3; rm -rf "$home" || true' EXIT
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
start() { end_ours; tmux respawn-pane -k "exec '$app' '$home/files'"; pids=$(tmux display -p '#{pane_pid}'); until_so "Yazi didn't start" shows "hi.txt"; sleep 0.5; }
menu() { until_so "still open" hides "Enter puts on"; tmux send-keys T; until_so "no list" shows "Enter puts on"; }
# The pause after a question is as short as someone's own: Yazi closes it itself, and a key
# that comes at once reaches the files, not the list.
find_theme() { tmux send-keys /; until_so "no question" shows "Find a theme"; tmux send-keys -l "$1"; until_so "not found: $1" shows "$2"; sleep 0.3; tmux send-keys Enter; until_so "still asking" hides "Find a theme"; sleep 0.2; }

# The list has the theme's colors too, so it's on once that's gone.
picked() { until_so "still open" hides "Enter puts on"; until_so "not put on" colored "$1"; }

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
picked "40;42;54"

step "it stays when Yazi starts again"
start; until_so "not kept" colored "40;42;54"

step "one for light mode leaves the dark one"
menu; shows "● Dracula" || fail "it isn't marked"
tmux send-keys m; until_so "no mode" shows "m: for light "; until_so "no mode" hides "light and dark"
hides "installed" || fail "one that Yazi had is for a mode"
find_theme catppuccin "Catppuccin"; tmux send-keys Enter
until_so "the light one isn't there" grep -q "#eff1f5" "$config/flavors/themespace-light.yazi/flavor.toml"; sleep 0.5
colored "40;42;54" || fail "the dark one is gone"

step "one that Yazi had, and the way back"
menu; find_theme mine "installed"; tmux send-keys Enter; picked "171;205;239"
menu; find_theme "my own" "My own settings"; tmux send-keys Enter; until_so "still open" hides "Enter puts on"
until_so "their settings aren't as they were" cmp -s "$config/theme.toml" "$home/before"

step "with the hub, it's the hub's"
menu; find_theme nord "Nord"; tmux send-keys Enter; picked "46;52;64"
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
picked "171;205;239"
until_so "the old pick is kept" [ ! -e "$XDG_STATE_HOME/themespace/yazi.json" ]

step "a hub without Yazi, none, and one that fails"
printf '#!/bin/sh\nexit 3\n' >"$hub"; menu; find_theme dracula "Dracula"; tmux send-keys Enter; picked "40;42;54"
rm "$hub"; menu; tmux send-keys q; until_so "still open" hides "Enter puts on"
printf '#!/bin/sh\necho "It broke." >&2; exit 1\n' >"$hub"; chmod +x "$hub"
tmux send-keys T; until_so "it says nothing" shows "It broke."
rm "$hub" "$XDG_DATA_HOME/themespace/program"

library="$XDG_STATE_HOME/themespace/yazi-library.tsv"
# The open one is the one that's filled.
on_tab() { [ "$(tab_now)" = "$1" ]; }
tab_now() { tmux capture-pane -pe | grep -oE "48;2;[0-9;]*m (All|Favorites|Mine|Official|Community|Collections) " | sed 's/.*m \(.*\) /\1/'; }
left_tab() { ! on_tab "$1"; }
open_tab() {
  for _ in 1 2 3 4 5 6; do
    was=$(tab_now)
    if [ "$was" = "$1" ]; then return; fi
    # As fast as someone could: one that comes at once reaches the files, not the list.
    sleep 0.1; tmux send-keys Tab; until_so "it stays on $was" left_tab "$was"
  done
  fail "no tab $1"
}
# What someone types on a line of its own: its key, the question and the words.
answer() { tmux send-keys "$1"; until_so "no question" shows "$2"; tmux send-keys -l -- "$3"; sleep 0.2; tmux send-keys Enter; until_so "still asking" hides "$2"; sleep 0.2; }
leave() { tmux send-keys q; until_so "still open" hides "q closes"; }
online() { answer / "Search ThemeSpace:" "$1"; }
asked() { [ "$(wc -l <"$home/asked")" = "$1" ]; }

step "each tab"
python3 "$here/tests/site.py" "$home" "$here/assets/themes.tsv" >"$home/port" & site=$!
until_so "no website" [ -s "$home/port" ]
: >"$home/asked"
export THEMESPACE_SERVER="http://127.0.0.1:$(cat "$home/port")"
tmux set-environment -g THEMESPACE_SERVER "$THEMESPACE_SERVER"
start; menu
on_tab All || fail "All isn't open"
shows "662 of 662" || fail "no count"
[ -z "${SHOTS:-}" ] || tmux capture-pane -pe >"$SHOTS/all"
open_tab Favorites; until_so "it says nothing" shows "Press f on a theme"
open_tab Mine; until_so "theirs isn't there" shows "1 of 662"; shows "installed" || fail "not theirs"
open_tab Official; until_so "not ThemeSpace's" shows "661 of 662"
tmux send-keys Tab; sleep 0.05; tmux send-keys Tab; until_so "no collections" on_tab Collections; shows "Tokyo Night" || fail "not the collections"
[ -z "${SHOTS:-}" ] || tmux capture-pane -pe >"$SHOTS/collections"
for key in j j Enter; do tmux send-keys $key; sleep 0.05; done; until_so "it doesn't open" shows "› Atelier"
shows "Atelier Cave" || fail "not its themes"
[ -z "${SHOTS:-}" ] || tmux capture-pane -pe >"$SHOTS/collection"
tmux send-keys Escape; until_so "no way back" shows "every collection"
open_tab All
leave

step "only Community asks, and nothing bad comes out of it"
menu; find_theme dracula "Dracula"; tmux send-keys f; until_so "not starred" shows "★"; leave
asked 0 || fail "it asked when nobody did"
menu; open_tab Community; until_so "nothing came" shows "Moss"
[ -z "${SHOTS:-}" ] || tmux capture-pane -pe >"$SHOTS/community"
for bad in "A path" "A command" "Two words" "No hex" "Short" "Nothing in it"; do hides "$bad" || fail "it took: $bad"; done
shows "2 themes" || fail "not those two"
shows "Sly\"'\$(touch" || fail "its name isn't as it's written"
online "moss & co"; until_so "no search" shows "1 theme "
tail -n 1 "$home/asked" | grep -qxE "/api/plugins/yazi/themes\?q=moss(%20|\+)%26(%20|\+)co" || fail "it sent something else"
online ""; tmux send-keys Escape; until_so "not all again" shows "2 themes"
asked 2 || fail "it asked again for the same"

step "one from online, starred and worn"
find_sly() { tmux send-keys j; sleep 0.2; }
find_sly; tmux send-keys f; until_so "not starred" shows "★"
tmux send-keys Enter; picked "16;17;18"
[ ! -e "$home/broken-out" ] || fail "it broke out"
python3 - "$config/flavors/themespace-dark.yazi" <<'END' || fail "it broke a file"
import sys, tomllib, xml.dom.minidom
tomllib.load(open(sys.argv[1] + "/flavor.toml", "rb"))
xml.dom.minidom.parse(sys.argv[1] + "/tmtheme.xml")
END

step "imports by code and by link"
menu; answer i "Import, a theme" "K7M2-QX9A, https://themespace.app/themes/kqmx-htzr?x=1"
until_so "not in Mine" on_tab Mine; until_so "not there" shows "Fern"; shows "Moss" || fail "only one is there"
answer i "Import, a theme" "nord"; until_so "it says nothing" shows "That isn't a theme's code or link."
answer i "Import, a theme" "BBBBB"; until_so "it says nothing" shows "No theme you can open has the code BBBBB."
leave

step "without internet, they're all still there"
export THEMESPACE_SERVER=http://127.0.0.1:1; tmux set-environment -g THEMESPACE_SERVER "$THEMESPACE_SERVER"
start; until_so "not kept" colored "16;17;18"
menu; shows "● Sly" || fail "it isn't marked"
open_tab Favorites; until_so "not starred" shows "2 of 665"; shows "Dracula" || fail "a favorite is gone"
open_tab Mine; until_so "not in Mine" shows "3 of 665"
tmux send-keys x; sleep 0.2; shows "3 of 665" || fail "it took out a flavor they installed"
tmux send-keys j; sleep 0.1; tmux send-keys x; until_so "not taken out" shows "2 of 664"; hides "Fern" || fail "it took out another"
open_tab Community; until_so "it doesn't say so" shows "Couldn't reach ThemeSpace. Enter tries again"
tmux send-keys Enter; sleep 0.1; until_so "it's stuck" shows "Couldn't reach ThemeSpace. Enter tries again"
leave; menu; find_theme moss "Moss"; tmux send-keys Enter; picked "11;26;18"
start; until_so "not kept" colored "11;26;18"
menu; find_theme "my own" "My own settings"; tmux send-keys Enter
# As the pretend hub left them.
printf '[flavor]\ndark = "mine"\nlight = "mine"\n' >"$home/before"
until_so "their settings aren't as they were" cmp -s "$config/theme.toml" "$home/before"

step "with the hub, tabs, stars, import and Community are the hub's"
cat >"$hub" <<'END'
#!/bin/sh
echo "$*" >>"$HOME/told"
c='{"background":"#010203","foreground":"#ffffff","surface":"#111111","hover":"#222222","muted":"#888888","accent":"#ff00ff","syntaxString":"#00ff00","syntaxKeyword":"#0000ff","syntaxNumber":"#ff0000"}'
case $4 in
  --json) echo '{"others":["Zed"],"light":"x","dark":"x","favorites":["y"],"collections":[{"name":"Two of them","themes":["x","y"]}],"themes":[{"id":"x","name":"From the hub","official":true,"mine":false,"light":null,"dark":'$c'},{"id":"y","name":"Their own","official":false,"mine":true,"light":null,"dark":'$c'}]}' ;;
  --online) sleep 2; echo '{"others":[],"themes":[{"id":"--json","name":"An option","light":null,"dark":'$c'},{"id":"k7m2qx9a","name":"Moss","light":null,"dark":'$c'}]}' ;;
  --import) echo '{"others":[],"themes":[{"id":"kqmxhtzr","name":"Fern","light":null,"dark":'$c'}]}' ;;
esac
END
chmod +x "$hub"; echo "$hub" >"$XDG_DATA_HOME/themespace/program"
told() { grep -qxF -- "pick --app yazi $1" "$home/told"; }
menu; shows "● From the hub" || fail "it isn't marked"; shows "3 of 3" || fail "not the hub's and theirs"
open_tab Favorites; until_so "not its favorites" shows "1 of 3"
open_tab Mine; until_so "not its own" shows "2 of 3"
open_tab Official; until_so "not its official ones" shows "1 of 3"
open_tab Collections; until_so "not its collections" shows "Two of them"
tmux send-keys BTab; until_so "it says nothing" shows "Looking on ThemeSpace…"
# Keys still work while it looks, and none of them reaches the files.
tmux send-keys BTab; until_so "it's stuck" on_tab Official; shows "Looking" && fail "it's stuck"
tmux send-keys Tab; until_so "nothing came" shows "Moss"; hides "An option" || fail "an ID can be an option"
online "-moss"; until_so "the words are an option" told "--online --json -- -moss"; until_so "nothing came" shows "Moss"
tmux send-keys f; until_so "not starred" shows "★"; told "--star -- k7m2qx9a" || fail "the hub wasn't told"
answer i "Import, a theme" "-x kqmx-htzr"; until_so "not there" shows "Fern"; on_tab Mine || fail "not in Mine"
told "--import --json -- -x kqmx-htzr" || fail "the hub wasn't told"
tmux send-keys Enter; until_so "still open" hides "q closes"; until_so "not picked" told "kqmxhtzr --mode both"
[ "$(head -n 1 "$library")" = "bcdfghjk dracula" ] || fail "the plugin's own were changed"

step "only the hub's file, with a new hub and an old one"
rm "$config/plugins/themespace.yazi"; mkdir "$config/plugins/themespace.yazi"; cp "$here/main.lua" "$config/plugins/themespace.yazi/"
start; menu; shows "2 of 2" || fail "not only the hub's"; open_tab Collections; leave
cat >"$hub" <<'END'
#!/bin/sh
[ "$4" = --json ] && echo '{"others":["Zed"],"light":null,"dark":null,"themes":[{"id":"x","name":"From the hub","light":null,"dark":{"background":"#010203","foreground":"#ffffff","surface":"#111111","hover":"#222222","muted":"#888888","accent":"#ff00ff","syntaxString":"#00ff00","syntaxKeyword":"#0000ff","syntaxNumber":"#ff0000"}}]}'
exit 0
END
menu; shows "From the hub" || fail "not the hub's"
for gone in Favorites Mine Official Community Collections "i imports"; do hides "$gone" || fail "$gone is there, and that hub doesn't have it"; done
for key in Tab f i; do tmux send-keys $key; sleep 0.1; done; shows "From the hub" || fail "it's stuck"; leave
printf '#!/bin/sh\nexit 3\n' >"$hub"; tmux send-keys T; until_so "it says nothing" shows "Yazi isn't in the hub any more."
echo "All passed, in $("$app" --version | sed -n 2p)."
