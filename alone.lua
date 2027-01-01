-- What the plugin does without the ThemeSpace hub: the themes it carries, and one or two of
-- them written as Yazi's own flavors.
local M = {}

local function folder(name, usual)
  local path = os.getenv(name)
  return path and path ~= "" and path or os.getenv("HOME") .. usual
end
local config = os.getenv("YAZI_CONFIG_HOME") or folder("XDG_CONFIG_HOME", "/.config") .. "/yazi"
local assets = config .. "/plugins/themespace.yazi/assets/"
local settings = config .. "/theme.toml"
-- What was picked here, as JSON: `own`, a flavor Yazi had, or `light` and `dark`, two of
-- ours, and the flavors of before.
local state = folder("XDG_STATE_HOME", "/.local/state") .. "/themespace/"
local kept = state .. "yazi.json"
-- The favorites' IDs on the first line, and then the themes from online that were starred,
-- imported or put on: the row that came, the names of its colors, and `m` if it's in Mine.
local library_at = state .. "yazi-library.tsv"

local function read(path)
  local file = io.open(path)
  local text = file and file:read("*a")
  if file then
    file:close()
  end
  return text
end

local function write(path, text)
  fs.create("dir_all", Url(path:match("^(.*)/")))
  local file, why = io.open(path, "w")
  if not file then
    return why
  end
  file:write(text)
  file:close()
end

--- The flavors its settings name, and the settings with others: none takes them out.
local function flavors(text, set)
  local found, lines, inside, at = {}, {}, false, nil
  local function named(line, key)
    return line:match("^%s*" .. key .. '%s*=%s*"([^"]*)"') or line:match("^%s*" .. key .. "%s*=%s*'([^']*)'")
  end
  for line in (text:gsub("([^\n])$", "%1\n")):gmatch("([^\n]*)\n") do
    local keep = true
    local inline = line:match("^%s*flavor%s*=%s*{(.*)}")
    if inline then
      for part in inline:gmatch("[^,]+") do
        for _, key in ipairs({ "light", "dark" }) do
          found[key] = named(part, key) or found[key]
        end
      end
      keep, at = false, #lines + 1
    elseif line:match("^%s*%[") then
      inside = line:match("^%s*%[%s*flavor%s*%]") ~= nil
      if inside then
        keep, at = false, #lines + 1
      end
    elseif inside then
      for _, key in ipairs({ "light", "dark" }) do
        local name = named(line, key)
        found[key] = name or found[key]
        keep = keep and not name
      end
    end
    if keep then
      lines[#lines + 1] = line
    end
  end
  if not set then
    return found
  end
  local ours = {}
  for _, key in ipairs({ "dark", "light" }) do
    if set[key] then
      ours[#ours + 1] = ('%s = "%s"'):format(key, set[key])
    end
  end
  if #ours > 0 then
    -- One line, before any section, is what works wherever it was.
    local first = 1
    while lines[first] and lines[first]:match("^%s*#") do
      first = first + 1
    end
    table.insert(lines, first, "flavor = { " .. table.concat(ours, ", ") .. " }")
  end
  return #lines > 0 and table.concat(lines, "\n") .. "\n" or ""
end

--- The parts of a line between its tabs.
local function parts_of(line)
  local parts = {}
  for part in (line .. "\t"):gmatch("([^\t]*)\t") do
    parts[#parts + 1] = part
  end
  return parts
end

local function words_of(text)
  local words = {}
  for word in (text or ""):gmatch("%S+") do
    words[#words + 1] = word
  end
  return words
end

--- The themes that come with the plugin, with the names of their colors, and of the
--- collections.
local carried_names, carried_themes, collections
local function carried()
  if carried_names then
    return carried_names, carried_themes
  end
  carried_themes, collections = {}, {}
  for line in read(assets .. "themes.tsv"):gmatch("[^\n]+") do
    local parts = parts_of(line)
    if not carried_names then
      carried_names = words_of(parts[1])
      for name in (parts[2] or ""):gmatch("[^|]+") do
        collections[#collections + 1] = { name = name, themes = {} }
        collections[name] = collections[#collections].themes
      end
    else
      local id, name, light, dark = parts[1], parts[2], parts[3], parts[4]
      carried_themes[#carried_themes + 1] = { id = id, name = name, light = light ~= "" and light or nil, dark = dark ~= "" and dark or nil, names = carried_names, official = true }
      for name in (parts[6] or ""):gmatch("[^|]+") do
        table.insert(collections[name], id)
      end
    end
  end
  return carried_names, carried_themes
end

--- A name without control characters or broken letters, and of 60 letters at most.
local function clean(name)
  local letters = {}
  for letter in name:gmatch("[^\128-\191][\128-\191]*") do
    local first = letter:byte()
    if #letters < 60 and #letter == (first < 128 and 1 or first < 224 and 2 or first < 240 and 3 or 4) then
      letters[#letters + 1] = (letter:find("^%c") or letter:find("^\194[\128-\159]")) and " " or letter
    end
  end
  return table.concat(letters)
end

--- The theme on a line from online. Anyone can share one, so nothing unless it's plainly one.
local function theme_of(names, line)
  local parts = parts_of(line)
  local id, name = parts[1], parts[2]
  if not name or not id:find("^%w[%w-]*$") or #id > 64 then
    return nil
  end
  local has = {}
  for _, one in ipairs(names) do
    has[one] = true
  end
  for _, one in ipairs((carried())) do
    if not has[one] then
      return nil
    end
  end
  local halves = {}
  for i, mode in ipairs({ "light", "dark" }) do
    local half = parts[i + 2] or ""
    if half ~= "" and (#half ~= #names * 6 or half:find("%X")) then
      return nil
    end
    halves[mode] = half ~= "" and half or nil
  end
  if not halves.light and not halves.dark then
    return nil
  end
  return { id = id:lower(), name = clean(name), light = halves.light, dark = halves.dark, names = names, online = true }
end

local function named_colors(names, text)
  local found = {}
  for i, name in ipairs(names) do
    found[name] = "#" .. text:sub(i * 6 - 5, i * 6)
  end
  return found
end

--- The same theme with the colors the list shows.
local function shown(theme)
  local one = {}
  for key, value in pairs(theme) do
    one[key] = value
  end
  for _, mode in ipairs({ "light", "dark" }) do
    one[mode] = theme[mode] and named_colors(theme.names, theme[mode])
  end
  one.row = theme
  return one
end

--- What someone starred, and what they have from online.
local function library()
  local all = { favorites = {}, themes = {} }
  local first = true
  for line in (read(library_at) or ""):gmatch("([^\n]*)\n") do
    if first then
      first, all.favorites = false, words_of(line)
    else
      local parts = parts_of(line)
      local theme = theme_of(words_of(parts[5]), line)
      if theme then
        theme.mine = parts[6] == "m" or nil
        all.themes[#all.themes + 1] = theme
      end
    end
  end
  return all
end

--- Keeps it, but for themes that aren't starred, imported or on any more.
local function save(all)
  local needed = {}
  for _, id in ipairs(all.favorites) do
    needed[id] = true
  end
  local pick = M.kept() or {}
  needed[pick.light or ""], needed[pick.dark or ""] = true, true
  local lines = { table.concat(all.favorites, " ") }
  for _, theme in ipairs(all.themes) do
    if theme.mine or needed[theme.id] then
      lines[#lines + 1] = table.concat({ theme.id, theme.name, theme.light or "", theme.dark or "", table.concat(theme.names, " "), theme.mine and "m" or "" }, "\t")
    end
  end
  return write(library_at, table.concat(lines, "\n") .. "\n")
end

--- Puts a theme from online first in `all`, or changes the one that's there.
local function hold(all, theme, mine)
  for i, one in ipairs(all.themes) do
    if one.id == theme.id then
      table.remove(all.themes, i)
      break
    end
  end
  if theme.online then
    theme.row.mine = mine
    table.insert(all.themes, 1, theme.row)
  end
end

--- Makes a theme a favorite, or not one any more. Like the two after it, it says what went wrong.
function M.star(theme, starred)
  local all = library()
  for i = #all.favorites, 1, -1 do
    if all.favorites[i] == theme.id then
      table.remove(all.favorites, i)
    end
  end
  if starred then
    table.insert(all.favorites, 1, theme.id)
  end
  hold(all, theme, theme.mine)
  return save(all)
end

--- Puts a theme from online in Mine, or takes it out.
function M.own(theme, mine)
  local all = library()
  hold(all, theme, mine or nil)
  return save(all)
end

--- What was picked here, if Yazi still wears it.
function M.kept()
  local pick = ya.json_decode(read(kept) or "null")
  if type(pick) ~= "table" then
    return nil
  end
  local now = flavors(read(settings) or "")
  return now.dark == (pick.own or "themespace-dark") and pick or nil
end

--- Every theme, with those from online first.
function M.list()
  local _, ours = carried()
  local pick, mine = M.kept() or {}, library()
  local themes = {}
  for _, some in ipairs({ mine.themes, ours }) do
    for _, theme in ipairs(some) do
      themes[#themes + 1] = shown(theme)
    end
  end
  return { others = {}, light = pick.light, dark = pick.dark, favorites = mine.favorites, collections = collections, themes = themes }
end

--- What people published with these words, or the newest. Nothing if it couldn't be asked, and
--- why. It sends only the words.
function M.online(words)
  local server = os.getenv("THEMESPACE_SERVER")
  server = server and server ~= "" and server or "https://themespace.app"
  local out = Command("curl")
    :arg({ "-fsSL", "--max-time", "15", "--max-filesize", "4000000", "--proto", "=https,http", "--get", "--data-urlencode", "q=" .. words, server .. "/api/plugins/yazi/themes" })
    :stdout(Command.PIPED)
    :stderr(Command.PIPED)
    :output()
  if not out then
    return nil, "Searching online needs curl."
  elseif not out.status.success then
    return nil, "Couldn't reach ThemeSpace."
  end
  local _, ours = carried()
  local known = {}
  for _, theme in ipairs(ours) do
    known[theme.id] = theme
  end
  local names, themes = nil, {}
  for line in out.stdout:gmatch("[^\r\n]+") do
    if not names then
      names = words_of(parts_of(line)[1])
    else
      local theme = theme_of(names, line)
      if theme then
        themes[#themes + 1] = shown(known[theme.id] or theme)
      end
    end
  end
  if not names then
    return nil, "Couldn't reach ThemeSpace."
  end
  return themes
end

--- The codes in what someone pasted: codes, or links that end in one.
local function codes(text)
  local found = {}
  for word in text:gmatch("[^%s,]+") do
    local code = word:gsub("[?#].*$", ""):gsub("/+$", ""):match("[^/]*$"):gsub("%-", ""):upper()
    if #code < 5 or #code > 8 or code:find("%W") then
      return {}
    end
    found[#found + 1] = code
  end
  return found
end

--- Gets the themes that codes or links name, and puts them in Mine. Nothing if one of them
--- can't be had, and why.
function M.import(text)
  local found = {}
  local asked = codes(text)
  if #asked == 0 then
    return nil, "That isn't a theme's code or link."
  end
  for _, code in ipairs(asked) do
    local themes, why = M.online(code)
    local theme = themes and themes[1]
    if not theme or not theme.official and theme.id:gsub("%-", ""):upper() ~= code then
      return nil, why or ("No theme you can open has the code %s."):format(code)
    end
    found[#found + 1] = theme
  end
  for _, theme in ipairs(found) do
    local why = theme.online and M.own(theme, true)
    if why then
      return nil, why
    end
  end
  return found
end

--- Flavors someone installed, with colors out of each.
function M.installed()
  local found = {}
  for _, file in ipairs(fs.read_dir(Url(config .. "/flavors"), {}) or {}) do
    local name = tostring(file.url):match("([^/]+)%.yazi/?$")
    if name and not name:find("^themespace%-") then
      local colors, seen = {}, {}
      for color in (read(config .. "/flavors/" .. name .. ".yazi/flavor.toml") or ""):gmatch("[\"'](#%x%x%x%x%x%x)[\"']") do
        if not seen[color] and #colors < 7 then
          seen[color], colors[#colors + 1] = true, color
        end
      end
      found[#found + 1] = { own = name, name = name, swatches = colors }
    end
  end
  table.sort(found, function(a, b)
    return a.name < b.name
  end)
  return found
end

local function put(names, pick)
  local text = read(settings) or ""
  local old = M.kept()
  local theirs = old and old.theirs or { was = text, flavor = flavors(text) }
  if pick then
    pick.theirs = theirs
    return write(settings, flavors(text, names)) or write(kept, ya.json_encode(pick))
  end
  os.remove(kept)
  -- As it was, if nothing else in it changed.
  local back = flavors(text, theirs.flavor)
  if back == flavors(theirs.was, theirs.flavor) then
    back = theirs.was
  end
  return write(settings, back)
end

--- Puts one on, and says what went wrong.
function M.wear(theme, mode)
  if theme.forget then
    return M.kept() and put(nil, nil)
  elseif theme.own then
    return put({ light = theme.own, dark = theme.own }, { own = theme.own })
  end
  local all, old = library(), M.kept() or {}
  hold(all, theme, theme.mine)
  local by_id = {}
  for _, some in ipairs({ all.themes, (select(2, carried())) }) do
    for _, one in ipairs(some) do
      by_id[one.id] = one
    end
  end
  if mode == "both" then
    mode = not theme.light and "dark" or not theme.dark and "light" or mode
  end
  local function other(id)
    return by_id[id or ""] and id or theme.id
  end
  local pick = { light = mode ~= "dark" and theme.id or other(old.light), dark = mode ~= "light" and theme.id or other(old.dark) }
  for _, half in ipairs({ "light", "dark" }) do
    local one = by_id[pick[half]]
    local places = {}
    for name, color in pairs(named_colors(one.names, one[half] or one.light or one.dark)) do
      places[name] = color:sub(2)
    end
    -- Only in an XML file.
    places.name = one.name:gsub("[&<>\"']", function(letter)
      return ("&#%d;"):format(letter:byte())
    end)
    places.mode = half
    for _, file in ipairs({ "flavor.toml", "tmtheme.xml" }) do
      local why = write(config .. "/flavors/themespace-" .. half .. ".yazi/" .. file, (read(assets .. file):gsub("{{([%w_]+)}}", places)))
      if why then
        return why
      end
    end
  end
  local why = put({ light = "themespace-light", dark = "themespace-dark" }, pick)
  -- After it, as what's on is kept too.
  return why or save(all)
end

--- The hub's is on now, and stays.
function M.forget()
  os.remove(kept)
end

return M
