local HttpService = game:GetService("HttpService")

local SaveManager = { Folder = "ImUI", Library = nil, Ignore = {} }

function SaveManager:SetLibrary(library)
	self.Library = library
end

function SaveManager:SetFolder(folder)
	self.Folder = folder
end

function SaveManager:SetIgnoreIndexes(list)
	for _, idx in ipairs(list) do self.Ignore[idx] = true end
end

function SaveManager:IgnoreThemeSettings()
	self.IgnoreTheme = true
end

function SaveManager:_skip(idx)
	if self.Ignore[idx] or idx:sub(1, 3) == "SM_" then return true end
	return self.IgnoreTheme and idx:sub(1, 3) == "TM_"
end

function SaveManager:_path(file)
	local path = ""
	for part in (self.Folder .. "/configs"):gmatch("[^/]+") do
		path = path == "" and part or (path .. "/" .. part)
		if makefolder and isfolder and not isfolder(path) then makefolder(path) end
	end
	return path .. "/" .. (file or "")
end

local function clean(name)
	return (tostring(name or ""):gsub("[^%w _%-]", ""):match("^%s*(.-)%s*$"))
end

function SaveManager:Save(name)
	name = clean(name)
	if name == "" then return false, "no name given" end
	local data = { Toggles = {}, Options = {} }
	for idx, toggle in pairs(self.Library.Toggles) do
		if not self:_skip(idx) then data.Toggles[idx] = toggle.Value end
	end
	for idx, o in pairs(self.Library.Options) do
		if not self:_skip(idx) then
			if o.Type == "ColorPicker" then
				data.Options[idx] = { o.Value.R, o.Value.G, o.Value.B }
			elseif o.Type == "KeyPicker" then
				data.Options[idx] = { o.Value, o.Mode }
			elseif o.Type == "Dropdown" and o.Multi then
				local list = {}
				for key in pairs(o.Value) do table.insert(list, key) end
				data.Options[idx] = list
			else
				data.Options[idx] = o.Value
			end
		end
	end
	local ok = pcall(function()
		writefile(self:_path(name .. ".json"), HttpService:JSONEncode(data))
	end)
	return ok, ok and name or "file write failed"
end

function SaveManager:Load(name)
	name = clean(name)
	local ok, data = pcall(function()
		return HttpService:JSONDecode(readfile(self:_path(name .. ".json")))
	end)
	if not ok or type(data) ~= "table" then return false, "could not read config" end
	for idx, value in pairs(data.Toggles or {}) do
		local toggle = self.Library.Toggles[idx]
		if toggle and not self:_skip(idx) then toggle:SetValue(value) end
	end
	for idx, value in pairs(data.Options or {}) do
		local o = self.Library.Options[idx]
		if o and not self:_skip(idx) then
			-- one bad entry must not stop the rest
			pcall(function()
				if o.Type == "ColorPicker" then
					o:SetValueRGB(Color3.new(value[1], value[2], value[3]))
				else
					o:SetValue(value)
				end
			end)
		end
	end
	return true, name
end

function SaveManager:Delete(name)
	if not delfile then return false end
	return (pcall(delfile, self:_path(clean(name) .. ".json")))
end

function SaveManager:List()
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

function SaveManager:SetAutoload(name)
	return (pcall(writefile, self:_path("autoload.txt"), name or ""))
end

function SaveManager:GetAutoload()
	local ok, name = pcall(function() return readfile(self:_path("autoload.txt")) end)
	if ok and name and name ~= "" then return name end
end

function SaveManager:LoadAutoloadConfig()
	local name = self:GetAutoload()
	if not name then return end
	local ok, result = self:Load(name)
	self.Library:Notify(ok and ("Auto loaded " .. result) or ("Autoload failed: " .. result))
end

function SaveManager:BuildConfigSection(tab)
	assert(self.Library, "call SaveManager:SetLibrary first")
	local library, options = self.Library, self.Library.Options
	local box = tab:AddSubTab("Configs"):AddGroupbox("Configs", { Icon = "folder", Toggle = false })
	local left, right = box.Left, box.Right

	left:AddInput("SM_Name", { Text = "Config name", Placeholder = "my config" })
	left:AddDropdown("SM_List", { Text = "Config list", Values = self:List() })

	local function refresh(select)
		options.SM_List:SetValues(self:List())
		options.SM_List:SetValue(select)
	end
	local function selected()
		local name = options.SM_List.Value
		if not name then library:Notify("Pick a config first") end
		return name
	end

	left:AddButton({ Text = "Create config", Func = function()
		local ok, result = self:Save(options.SM_Name.Value)
		library:Notify(ok and ("Created " .. result) or ("Not saved: " .. result))
		if ok then refresh(result) end
	end })
	left:AddButton({ Text = "Refresh list", Func = function() refresh(options.SM_List.Value) end })

	right:AddButton({ Text = "Load config", Func = function()
		local name = selected()
		if not name then return end
		local ok, result = self:Load(name)
		library:Notify(ok and ("Loaded " .. result) or result)
	end })
	right:AddButton({ Text = "Overwrite config", Func = function()
		local name = selected()
		if not name then return end
		library:Dialog({ Title = "Overwrite " .. name .. "?", Text = "The saved settings are replaced.", Buttons = {
			{ Text = "Cancel" },
			{ Text = "Overwrite", Func = function()
				library:Notify(self:Save(name) and ("Saved " .. name) or "Could not save")
			end },
		} })
	end })
	right:AddButton({ Text = "Delete config", Func = function()
		local name = selected()
		if not name then return end
		library:Dialog({ Title = "Delete " .. name .. "?", Text = "This cannot be undone.", Buttons = {
			{ Text = "Cancel" },
			{ Text = "Delete", Func = function()
				library:Notify(self:Delete(name) and ("Deleted " .. name) or "Could not delete")
				refresh(nil)
			end },
		} })
	end })

	local status
	local function showAutoload()
		status.Text = "Autoload: " .. (self:GetAutoload() or "none")
	end
	right:AddButton({ Text = "Set as autoload", Func = function()
		local name = selected()
		if name then self:SetAutoload(name) showAutoload() end
	end })
	right:AddButton({ Text = "Clear autoload", Func = function()
		self:SetAutoload("")
		showAutoload()
	end })
	status = right:AddLabel("")
	showAutoload()
end

return SaveManager
