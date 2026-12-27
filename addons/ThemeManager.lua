local HttpService = game:GetService("HttpService")

local ThemeManager = { Folder = "ImUI", Library = nil, Applying = false }

local function hex(h)
	return Color3.fromRGB(tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16))
end

local function toHex(c)
	return string.format("%02x%02x%02x", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function shade(c, m)
	return Color3.new(c.R * m, c.G * m, c.B * m)
end

local COLORS = { "Accent", "Text", "SubText", "Card", "Field", "Popup", "Tint" }
local NAMES = {
	Accent = "Accent", Text = "Text", SubText = "Secondary text", Card = "Card",
	Field = "Fields", Popup = "Popups", Tint = "Background tint",
}

local function theme(accent, text, sub, card, field, popup, tint, transparency)
	return {
		Accent = accent, Text = text, SubText = sub, Card = card, Field = field, Popup = popup,
		Tint = tint, CardTransparency = transparency, Background = "",
	}
end

ThemeManager.Order = { "Lavender", "Midnight", "Crimson", "Mint", "Ocean", "Amber", "Rose", "Solid black" }
ThemeManager.BuiltInThemes = {
	["Lavender"] = theme("c089dd", "e8e8eb", "a5a5aa", "1e1e22", "1e1e20", "222126", "ffffff", 0.35),
	["Midnight"] = theme("6c7cff", "e6e8f5", "9095b0", "12131f", "10111a", "171827", "7a80b8", 0.25),
	["Crimson"] = theme("e2485f", "f0e6e8", "b09a9e", "211417", "1c1012", "26181b", "c98a92", 0.3),
	["Mint"] = theme("4fd6a4", "e4f2ec", "96b0a6", "13201c", "101a17", "17251f", "86c4ac", 0.3),
	["Ocean"] = theme("45b4e6", "e4eef5", "93a9b8", "101c25", "0d171f", "14222c", "79aecb", 0.3),
	["Amber"] = theme("f0a93c", "f3ede2", "b3a791", "221b10", "1c160d", "282015", "cdb187", 0.3),
	["Rose"] = theme("ff8ac4", "faeaf2", "bba3af", "231a1f", "1e161a", "2a2025", "ffc4e0", 0.35),
	["Solid black"] = theme("c089dd", "eeeeee", "999999", "0c0c0d", "151517", "121214", "303030", 0),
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
		if makefolder and isfolder and not isfolder(path) then makefolder(path) end
	end
	return path .. "/" .. (file or "")
end

local function clean(name)
	return (tostring(name or ""):gsub("[^%w _%-]", ""):match("^%s*(.-)%s*$"))
end

-- push colours into the library and keep the pickers in sync
function ThemeManager:Apply(data)
	local library, options = self.Library, self.Library.Options
	local base = self.BuiltInThemes.Lavender
	local colors = {}
	for _, key in ipairs(COLORS) do
		colors[key] = hex(data[key] or base[key])
	end
	local transparency = tonumber(data.CardTransparency) or base.CardTransparency

	self.Applying = true
	library:SetTheme({
		Accent = colors.Accent,
		Check = shade(colors.Accent, 0.96),
		OnAccent = shade(colors.Accent, 0.18),
		Text = colors.Text,
		SideText = shade(colors.Text, 0.9),
		SubText = colors.SubText,
		Card = colors.Card,
		Field = colors.Field,
		Box = shade(colors.Field, 0.98),
		Popup = colors.Popup,
		Tint = colors.Tint,
		CardTransparency = transparency,
	})
	library:SetBackground(data.Background)
	for _, key in ipairs(COLORS) do
		if options["TM_" .. key] then options["TM_" .. key]:SetValueRGB(colors[key]) end
	end
	if options.TM_CardTransparency then options.TM_CardTransparency:SetValue(transparency) end
	if options.TM_Background then options.TM_Background:SetValue(data.Background or "") end
	self.Applying = false
end

function ThemeManager:Current()
	local options = self.Library.Options
	local data = {}
	for _, key in ipairs(COLORS) do
		data[key] = toHex(options["TM_" .. key].Value)
	end
	data.CardTransparency = options.TM_CardTransparency.Value
	data.Background = options.TM_Background.Value
	return data
end

function ThemeManager:ListCustom()
	local out = {}
	if not listfiles then return out end
	local ok, files = pcall(listfiles, self:_path())
	if ok then
		for _, file in ipairs(files) do
			local name = file:match("([^/\\]+)%.json$")
			if name then table.insert(out, name) end
		end
	end
	return out
end

function ThemeManager:GetTheme(name)
	if self.BuiltInThemes[name] then return self.BuiltInThemes[name] end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(readfile(self:_path(clean(name) .. ".json")))
	end)
	if ok and type(data) == "table" then return data end
end

function ThemeManager:ApplyTheme(name)
	local data = name and self:GetTheme(name)
	if data then self:Apply(data) end
	return data ~= nil
end

function ThemeManager:SaveCustom(name)
	name = clean(name)
	if name == "" or self.BuiltInThemes[name] then return false, "pick a different name" end
	local ok = pcall(function()
		writefile(self:_path(name .. ".json"), HttpService:JSONEncode(self:Current()))
	end)
	return ok, ok and name or "file write failed"
end

function ThemeManager:SaveDefault(name)
	return (pcall(writefile, self:_path("default.txt"), name))
end

function ThemeManager:LoadDefault()
	local ok, name = pcall(function() return readfile(self:_path("default.txt")) end)
	if ok and name and name ~= "" then self:ApplyTheme(name) end
end

function ThemeManager:ApplyToTab(tab)
	assert(self.Library, "call ThemeManager:SetLibrary first")
	local library, options = self.Library, self.Library.Options
	local box = tab:AddSubTab("Themes"):AddGroupbox("Themes", { Icon = "eye", Toggle = false })
	local left, right = box.Left, box.Right
	self.Applying = true

	left:AddDropdown("TM_Theme", { Text = "Theme", Values = self.Order, Default = "Lavender" }):OnChanged(function(name)
		if not self.Applying then self:ApplyTheme(name) end
	end)
	left:AddInput("TM_Name", { Text = "New theme name", Placeholder = "my theme" })
	left:AddButton({ Text = "Save theme", Func = function()
		local ok, result = self:SaveCustom(options.TM_Name.Value)
		library:Notify(ok and ("Saved theme " .. result) or ("Not saved: " .. result))
		options.TM_Custom:SetValues(self:ListCustom())
	end })
	left:AddDropdown("TM_Custom", { Text = "Your themes", Values = self:ListCustom() })
	left:AddButton({ Text = "Load theme", Func = function()
		if not self:ApplyTheme(options.TM_Custom.Value) then library:Notify("Pick a theme first") end
	end })
	left:AddButton({ Text = "Set as default", Func = function()
		local name = options.TM_Custom.Value or options.TM_Theme.Value
		library:Notify(self:SaveDefault(name) and ("Default theme: " .. name) or "Could not save")
	end })
	left:AddButton({ Text = "Delete theme", Confirm = "This removes the theme file.", Func = function()
		local name = options.TM_Custom.Value
		if name and delfile then
			pcall(delfile, self:_path(name .. ".json"))
			options.TM_Custom:SetValues(self:ListCustom())
			options.TM_Custom:SetValue(nil)
			library:Notify("Deleted " .. name)
		end
	end })

	local function changed()
		if not self.Applying then self:Apply(self:Current()) end
	end
	for _, key in ipairs(COLORS) do
		local color = library.Theme[key]
		right:AddColorPicker("TM_" .. key, { Text = NAMES[key], Default = color })
	end
	right:AddSlider("TM_CardTransparency", {
		Text = "Card transparency", Default = library.Theme.CardTransparency, Min = 0, Max = 1, Rounding = 2,
	})
	right:AddInput("TM_Background", { Text = "Background image", Placeholder = "rbxassetid://..." })

	for _, key in ipairs(COLORS) do options["TM_" .. key]:OnChanged(changed) end
	options.TM_CardTransparency:OnChanged(changed)
	options.TM_Background:OnChanged(changed)
	self.Applying = false
end

return ThemeManager
