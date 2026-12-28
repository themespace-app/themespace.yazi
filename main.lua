--- @since 25.5.31
-- ThemeSpace in Yazi. Its key lists the themes. If the ThemeSpace hub has Yazi, a pick is for
-- every app in its group. If not, it's for Yazi, and nothing else is needed. The hub installs
-- this file alone. `alone.lua` is what works without it.
local swatches = { "background", "surface", "muted", "accent", "syntaxString", "syntaxKeyword", "syntaxNumber" }
local modes = { "both", "light", "dark" }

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

--- What the hub says. Nothing if it went wrong, and false if there's none or it doesn't
--- have Yazi.
local function run(...)
  local path = program()
  local out = path and path ~= "" and Command(path):arg({ "pick", "--app", "yazi", ... }):stdout(Command.PIPED):stderr(Command.PIPED):output()
  if not out or out.status.code == 3 then
    return false
  end
  if not out.status.success then
    return say("error", (out.stderr:gsub("%s+$", "")))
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
  local w, h = math.min(56, self.area.w), math.min(22, self.area.h)
  local area = ui.Rect({ x = self.area.x + math.floor((self.area.w - w) / 2), y = self.area.y + math.floor((self.area.h - h) / 2), w = w, h = h })
  local c = state.colors
  local base = ui.Style():fg(c.foreground):bg(c.background)
  local quiet = ui.Style():fg(c.muted):bg(c.background)
  local lines = { ui.Line({ ui.Span(" › "):fg(c.accent), ui.Span(state.find == "" and "every theme" or state.find) }) }
  for _, row in ipairs(state.rows) do
    local parts = {
      ui.Span(row.on and " ● " or "   "):fg(c.accent),
      ui.Span(row.name .. string.rep(" ", math.max(1, w - 2 - 3 - 16 - #row.note - row.wide))),
      ui.Span(row.note .. " "):fg(c.muted),
    }
    for _, color in ipairs(row.colors) do
      parts[#parts + 1] = ui.Span("██"):fg(color)
    end
    lines[#lines + 1] = ui.Line(parts):style(row.at and ui.Style():bg(c.hover) or base)
  end
  if #state.rows == 0 then
    lines[#lines + 1] = ui.Line("   No theme by that name")
  end
  while #lines < h - 4 do
    lines[#lines + 1] = ui.Line("")
  end
  lines[#lines + 1] = ui.Line(state.others):style(quiet)
  lines[#lines + 1] = ui.Line(state.help):style(quiet)
  return {
    ui.Clear(area),
    ui.Border(ui.Edge.ALL):area(area):type(ui.Border.ROUNDED):style(ui.Style():fg(c.accent):bg(c.background)):title(ui.Line(" ThemeSpace "):align(ui.Align.CENTER)),
    ui.Text(lines):area(area:pad(ui.Pad.xy(1, 1))):style(base),
  }
end

-- What it does with each key. Every other letter is taken too, so none of them reaches
-- the files behind it.
local acts = {
  { "<Esc>", "close" }, { "q", "close" }, { "<C-c>", "close" }, { "<Enter>", "pick" }, { "<Tab>", "mode" },
  { "/", "find" }, { "f", "find" }, { "<Up>", -1 }, { "k", -1 }, { "<Down>", 1 }, { "j", 1 },
  { "<PageUp>", -10 }, { "<PageDown>", 10 }, { "<C-u>", -10 }, { "<C-d>", 10 }, { "<Space>" }, { "<Backspace>" },
}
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

function M:entry()
  local has_alone, alone = pcall(require, "themespace.alone")
  local text = run("--json")
  if text == nil then
    return
  elseif not text and not has_alone then
    return say("error", "Yazi isn't in the hub any more.")
  end
  local all = text and ya.json_decode(text) or alone.list()
  -- The hub doesn't know the flavors someone installed.
  if has_alone then
    local pick = alone.kept()
    local own = pick and pick.own
    local themes = {}
    for _, some in ipairs({ alone.installed(), all.themes }) do
      for _, theme in ipairs(some) do
        if own then
          theme.on = theme.own == own
        else
          theme.on = not theme.own and (theme.id == all.light or theme.id == all.dark)
        end
        table.insert(themes, theme.on and 1 or #themes + 1, theme)
      end
    end
    if pick then
      themes[#themes + 1] = { forget = true, name = "My own settings" }
    end
    all.themes = themes
  else
    for _, theme in ipairs(all.themes) do
      theme.on = theme.id == all.light or theme.id == all.dark
    end
  end

  local function pick(theme, mode)
    local said = false
    if not theme.own and not theme.forget then
      said = run(theme.id, "--mode", mode)
      if said == nil then
        return
      end
    end
    if said then
      if has_alone then
        alone.forget()
      end
    elseif has_alone then
      local why = alone.wear(theme, mode)
      if why then
        return say("error", tostring(why))
      end
    end
    wear()
  end

  local mode, find, at = 1, "", 1
  local rows = 16
  local draw, shown
  local looks
  for _, theme in ipairs(all.themes) do
    looks = looks or not theme.own and not theme.forget and half(theme, "both") or nil
  end

  function draw()
    shown = {}
    for _, theme in ipairs(all.themes) do
      if half(theme, modes[mode]) and theme.name:lower():find(find:lower(), 1, true) then
        shown[#shown + 1] = theme
      end
    end
    at = math.max(1, math.min(at, #shown))
    local first = math.max(1, math.min(at - math.floor(rows / 2), #shown - rows + 1))
    local list = {}
    for i = first, math.min(first + rows - 1, #shown) do
      local theme = shown[i]
      local colors = {}
      for j, name in ipairs(swatches) do
        colors[j] = theme.swatches and theme.swatches[j] or half(theme, modes[mode])[name]
      end
      list[#list + 1] = { name = theme.name, wide = utf8.len(theme.name) or #theme.name, note = theme.own and "installed" or "", on = theme.on, at = i == at, colors = colors }
    end
    local c = shown[at] and half(shown[at], modes[mode])
    looks = c and c.background and c or looks
    show({
      find = find,
      rows = list,
      colors = looks,
      others = #all.others > 0 and " Also changes " .. table.concat(all.others, ", ") or "",
      help = " Enter puts on · / finds · Tab: for " .. (mode == 1 and "light and dark" or modes[mode]),
    })
  end

  draw()
  while true do
    local key = ya.which({ cands = keys, silent = true })
    local act = key and acts[key] and acts[key][2]
    if act == "close" then
      return show(nil)
    elseif act == "pick" then
      show(nil)
      return shown[at] and pick(shown[at], modes[mode])
    elseif act == "find" then
      local typed = ya.input({ title = "Find a theme:", value = find, pos = { "top-center", y = 2, w = 50 }, realtime = true, debounce = 0.05 })
      while true do
        local value, event = typed:recv()
        if event ~= 1 and event ~= 3 then
          break
        end
        find, at = value, 1
        draw()
        if event == 1 then
          break
        end
      end
    elseif act == "mode" then
      mode = mode % 3 + 1
      draw()
    elseif act then
      at = at + act
      draw()
    end
  end
end

return M
