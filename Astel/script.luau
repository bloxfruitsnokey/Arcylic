-- Astel window. Running this again replaces the previous window.

local UI_URL = "https://raw.githubusercontent.com/aavren/Astel/refs/heads/main/ui.luau"

local function readUi()
	if typeof(readfile) == "function" and typeof(isfile) == "function" then
		local paths = {"ui.luau", "Astel/ui.luau", "Solar/ui.luau"}
		for _, path in ipairs(paths) do
			local existsOk, exists = pcall(isfile, path)
			if existsOk and exists then
				local readOk, body = pcall(readfile, path)
				if readOk and type(body) == "string" and string.find(body, "Library.new", 1, true) then
					return body
				end
			end
		end
	end
	local ok, body = pcall(function()
		return game:HttpGet(UI_URL)
	end)
	if not ok then
		error("[Astel] Could not download the UI: " .. tostring(body))
	end
	return body
end

local chunk, loadErr = loadstring(readUi())
if not chunk then
	warn("[Astel] " .. tostring(loadErr))
	return
end

local started, Library = pcall(chunk)
if not started or type(Library) ~= "table" then
	warn("[Astel] UI failed to start: " .. tostring(Library))
	return
end

local Window = Library.new("Astel")

local main = Window:CreateSection("Main")
local home = main:CreateTab("Home", "A")

local status = home:CreateParagraph({
	Title = "Session",
	Content = "Idle. Enable the pulse and the count starts over.",
})

home:CreateToggle({
	Name = "Session pulse",
	Description = "Turn it off, then on. The count starts at 1 again.",
	Default = false,
	Keybind = Enum.KeyCode.F,
	Flag = "SessionPulse",
	Callback = Library.bind(function(api)
		local count = 0
		api.onStop(function()
			status:SetContent("Idle. Enable the pulse and the count starts over.")
		end)
		api.spawn(function()
			while api.alive() do
				count = count + 1
				status:SetContent("Pulse " .. tostring(count) .. ". Turn it off and on again. It starts at 1.")
				task.wait(0.5)
			end
		end)
	end),
})

home:CreateButton({
	Name = "Copy loader",
	Description = "Puts the loadstring on your clipboard.",
	Callback = function()
		local line = 'loadstring(game:HttpGet("https://raw.githubusercontent.com/aavren/Astel/refs/heads/main/load.luau"))()'
		if typeof(setclipboard) ~= "function" then
			Window:Notify({
				Title = "Clipboard",
				Description = "This client cannot copy text",
				Duration = 3,
			})
			return
		end
		setclipboard(line)
		Window:Notify({
			Title = "Copied",
			Description = "Loader is on your clipboard",
			Duration = 2,
		})
	end,
})

home:CreateButton({
	Name = "Unload",
	Description = "Closes Astel and stops its loops.",
	Callback = function()
		Window:Destroy()
	end,
})

local look = main:CreateTab("Interface", "I")
look:CreateSection("Window")

look:CreateSlider({
	Name = "Scale",
	Min = 80,
	Max = 120,
	Default = 100,
	Flag = "Scale",
	Callback = function(value)
		Window:SetScale(value / 100)
	end,
})

look:CreateSlider({
	Name = "Glass",
	Description = "How see-through the window is.",
	Min = 0,
	Max = 40,
	Default = 2,
	Flag = "Glass",
	Callback = function(value)
		Window:SetBackgroundTransparency(value / 100)
	end,
})

look:CreateColorPicker({
	Name = "Accent",
	Default = Color3.fromRGB(255, 170, 48),
	Flag = "Accent",
	Callback = function(color)
		Window:SetAccent(color)
	end,
})

look:CreateToggle({
	Name = "Dim the game",
	Description = "Shade behind the window. Off, then on, works again.",
	Default = false,
	Flag = "Dim",
	Callback = function(on)
		Window:SetDim(on)
	end,
})

look:CreateToggle({
	Name = "Lock position",
	Default = false,
	Flag = "Lock",
	Callback = function(on)
		Window:SetLocked(on)
	end,
})

look:CreateKeybind({
	Name = "Menu key",
	Description = "Click the key, then press a new one.",
	Default = Enum.KeyCode.RightControl,
	Flag = "MenuKey",
	Changed = function(key)
		Window:SetToggleKey(key)
	end,
})

look:CreateButton({
	Name = "Test notification",
	Callback = function()
		Window:Notify({
			Title = "Astel",
			Description = "This still shows after you hide the window and open it again.",
			Duration = 3,
		})
	end,
})

local system = Window:CreateSection("System")
local configs = system:CreateTab("Config", "C")
configs:CreateConfigSection()

Window:Notify({
	Title = "Astel",
	Description = "by avren. Right Control hides it. The A orb brings it back.",
	Duration = 4,
})

return Window
