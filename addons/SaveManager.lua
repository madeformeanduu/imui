--[[
	ImUI SaveManager v2
	- versioned JSON configs (reads the old v1 format too)
	- per element-type parsers (SaveManager.Parser) you can extend
	- backup before overwrite, rename, autoload, timed autosave
	- export / import through the clipboard
	- every file call is guarded; without a filesystem it falls back to memory
	- one bad entry never stops a load
]]

local HttpService = game:GetService("HttpService")

local SaveManager = {
	Folder = "ImUI",
	Library = nil,
	Ignore = {},
	IgnoreTheme = false,
	Memory = {},
	AutosaveToken = 0,
	Version = 2,
}

---------------------------------------------------------------- helpers
local function clean(name)
	return (tostring(name or ""):gsub("[^%w _%-]", ""):match("^%s*(.-)%s*$"))
end

local function hasFS()
	return writefile and readfile and isfile and makefolder and isfolder and true or false
end

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

function SaveManager:SetLibrary(library)
	self.Library = library
end

function SaveManager:SetFolder(folder)
	self.Folder = folder
end

function SaveManager:SetIgnoreIndexes(list)
	for _, idx in ipairs(list) do self.Ignore[idx] = true end
end

function SaveManager:AddIgnore(idx)
	self.Ignore[idx] = true
end

function SaveManager:IgnoreThemeSettings()
	self.IgnoreTheme = true
end

function SaveManager:_skip(idx)
	if self.Ignore[idx] or tostring(idx):sub(1, 3) == "SM_" then return true end
	return self.IgnoreTheme and tostring(idx):sub(1, 3) == "TM_"
end

---------------------------------------------------------------- parsers (extend or override freely)
SaveManager.Parser = {
	Toggle = {
		Save = function(idx, object) return { type = "Toggle", value = object.Value and true or false } end,
		Load = function(idx, object, data) object:SetValue(data.value and true or false) end,
	},
	Slider = {
		Save = function(idx, object) return { type = "Slider", value = object.Value } end,
		Load = function(idx, object, data)
			local v = tonumber(data.value)
			if v then object:SetValue(clamp(v, object.Min, object.Max)) end
		end,
	},
	Input = {
		Save = function(idx, object) return { type = "Input", value = object.Value } end,
		Load = function(idx, object, data) if type(data.value) == "string" then object:SetValue(data.value) end end,
	},
	Dropdown = {
		Save = function(idx, object)
			if object.Multi then
				local list = {}
				for _, v in ipairs(object.Values) do if object.Value[v] then table.insert(list, v) end end
				return { type = "Dropdown", multi = true, value = list }
			end
			return { type = "Dropdown", multi = false, value = object.Value }
		end,
		Load = function(idx, object, data)
			if object.Multi then
				local list = {}
				for _, v in ipairs(type(data.value) == "table" and data.value or {}) do
					if #object.Values == 0 or table.find(object.Values, v) then table.insert(list, v) end
				end
				object:SetValue(list)
			elseif data.value == nil or #object.Values == 0 or table.find(object.Values, data.value) then
				object:SetValue(data.value)
			end
		end,
	},
	KeyPicker = {
		Save = function(idx, object) return { type = "KeyPicker", key = object.Value, mode = object.Mode } end,
		Load = function(idx, object, data) if data.key then object:SetValue(data.key, data.mode) end end,
	},
	ColorPicker = {
		Save = function(idx, object)
			return { type = "ColorPicker", r = object.Value.R, g = object.Value.G, b = object.Value.B, a = object.Transparency }
		end,
		Load = function(idx, object, data)
			if tonumber(data.r) and tonumber(data.g) and tonumber(data.b) then
				object:SetValueRGB(Color3.new(data.r, data.g, data.b), data.a)
			end
		end,
	},
}

---------------------------------------------------------------- storage
function SaveManager:_path(file)
	local path = ""
	for part in (self.Folder .. "/configs"):gmatch("[^/]+") do
		path = path == "" and part or (path .. "/" .. part)
		if hasFS() and not isfolder(path) then pcall(makefolder, path) end
	end
	return path .. "/" .. (file or "")
end

function SaveManager:_write(file, content)
	if hasFS() then return (pcall(writefile, self:_path(file), content)) end
	self.Memory[file] = content
	return true
end

function SaveManager:_read(file)
	if hasFS() then
		local path = self:_path(file)
		local ok, exists = pcall(isfile, path)
		if not (ok and exists) then return nil end
		local ok2, content = pcall(readfile, path)
		return ok2 and content or nil
	end
	return self.Memory[file]
end

function SaveManager:List()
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

function SaveManager:Exists(name)
	return self:_read(clean(name) .. ".json") ~= nil
end

---------------------------------------------------------------- serialise
function SaveManager:Collect()
	local lib = self.Library
	local data = {
		version = self.Version,
		meta = { saved = os.time(), place = game.PlaceId },
		objects = {},
	}
	local function collect(registry)
		for idx, object in pairs(registry) do
			if not self:_skip(idx) then
				local parser = self.Parser[object.Type]
				if parser then
					local ok, entry = pcall(parser.Save, idx, object)
					if ok and entry then data.objects[idx] = entry end
				end
			end
		end
	end
	collect(lib.Toggles)
	collect(lib.Options)
	return data
end

function SaveManager:Encode()
	local ok, json = pcall(function() return HttpService:JSONEncode(self:Collect()) end)
	if ok then return json end
end

-- returns applied, failed
function SaveManager:Apply(data)
	local lib = self.Library
	local applied, failed = 0, 0
	local function run(idx, object, entry)
		if not object or self:_skip(idx) then return end
		local parser = self.Parser[object.Type]
		if not parser or type(entry) ~= "table" then return end
		local ok, err = pcall(parser.Load, idx, object, entry)
		if ok then applied = applied + 1 else
			failed = failed + 1
			warn("[SaveManager] could not load '" .. tostring(idx) .. "': " .. tostring(err))
		end
	end

	if type(data.objects) == "table" then
		-- toggles first so dependent options see the final state
		for idx, entry in pairs(data.objects) do
			if lib.Toggles[idx] then run(idx, lib.Toggles[idx], entry) end
		end
		for idx, entry in pairs(data.objects) do
			if lib.Options[idx] and not lib.Toggles[idx] then run(idx, lib.Options[idx], entry) end
		end
	else
		-- legacy v1: { Toggles = {idx=bool}, Options = {...} }
		for idx, value in pairs(data.Toggles or {}) do
			run(idx, lib.Toggles[idx], { value = value })
		end
		for idx, value in pairs(data.Options or {}) do
			local object = lib.Options[idx]
			if object then
				local entry
				if object.Type == "ColorPicker" and type(value) == "table" then entry = { r = value[1], g = value[2], b = value[3] }
				elseif object.Type == "KeyPicker" and type(value) == "table" then entry = { key = value[1], mode = value[2] }
				else entry = { value = value } end
				run(idx, object, entry)
			end
		end
	end
	return applied, failed
end

---------------------------------------------------------------- config api
function SaveManager:Save(name, silent)
	name = clean(name)
	if name == "" then return false, "no name given" end
	local json = self:Encode()
	if not json then return false, "could not encode settings" end
	-- keep the previous file as a backup
	local previous = self:_read(name .. ".json")
	if previous then self:_write("backups_" .. name .. ".bak", previous) end
	if not self:_write(name .. ".json", json) then return false, "file write failed" end
	return true, name
end

function SaveManager:LoadJson(json)
	local ok, data = pcall(function() return HttpService:JSONDecode(tostring(json)) end)
	if not ok or type(data) ~= "table" then return false, "could not read config" end
	local applied, failed = self:Apply(data)
	return true, applied, failed
end

function SaveManager:Load(name)
	name = clean(name)
	local content = self:_read(name .. ".json")
	if not content then return false, "config not found" end
	local ok, a, b = self:LoadJson(content)
	if not ok then return false, a end
	return true, name, a, b
end

function SaveManager:Delete(name)
	name = clean(name)
	if hasFS() then
		if not delfile then return false end
		return (pcall(delfile, self:_path(name .. ".json")))
	end
	self.Memory[name .. ".json"] = nil
	return true
end

function SaveManager:Rename(old, new)
	old, new = clean(old), clean(new)
	if old == "" or new == "" then return false, "missing name" end
	if self:Exists(new) then return false, "that name is already used" end
	local content = self:_read(old .. ".json")
	if not content then return false, "config not found" end
	if not self:_write(new .. ".json", content) then return false, "file write failed" end
	self:Delete(old)
	if self:GetAutoload() == old then self:SetAutoload(new) end
	return true, new
end

function SaveManager:Restore(name)
	name = clean(name)
	local backup = self:_read("backups_" .. name .. ".bak")
	if not backup then return false, "no backup for this config" end
	if not self:_write(name .. ".json", backup) then return false, "file write failed" end
	return true, name
end

function SaveManager:Export()
	local json = self:Encode()
	if json and setclipboard then pcall(setclipboard, json) end
	return json
end

function SaveManager:SetAutoload(name)
	return self:_write("autoload.txt", name and clean(name) or "")
end

function SaveManager:GetAutoload()
	local name = self:_read("autoload.txt")
	if name and name ~= "" then return name end
end

function SaveManager:LoadAutoloadConfig()
	local name = self:GetAutoload()
	if not name then return end
	local ok, result, applied, failed = self:Load(name)
	local lib = self.Library
	if ok then
		lib:Notify("Auto loaded " .. result .. (failed and failed > 0 and (" (" .. failed .. " failed)") or ""), 3, failed and failed > 0 and "warning" or "success")
	else
		lib:Notify("Autoload failed: " .. tostring(result), 3, "error")
	end
end

---------------------------------------------------------------- autosave
function SaveManager:StopAutosave()
	self.AutosaveToken = self.AutosaveToken + 1
end

function SaveManager:StartAutosave(name, interval)
	self.AutosaveToken = self.AutosaveToken + 1
	local token = self.AutosaveToken
	interval = clamp(tonumber(interval) or 60, 5, 3600)
	task.spawn(function()
		while token == self.AutosaveToken and not self.Library.Unloaded do
			local waited = 0
			while waited < interval and token == self.AutosaveToken and not self.Library.Unloaded do
				task.wait(1)
				waited = waited + 1
			end
			if token == self.AutosaveToken and not self.Library.Unloaded then
				local ok = self:Save(name)
				if not ok then warn("[SaveManager] autosave failed") end
			end
		end
	end)
end

---------------------------------------------------------------- UI
function SaveManager:BuildConfigSection(tab)
	assert(self.Library, "call SaveManager:SetLibrary first")
	local library, options = self.Library, self.Library.Options
	local sub = tab:AddSubTab("Configs")
	local box = sub:AddGroupbox("Configs", { Icon = "folder", Toggle = false, Description = hasFS() and "Saved to your executor workspace" or "No file access: configs last until you leave" })
	local left, right = box.Left, box.Right

	left:AddInput("SM_Name", { Text = "Config name", Placeholder = "my config", MaxLength = 32 })
	left:AddDropdown("SM_List", { Text = "Config list", Values = self:List() })

	local function refresh(select)
		options.SM_List:SetValues(self:List())
		options.SM_List:SetValue(select)
	end
	local function selected()
		local name = options.SM_List.Value
		if not name then library:Notify("Pick a config first", 2, "warning") end
		return name
	end

	left:AddButton({ Text = "Create config", Func = function()
		local name = clean(options.SM_Name.Value)
		if name == "" then library:Notify("Type a name first", 2, "warning") return end
		if self:Exists(name) then library:Notify("That config exists, use Overwrite", 3, "warning") return end
		local ok, result = self:Save(name)
		library:Notify(ok and ("Created " .. result) or ("Not saved: " .. tostring(result)), 3, ok and "success" or "error")
		if ok then refresh(result) end
	end })
	left:AddButton({ Text = "Refresh list", Func = function() refresh(options.SM_List.Value) end })
	left:AddButton({ Text = "Rename selected", Func = function()
		local name = selected()
		if not name then return end
		local ok, result = self:Rename(name, options.SM_Name.Value)
		library:Notify(ok and ("Renamed to " .. result) or ("Not renamed: " .. tostring(result)), 3, ok and "success" or "error")
		if ok then refresh(result) end
	end })

	right:AddButton({ Text = "Load config", Func = function()
		local name = selected()
		if not name then return end
		local ok, result, applied, failed = self:Load(name)
		if ok then
			library:Notify("Loaded " .. result .. (failed and failed > 0 and (" (" .. failed .. " failed)") or ""), 3, failed and failed > 0 and "warning" or "success")
		else
			library:Notify(tostring(result), 3, "error")
		end
	end })
	right:AddButton({ Text = "Overwrite config", Func = function()
		local name = selected()
		if not name then return end
		library:Dialog({ Title = "Overwrite " .. name .. "?", Text = "The saved settings are replaced. A backup is kept.", Buttons = {
			{ Text = "Cancel" },
			{ Text = "Overwrite", Func = function()
				local ok, err = self:Save(name)
				library:Notify(ok and ("Saved " .. name) or ("Could not save: " .. tostring(err)), 3, ok and "success" or "error")
			end },
		} })
	end })
	right:AddButton({ Text = "Restore backup", Func = function()
		local name = selected()
		if not name then return end
		local ok, err = self:Restore(name)
		library:Notify(ok and ("Restored backup of " .. name) or tostring(err), 3, ok and "success" or "error")
	end })
	right:AddButton({ Text = "Delete config", Func = function()
		local name = selected()
		if not name then return end
		library:Dialog({ Title = "Delete " .. name .. "?", Text = "This cannot be undone.", Buttons = {
			{ Text = "Cancel" },
			{ Text = "Delete", Func = function()
				library:Notify(self:Delete(name) and ("Deleted " .. name) or "Could not delete", 3)
				refresh(nil)
			end },
		} })
	end })

	local status
	local function showAutoload()
		status:SetText("Autoload: " .. (self:GetAutoload() or "none"))
	end
	right:AddButton({ Text = "Set as autoload", Func = function()
		local name = selected()
		if name then self:SetAutoload(name) showAutoload() end
	end })
	right:AddButton({ Text = "Clear autoload", Func = function()
		self:SetAutoload(nil)
		showAutoload()
	end })
	status = right:AddLabel("")
	showAutoload()

	-------- share + autosave
	local extra = sub:AddGroupbox("Share & Autosave", { Icon = "folder", Toggle = false, Description = "Clipboard export / import, timed saving" })
	local el, er = extra.Left, extra.Right
	el:AddButton({ Text = "Copy config to clipboard", Func = function()
		local json = self:Export()
		library:Notify(json and (setclipboard and "Config copied" or "No clipboard access") or "Export failed", 2, json and "success" or "error")
	end })
	el:AddInput("SM_Import", { Text = "Paste config json", Placeholder = "{...}" })
	el:AddButton({ Text = "Import config", Func = function()
		local ok, applied, failed = self:LoadJson(options.SM_Import.Value)
		if ok then
			library:Notify("Imported " .. applied .. " settings" .. (failed > 0 and (" (" .. failed .. " failed)") or ""), 3, failed > 0 and "warning" or "success")
		else
			library:Notify(tostring(applied), 3, "error")
		end
	end })

	er:AddToggle("SM_Autosave", { Text = "Autosave selected config", Default = false, Tooltip = "Saves the selected config on a timer" }):OnChanged(function(value)
		if value then
			local name = options.SM_List.Value
			if not name then
				options.SM_Autosave:SetValue(false)
				library:Notify("Pick a config first", 2, "warning")
				return
			end
			self:StartAutosave(name, options.SM_Interval.Value)
		else
			self:StopAutosave()
		end
	end)
	er:AddSlider("SM_Interval", { Text = "Autosave every", Default = 60, Min = 10, Max = 300, Rounding = 0, Suffix = "s" }):OnChanged(function(value)
		if options.SM_Autosave and options.SM_Autosave.Value and options.SM_List.Value then
			self:StartAutosave(options.SM_List.Value, value)
		end
	end)

	library:OnUnload(function() self:StopAutosave() end)
end

return SaveManager
