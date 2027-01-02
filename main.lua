--- @since 25.12.29
-- ThemeSpace in Yazi. Its key lists the themes. If the ThemeSpace hub has Yazi, a pick is for
-- every app in its group. If not, it's for Yazi, and nothing else is needed. The hub installs
-- this file alone. `alone.lua` is what works without it.
local swatches = { "background", "surface", "muted", "accent", "syntaxString", "syntaxKeyword", "syntaxNumber" }
local modes = { "both", "light", "dark" }
local community = "Community"
local empty = {
  Favorites = "Press f on a theme, and it's here",
  Mine = "Press i to import a theme, and it's here",
  [community] = "Nobody has shared one yet",
}

local function say(level, text)
  ya.notify({ title = "ThemeSpace", content = text, level = level, timeout = 5 })
end

local function program()
  local data = os.getenv("XDG_DATA_HOME")
  local file = io.open((data and data ~= "" and data or os.getenv("HOME") .. "/.local/share") .. "/themespace/program")
  local path = file and file:read("*l")
  if file then
    file:close()
  end
  return path
end

--- What the hub says. Nothing if it went wrong, and why, and false if there's none or it
--- doesn't have Yazi.
local function run(...)
  local path = program()
  local out = path and path ~= "" and Command(path):arg({ "pick", "--app", "yazi", ... }):stdout(Command.PIPED):stderr(Command.PIPED):output()
  if not out or out.status.code == 3 then
    return false
  end
  if not out.status.success then
    return nil, (out.stderr:gsub("%s+$", ""))
  end
  return out.stdout
end

local function half(theme, mode)
  -- One that Yazi had isn't for a mode.
  if theme.own or theme.forget then
    return (mode == "both" or theme.forget) and {} or nil
  end
  if mode ~= "both" then
    return type(theme[mode]) == "table" and theme[mode] or nil
  end
  return type(theme.dark) == "table" and theme.dark or theme.light
end

local show = ya.sync(function(self, state)
  self.state = state
  if state and not self.id then
    self.id = Modal:children_add(self, 10)
  elseif not state and self.id then
    Modal:children_remove(self.id)
    self.id = nil
  end
  if ui.render then
    ui.render()
  else
    ya.render()
  end
end)

local M = {}

function M:new(area)
  self.area = area
  return self
end

function M:reflow()
  return { self }
end

function M:redraw()
  local state = self.state
  if not state then
    return {}
  end
  local w, h = math.min(66, self.area.w), math.min(24, self.area.h)
  local area = ui.Rect({ x = self.area.x + math.floor((self.area.w - w) / 2), y = self.area.y + math.floor((self.area.h - h) / 2), w = w, h = h })
  local c = state.colors
  local base = ui.Style():fg(c.foreground):bg(c.background)
  local quiet = ui.Style():fg(c.muted):bg(c.background)
  -- The open tab stays in sight in a narrow window.
  local first, size = 1, 0
  for i = 1, state.tab do
    size = size + #state.tabs[i] + 3
    while size > w - 2 and first < i do
      size, first = size - #state.tabs[first] - 3, first + 1
    end
  end
  local bar = {}
  for i = first, #state.tabs do
    local one = ui.Span(" " .. state.tabs[i] .. " ")
    bar[#bar + 1] = i == state.tab and one:fg(c.background):bg(c.accent) or one:fg(c.muted)
    bar[#bar + 1] = ui.Span(" ")
  end
  local function fit(text, most)
    return (ui.truncate or ya.truncate)(text, { max = math.max(0, most) })
  end
  local found = fit(state.find, w - 6 - #state.count)
  local gap = w - 6 - ui.Line(found):width() - #state.count
  local lines = {
    ui.Line(bar),
    ui.Line({ ui.Span(" › "):fg(c.accent), ui.Span(found .. string.rep(" ", math.max(0, gap))), ui.Span(state.count .. " "):fg(c.muted) }),
  }
  for _, row in ipairs(state.rows) do
    local right = (row.note ~= "" and row.note .. " " or "") .. (row.starred and "★ " or "")
    local room = w - 2 - 3 - 1 - ui.Line(right):width() - 2 * #row.colors
    local name = fit(row.name, room - 1)
    local parts = {
      ui.Span(row.on and " ● " or "   "):fg(c.accent),
      ui.Span(name .. string.rep(" ", math.max(1, room - ui.Line(name):width()))),
      ui.Span(row.note ~= "" and row.note .. " " or ""):fg(c.muted),
      ui.Span(row.starred and "★ " or ""):fg(c.accent),
    }
    for _, color in ipairs(row.colors) do
      parts[#parts + 1] = ui.Span("██"):fg(color)
    end
    lines[#lines + 1] = ui.Line(parts):style(row.at and ui.Style():bg(c.hover) or base)
  end
  if #state.rows == 0 then
    lines[#lines + 1] = ui.Line("   " .. fit(state.none, w - 6))
  end
  while #lines < h - 5 do
    lines[#lines + 1] = ui.Line("")
  end
  for _, line in ipairs({ state.others, state.help, state.more }) do
    lines[#lines + 1] = ui.Line(line):style(quiet)
  end
  return {
    ui.Clear(area),
    ui.Border(ui.Edge.ALL):area(area):type(ui.Border.ROUNDED):style(ui.Style():fg(c.accent):bg(c.background)):title(ui.Line(" ThemeSpace "):align(ui.Align.CENTER)),
    ui.Text(lines):area(area:pad(ui.Pad.xy(1, 1))):style(base),
  }
end

-- What it does with each key. Every other letter is taken too, so none of them reaches
-- the files behind it.
local acts = {
  { "<Esc>", "back" }, { "<Backspace>", "back" }, { "q", "close" }, { "<C-c>", "close" }, { "<Enter>", "pick" },
  { "<Tab>", "next" }, { "<S-Tab>", "last" }, { "<BackTab>", "last" }, { "m", "mode" }, { "/", "find" }, { "f", "star" }, { "i", "import" }, { "x", "remove" },
  { "<Up>", -1 }, { "k", -1 }, { "<Down>", 1 }, { "j", 1 },
  { "<PageUp>", -10 }, { "<PageDown>", 10 }, { "<C-u>", -10 }, { "<C-d>", 10 }, { "<Space>" },
}
local leaving = { find = true, import = true, pick = true, back = true, close = true }
local keys, taken = {}, {}
for i, act in ipairs(acts) do
  keys[i], taken[act[1]] = { on = act[1] }, true
end
local letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.,;:~[]{}?"
for i = 1, #letters do
  local letter = letters:sub(i, i)
  if not taken[letter] then
    keys[#keys + 1] = { on = letter }
  end
end

--- Yazi reads its flavors again, from version 26.5.6 on.
local function wear()
  ya.emit("app:theme", {})
end

--- What someone types on a line of its own. With `typing`, that gets it letter by letter.
local function ask(title, value, typing)
  local pos = { "top-center", y = 2, w = 50 }
  -- Older ones know the place by another name.
  local typed, event = ya.input({ title = title, value = value, pos = pos, position = pos, realtime = typing ~= nil, debounce = typing and 0.05 })
  if not typing then
    return event == 1 and typed or nil
  end
  while true do
    value, event = typed:recv()
    if event ~= 1 and event ~= 3 then
      return nil
    end
    typing(value)
    if event == 1 then
      return value
    end
  end
end

--- Shows `all` until it's left. `act` has what to do: `pick` with a theme and a mode, `online`
--- with words, `star`, `import` with codes, and `remove` where the list can. What can take a
--- while runs beside the keys, as Yazi's files would get those nobody waits for.
local function open(all, act)
  local keys_in, events = ya.chan("mpsc")
  local heard, go_on = ya.chan("mpsc")
  local work, works = ya.chan("mpsc")
  local is_open = true

  local has_own, has_official = false, false
  for _, theme in ipairs(all.themes) do
    has_own, has_official = has_own or theme.own ~= nil, has_official or theme.official == true
  end
  -- An older hub doesn't have them all.
  local tabs = { "All" }
  for _, one in ipairs({
    { "Favorites", all.favorites },
    { "Mine", all.favorites or has_own },
    { "Official", has_official },
    { community, all.favorites },
    { "Collections", all.collections and all.collections[1] },
  }) do
    if one[2] then
      tabs[#tabs + 1] = one[1]
    end
  end
  local starred, by_id, online = {}, {}, {}
  for _, id in ipairs(all.favorites or {}) do
    starred[id] = true
  end
  -- What's on, the favorites and the person's own come first, and stay put while it's open.
  local groups = { {}, {}, {}, {}, {} }
  for _, theme in ipairs(all.themes) do
    if theme.id then
      by_id[theme.id] = theme
    end
    local group = theme.on and 1 or starred[theme.id] and 2 or (theme.mine or theme.own) and 3 or theme.forget and 5 or 4
    table.insert(groups[group], theme)
  end
  local themes = {}
  for _, group in ipairs(groups) do
    for _, theme in ipairs(group) do
      themes[#themes + 1] = theme
    end
  end
  local looks
  for _, theme in ipairs(themes) do
    looks = looks or theme.id and half(theme, "both") or nil
  end
  if not looks then
    return say("error", "There are no themes.")
  end

  local tab, mode, find, at = 1, 1, "", 1
  -- The collection that's open, and what it's waiting for.
  local inside, busy
  local shown = {}
  local rows = 16

  --- What the tab has, and what to say if that's nothing.
  local function listed()
    local name = tabs[tab]
    if name == "Collections" and not inside then
      return all.collections, ""
    elseif name == community then
      local got = online[find]
      if not got or not got.themes and not got.why then
        return {}, "Looking on ThemeSpace…"
      end
      return got.themes or {}, got.why and got.why .. " Enter tries again" or nil
    end
    local members = {}
    for _, id in ipairs(inside and inside.themes or {}) do
      members[id] = true
    end
    local list = {}
    for _, theme in ipairs(themes) do
      local fits = name == "All" and (not theme.forget or find == "" or theme.name:lower():find(find:lower(), 1, true))
        or name == "Favorites" and starred[theme.id]
        or name == "Mine" and (theme.mine or theme.own)
        or name == "Official" and theme.official
        or inside and members[theme.id]
      if fits then
        list[#list + 1] = theme
      end
    end
    return list
  end

  local function draw()
    local list, none = listed()
    local is_names = list == all.collections
    shown = {}
    for _, theme in ipairs(list) do
      if is_names or half(theme, modes[mode]) and (tabs[tab] == community or theme.name:lower():find(find:lower(), 1, true)) then
        shown[#shown + 1] = theme
      end
    end
    if not none and #list > 0 then
      none = find ~= "" and "No theme by that name" or "None here are for " .. modes[mode]
    elseif not none then
      none = tabs[tab] == community and find ~= "" and "Nobody shared one by that name" or empty[tabs[tab]] or "No theme by that name"
    end
    at = math.max(1, math.min(at, #shown))
    local first = math.max(1, math.min(at - math.floor(rows / 2), #shown - rows + 1))
    local lines = {}
    for i = first, math.min(first + rows - 1, #shown) do
      local theme = shown[i]
      local colors, note = {}, theme.own and "installed" or ""
      if is_names then
        note = #theme.themes .. (#theme.themes == 1 and " theme" or " themes")
      else
        for j, name in ipairs(swatches) do
          colors[j] = theme.swatches and theme.swatches[j] or half(theme, modes[mode])[name]
        end
      end
      lines[#lines + 1] = { name = theme.name:gsub("%c", " "), note = note, on = theme.on, starred = not is_names and starred[theme.id], at = i == at, colors = colors }
    end
    local c = shown[at] and not is_names and half(shown[at], modes[mode])
    looks = c and c.background and c or looks
    local total = 0
    for _, theme in ipairs(themes) do
      total = total + (theme.forget and 0 or 1)
    end
    local count = #shown - (shown[#shown] and shown[#shown].forget and 1 or 0)
    show({
      tabs = tabs,
      tab = tab,
      find = is_names and "every collection" or find ~= "" and find or inside and inside.name or tabs[tab] == "All" and "every theme" or "",
      count = is_names and "" or tabs[tab] == community and count .. (count == 1 and " theme" or " themes") or count .. " of " .. total,
      rows = lines,
      none = none,
      colors = looks,
      others = busy and " " .. busy or #all.others > 0 and " Also changes " .. table.concat(all.others, ", ") or "",
      help = is_names and " Enter opens · / finds · i imports"
        or " Enter puts on · / finds" .. (all.favorites and " · f favorite · i imports" or "") .. (tabs[tab] == "Mine" and act.remove and " · x removes" or ""),
      more = (#tabs > 1 and " Tab: next tab" or "") .. " · m: for " .. (mode == 1 and "light and dark" or modes[mode]) .. ((inside or find ~= "") and " · Esc goes back" or " · q closes"),
    })
  end

  --- Runs `run` beside the keys, and then `done` with what it gave.
  local function beside(run, done)
    work:send(function()
      local got, why = run()
      keys_in:send(function()
        done(got, why)
      end)
    end)
  end

  --- Asks what people published, once for the same words unless that failed.
  local function look()
    if tabs[tab] ~= community or online[find] and not online[find].why then
      return
    end
    local asked, words = {}, find
    online[words] = asked
    beside(function()
      -- Collections is behind it, and passing by sends nothing.
      ya.sleep(0.3)
      if not is_open or tabs[tab] ~= community or find ~= words then
        -- Someone went on since, so it's asked when they're back.
        online[words] = nil
        return nil
      end
      return act.online(words)
    end, function(got, why)
      asked.why = why
      asked.themes = got and {}
      for _, theme in ipairs(got or {}) do
        -- One that's in the list already is that one, and Official has ThemeSpace's own.
        theme = by_id[theme.id] or theme
        by_id[theme.id] = theme
        if not theme.official then
          table.insert(asked.themes, theme)
        end
      end
    end)
  end
  local function go(to)
    tab, inside, at = to, nil, 1
    look()
  end
  local function known(theme)
    for _, one in ipairs(themes) do
      if one == theme then
        return
      end
    end
    by_id[theme.id] = theme
    table.insert(themes, 1, theme)
  end

  local does = {}
  function does.close()
    is_open = false
  end
  function does.back()
    if find ~= "" then
      find, at = "", 1
      look()
    elseif inside then
      local was = inside
      go(tab)
      for i, one in ipairs(all.collections) do
        at = one == was and i or at
      end
    else
      is_open = false
    end
  end
  does["next"] = function()
    go(tab % #tabs + 1)
  end
  function does.last()
    go((tab - 2) % #tabs + 1)
  end
  function does.mode()
    mode = mode % 3 + 1
  end
  function does.find()
    -- A search is for themes, not for the names of collections.
    if tabs[tab] == "Collections" and not inside then
      tab = 1
    end
    if tabs[tab] == community then
      -- What's typed is sent, so only once it's all there.
      local words = ask("Search ThemeSpace:", find)
      find = words and words:gsub("^%s+", ""):gsub("%s+$", "") or find
      at = 1
      look()
    else
      ask("Find a theme:", find, function(words)
        find, at = words, 1
        draw()
      end)
    end
  end
  function does.star()
    local theme = shown[at]
    if not all.favorites or not theme or theme.themes then
      return
    elseif not theme.id then
      return say("info", "Only ThemeSpace's themes can be favorites.")
    end
    local now = not starred[theme.id]
    beside(function()
      return act.star(theme, now)
    end, function(_, why)
      if why then
        return say("error", why)
      end
      starred[theme.id] = now or nil
      known(theme)
    end)
  end
  does["import"] = function()
    local text = all.favorites and ask("Import, a theme's code or link:", "")
    if not text or not text:find("%S") then
      return
    end
    busy = "Importing…"
    beside(function()
      return act.import(text)
    end, function(got, why)
      busy = nil
      if not got or not got[1] then
        return say("error", why or "There's nothing to import.")
      end
      local last
      for _, theme in ipairs(got) do
        last = by_id[theme.id] or theme
        last.mine = not last.official or nil
        known(last)
      end
      find, mode = "", 1
      for i, name in ipairs(tabs) do
        -- What comes with ThemeSpace isn't in Mine.
        if name == (last.official and "Official" or "Mine") then
          go(i)
        end
      end
      draw()
      for i, theme in ipairs(shown) do
        at = theme == last and i or at
      end
    end)
  end
  function does.remove()
    local theme = shown[at]
    if theme and theme.mine and act.remove then
      local why = act.remove(theme)
      if why then
        return say("error", why)
      end
      theme.mine = nil
      for i = #themes, 1, -1 do
        if themes[i] == theme and not theme.on and not starred[theme.id] then
          table.remove(themes, i)
        end
      end
    end
  end
  function does.pick()
    local theme = shown[at]
    if theme and theme.themes then
      inside, at = theme, 1
    elseif theme then
      is_open = false
      show(nil)
      act.pick(theme, modes[mode])
    else
      look()
    end
  end

  ya.join(function()
    local more, none = true, 0
    while more do
      local since = ya.time()
      local key = ya.which({ cands = keys, silent = true })
      local act = key and acts[key] and acts[key][2] or false
      -- Once its terminal is gone, Yazi answers at once with no key, and would forever. It
      -- stays until this ends.
      none = not key and ya.time() - since < 0.01 and none + 1 or 0
      if none > 20 then
        act = "close"
      end
      keys_in:send(act)
      -- It waits again right away, as the files get a key that comes before that. But a
      -- question needs the keys itself, and some leave the list.
      if leaving[act] then
        more = go_on:recv()
      end
    end
  end, function()
    local run = works:recv()
    while run do
      run()
      run = works:recv()
    end
  end, function()
    -- After the first, so there's no list yet that doesn't get its keys.
    draw()
    while is_open do
      local event = events:recv()
      if type(event) == "function" then
        event()
      elseif type(event) == "number" then
        at = at + event
      elseif event then
        does[event]()
      end
      -- First, as the files get the keys until then.
      if leaving[event] then
        heard:send(is_open)
      end
      if is_open then
        draw()
      end
    end
    show(nil)
    work:send(false)
  end)
end

local function gone()
  return nil, "Yazi isn't in the hub any more."
end

--- What a pick does with the hub: it's for the whole group, or for Yazi if the hub is gone.
local function pick(alone, theme, mode)
  local said, why = false, nil
  if theme.id then
    said, why = run(theme.id, "--mode", mode)
  end
  if said == nil then
    return say("error", why)
  elseif said then
    if alone then
      alone.forget()
    end
  elseif alone then
    why = alone.wear(theme, mode)
  else
    _, why = gone()
  end
  if why then
    return say("error", tostring(why))
  end
  wear()
end

function M:entry()
  local has_alone, alone = pcall(require, "themespace.alone")
  alone = has_alone and alone or nil
  local text, why = run("--json")
  if text == false and not alone then
    _, why = gone()
  end
  if why then
    return say("error", why)
  end
  local all = text and ya.json_decode(text) or alone.list()
  local kept = alone and alone.kept()
  -- The hub doesn't know the flavors someone installed.
  if alone then
    local themes = alone.installed()
    for _, theme in ipairs(all.themes) do
      themes[#themes + 1] = theme
    end
    if kept then
      themes[#themes + 1] = { forget = true, name = "My own settings" }
    end
    all.themes = themes
  end
  local own = kept and kept.own
  for _, theme in ipairs(all.themes) do
    if own then
      theme.on = theme.own == own
    else
      theme.on = theme.id ~= nil and (theme.id == all.light or theme.id == all.dark)
    end
  end
  local act = {
    pick = function(theme, mode)
      pick(alone, theme, mode)
    end,
  }
  if not text then
    act.online, act.import, act.star = alone.online, alone.import, function(theme, starred)
      return nil, alone.star(theme, starred)
    end
    act.remove = function(theme)
      return alone.own(theme, false)
    end
    return open(all, act)
  end
  local function hub(...)
    local said, failed = run(...)
    if said == false then
      return gone()
    end
    return said, failed
  end
  -- The dashes are there as words someone typed can start with one too.
  local function themes_of(said, failed)
    local themes = said and {}
    for _, theme in ipairs(said and ya.json_decode(said).themes or {}) do
      -- Its ID is part of a command when it's picked.
      if theme.id:find("^%w[%w-]*$") then
        themes[#themes + 1] = theme
      end
    end
    return themes, failed
  end
  function act.online(words)
    return themes_of(hub("--online", "--json", "--", words))
  end
  function act.import(words)
    return themes_of(hub("--import", "--json", "--", words))
  end
  function act.star(theme)
    return hub("--star", "--", theme.id)
  end
  open(all, act)
end

return M
