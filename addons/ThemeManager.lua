local HttpService = game:GetService("HttpService")

local ThemeManager = {
	Folder = "ImUI",
	Library = nil,
	Applying = false,
	Memory = {},
	DefaultName = "Lavender",
}

local function hex(h)
	h = tostring(h or ""):gsub("#", "")
	local r, g, b = h:match("^(%x%x)(%x%x)(%x%x)$")
	if not r then return nil end
	return Color3.fromRGB(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))
end

local function toHex(c)
	return string.format("%02x%02x%02x", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function shade(c, m)
	return Color3.new(math.clamp(c.R * m, 0, 1), math.clamp(c.G * m, 0, 1), math.clamp(c.B * m, 0, 1))
end

local function close(a, b)
	return math.abs(a.R - b.R) < 0.005 and math.abs(a.G - b.G) < 0.005 and math.abs(a.B - b.B) < 0.005
end

local function clean(name)
	return (tostring(name or ""):gsub("[^%w _%-]", ""):match("^%s*(.-)%s*$"))
end

local function hasFS()
	return writefile and readfile and isfile and makefolder and isfolder and true or false
end

local function safe(fn, ...)
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
	return nil
end

local COLORS = {
	{ "Accent", "Accent" }, { "Text", "Text" }, { "SubText", "Secondary text" }, { "Card", "Cards" },
	{ "Field", "Fields" }, { "Popup", "Popups" }, { "Tint", "Background tint" }, { "Window", "Window" },
	{ "Check", "Toggle fill" }, { "Box", "Unchecked box" }, { "SideText", "Side tab text" }, { "OnAccent", "Text on accent" },
	{ "Slider", "Slider fill" }, { "Danger", "Danger" }, { "Success", "Success" }, { "Warning", "Warning" },
}
local PRIMARY = { "Accent", "Text", "SubText", "Card", "Field", "Popup", "Tint", "Window", "Danger", "Success", "Warning" }
local DERIVED = { "Slider", "Check", "Box", "SideText", "OnAccent" }

local function derive(c)
	return {
		Check = shade(c.Accent, 0.96),
		Slider = shade(c.Accent, 0.96),
		Box = shade(c.Field, 0.98),
		SideText = shade(c.Text, 0.9),
		OnAccent = shade(c.Accent, 0.18),
	}
end

local function theme(accent, text, sub, card, field, popup, tint, transparency, window)
	return {
		Accent = accent, Text = text, SubText = sub, Card = card, Field = field, Popup = popup, Tint = tint,
		Window = window or "3a393b", Danger = "ff7878", Success = "56d68a", Warning = "f0c04a",
		CardTransparency = transparency, Rounding = 1, Font = "Source Sans", Background = "", Auto = true,
	}
end

ThemeManager.Order = {
	"Lavender", "Midnight", "Crimson", "Mint", "Ocean", "Amber", "Rose", "Sunset", "Forest", "Cherry", "Monochrome", "Solid black",
}
ThemeManager.BuiltInThemes = {
	["Lavender"] = theme("c089dd", "e8e8eb", "a5a5aa", "1e1e22", "1e1e20", "222126", "fffefd", 0.35),
	["Midnight"] = theme("6c7cff", "e6e8f5", "9095b0", "12131f", "10111a", "171827", "7a80b8", 0.25),
	["Crimson"] = theme("e2485f", "f0e6e8", "b09a9e", "211417", "1c1012", "26181b", "c98a92", 0.3),
	["Mint"] = theme("4fd6a4", "e4f2ec", "96b0a6", "13201c", "101a17", "17251f", "86c4ac", 0.3),
	["Ocean"] = theme("45b4e6", "e4eef5", "93a9b8", "101c25", "0d171f", "14222c", "79aecb", 0.3),
	["Amber"] = theme("f0a93c", "f3ede2", "b3a791", "221b10", "1c160d", "282015", "cdb187", 0.3),
	["Rose"] = theme("ff8ac4", "faeaf2", "bba3af", "231a1f", "1e161a", "2a2025", "ffc4e0", 0.35),
	["Sunset"] = theme("ff7a45", "f6ebe4", "b8a398", "241713", "1d1210", "2b1c17", "d99a7a", 0.3),
	["Forest"] = theme("7bc95b", "e8efe3", "9aab90", "151d12", "11170f", "1a2316", "8fb57a", 0.3),
	["Cherry"] = theme("ff4d7d", "f7e8ee", "b99aa6", "22121a", "1b0e14", "291720", "d98aa6", 0.3),
	["Monochrome"] = theme("e6e6e6", "f2f2f2", "9a9a9a", "161616", "121212", "1b1b1b", "9a9a9a", 0.3, "2b2b2b"),
	["Solid black"] = theme("c089dd", "eeeeee", "999999", "0c0c0d", "151517", "121214", "303030", 0, "0c0c0d"),
}

function ThemeManager:SetLibrary(library)
	self.Library = library
end

function ThemeManager:SetFolder(folder)
	self.Folder = folder
end

function ThemeManager:_path(file)
	local path = ""
	for part in (self.Folder .. "/themes"):gmatch("[^/]+") do
		path = path == "" and part or (path .. "/" .. part)
		if hasFS() and not isfolder(path) then pcall(makefolder, path) end
	end
	return path .. "/" .. (file or "")
end

function ThemeManager:_write(file, content)
	if hasFS() then return (pcall(writefile, self:_path(file), content)) end
	self.Memory[file] = content
	return true
end

function ThemeManager:_read(file)
	if hasFS() then
		local path = self:_path(file)
		local ok, exists = pcall(isfile, path)
		if not (ok and exists) then return nil end
		local ok2, content = pcall(readfile, path)
		return ok2 and content or nil
	end
	return self.Memory[file]
end

function ThemeManager:ListCustom()
	local out = {}
	if hasFS() and listfiles then
		local ok, files = pcall(listfiles, self:_path())
		if ok and type(files) == "table" then
			for _, file in ipairs(files) do
				local name = tostring(file):match("([^/\\]+)%.json$")
				if name then table.insert(out, name) end
			end
		end
	else
		for file in pairs(self.Memory) do
			local name = file:match("^(.+)%.json$")
			if name then table.insert(out, name) end
		end
	end
	table.sort(out)
	return out
end

function ThemeManager:GetTheme(name)
	if not name then return nil end
	if self.BuiltInThemes[name] then return self.BuiltInThemes[name] end
	local content = self:_read(clean(name) .. ".json")
	if not content then return nil end
	local ok, data = pcall(function() return HttpService:JSONDecode(content) end)
	if ok and type(data) == "table" then return data end
end

function ThemeManager:Apply(data, animate)
	local library = self.Library
	if not library or type(data) ~= "table" then return end
	local options = library.Options
	local base = self.BuiltInThemes.Lavender
	local auto = data.Auto ~= false

	local colors = {}
	for _, key in ipairs(PRIMARY) do
		colors[key] = hex(data[key]) or hex(base[key])
	end
	local derived = derive(colors)
	for _, key in ipairs(DERIVED) do
		colors[key] = (not auto and hex(data[key])) or derived[key]
	end
	local transparency = math.clamp(tonumber(data.CardTransparency) or base.CardTransparency, 0, 1)
	local rounding = math.clamp(tonumber(data.Rounding) or 1, 0, 2)
	local font = data.Font or "Source Sans"

	self.Applying = true
	local windowTransparency = math.clamp(tonumber(data.WindowTransparency) or 0, 0, 0.8)
	local changes = { CardTransparency = transparency, WindowTransparency = windowTransparency }
	for key, color in pairs(colors) do changes[key] = color end
	library:SetTheme(changes, animate)
	library:SetBackground(data.Background)
	library:SetRounding(rounding)
	library:SetFont(font)

	for _, item in ipairs(COLORS) do
		local picker = options["TM_" .. item[1]]
		if picker and not close(picker.Value, colors[item[1]]) then picker:SetValueRGB(colors[item[1]]) end
	end
	if options.TM_Auto then options.TM_Auto:SetValue(auto) end
	if options.TM_CardTransparency then options.TM_CardTransparency:SetValue(transparency) end
	if options.TM_WindowTransparency then options.TM_WindowTransparency:SetValue(windowTransparency) end
	if options.TM_Rounding then options.TM_Rounding:SetValue(rounding * 100) end
	if options.TM_Font then options.TM_Font:SetValue(font) end
	if options.TM_Background and options.TM_Background.Value ~= (data.Background or "") then
		options.TM_Background:SetValue(data.Background or "")
	end
	self.Applying = false
end

function ThemeManager:Current()
	local options = self.Library.Options
	local data = {}
	for _, item in ipairs(COLORS) do
		local picker = options["TM_" .. item[1]]
		data[item[1]] = picker and toHex(picker.Value) or toHex(self.Library.Theme[item[1]])
	end
	data.Auto = options.TM_Auto and options.TM_Auto.Value
	data.CardTransparency = options.TM_CardTransparency and options.TM_CardTransparency.Value or self.Library.Theme.CardTransparency
	data.WindowTransparency = options.TM_WindowTransparency and options.TM_WindowTransparency.Value or 0
	data.Rounding = options.TM_Rounding and options.TM_Rounding.Value / 100 or 1
	data.Font = options.TM_Font and options.TM_Font.Value or "Source Sans"
	data.Background = options.TM_Background and options.TM_Background.Value or ""
	return data
end

function ThemeManager:ApplyTheme(name)
	local data = self:GetTheme(name)
	if data then
		self:Apply(data, true)
		self.DefaultName = name
		local preset = self.Library.Options.TM_Theme
		if preset and self.BuiltInThemes[name] then
			self.Applying = true
			preset:SetValue(name)
			self.Applying = false
		end
	end
	return data ~= nil
end

function ThemeManager:Reset()
	self:ApplyTheme("Lavender")
end

function ThemeManager:SaveCustom(name)
	name = clean(name)
	if name == "" then return false, "no name given" end
	if self.BuiltInThemes[name] then return false, "pick a different name" end
	local ok, json = pcall(function() return HttpService:JSONEncode(self:Current()) end)
	if not ok then return false, "could not encode theme" end
	if not self:_write(name .. ".json", json) then return false, "file write failed" end
	return true, name
end

function ThemeManager:DeleteCustom(name)
	name = clean(name)
	if name == "" or self.BuiltInThemes[name] then return false end
	if hasFS() and delfile then return (pcall(delfile, self:_path(name .. ".json"))) end
	self.Memory[name .. ".json"] = nil
	return true
end

function ThemeManager:SaveDefault(name)
	return self:_write("default.txt", tostring(name))
end

function ThemeManager:GetDefault()
	local name = self:_read("default.txt")
	if name and name ~= "" then return name end
end

function ThemeManager:LoadDefault()
	local name = self:GetDefault()
	if name and self:GetTheme(name) then self:ApplyTheme(name) return true end
	return false
end

function ThemeManager:Export()
	local ok, json = pcall(function() return HttpService:JSONEncode(self:Current()) end)
	if not ok then return nil end
	if setclipboard then pcall(setclipboard, json) end
	return json
end

function ThemeManager:Import(json)
	local ok, data = pcall(function() return HttpService:JSONDecode(tostring(json)) end)
	if not ok or type(data) ~= "table" or not (data.Accent or data.Card) then return false, "invalid theme json" end
	self:Apply(data, true)
	return true
end

function ThemeManager:ApplyToTab(tab)
	assert(self.Library, "call ThemeManager:SetLibrary first")
	local library, options = self.Library, self.Library.Options
	self.Applying = true

	local themes = tab:AddSubTab("Themes"):AddGroupbox("Themes", { Icon = "eye", Toggle = false, Description = "Presets, your own themes, sharing" })
	local left, right = themes.Left, themes.Right

	left:AddDropdown("TM_Theme", { Text = "Preset", Values = self.Order, Default = "Lavender" }):OnChanged(function(name)
		if not self.Applying then self:ApplyTheme(name) end
	end)
	left:AddInput("TM_Name", { Text = "New theme name", Placeholder = "my theme", MaxLength = 32 })
	left:AddButton({ Text = "Save theme", Func = function()
		local ok, result = self:SaveCustom(options.TM_Name.Value)
		library:Notify(ok and ("Saved theme " .. result) or ("Not saved: " .. result), 3, ok and "success" or "error")
		options.TM_Custom:SetValues(self:ListCustom())
	end })
	left:AddDropdown("TM_Custom", { Text = "Your themes", Values = self:ListCustom() })
	left:AddButton({ Text = "Load theme", Func = function()
		if not self:ApplyTheme(options.TM_Custom.Value) then library:Notify("Pick a theme first", 2, "warning") end
	end })
	left:AddButton({ Text = "Set as default", Func = function()
		local name = options.TM_Custom.Value or options.TM_Theme.Value
		library:Notify(self:SaveDefault(name) and ("Default theme: " .. name) or "Could not save", 3)
	end })
	left:AddButton({ Text = "Delete theme", Confirm = "This removes the theme file.", Func = function()
		local name = options.TM_Custom.Value
		if not name then library:Notify("Pick a theme first", 2, "warning") return end
		self:DeleteCustom(name)
		options.TM_Custom:SetValues(self:ListCustom())
		options.TM_Custom:SetValue(nil)
		library:Notify("Deleted " .. name)
	end })

	right:AddLabel("Share", false)
	right:AddButton({ Text = "Copy theme to clipboard", Func = function()
		local json = self:Export()
		library:Notify(json and (setclipboard and "Theme copied" or "No clipboard access") or "Export failed", 2, json and "success" or "error")
	end })
	right:AddInput("TM_Import", { Text = "Paste theme json", Placeholder = "{...}" })
	right:AddButton({ Text = "Import theme", Func = function()
		local ok, err = self:Import(options.TM_Import.Value)
		library:Notify(ok and "Theme imported" or tostring(err), 3, ok and "success" or "error")
	end })
	right:AddButton({ Text = "Randomize accent", Func = function()
		local c = Color3.fromHSV(math.random(), 0.5 + math.random() * 0.35, 0.85 + math.random() * 0.15)
		options.TM_Auto:SetValue(true)
		options.TM_Accent:SetValueRGB(c)
	end })
	right:AddButton({ Text = "Reset to Lavender", Func = function() self:Reset() end })

	local colorsBox = tab:AddSubTab("Colors"):AddGroupbox("Colors", { Icon = "eye", Toggle = false, Description = "Every colour in the interface, live" })
	local function changed(key)
		return function()
			if self.Applying then return end

			if table.find(DERIVED, key) and options.TM_Auto.Value then
				self.Applying = true
				options.TM_Auto:SetValue(false)
				self.Applying = false
			end
			self:Apply(self:Current(), false)
		end
	end
	local leftKeys = { "Accent", "Text", "SubText", "Card", "Field", "Popup", "Tint", "Window" }
	local rightKeys = { "Slider", "Check", "Box", "SideText", "OnAccent", "Danger", "Success", "Warning" }
	local names = {}
	for _, item in ipairs(COLORS) do names[item[1]] = item[2] end
	local cl, cr = colorsBox.Left, colorsBox.Right
	for _, key in ipairs(leftKeys) do
		cl:AddColorPicker("TM_" .. key, { Text = names[key], Default = library.Theme[key] }):OnChanged(changed(key))
	end
	cr:AddToggle("TM_Auto", { Text = "Auto derive toggle / box / side colours", Default = true, Tooltip = "Computes those colours from Accent, Text and Fields" }):OnChanged(function()
		if not self.Applying then self:Apply(self:Current(), false) end
	end)
	for _, key in ipairs(rightKeys) do
		cr:AddColorPicker("TM_" .. key, { Text = names[key], Default = library.Theme[key] }):OnChanged(changed(key))
	end
	cr:AddSlider("TM_CardTransparency", { Text = "Card transparency", Default = library.Theme.CardTransparency, Min = 0, Max = 1, Rounding = 2 })
		:OnChanged(function() if not self.Applying then self:Apply(self:Current(), false) end end)

	cr:AddSlider("TM_WindowTransparency", { Text = "Window transparency", Default = 0, Min = 0, Max = 0.8, Rounding = 2 })
		:OnChanged(function() if not self.Applying then self:Apply(self:Current(), false) end end)

	local interface = tab:AddSubTab("Interface"):AddGroupbox("Interface", { Icon = "gear", Toggle = false, Description = "Size, speed, shape, font, extras" })
	local il, ir = interface.Left, interface.Right
	local syncing = false

	local scale = il:AddSlider("TM_Scale", { Text = "UI scale", Default = 100, Min = 50, Max = 160, Rounding = 0, Suffix = "%" })
	scale:OnChanged(function(value)
		if not syncing and not self.Applying then library:SetUIScale(value) end
	end)
	library:OnScaleChanged(function(percent)
		syncing = true
		scale:SetValue(percent, 0.1)
		syncing = false
	end)

	il:AddSlider("TM_AnimSpeed", { Text = "Animation speed", Default = 100, Min = 0, Max = 300, Rounding = 0, Suffix = "%", Tooltip = "0% turns animations off" })
		:OnChanged(function(value) library:SetAnimSpeed(value / 100) end)
	il:AddSlider("TM_Rounding", { Text = "Corner rounding", Default = 100, Min = 0, Max = 200, Rounding = 0, Suffix = "%" })
		:OnChanged(function(value)
			if self.Applying then return end
			library:SetRounding(value / 100)
		end)
	il:AddDropdown("TM_Font", { Text = "Font", Values = library.FontOrder, Default = "Source Sans" }):OnChanged(function(name)
		if not self.Applying then library:SetFont(name) end
	end)
	il:AddInput("TM_Background", { Text = "Background image", Placeholder = "https://...png or asset id" }):OnChanged(function(value)
		if not self.Applying then library:SetBackground(value) end
	end)

	ir:AddToggle("TM_Glow", { Text = "Glow effects", Default = true }):OnChanged(function(value) library:SetGlow(value) end)
	ir:AddToggle("TM_Watermark", { Text = "Watermark", Default = false }):OnChanged(function(value)
		if library.Gui then library:SetWatermarkVisibility(value) end
	end)
	ir:AddToggle("TM_Keybinds", { Text = "Keybind list", Default = false }):OnChanged(function(value)
		if library.Gui then library:SetKeybindListVisibility(value) end
	end)
	ir:AddKeyPicker("TM_MenuKey", { Text = "Menu key", Default = library.ToggleKey.Name, Mode = "Always", HideFromList = true,
		ChangedCallback = function(key)
			if not library:SetToggleKey(key) then
				task.defer(function() options.TM_MenuKey:SetValue(library.ToggleKey.Name) end)
			end
		end })
	ir:AddButton({ Text = "Reset interface", Func = function()
		options.TM_Scale:SetValue(100)
		options.TM_AnimSpeed:SetValue(100)
		options.TM_Rounding:SetValue(100)
		options.TM_Font:SetValue("Source Sans")
		options.TM_Glow:SetValue(true)
		library:Notify("Interface reset")
	end })

	self.Applying = false
end

return ThemeManager
