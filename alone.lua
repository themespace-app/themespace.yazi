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
local kept = folder("XDG_STATE_HOME", "/.local/state") .. "/themespace/yazi.json"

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

local function carried()
  local names, themes = nil, {}
  for line in read(assets .. "themes.tsv"):gmatch("[^\n]+") do
    if not names then
      names = {}
      for name in line:match("^[^\t]*"):gmatch("%S+") do
        names[#names + 1] = name
      end
    else
      local id, name, light, dark = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)")
      themes[#themes + 1] = { id = id, name = name, light = light ~= "" and light or nil, dark = dark ~= "" and dark or nil }
    end
  end
  return names, themes
end

local function named_colors(names, text, most)
  local found = {}
  for i = 1, most do
    found[names[i]] = "#" .. text:sub(i * 6 - 5, i * 6)
  end
  return found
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

--- Every theme. The first nine colors are those the list shows.
function M.list()
  local names, themes = carried()
  local pick = M.kept() or {}
  for _, theme in ipairs(themes) do
    for _, mode in ipairs({ "light", "dark" }) do
      theme[mode] = theme[mode] and named_colors(names, theme[mode], 9)
    end
  end
  return { others = {}, light = pick.light, dark = pick.dark, themes = themes }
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
  local names, themes = carried()
  local old = M.kept() or {}
  if mode == "both" then
    mode = not theme.light and "dark" or not theme.dark and "light" or mode
  end
  local pick = { light = mode ~= "dark" and theme.id or old.light or theme.id, dark = mode ~= "light" and theme.id or old.dark or theme.id }
  for _, half in ipairs({ "light", "dark" }) do
    for _, one in ipairs(themes) do
      if one.id == pick[half] then
        local places = named_colors(names, one[half] or one.light or one.dark, #names)
        for name, color in pairs(places) do
          places[name] = color:sub(2)
        end
        places.name, places.mode = one.name, half
        for _, file in ipairs({ "flavor.toml", "tmtheme.xml" }) do
          local why = write(config .. "/flavors/themespace-" .. half .. ".yazi/" .. file, (read(assets .. file):gsub("{{([%w_]+)}}", places)))
          if why then
            return why
          end
        end
      end
    end
  end
  return put({ light = "themespace-light", dark = "themespace-dark" }, pick)
end

--- The hub's is on now, and stays.
function M.forget()
  os.remove(kept)
end

return M
