<a href="https://themespace.app"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/yazi-dark.svg"><img src="docs/readme/yazi-light.svg" width="100%" alt="ThemeSpace for Yazi: pick themes inside Yazi"></picture></a>

<p>
  <a href="LICENSE"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/license-dark.svg"><img src="docs/readme/license-light.svg" height="22" alt="license: MIT"></picture></a>
  <a href="https://themespace.app/explore"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/themes-dark.svg"><img src="docs/readme/themes-light.svg" height="22" alt="themes: 661"></picture></a>
</p>

Press `T` in Yazi, move to a theme or find one with `/`, press Enter. It's on at once.

- **661 themes come with it**, and the flavors you already installed are in the same list.
- **Tabs** for your favorites, your own, ThemeSpace's, what people share, and collections. Tab goes
  through them, and `f` makes a theme a favorite.
- **More online.** Community has what people publish on [themespace.app](https://themespace.app/explore).
  `i` imports a theme by its code or link. What you pick or star there stays, also without internet.
- **The list looks like the theme you're on.** Leaving it changes nothing.
- **Different themes for light and dark**, with `m`. Yazi follows your terminal.
- **"My own settings"**, last in the list, puts your `theme.toml` back as it was.

It works offline. Only Community and importing contact ThemeSpace. They send what you typed, and need curl.

## Install it

```sh
ya pkg add themespace-app/themespace
```

And a key for it, in `~/.config/yazi/keymap.toml`:

```toml
[[mgr.prepend_keymap]]
on = "T"
run = "plugin themespace"
desc = "ThemeSpace"
```

It needs Yazi 25.12.29 or newer. Before 26.5.6, a pick shows the next time you open it.

## With the ThemeSpace hub

If the [hub](https://github.com/themespace-app/hub) has Yazi, a theme picked here is for every app
in Yazi's group, and the list says which. The hub adds this itself, so you don't need to install it too.

## Working on it

`tests/run.sh` tries it in the real Yazi, in a home of its own. The themes are written by
[core](https://github.com/themespace-app/core): `scripts/themes.sh` writes them again, from the
commit in `core.txt`. The hub ships `main.lua` as it is here.

[MIT](LICENSE)
