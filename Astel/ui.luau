-- Astel UI
-- A second run unloads the previous window before building a new one.
-- Toggles always emit the new state, so turning something off and back on runs it again.

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local ENV = shared
pcall(function()
	if typeof(getgenv) == "function" then
		ENV = getgenv()
	end
end)

local Library = {}
Library.__index = Library
Library.version = "1.2.0"

local THEME = {
	Bg = Color3.fromRGB(14, 11, 9),
	Raised = Color3.fromRGB(36, 26, 16),
	Line = Color3.fromRGB(132, 88, 36),
	Text = Color3.fromRGB(255, 246, 230),
	Muted = Color3.fromRGB(204, 174, 132),
	Faint = Color3.fromRGB(148, 122, 90),
	Accent = Color3.fromRGB(255, 170, 48),
	Knob = Color3.fromRGB(255, 252, 246),
	SwitchOff = Color3.fromRGB(58, 44, 30),
	Danger = Color3.fromRGB(255, 98, 84),
}

local function loadFont(weight, fallback)
	local ok, font = pcall(function()
		return Font.new("rbxasset://fonts/families/GothamSSm.json", weight)
	end)
	if ok and font then
		return font
	end
	local okEnum, enumFont = pcall(function()
		return Font.fromEnum(fallback)
	end)
	if okEnum and enumFont then
		return enumFont
	end
	return Font.fromEnum(Enum.Font.Gotham)
end

local FONT_REGULAR = loadFont(Enum.FontWeight.Medium, Enum.Font.GothamMedium)
local FONT_BOLD = loadFont(Enum.FontWeight.Bold, Enum.Font.GothamBold)

local function create(className, props, parent)
	local object = Instance.new(className)
	for key, value in pairs(props) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function corner(parent, radius)
	return create("UICorner", {CornerRadius = UDim.new(0, radius)}, parent)
end

local function stroke(parent, color, transparency)
	return create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = color,
		Transparency = transparency or 0,
		Thickness = 1,
	}, parent)
end

local function padding(parent, top, bottom, left, right)
	return create("UIPadding", {
		PaddingTop = UDim.new(0, top or 0),
		PaddingBottom = UDim.new(0, bottom or 0),
		PaddingLeft = UDim.new(0, left or 0),
		PaddingRight = UDim.new(0, right or 0),
	}, parent)
end

local function list(parent, gap)
	return create("UIListLayout", {
		Padding = UDim.new(0, gap or 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
	}, parent)
end

local function safeCall(callback, ...)
	if type(callback) ~= "function" then
		return true
	end
	return pcall(callback, ...)
end

local function scrubStale()
	local parents = {}
	local player = Players.LocalPlayer
	if player then
		local playerGui = player:FindFirstChild("PlayerGui")
		if playerGui then
			table.insert(parents, playerGui)
		end
	end
	pcall(function()
		if typeof(gethui) == "function" then
			table.insert(parents, gethui())
		end
	end)
	for _, parent in ipairs(parents) do
		for _, name in ipairs({"Astel", "Solar"}) do
			local old = parent:FindFirstChild(name)
			if old then
				old:Destroy()
			end
		end
	end
end

local function guiParent()
	local hidden
	pcall(function()
		if typeof(gethui) == "function" then
			hidden = gethui()
		end
	end)
	if hidden then
		return hidden
	end
	local player = Players.LocalPlayer or Players.PlayerAdded:Wait()
	return player:WaitForChild("PlayerGui")
end

local function cleanName(name)
	name = tostring(name or "")
	name = string.gsub(name, "^%s+", "")
	name = string.gsub(name, "%s+$", "")
	if name == "" or #name > 64 then
		return nil
	end
	if string.find(name, "/") or string.find(name, "\\") or string.find(name, "%.%.") then
		return nil
	end
	return name
end

local function copyList(source)
	local out = {}
	if type(source) == "table" then
		for _, value in ipairs(source) do
			table.insert(out, value)
		end
	end
	return out
end

local function snap(value, minValue, maxValue, increment)
	if increment <= 0 then
		increment = 1
	end
	local steps = math.floor(((value - minValue) / increment) + 0.5)
	local snapped = minValue + (steps * increment)
	if snapped < minValue then
		snapped = minValue
	end
	if snapped > maxValue then
		snapped = maxValue
	end
	return snapped
end

local function formatNumber(value, increment)
	if increment >= 1 then
		return tostring(math.floor(value + 0.5))
	end
	local text = tostring(increment)
	local dot = string.find(text, ".", 1, true)
	local places = 0
	if dot then
		places = #text - dot
	end
	return string.format("%." .. tostring(places) .. "f", value)
end

local function cleanNumberText(text)
	local negative = string.sub(text, 1, 1) == "-"
	local rest = string.gsub(text, "[^%d%.]", "")
	local seenDot = false
	local out = {}
	for index = 1, #rest do
		local character = string.sub(rest, index, index)
		if character == "." then
			if not seenDot then
				seenDot = true
				table.insert(out, character)
			end
		else
			table.insert(out, character)
		end
	end
	if negative then
		return "-" .. table.concat(out)
	end
	return table.concat(out)
end

function Library.bind(callback)
	local generation = 0
	local bucket = {}
	local owners = {}

	local function cleanup()
		local items = bucket
		bucket = {}
		for _, item in ipairs(items) do
			pcall(function()
				if typeof(item) == "RBXScriptConnection" then
					item:Disconnect()
				elseif type(item) == "function" then
					item()
				elseif typeof(item) == "Instance" then
					item:Destroy()
				end
			end)
		end
	end

	return function(enabled)
		generation = generation + 1
		local gen = generation
		cleanup()
		if not enabled then
			return
		end

		local host = Library._active
		local api = {}
		function api.alive()
			if gen ~= generation then
				return false
			end
			if host and host._dead then
				return false
			end
			return true
		end
		function api.connect(signal, fn)
			if gen ~= generation then
				return nil
			end
			local connection = signal:Connect(function(...)
				if gen ~= generation then
					return
				end
				fn(...)
			end)
			table.insert(bucket, connection)
			return connection
		end
		function api.onStop(fn)
			if gen ~= generation then
				return
			end
			table.insert(bucket, fn)
		end
		function api.spawn(fn)
			task.spawn(function()
				if gen ~= generation then
					return
				end
				local ok, err = pcall(fn, api)
				if not ok and gen == generation then
					warn("[Astel] " .. tostring(err))
				end
			end)
		end

		local owner = Library._active
		if owner and owner._bindStops and not owners[owner] then
			owners[owner] = true
			table.insert(owner._bindStops, function()
				owners[owner] = nil
				generation = generation + 1
				cleanup()
			end)
		end

		callback(api)
	end
end

function Library:_connect(signal, fn)
	local connection = signal:Connect(fn)
	table.insert(self._conns, connection)
	return connection
end

function Library:_tween(key, instance, props, duration, style, direction)
	local existing = self._tweens[key]
	if existing then
		pcall(function()
			existing:Cancel()
		end)
	end
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(duration or 0.18, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out),
		props
	)
	self._tweens[key] = tween
	tween:Play()
	return tween
end

function Library:_onTheme(fn)
	table.insert(self._themeHooks, fn)
end

function Library:_nextId()
	self._id = self._id + 1
	return self._id
end

function Library:_beginDrag(onMove, onEnd)
	if self._dragEnd then
		local previous = self._dragEnd
		self._drag = nil
		self._dragEnd = nil
		pcall(previous)
	end
	self._drag = onMove
	self._dragEnd = onEnd
end

function Library:_endDrag()
	local fn = self._dragEnd
	self._drag = nil
	self._dragEnd = nil
	if fn then
		pcall(fn)
	end
end

function Library:ClosePopups()
	if self.popupSink then
		self.popupSink.Visible = false
	end
	local closeFn = self._popupClose
	self._popupClose = nil
	if closeFn then
		pcall(closeFn)
	end
end

function Library:_pushPopup(closeFn)
	if self._popupClose and self._popupClose ~= closeFn then
		local previous = self._popupClose
		self._popupClose = nil
		pcall(previous)
	end
	self._popupClose = closeFn
	self.popupSink.Visible = true
end

function Library:SetAccent(color)
	if typeof(color) ~= "Color3" then
		return
	end
	self.theme.Accent = color
	if self.halo then
		self.halo.BackgroundColor3 = color
	end
	local live = {}
	for _, fn in ipairs(self._themeHooks) do
		local ok, keep = pcall(fn)
		if ok and keep ~= false then
			table.insert(live, fn)
		end
	end
	self._themeHooks = live
end

function Library:SetScale(scale)
	scale = math.clamp(scale, 0.7, 1.35)
	local changed = math.abs(scale - (self._userScale or 1)) > 0.001
	self._userScale = scale
	if not self._scale then
		return
	end
	if not changed and os.clock() < (self._introUntil or 0) then
		return
	end
	if changed then
		local intro = self._tweens["scale"]
		if intro then
			intro:Cancel()
		end
		self._introUntil = 0
		self:ClosePopups()
	end
	self._scale.Scale = scale
	self:_syncHalo()
end

function Library:SetBackgroundTransparency(value)
	value = math.clamp(value, 0, 0.6)
	self.container.BackgroundTransparency = value
end

function Library:SetDim(enabled)
	if enabled then
		if self._dim then
			return
		end
		self._dim = create("TextButton", {
			Name = "Dim",
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.4,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 1,
			Active = true,
		}, self.gui)
		return
	end
	if self._dim then
		self._dim:Destroy()
		self._dim = nil
	end
end

function Library:SetLocked(locked)
	self._locked = locked and true or false
end

function Library:SetVisible(visible)
	if self._dead then
		return
	end
	self._visible = visible and true or false
	self.container.Visible = self._visible
	if self.halo then
		self.halo.Visible = self._visible
	end
	if self.shadow then
		self.shadow.Visible = self._visible
	end
	if self._visible then
		self:_syncHalo()
	else
		self:ClosePopups()
	end
	if self.orb then
		self.orb.Visible = not self._visible
	end
end

function Library:Toggle()
	self:SetVisible(not self._visible)
end

function Library:SetToggleKey(key)
	if typeof(key) ~= "EnumItem" then
		return
	end
	self._toggleKey = key
	if self.footerHint then
		self.footerHint.Text = "Hide    " .. key.Name
	end
end

function Library:SetMinimized(minimized)
	if self._dead or self._minimized == minimized then
		return
	end
	self._minimized = minimized and true or false
	self:ClosePopups()
	self._minToken = self._minToken + 1
	local token = self._minToken
	if self._minimized then
		self.footer.Visible = false
		self.resize.Visible = false
		self:_tween("winSize", self.container, {Size = UDim2.fromOffset(self._width, 54)}, 0.2)
		task.delay(0.2, function()
			if self._dead or token ~= self._minToken or not self._minimized then
				return
			end
			if self.body then
				self.body.Visible = false
			end
		end)
		return
	end
	if self.body then
		self.body.Visible = true
	end
	self:_tween("winSize", self.container, {Size = UDim2.fromOffset(self._width, self._height)}, 0.24, Enum.EasingStyle.Quint)
	task.delay(0.22, function()
		if self._dead or token ~= self._minToken or self._minimized then
			return
		end
		self.footer.Visible = true
		self.resize.Visible = true
	end)
end

function Library:_syncHalo()
	if self._dead or not self.container then
		return
	end
	local pos = self.container.AbsolutePosition
	local size = self.container.AbsoluteSize
	if self.halo then
		self.halo.Position = UDim2.fromOffset(pos.X - 18, pos.Y - 14)
		self.halo.Size = UDim2.fromOffset(size.X + 36, size.Y + 32)
	end
	if self.shadow then
		self.shadow.Position = UDim2.fromOffset(pos.X - 8, pos.Y + 10)
		self.shadow.Size = UDim2.fromOffset(size.X + 16, size.Y + 16)
	end
end

function Library:Notify(config)
	config = config or {}
	if self._dead or not self.notes then
		return nil
	end

	local title = config.Title or "Astel"
	local description = config.Description or ""
	local duration = config.Duration or 3
	local id = self:_nextId()

	local note = create("Frame", {
		Name = "Note",
		BackgroundColor3 = Color3.fromRGB(36, 24, 14),
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, description ~= "" and 72 or 52),
		ClipsDescendants = true,
		LayoutOrder = id,
		ZIndex = 42,
	}, self.notes)
	corner(note, 14)
	local noteStroke = stroke(note, self.theme.Accent, 0.35)
	local accentBar = create("Frame", {
		BackgroundColor3 = self.theme.Accent,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 3, 1, -18),
		Position = UDim2.fromOffset(0, 9),
		ZIndex = 43,
	}, note)
	corner(accentBar, 99)
	create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, create("Frame", {
		BackgroundColor3 = self.theme.Accent,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 28),
		Active = false,
		ZIndex = 42,
	}, note))
	local noteScale = create("UIScale", {Scale = 0.92}, note)
	self:_tween("notescale" .. tostring(id), noteScale, {Scale = 1}, 0.28, Enum.EasingStyle.Back)
	self:_onTheme(function()
		if not note.Parent then
			return false
		end
		noteStroke.Color = self.theme.Accent
		accentBar.BackgroundColor3 = self.theme.Accent
		return true
	end)

	create("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_BOLD,
		Text = title,
		TextColor3 = self.theme.Text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -28, 0, 18),
		ZIndex = 43,
	}, note)

	if description ~= "" then
		create("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT_REGULAR,
			Text = description,
			TextColor3 = self.theme.Muted,
			TextSize = 12,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(16, 30),
			Size = UDim2.new(1, -28, 0, 28),
			ZIndex = 43,
		}, note)
	end

	local bar = create("Frame", {
		BackgroundColor3 = self.theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -2),
		Size = UDim2.new(1, 0, 0, 2),
		ZIndex = 44,
	}, note)
	self:_onTheme(function()
		if not bar.Parent then
			return false
		end
		bar.BackgroundColor3 = self.theme.Accent
		return true
	end)

	table.insert(self._notes, note)
	while #self._notes > 5 do
		local oldest = table.remove(self._notes, 1)
		if oldest and oldest ~= note then
			oldest:Destroy()
		end
	end

	local closed = false
	local function dismiss()
		if closed or not note.Parent then
			return
		end
		closed = true
		for index, item in ipairs(self._notes) do
			if item == note then
				table.remove(self._notes, index)
				break
			end
		end
		self:_tween("note" .. tostring(id), note, {BackgroundTransparency = 1}, 0.16)
		self:_tween("notestroke" .. tostring(id), noteStroke, {Transparency = 1}, 0.16)
		task.delay(0.16, function()
			if note.Parent then
				note:Destroy()
			end
		end)
	end

	local hit = create("TextButton", {
		Text = "",
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 45,
	}, note)
	hit.MouseButton1Click:Connect(dismiss)

	self:_tween("notebar" .. tostring(id), bar, {Size = UDim2.new(0, 0, 0, 2)}, duration, Enum.EasingStyle.Linear)
	task.delay(duration, dismiss)
	return note
end

function Library:_applySearch()
	local query = self._query or ""
	for _, section in ipairs(self._sections) do
		if section._forceQuery then
			section._forceQuery(query ~= "")
		end
	end
	for _, tab in ipairs(self._allTabs) do
		local visibleRows = 0
		for _, entry in ipairs(tab._loose) do
			local show = query == "" or string.find(entry.name, query, 1, true) ~= nil
			entry.frame.Visible = show
			if show then
				visibleRows = visibleRows + 1
			end
		end
		for _, group in ipairs(tab._groups) do
			local any = false
			local headerMatch = query == "" or string.find(group.name, query, 1, true) ~= nil
			for _, entry in ipairs(group.rows) do
				local show = query == "" or headerMatch or string.find(entry.name, query, 1, true) ~= nil
				entry.frame.Visible = show
				if show then
					any = true
					visibleRows = visibleRows + 1
				end
			end
			group.header.Visible = query == "" or headerMatch or any
		end
		if tab.empty then
			tab.empty.Visible = query ~= "" and visibleRows == 0
		end
	end
end

function Library:_place(tab, frame, name)
	tab._order = tab._order + 1
	frame.LayoutOrder = tab._order
	local entry = {frame = frame, name = string.lower(name or "")}
	if tab._group then
		table.insert(tab._group.rows, entry)
	else
		table.insert(tab._loose, entry)
	end
	if self._query ~= "" then
		self:_applySearch()
	end
end

function Library:_header(tab, frame, name)
	tab._order = tab._order + 1
	frame.LayoutOrder = tab._order
	tab._group = {header = frame, rows = {}, name = string.lower(name or "")}
	table.insert(tab._groups, tab._group)
end

function Library:_paintTab(tab, active)
	tab.bar.BackgroundColor3 = self.theme.Accent
	tab.bar.BackgroundTransparency = active and 0 or 1
	tab.button.BackgroundColor3 = self.theme.Accent
	tab.button.BackgroundTransparency = active and 0.68 or 1
	tab.label.FontFace = active and FONT_BOLD or FONT_REGULAR
	tab.label.TextColor3 = active and self.theme.Text or self.theme.Muted
	if tab.icon:IsA("ImageLabel") then
		tab.icon.ImageColor3 = active and self.theme.Accent or self.theme.Muted
	else
		tab.icon.TextColor3 = active and self.theme.Accent or self.theme.Muted
	end
end

function Library:_selectTab(tab)
	if self._current == tab then
		return
	end
	if self._current then
		self._current.page.Visible = false
		self:_paintTab(self._current, false)
	end
	self._current = tab
	tab.page.Visible = true
	self:_paintTab(tab, true)
	self:ClosePopups()
end

function Library:_card(tab, name, description)
	local hasDescription = type(description) == "string" and description ~= ""
	local height = hasDescription and 60 or 46
	local frame = create("Frame", {
		Name = name,
		BackgroundColor3 = self.theme.Raised,
		BackgroundTransparency = 0.18,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, height),
		Active = true,
	}, tab.page)
	corner(frame, 12)
	local cardStroke = stroke(frame, self.theme.Line, 0.42)
	create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.86,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		Active = false,
		ZIndex = 2,
	}, frame)
	self:_trackHover(frame, cardStroke, 0.18, 0.02)
	self:_hoverTarget(frame, frame)
	self:_place(tab, frame, name .. " " .. (hasDescription and string.lower(description) or ""))

	local title = create("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_REGULAR,
		Text = name,
		TextColor3 = self.theme.Text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = hasDescription and Enum.TextYAlignment.Bottom or Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(12, hasDescription and 6 or 0),
		Size = UDim2.new(1, -188, 0, hasDescription and 22 or height),
	}, frame)

	if hasDescription then
		create("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT_REGULAR,
			Text = description,
			TextColor3 = self.theme.Muted,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(12, 30),
			Size = UDim2.new(1, -188, 0, 18),
		}, frame)
	end

	return frame, title
end

function Library:_trackHover(frame, cardStroke, rest, hotTransparency)
	if not self._cardChrome then
		self._cardChrome = {}
	end
	self._cardChrome[frame] = {
		stroke = cardStroke,
		rest = rest,
		hotTransparency = hotTransparency or 0.02,
		hot = false,
		token = 0,
		id = self:_nextId(),
	}
end

function Library:_hoverTarget(frame, target)
	local state = self._cardChrome[frame]
	if not state then
		return
	end
	local function paint(hot)
		if self._dead or not frame.Parent then
			return
		end
		if hot then
			self:_tween("card" .. tostring(state.id), frame, {BackgroundTransparency = state.hotTransparency}, 0.12)
			self:_tween("cardstroke" .. tostring(state.id), state.stroke, {
				Transparency = 0.12,
				Color = self.theme.Accent,
			}, 0.12)
			return
		end
		self:_tween("card" .. tostring(state.id), frame, {BackgroundTransparency = state.rest}, 0.16)
		self:_tween("cardstroke" .. tostring(state.id), state.stroke, {
			Transparency = 0.45,
			Color = self.theme.Line,
		}, 0.16)
	end
	target.MouseEnter:Connect(function()
		state.hot = true
		state.token = state.token + 1
		paint(true)
	end)
	target.MouseLeave:Connect(function()
		state.hot = false
		state.token = state.token + 1
		local token = state.token
		task.defer(function()
			if state.token ~= token or state.hot then
				return
			end
			paint(false)
		end)
	end)
end

function Library:_flag(id, getValue, setValue)
	if id == nil or id == "" then
		return
	end
	self._flags[tostring(id)] = {get = getValue, set = setValue}
end

local function makeToggle(window, tab, config)
	config = config or {}
	local name = config.Name or "Toggle"
	local enabled = config.Default == true
	local callback = config.Callback or function() end
	local id = window:_nextId()
	local hotkey = config.Keybind

	local frame = window:_card(tab, name, config.Description)
	local glow = create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(58, 34),
		BackgroundColor3 = window.theme.Accent,
		BackgroundTransparency = enabled and 0.72 or 1,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 1,
	}, frame)
	corner(glow, 99)
	local switch = create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(46, 24),
		BackgroundColor3 = enabled and window.theme.Accent or window.theme.SwitchOff,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, frame)
	corner(switch, 99)
	local switchStroke = stroke(switch, window.theme.Accent, enabled and 0.35 or 1)

	local knob = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, enabled and 25 or 3, 0.5, 0),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = window.theme.Knob,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, switch)
	corner(knob, 99)

	if typeof(hotkey) == "EnumItem" then
		local keycap = create("TextButton", {
			Text = hotkey.Name,
			AutoButtonColor = false,
			FontFace = FONT_BOLD,
			TextSize = 11,
			TextColor3 = window.theme.Text,
			BackgroundColor3 = window.theme.Bg,
			BackgroundTransparency = 0.2,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -66, 0.5, 0),
			Size = UDim2.fromOffset(math.max(28, #hotkey.Name * 7 + 12), 24),
			ZIndex = 8,
		}, frame)
		corner(keycap, 7)
		stroke(keycap, window.theme.Line, 0.4)
		window:_hoverTarget(frame, keycap)
		keycap.MouseButton1Click:Connect(function()
			keycap.Text = "..."
			window._binding = function(key)
				window._binding = nil
				if not key then
					keycap.Text = hotkey and hotkey.Name or "..."
					return
				end
				hotkey = key
				keycap.Text = key.Name
				keycap.Size = UDim2.fromOffset(math.max(28, #key.Name * 7 + 12), 24)
				if window._hotkeys[id] then
					window._hotkeys[id].key = key
				end
			end
		end)
	end

	local function paint()
		window:_tween("sw" .. tostring(id), switch, {
			BackgroundColor3 = enabled and window.theme.Accent or window.theme.SwitchOff,
		}, 0.18, Enum.EasingStyle.Quint)
		window:_tween("kn" .. tostring(id), knob, {
			Position = UDim2.new(0, enabled and 25 or 3, 0.5, 0),
		}, 0.2, Enum.EasingStyle.Back)
		window:_tween("gl" .. tostring(id), glow, {
			BackgroundTransparency = enabled and 0.68 or 1,
			BackgroundColor3 = window.theme.Accent,
		}, 0.18)
		switchStroke.Color = window.theme.Accent
		switchStroke.Transparency = enabled and 0.2 or 1
	end

	window:_onTheme(paint)

	local pending = true
	local function emit()
		pending = false
		local ok, err = safeCall(callback, enabled)
		if not ok then
			warn("[Astel] " .. tostring(err))
			window:Notify({
				Title = "Toggle failed",
				Description = tostring(err),
				Duration = 4,
			})
		end
	end

	local methods = {}
	function methods:SetValue(value, fire)
		local nextValue = value and true or false
		local changed = nextValue ~= enabled
		enabled = nextValue
		paint()
		if fire == false then
			return
		end
		if fire == true or changed then
			emit()
		end
	end
	function methods:GetValue()
		return enabled
	end

	if typeof(hotkey) == "EnumItem" then
		window._hotkeys[id] = {
			key = hotkey,
			run = function()
				methods:SetValue(not enabled)
			end,
		}
	end

	local hit = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, frame)
	window:_hoverTarget(frame, hit)
	hit.MouseButton1Click:Connect(function()
		if window._dead then
			return
		end
		methods:SetValue(not enabled)
	end)

	window:_flag(config.Flag, function()
		return enabled
	end, function(value)
		methods:SetValue(value, true)
	end)

	task.defer(function()
		if pending and not window._dead then
			emit()
		end
	end)

	return methods
end

local function makeButton(window, tab, config)
	config = config or {}
	local name = config.Name or "Button"
	local callback = config.Callback or function() end
	local frame, title = window:_card(tab, name, config.Description)
	local id = window:_nextId()

	local mark = create("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		FontFace = FONT_BOLD,
		Text = ">",
		TextSize = 14,
		TextColor3 = window.theme.Accent,
	}, frame)
	window:_onTheme(function()
		mark.TextColor3 = window.theme.Accent
	end)

	local hit = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, frame)
	window:_hoverTarget(frame, hit)
	hit.MouseButton1Click:Connect(function()
		window:_tween("btn" .. tostring(id), mark, {TextTransparency = 0.45}, 0.08)
		task.delay(0.08, function()
			if mark.Parent then
				window:_tween("btn" .. tostring(id), mark, {TextTransparency = 0}, 0.16)
			end
		end)
		task.spawn(function()
			local ok, err = safeCall(callback)
			if not ok then
				warn("[Astel] " .. tostring(err))
				window:Notify({Title = "Button failed", Description = tostring(err), Duration = 4})
			end
		end)
	end)

	return {
		SetText = function(_, text)
			title.Text = tostring(text)
		end,
	}
end

local function makeSlider(window, tab, config)
	config = config or {}
	local name = config.Name or "Slider"
	local minValue = config.Min
	if minValue == nil then
		minValue = 0
	end
	local maxValue = config.Max
	if maxValue == nil then
		maxValue = 100
	end
	if maxValue < minValue then
		minValue, maxValue = maxValue, minValue
	end
	local increment = config.Increment
	if increment == nil or increment == 0 then
		increment = 1
	end
	local callback = config.Callback or function() end
	local current = config.Default
	if current == nil then
		current = minValue
	end
	current = snap(current, minValue, maxValue, increment)
	local id = window:_nextId()

	local frame = create("Frame", {
		Name = name,
		BackgroundColor3 = window.theme.Raised,
		BackgroundTransparency = 0.18,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 62),
		Active = true,
	}, tab.page)
	corner(frame, 12)
	local sliderStroke = stroke(frame, window.theme.Line, 0.42)
	create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.86,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		Active = false,
		ZIndex = 2,
	}, frame)
	window:_trackHover(frame, sliderStroke, 0.18, 0.02)
	window:_hoverTarget(frame, frame)
	window:_place(tab, frame, name)

	create("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_REGULAR,
		Text = name,
		TextColor3 = window.theme.Text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -80, 0, 18),
	}, frame)

	local valueLabel = create("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_BOLD,
		Text = formatNumber(current, increment),
		TextColor3 = window.theme.Accent,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 8),
		Size = UDim2.fromOffset(64, 18),
	}, frame)

	local hit = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 30),
		Size = UDim2.new(1, -24, 0, 22),
		ZIndex = 3,
	}, frame)
	local track = create("Frame", {
		BackgroundColor3 = window.theme.Bg,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 6),
		Active = false,
	}, hit)
	corner(track, 99)

	local alpha = 0
	if maxValue > minValue then
		alpha = (current - minValue) / (maxValue - minValue)
	end
	local fill = create("Frame", {
		BackgroundColor3 = window.theme.Accent,
		BorderSizePixel = 0,
		Active = false,
		Size = UDim2.new(alpha, 0, 1, 0),
	}, track)
	corner(fill, 99)
	local knob = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(alpha, 0, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = window.theme.Knob,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 4,
	}, hit)
	corner(knob, 99)
	local knobStroke = stroke(knob, window.theme.Accent, 0.05)
	window:_onTheme(function()
		fill.BackgroundColor3 = window.theme.Accent
		valueLabel.TextColor3 = window.theme.Accent
		knobStroke.Color = window.theme.Accent
	end)

	local pending = true
	local function emit()
		pending = false
		local ok, err = safeCall(callback, current)
		if not ok then
			warn("[Astel] " .. tostring(err))
		end
	end

	local function render(fire)
		local nextAlpha = 0
		if maxValue > minValue then
			nextAlpha = (current - minValue) / (maxValue - minValue)
		end
		local clamped = math.clamp(nextAlpha, 0, 1)
		fill.Size = UDim2.new(clamped, 0, 1, 0)
		knob.Position = UDim2.new(clamped, 0, 0.5, 0)
		valueLabel.Text = formatNumber(current, increment)
		if fire ~= false then
			emit()
		end
	end

	local function fromInput(input)
		local size = hit.AbsoluteSize.X
		local origin = hit.AbsolutePosition.X
		local ratio = 0
		if size > 0 then
			ratio = math.clamp((input.Position.X - origin) / size, 0, 1)
		end
		current = snap(minValue + ((maxValue - minValue) * ratio), minValue, maxValue, increment)
		render(true)
	end

	window:_hoverTarget(frame, hit)
	hit.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		fromInput(input)
		window:_beginDrag(function(move)
			if window._dead then
				return
			end
			fromInput(move)
		end)
	end)

	local methods = {}
	function methods:SetValue(value, fire)
		current = snap(tonumber(value) or minValue, minValue, maxValue, increment)
		render(fire ~= false)
	end
	function methods:GetValue()
		return current
	end

	window:_flag(config.Flag, function()
		return current
	end, function(value)
		methods:SetValue(value, true)
	end)

	task.defer(function()
		if pending and not window._dead then
			emit()
		end
	end)
	return methods
end

local function makeDropdown(window, tab, config)
	config = config or {}
	local name = config.Name or "Dropdown"
	local multi = config.MultiSelect == true
	local callback = config.Callback or function() end
	local options = copyList(config.Options or {})
	local selected
	if multi then
		selected = copyList(config.Default)
	else
		if config.Default == nil then
			selected = options[1]
		else
			selected = config.Default
		end
	end

	local frame = window:_card(tab, name, config.Description)
	local anchor = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = window.theme.Bg,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(148, 28),
		ZIndex = 4,
	}, frame)
	corner(anchor, 8)
	stroke(anchor, window.theme.Line, 0.35)

	local function selectedText()
		if multi then
			if #selected == 0 then
				return "None"
			end
			return table.concat(selected, ", ")
		end
		if selected == nil then
			return "None"
		end
		return tostring(selected)
	end

	local valueLabel = create("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_REGULAR,
		Text = selectedText(),
		TextColor3 = window.theme.Text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -24, 1, 0),
		ZIndex = 5,
	}, anchor)

	local chevron = create("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(12, 12),
		FontFace = FONT_BOLD,
		Text = ">",
		TextSize = 11,
		Rotation = 90,
		TextColor3 = window.theme.Muted,
		ZIndex = 5,
	}, anchor)

	local popupShadow = create("Frame", {
		Visible = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(148, 30),
		ZIndex = 29,
	}, window.popupLayer)
	corner(popupShadow, 12)

	local popup = create("Frame", {
		Visible = false,
		BackgroundColor3 = window.theme.Bg,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(148, 30),
		ZIndex = 30,
	}, window.popupLayer)
	corner(popup, 10)
	popup.Active = true
	local popupStroke = stroke(popup, window.theme.Accent, 0.45)
	window:_onTheme(function()
		popupStroke.Color = window.theme.Accent
	end)

	local scroll = create("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = window.theme.Accent,
		ZIndex = 31,
	}, popup)
	list(scroll, 0)
	padding(scroll, 4, 4, 4, 4)

	local buttons = {}
	local expanded = false
	local pending = true

	local function emit()
		pending = false
		local payload = selected
		if multi then
			payload = copyList(selected)
		end
		local ok, err = safeCall(callback, payload)
		if not ok then
			warn("[Astel] " .. tostring(err))
		end
	end

	local function paint()
		valueLabel.Text = selectedText()
		for _, item in ipairs(buttons) do
			local option = item.option
			local button = item.button
			local on = false
			if multi then
				on = table.find(selected, option) ~= nil
			else
				on = selected == option
			end
			button.BackgroundTransparency = on and 0.62 or 1
			button.TextColor3 = on and window.theme.Accent or window.theme.Text
		end
	end
	window:_onTheme(paint)

	local function hide()
		expanded = false
		popup.Visible = false
		popupShadow.Visible = false
		chevron.Rotation = 90
	end

	local function position()
		local abs = anchor.AbsolutePosition
		local size = anchor.AbsoluteSize
		local count = #options
		if count == 0 then
			count = 1
		end
		local height = math.min(count * 30 + 8, 188)
		local width = math.max(size.X, 168)
		local viewport = Vector2.new(1280, 720)
		if workspace.CurrentCamera then
			viewport = workspace.CurrentCamera.ViewportSize
		end
		local x = abs.X + size.X - width
		local y = abs.Y + size.Y + 6
		if y + height > viewport.Y - 8 then
			y = math.max(8, abs.Y - height - 6)
		end
		if x < 8 then
			x = 8
		end
		popup.Position = UDim2.fromOffset(x, y)
		popup.Size = UDim2.fromOffset(width, height)
		popupShadow.Position = UDim2.fromOffset(x + 4, y + 6)
		popupShadow.Size = UDim2.fromOffset(width, height)
	end

	local function rebuild()
		for _, child in ipairs(scroll:GetChildren()) do
			if child:IsA("TextButton") or child:IsA("TextLabel") then
				child:Destroy()
			end
		end
		buttons = {}
		if #options == 0 then
			create("TextLabel", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 28),
				FontFace = FONT_REGULAR,
				Text = "Nothing here",
				TextColor3 = window.theme.Faint,
				TextSize = 12,
				ZIndex = 32,
			}, scroll)
			paint()
			return
		end
		for index, option in ipairs(options) do
			local button = create("TextButton", {
				Text = tostring(option),
				AutoButtonColor = false,
				FontFace = FONT_REGULAR,
				TextSize = 13,
				TextColor3 = window.theme.Text,
				TextXAlignment = Enum.TextXAlignment.Left,
				BackgroundColor3 = window.theme.Accent,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 30),
				ZIndex = 32,
			}, scroll)
			padding(button, 0, 0, 8, 8)
			corner(button, 7)
			button.LayoutOrder = index
			buttons[index] = {button = button, option = option}
			button.MouseButton1Click:Connect(function()
				if multi then
					local index = table.find(selected, option)
					if index then
						table.remove(selected, index)
					else
						table.insert(selected, option)
					end
					paint()
					emit()
				else
					selected = option
					paint()
					emit()
					window:ClosePopups()
				end
			end)
		end
		paint()
	end

	rebuild()

	local function openMenu()
		if expanded then
			window:ClosePopups()
			return
		end
		position()
		expanded = true
		popup.Visible = true
		popupShadow.Visible = true
		chevron.Rotation = 270
		window:_pushPopup(hide)
	end

	local row = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, frame)
	window:_hoverTarget(frame, row)
	window:_hoverTarget(frame, anchor)
	row.MouseButton1Click:Connect(openMenu)
	anchor.MouseButton1Click:Connect(openMenu)

	local methods = {}
	function methods:SetValue(value, fire)
		if multi then
			selected = copyList(value)
		else
			selected = value
		end
		paint()
		if fire ~= false then
			emit()
		end
	end
	function methods:GetValue()
		if multi then
			return copyList(selected)
		end
		return selected
	end
	function methods:Refresh(newOptions, fire)
		options = copyList(newOptions)
		if multi then
			local kept = {}
			for _, option in ipairs(selected) do
				if table.find(options, option) then
					table.insert(kept, option)
				end
			end
			selected = kept
		elseif selected ~= nil and table.find(options, selected) == nil then
			selected = options[1]
		end
		rebuild()
		if expanded then
			position()
		end
		if fire == true then
			emit()
		end
	end

	window:_flag(config.Flag, function()
		return methods:GetValue()
	end, function(value)
		methods:SetValue(value, true)
	end)

	task.defer(function()
		if pending and not window._dead then
			emit()
		end
	end)
	return methods
end

local function makeKeybind(window, tab, config)
	config = config or {}
	local name = config.Name or "Keybind"
	local callback = config.Callback or function() end
	local changed = config.Changed
	local current = config.Default or Enum.KeyCode.F
	local mode = config.Mode or "Press"
	local toggled = false
	local id = window:_nextId()

	local frame = window:_card(tab, name, config.Description)
	local pill = create("TextButton", {
		Text = current.Name,
		AutoButtonColor = false,
		FontFace = FONT_BOLD,
		TextSize = 12,
		TextColor3 = window.theme.Text,
		BackgroundColor3 = window.theme.Bg,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(math.max(36, #current.Name * 8 + 16), 26),
		ZIndex = 4,
	}, frame)
	corner(pill, 8)
	stroke(pill, window.theme.Line, 0.35)

	local function paint()
		pill.Text = current.Name
		pill.Size = UDim2.fromOffset(math.max(36, #current.Name * 8 + 16), 26)
	end

	local entry = {key = current, run = nil}
	window._hotkeys[id] = entry
	entry.run = function()
		if mode == "Toggle" then
			toggled = not toggled
			local ok, err = safeCall(callback, toggled)
			if not ok then
				warn("[Astel] " .. tostring(err))
			end
			return
		end
		local ok, err = safeCall(callback, current)
		if not ok then
			warn("[Astel] " .. tostring(err))
		end
	end

	local pendingChanged = type(changed) == "function"
	local methods = {}
	function methods:SetKey(key, fire)
		if typeof(key) ~= "EnumItem" then
			return
		end
		current = key
		entry.key = key
		paint()
		pendingChanged = false
		if fire ~= false and type(changed) == "function" then
			safeCall(changed, key)
		end
	end
	function methods:GetKey()
		return current
	end
	function methods:GetValue()
		if mode == "Toggle" then
			return toggled
		end
		return current
	end

	local function beginBind()
		pill.Text = "..."
		window._binding = function(key)
			window._binding = nil
			if not key then
				paint()
				return
			end
			methods:SetKey(key, true)
		end
	end
	local row = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, frame)
	window:_hoverTarget(frame, row)
	window:_hoverTarget(frame, pill)
	row.MouseButton1Click:Connect(beginBind)
	pill.MouseButton1Click:Connect(beginBind)

	window:_flag(config.Flag, function()
		return current
	end, function(value)
		methods:SetKey(value, true)
	end)

	if type(changed) == "function" then
		task.defer(function()
			if pendingChanged and not window._dead then
				pendingChanged = false
				safeCall(changed, current)
			end
		end)
	end
	return methods
end

local function makeColorPicker(window, tab, config)
	config = config or {}
	local name = config.Name or "Color"
	local callback = config.Callback or function() end
	local current = config.Default or Color3.fromRGB(255, 170, 48)
	local hue, sat, val = current:ToHSV()

	local frame = window:_card(tab, name, config.Description)
	local swatch = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = current,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(42, 22),
		ZIndex = 4,
	}, frame)
	corner(swatch, 7)
	stroke(swatch, window.theme.Line, 0.3)

	local popupShadow = create("Frame", {
		Visible = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(196, 168),
		ZIndex = 29,
	}, window.popupLayer)
	corner(popupShadow, 14)

	local popup = create("Frame", {
		Visible = false,
		BackgroundColor3 = window.theme.Bg,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(196, 168),
		ZIndex = 30,
	}, window.popupLayer)
	corner(popup, 12)
	local pickerStroke = stroke(popup, window.theme.Accent, 0.45)
	popup.Active = true
	window:_onTheme(function()
		if not popup.Parent then
			return false
		end
		pickerStroke.Color = window.theme.Accent
		return true
	end)

	local sv = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromHSV(hue, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 0, 112),
		ZIndex = 31,
	}, popup)
	corner(sv, 8)

	local whiteLayer = create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		Active = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 32,
	}, sv)
	corner(whiteLayer, 8)
	create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, whiteLayer)

	local blackLayer = create("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		Active = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 33,
	}, sv)
	corner(blackLayer, 8)
	create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
	}, blackLayer)

	local svCursor = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(sat, 0, 1 - val, 0),
		Size = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 1,
		Active = false,
		ZIndex = 35,
	}, sv)
	corner(svCursor, 99)
	stroke(svCursor, Color3.new(1, 1, 1), 0)
	pcall(function()
		whiteLayer.Interactable = false
		blackLayer.Interactable = false
		svCursor.Interactable = false
	end)

	local hueRow = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.new(0, 10, 1, -22),
		Size = UDim2.new(1, -20, 0, 10),
		ZIndex = 31,
	}, popup)
	corner(hueRow, 99)
	create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)),
			ColorSequenceKeypoint.new(0.17, Color3.fromHSV(0.17, 1, 1)),
			ColorSequenceKeypoint.new(0.33, Color3.fromHSV(0.33, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.fromHSV(0.5, 1, 1)),
			ColorSequenceKeypoint.new(0.67, Color3.fromHSV(0.67, 1, 1)),
			ColorSequenceKeypoint.new(0.83, Color3.fromHSV(0.83, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.fromHSV(1, 1, 1)),
		}),
	}, hueRow)

	local hueCursor = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(hue, 0, 0.5, 0),
		Size = UDim2.fromOffset(8, 14),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 35,
	}, hueRow)
	corner(hueCursor, 99)

	local open = false
	local pending = true

	local function emit()
		pending = false
		local ok, err = safeCall(callback, current)
		if not ok then
			warn("[Astel] " .. tostring(err))
		end
	end

	local function render(fire)
		current = Color3.fromHSV(hue, sat, val)
		swatch.BackgroundColor3 = current
		sv.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		svCursor.Position = UDim2.new(sat, 0, 1 - val, 0)
		hueCursor.Position = UDim2.new(hue, 0, 0.5, 0)
		if fire ~= false then
			emit()
		end
	end

	local function hide()
		open = false
		popup.Visible = false
		popupShadow.Visible = false
	end

	local function show()
		local abs = swatch.AbsolutePosition
		local viewport = Vector2.new(1280, 720)
		if workspace.CurrentCamera then
			viewport = workspace.CurrentCamera.ViewportSize
		end
		local x = abs.X - 160
		local y = abs.Y + 28
		if x < 8 then
			x = 8
		end
		if y + 168 > viewport.Y - 8 then
			y = math.max(8, abs.Y - 176)
		end
		popup.Position = UDim2.fromOffset(x, y)
		popupShadow.Position = UDim2.fromOffset(x + 4, y + 6)
		open = true
		popup.Visible = true
		popupShadow.Visible = true
		window:_pushPopup(hide)
	end

	local function togglePicker()
		if open then
			window:ClosePopups()
		else
			show()
		end
	end

	local row = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, frame)
	window:_hoverTarget(frame, row)
	window:_hoverTarget(frame, swatch)
	row.MouseButton1Click:Connect(togglePicker)
	swatch.MouseButton1Click:Connect(togglePicker)

	sv.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local function apply(move)
			local size = sv.AbsoluteSize
			local origin = sv.AbsolutePosition
			if size.X > 0 then
				sat = math.clamp((move.Position.X - origin.X) / size.X, 0, 1)
			end
			if size.Y > 0 then
				val = 1 - math.clamp((move.Position.Y - origin.Y) / size.Y, 0, 1)
			end
			render(true)
		end
		apply(input)
		window:_beginDrag(apply)
	end)

	hueRow.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local function apply(move)
			local size = hueRow.AbsoluteSize.X
			local origin = hueRow.AbsolutePosition.X
			if size > 0 then
				hue = math.clamp((move.Position.X - origin) / size, 0, 1)
			end
			render(true)
		end
		apply(input)
		window:_beginDrag(apply)
	end)

	local methods = {}
	function methods:SetColor(color, fire)
		if typeof(color) ~= "Color3" then
			return
		end
		hue, sat, val = color:ToHSV()
		render(fire ~= false)
	end
	function methods:GetColor()
		return current
	end

	window:_flag(config.Flag, function()
		return current
	end, function(value)
		methods:SetColor(value, true)
	end)

	task.defer(function()
		if pending and not window._dead then
			emit()
		end
	end)
	return methods
end

local function makeTextBox(window, tab, config)
	config = config or {}
	local name = config.Name or "Text"
	local callback = config.Callback or function() end
	local current = config.Default
	if current == nil then
		current = ""
	end
	current = tostring(current)
	local numbersOnly = config.NumbersOnly == true

	local frame = window:_card(tab, name, config.Description)
	local box = create("TextBox", {
		FontFace = FONT_REGULAR,
		Text = tostring(current),
		PlaceholderText = config.Placeholder or "Type here",
		PlaceholderColor3 = window.theme.Faint,
		TextColor3 = window.theme.Text,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = config.ClearOnFocus == true,
		BackgroundColor3 = window.theme.Bg,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(156, 28),
		ZIndex = 4,
	}, frame)
	corner(box, 8)
	local boxStroke = stroke(box, window.theme.Line, 0.35)
	padding(box, 0, 0, 8, 8)

	box.Focused:Connect(function()
		boxStroke.Color = window.theme.Accent
	end)
	box.FocusLost:Connect(function(enterPressed)
		boxStroke.Color = window.theme.Line
	end)

	local committed = current
	local pending = true
	local function emit(enterPressed)
		pending = false
		local ok, err = safeCall(callback, current, enterPressed)
		if not ok then
			warn("[Astel] " .. tostring(err))
		end
	end

	box:GetPropertyChangedSignal("Text"):Connect(function()
		if numbersOnly then
			local filtered = cleanNumberText(box.Text)
			if filtered ~= box.Text then
				box.Text = filtered
				return
			end
		end
		current = box.Text
	end)

	local row = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, frame)
	window:_hoverTarget(frame, row)
	window:_hoverTarget(frame, box)
	row.MouseButton1Click:Connect(function()
		box:CaptureFocus()
	end)

	box.FocusLost:Connect(function(enterPressed)
		if numbersOnly then
			local number = tonumber(box.Text)
			if number then
				committed = tostring(number)
			end
			current = committed
			if box.Text ~= committed then
				box.Text = committed
			end
		else
			committed = box.Text
			current = committed
		end
		emit(enterPressed)
	end)

	local methods = {}
	function methods:SetText(text, fire)
		committed = tostring(text)
		current = committed
		box.Text = current
		if fire == true then
			emit(false)
		end
	end
	function methods:GetText()
		return current
	end
	function methods:SetPlaceholder(text)
		box.PlaceholderText = tostring(text)
	end
	function methods:Focus()
		box:CaptureFocus()
	end

	window:_flag(config.Flag, function()
		return current
	end, function(value)
		methods:SetText(value, true)
	end)

	task.defer(function()
		if pending and not window._dead then
			emit(false)
		end
	end)
	return methods
end

local function makeParagraph(window, tab, config)
	config = config or {}
	local frame = create("Frame", {
		Name = "Paragraph",
		BackgroundColor3 = window.theme.Raised,
		BackgroundTransparency = 0.22,
		BorderSizePixel = 0,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		Active = true,
	}, tab.page)
	corner(frame, 12)
	local noteStroke = stroke(frame, window.theme.Line, 0.45)
	list(frame, 4)
	padding(frame, 12, 12, 12, 12)
	window:_trackHover(frame, noteStroke, 0.22, 0.08)
	window:_hoverTarget(frame, frame)
	window:_place(tab, frame, (config.Title or "Note") .. " " .. (config.Content or ""))

	local title = create("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_BOLD,
		Text = config.Title or "Note",
		TextColor3 = window.theme.Text,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = 1,
	}, frame)

	local body = create("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_REGULAR,
		Text = config.Content or "",
		TextColor3 = window.theme.Muted,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = 2,
	}, frame)

	local function remember()
		local hay = string.lower((title.Text or "") .. " " .. (body.Text or ""))
		local function write(entries)
			for _, entry in ipairs(entries) do
				if entry.frame == frame then
					entry.name = hay
					return true
				end
			end
			return false
		end
		if not write(tab._loose) then
			for _, group in ipairs(tab._groups) do
				if write(group.rows) then
					break
				end
			end
		end
		if window._query ~= "" then
			window:_applySearch()
		end
	end

	return {
		SetTitle = function(_, text)
			title.Text = tostring(text)
			remember()
		end,
		SetContent = function(_, text)
			body.Text = tostring(text)
			remember()
		end,
	}
end

local function makeSectionLabel(window, tab, name)
	local label = create("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_BOLD,
		Text = string.upper(name),
		TextColor3 = window.theme.Faint,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 18),
	}, tab.page)
	window:_header(tab, label, name)
	return label
end

function Library:_bindInput()
	self:_connect(UserInputService.InputBegan, function(input, _gameProcessed)
		if self._dead then
			return
		end
		if self._binding and input.UserInputType == Enum.UserInputType.Keyboard then
			local captured = self._binding
			self._binding = nil
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Unknown then
				captured(nil)
			else
				captured(input.KeyCode)
			end
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			self:ClosePopups()
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == self._toggleKey then
			self:Toggle()
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			for _, hotkey in pairs(self._hotkeys) do
				if hotkey.key == input.KeyCode and hotkey.key ~= self._toggleKey then
					hotkey.run()
				end
			end
		end
	end)

	self:_connect(UserInputService.InputChanged, function(input)
		if self._dead or not self._drag then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		self._drag(input)
	end)

	self:_connect(UserInputService.InputEnded, function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		self:_endDrag()
	end)
end

function Library:_build(title)
	local width = 700
	local height = 452
	self._width = width
	self._height = height
	self._userScale = 1

	local parent = guiParent()
	self.gui = create("ScreenGui", {
		Name = "Astel",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
		DisplayOrder = 500,
	})
	pcall(function()
		if syn and typeof(syn.protect_gui) == "function" then
			syn.protect_gui(self.gui)
		end
	end)
	self.gui.Parent = parent

	self.popupSink = create("TextButton", {
		Name = "PopupSink",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 19,
	}, self.gui)
	self.popupSink.MouseButton1Click:Connect(function()
		self:ClosePopups()
	end)

	self.popupLayer = create("Frame", {
		Name = "Popups",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Active = false,
	}, self.gui)

	self.notes = create("Frame", {
		Name = "Notes",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 18),
		Size = UDim2.fromOffset(292, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 40,
	}, self.gui)
	list(self.notes, 8)

	local viewport = Vector2.new(1280, 720)
	if workspace.CurrentCamera then
		viewport = workspace.CurrentCamera.ViewportSize
	end
	local originX = math.floor((viewport.X - width) / 2)
	local originY = math.floor((viewport.Y - height) / 2)

	self.shadow = create("Frame", {
		Name = "Shadow",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.42,
		BorderSizePixel = 0,
		ZIndex = 2,
		Active = false,
	}, self.gui)
	corner(self.shadow, 24)

	self.halo = create("Frame", {
		Name = "Halo",
		BackgroundColor3 = self.theme.Accent,
		BackgroundTransparency = 0.84,
		BorderSizePixel = 0,
		ZIndex = 3,
		Active = false,
	}, self.gui)
	corner(self.halo, 30)
	create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.5, 0.45),
			NumberSequenceKeypoint.new(1, 0.85),
		}),
	}, self.halo)

	self.container = create("Frame", {
		Name = "Window",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(originX, originY + 16),
		Size = UDim2.fromOffset(width, height),
		ClipsDescendants = true,
		ZIndex = 4,
		Active = true,
	}, self.gui)
	corner(self.container, 18)
	create("UIGradient", {
		Rotation = 118,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(68, 40, 16)),
			ColorSequenceKeypoint.new(0.16, Color3.fromRGB(24, 16, 11)),
			ColorSequenceKeypoint.new(0.52, Color3.fromRGB(12, 9, 7)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(5, 4, 3)),
		}),
	}, self.container)
	local sheen = create("Frame", {
		BackgroundColor3 = self.theme.Accent,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 96),
		Active = false,
		ZIndex = 1,
	}, self.container)
	create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, sheen)
	local border = stroke(self.container, self.theme.Accent, 0.28)
	local borderGradient = create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, self.theme.Accent),
			ColorSequenceKeypoint.new(0.4, self.theme.Accent),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(42, 30, 16)),
		}),
	}, border)
	self:_onTheme(function()
		border.Color = self.theme.Accent
		borderGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, self.theme.Accent),
			ColorSequenceKeypoint.new(0.4, self.theme.Accent),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(42, 30, 16)),
		})
	end)

	self._scale = create("UIScale", {Scale = 0.96}, self.container)

	local top = create("Frame", {
		Name = "Top",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 54),
		Active = false,
		ZIndex = 4,
	}, self.container)

	local sunHolder = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(26, 26),
		ZIndex = 5,
		Active = false,
	}, top)
	local rays = {}
	for index = 0, 7 do
		local ray = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(2, 12),
			BackgroundColor3 = self.theme.Accent,
			BorderSizePixel = 0,
			Rotation = index * 45,
			ZIndex = 5,
			Active = false,
		}, sunHolder)
		corner(ray, 99)
		table.insert(rays, ray)
	end
	local sun = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = self.theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 6,
		Active = false,
	}, sunHolder)
	corner(sun, 99)
	local core = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Color3.fromRGB(48, 26, 8),
		BorderSizePixel = 0,
		ZIndex = 7,
		Active = false,
	}, sun)
	corner(core, 99)
	local spin = TweenService:Create(
		sunHolder,
		TweenInfo.new(18, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1),
		{Rotation = 360}
	)
	self._tweens["sunspin"] = spin
	spin:Play()

	create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(48, 8),
		Size = UDim2.fromOffset(160, 22),
		FontFace = FONT_BOLD,
		Text = title or "Astel",
		TextColor3 = self.theme.Text,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
		Active = false,
	}, top)

	local versionLabel = create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(48, 30),
		Size = UDim2.fromOffset(140, 14),
		FontFace = FONT_BOLD,
		Text = "by avren",
		TextColor3 = self.theme.Accent,
		TextTransparency = 0.15,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
		Active = false,
	}, top)

	local search = create("TextBox", {
		FontFace = FONT_REGULAR,
		Text = "",
		PlaceholderText = "Search",
		PlaceholderColor3 = self.theme.Faint,
		TextColor3 = self.theme.Text,
		TextSize = 13,
		BackgroundColor3 = Color3.fromRGB(8, 6, 4),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -86, 0.5, 0),
		Size = UDim2.fromOffset(156, 30),
		ClearTextOnFocus = false,
		ZIndex = 6,
	}, top)
	corner(search, 10)
	local searchStroke = stroke(search, self.theme.Line, 0.25)
	padding(search, 0, 0, 12, 12)
	self.search = search
	self.searchStroke = searchStroke
	search.Focused:Connect(function()
		searchStroke.Color = self.theme.Accent
	end)
	search.FocusLost:Connect(function()
		searchStroke.Color = self.theme.Line
	end)
	search:GetPropertyChangedSignal("Text"):Connect(function()
		self._query = string.lower(search.Text)
		self:_applySearch()
	end)

	local function headerIcon(offset)
		local button = create("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = self.theme.Raised,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, offset, 0.5, 0),
			Size = UDim2.fromOffset(28, 28),
			ZIndex = 7,
		}, top)
		corner(button, 9)
		return button
	end

	local function iconBar(parent, rotation)
		local bar = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(12, 2),
			BackgroundColor3 = self.theme.Muted,
			BorderSizePixel = 0,
			Rotation = rotation,
			ZIndex = 8,
			Active = false,
		}, parent)
		corner(bar, 99)
		return bar
	end

	local minimize = headerIcon(-48)
	local minBar = iconBar(minimize, 0)
	local closeButton = headerIcon(-12)
	local closeA = iconBar(closeButton, 45)
	local closeB = iconBar(closeButton, -45)
	minimize.MouseEnter:Connect(function()
		minimize.BackgroundTransparency = 0.45
		minBar.BackgroundColor3 = self.theme.Text
	end)
	minimize.MouseLeave:Connect(function()
		minimize.BackgroundTransparency = 1
		minBar.BackgroundColor3 = self.theme.Muted
	end)
	closeButton.MouseEnter:Connect(function()
		closeButton.BackgroundColor3 = self.theme.Danger
		closeButton.BackgroundTransparency = 0.08
		closeA.BackgroundColor3 = Color3.new(1, 1, 1)
		closeB.BackgroundColor3 = Color3.new(1, 1, 1)
	end)
	closeButton.MouseLeave:Connect(function()
		closeButton.BackgroundTransparency = 1
		closeA.BackgroundColor3 = self.theme.Muted
		closeB.BackgroundColor3 = self.theme.Muted
	end)
	minimize.MouseButton1Click:Connect(function()
		self:SetMinimized(not self._minimized)
	end)
	closeButton.MouseButton1Click:Connect(function()
		self:Destroy()
	end)

	local drag = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -250, 1, 0),
		ZIndex = 3,
	}, top)
	drag.InputBegan:Connect(function(input)
		if self._locked then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local opening = self._tweens["open"]
		if opening then
			opening:Cancel()
		end
		local start = input.Position
		local origin = self.container.Position
		local ox = origin.X.Offset
		local oy = origin.Y.Offset
		self:ClosePopups()
		self:_beginDrag(function(move)
			local scale = 1
			if self._scale and self._scale.Scale > 0 then
				scale = self._scale.Scale
			end
			local delta = move.Position - start
			local camera = workspace.CurrentCamera
			local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
			local visual = self.container.AbsoluteSize
			local visualW = visual.X
			local visualH = visual.Y
			if visualW < 40 then
				visualW = self._width * scale
			end
			if visualH < 40 then
				visualH = (self._minimized and 54 or self._height) * scale
			end
			local x = math.clamp(ox + delta.X, 8, math.max(8, view.X - visualW - 8))
			local y = math.clamp(oy + delta.Y, 8, math.max(8, view.Y - visualH - 8))
			self.container.Position = UDim2.fromOffset(x, y)
			self:_syncHalo()
		end)
	end)

	local rule = create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(16, 53),
		Size = UDim2.new(1, -32, 0, 1),
		ZIndex = 5,
		Active = false,
	}, self.container)
	local ruleFade = create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.72, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(self.theme.Accent),
	}, rule)

	self.body = create("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 1, -82),
		ZIndex = 2,
	}, self.container)
	local body = self.body

	create("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 176, 1, 0),
		ZIndex = 1,
		Active = false,
	}, body)

	local sidebar = create("ScrollingFrame", {
		Name = "Sidebar",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 176, 1, 0),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 2,
	}, body)
	list(sidebar, 4)
	padding(sidebar, 8, 12, 10, 8)

	local divider = create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(176, 12),
		Size = UDim2.new(0, 1, 1, -24),
		ZIndex = 3,
		Active = false,
	}, body)
	create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(self.theme.Line),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.18, 0.2),
			NumberSequenceKeypoint.new(0.82, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, divider)

	self.pages = create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(186, 0),
		Size = UDim2.new(1, -186, 1, 0),
	}, body)

	self.footer = create("Frame", {
		Name = "Footer",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 1, -28),
		Size = UDim2.new(1, 0, 0, 28),
		ZIndex = 5,
	}, self.container)
	local hair = create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -32, 0, 1),
		ZIndex = 5,
		Active = false,
	}, self.footer)
	local hairFade = create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.7, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(self.theme.Accent),
	}, hair)
	local brand = create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(0.5, -16, 1, 0),
		FontFace = FONT_BOLD,
		Text = "ASTEL",
		TextColor3 = self.theme.Accent,
		TextTransparency = 0.2,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 6,
	}, self.footer)
	self.footerHint = create("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -28, 0, 0),
		ZIndex = 6,
		Size = UDim2.new(0.6, 0, 1, 0),
		FontFace = FONT_REGULAR,
		Text = "Hide    " .. self._toggleKey.Name,
		TextColor3 = self.theme.Faint,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, self.footer)

	self.resize = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -2, 1, -2),
		Size = UDim2.fromOffset(18, 18),
		ZIndex = 6,
	}, self.container)
	local gripA = create("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -4, 1, -4),
		Size = UDim2.fromOffset(8, 2),
		BackgroundColor3 = self.theme.Accent,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Rotation = -45,
		ZIndex = 7,
		Active = false,
	}, self.resize)
	corner(gripA, 99)
	local gripB = create("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -4, 1, -8),
		Size = UDim2.fromOffset(5, 2),
		BackgroundColor3 = self.theme.Accent,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Rotation = -45,
		ZIndex = 7,
		Active = false,
	}, self.resize)
	corner(gripB, 99)

	self.resize.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local start = input.Position
		local startW = self._width
		local startH = self._height
		self:ClosePopups()
		self:_beginDrag(function(move)
			local scale = 1
			if self._scale and self._scale.Scale > 0 then
				scale = self._scale.Scale
			end
			local delta = move.Position - start
			self._width = math.clamp(startW + (delta.X / scale), 540, 1040)
			self._height = math.clamp(startH + (delta.Y / scale), 360, 760)
			self.container.Size = UDim2.fromOffset(self._width, self._height)
			self:_syncHalo()
		end)
	end)

	self.orb = create("TextButton", {
		Name = "Orb",
		Text = "A",
		AutoButtonColor = false,
		FontFace = FONT_BOLD,
		TextSize = 18,
		TextColor3 = self.theme.Bg,
		BackgroundColor3 = self.theme.Accent,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(18, math.floor(viewport.Y / 2 - 22)),
		Size = UDim2.fromOffset(44, 44),
		Visible = false,
		ZIndex = 50,
	}, self.gui)
	corner(self.orb, 99)
	local ring = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(56, 56),
		BackgroundTransparency = 1,
		ZIndex = 49,
		Active = false,
	}, self.orb)
	corner(ring, 99)
	local ringStroke = stroke(ring, self.theme.Accent, 0.2)
	ringStroke.Thickness = 2
	self.orb.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local start = input.Position
		local origin = self.orb.Position
		local ox = origin.X.Offset
		local oy = origin.Y.Offset
		local moved = false
		self:_beginDrag(function(move)
			local delta = move.Position - start
			if delta.Magnitude > 6 then
				moved = true
			end
			local camera = workspace.CurrentCamera
			local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
			local x = math.clamp(ox + delta.X, 8, math.max(8, view.X - 52))
			local y = math.clamp(oy + delta.Y, 8, math.max(8, view.Y - 52))
			self.orb.Position = UDim2.fromOffset(x, y)
		end, function()
			if not moved then
				self:SetVisible(true)
			end
		end)
	end)

	self.sidebar = sidebar

	self:_onTheme(function()
		sheen.BackgroundColor3 = self.theme.Accent
		versionLabel.TextColor3 = self.theme.Accent
		brand.TextColor3 = self.theme.Accent
		sun.BackgroundColor3 = self.theme.Accent
		for _, ray in ipairs(rays) do
			ray.BackgroundColor3 = self.theme.Accent
		end
		ruleFade.Color = ColorSequence.new(self.theme.Accent)
		hairFade.Color = ColorSequence.new(self.theme.Accent)
		gripA.BackgroundColor3 = self.theme.Accent
		gripB.BackgroundColor3 = self.theme.Accent
		ringStroke.Color = self.theme.Accent
		self.orb.BackgroundColor3 = self.theme.Accent
		if self.search and self.search:IsFocused() and self.searchStroke then
			self.searchStroke.Color = self.theme.Accent
		end
		if self._current then
			self:_paintTab(self._current, true)
		end
		for _, tab in ipairs(self._allTabs) do
			if tab.page then
				tab.page.ScrollBarImageColor3 = self.theme.Accent
			end
		end
		return true
	end)

	self:_connect(self.container:GetPropertyChangedSignal("AbsolutePosition"), function()
		self:_syncHalo()
	end)
	self:_connect(self.container:GetPropertyChangedSignal("AbsoluteSize"), function()
		self:_syncHalo()
	end)
	self:_syncHalo()

	self._userScale = 1
	self._introUntil = os.clock() + 0.55
	self:_tween("open", self.container, {
		Position = UDim2.fromOffset(originX, originY),
	}, 0.42, Enum.EasingStyle.Quint)
	self:_tween("scale", self._scale, {Scale = 1}, 0.42, Enum.EasingStyle.Quint)
end

function Library:CreateSection(name)
	local window = self
	local section = {
		name = name or "Section",
		_order = 0,
	}

	local block = create("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = #self._sections + 1,
	}, self.sidebar)
	list(block, 4)
	section._order = #self._sections + 1

	local tabsHolder = create("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = 1,
	}, block)
	list(tabsHolder, 4)

	local expanded = true
	local header = create("TextButton", {
		Text = string.upper(section.name),
		AutoButtonColor = false,
		FontFace = FONT_BOLD,
		TextSize = 11,
		TextColor3 = self.theme.Faint,
		TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 0,
	}, block)
	local mark = create("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		FontFace = FONT_BOLD,
		Text = "-",
		TextColor3 = self.theme.Faint,
		TextSize = 14,
		ZIndex = 2,
	}, header)
	local function applyExpanded(open)
		expanded = open and true or false
		tabsHolder.Visible = expanded
		mark.Text = expanded and "-" or "+"
	end
	header.MouseButton1Click:Connect(function()
		if section._queryOpen then
			section._restoreExpanded = not expanded
		end
		applyExpanded(not expanded)
	end)
	function section._forceQuery(open)
		if open then
			if not section._queryOpen then
				section._queryOpen = true
				section._restoreExpanded = expanded
				applyExpanded(true)
			end
			return
		end
		if section._queryOpen then
			section._queryOpen = false
			applyExpanded(section._restoreExpanded)
		end
	end

	function section:CreateTab(tabName, icon)
		local tab = {
			name = tabName or "Tab",
			_order = 0,
			_loose = {},
			_groups = {},
			_group = nil,
			_window = window,
		}

		local button = create("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = window.theme.Accent,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 34),
			LayoutOrder = #window._allTabs + 1,
		}, tabsHolder)
		corner(button, 8)

		local bar = create("Frame", {
			BackgroundColor3 = window.theme.Accent,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, 8),
			Size = UDim2.fromOffset(3, 18),
		}, button)
		corner(bar, 99)

		local iconObject
		if type(icon) == "string" and string.sub(icon, 1, 13) == "rbxassetid://" then
			iconObject = create("ImageLabel", {
				BackgroundTransparency = 1,
				Image = icon,
				ImageColor3 = window.theme.Muted,
				Position = UDim2.fromOffset(12, 9),
				Size = UDim2.fromOffset(16, 16),
			}, button)
		else
			iconObject = create("TextLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.fromOffset(22, 34),
				FontFace = FONT_BOLD,
				Text = type(icon) == "string" and icon or string.sub(tab.name, 1, 1),
				TextColor3 = window.theme.Muted,
				TextSize = 13,
			}, button)
		end

		local label = create("TextLabel", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(34, 0),
			Size = UDim2.new(1, -42, 1, 0),
			FontFace = FONT_REGULAR,
			Text = tab.name,
			TextColor3 = window.theme.Muted,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, button)

		local page = create("ScrollingFrame", {
			Name = tab.name,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			Visible = false,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = window.theme.Accent,
			ScrollingDirection = Enum.ScrollingDirection.Y,
		}, window.pages)
		list(page, 8)
		padding(page, 10, 16, 12, 14)
		local lastCanvas = page.CanvasPosition
		page:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			local now = page.CanvasPosition
			if (now - lastCanvas).Magnitude < 2 then
				lastCanvas = now
				return
			end
			lastCanvas = now
			window:ClosePopups()
		end)

		local empty = create("TextLabel", {
			BackgroundTransparency = 1,
			FontFace = FONT_REGULAR,
			Text = "No matches",
			TextColor3 = window.theme.Faint,
			TextSize = 13,
			Size = UDim2.new(1, 0, 0, 24),
			Visible = false,
			LayoutOrder = 0,
		}, page)

		tab.button = button
		tab.bar = bar
		tab.icon = iconObject
		tab.label = label
		tab.page = page
		tab.empty = empty

		button.MouseEnter:Connect(function()
			if window._current ~= tab then
				button.BackgroundTransparency = 0.78
			end
		end)
		button.MouseLeave:Connect(function()
			if window._current ~= tab then
				button.BackgroundTransparency = 1
			end
		end)
		button.MouseButton1Click:Connect(function()
			window:_selectTab(tab)
		end)

		table.insert(window._allTabs, tab)
		if not window._current then
			window:_selectTab(tab)
		end

		function tab:CreateSection(sectionName)
			return makeSectionLabel(window, tab, sectionName or "Section")
		end
		function tab:CreateParagraph(paragraphConfig)
			return makeParagraph(window, tab, paragraphConfig)
		end
		function tab:CreateButton(buttonConfig)
			return makeButton(window, tab, buttonConfig)
		end
		function tab:CreateToggle(toggleConfig)
			return makeToggle(window, tab, toggleConfig)
		end
		function tab:CreateSlider(sliderConfig)
			return makeSlider(window, tab, sliderConfig)
		end
		function tab:CreateDropdown(dropdownConfig)
			return makeDropdown(window, tab, dropdownConfig)
		end
		function tab:CreateKeybind(keybindConfig)
			return makeKeybind(window, tab, keybindConfig)
		end
		function tab:CreateColorPicker(colorConfig)
			return makeColorPicker(window, tab, colorConfig)
		end
		function tab:CreateTextBox(textConfig)
			return makeTextBox(window, tab, textConfig)
		end
		function tab:CreateConfigSection()
			tab:CreateSection("Configs")
			local nameBox = tab:CreateTextBox({
				Name = "Config name",
				Default = window._currentConfig,
				Placeholder = "Name",
				Callback = function(text)
					window._currentConfig = text
				end,
			})
			local saved = window:GetConfigs()
			if #saved == 0 then
				saved = {"default"}
			end
			local picker
			picker = tab:CreateDropdown({
				Name = "Saved configs",
				Options = saved,
				Default = window._currentConfig,
				Callback = function(selected)
					nameBox:SetText(selected)
					window._currentConfig = tostring(selected)
				end,
			})
			tab:CreateButton({
				Name = "Save config",
				Callback = function()
					if window:SaveConfig(nameBox:GetText()) then
						picker:Refresh(window:GetConfigs())
					end
				end,
			})
			tab:CreateButton({
				Name = "Load config",
				Callback = function()
					window:LoadConfig(nameBox:GetText())
					picker:Refresh(window:GetConfigs())
				end,
			})
			tab:CreateButton({
				Name = "Delete config",
				Callback = function()
					if window:DeleteConfig(nameBox:GetText()) then
						picker:Refresh(window:GetConfigs())
					end
				end,
			})
			tab:CreateButton({
				Name = "Refresh list",
				Callback = function()
					picker:Refresh(window:GetConfigs())
					window:Notify({Title = "Configs", Description = "List updated", Duration = 2})
				end,
			})
			tab:CreateToggle({
				Name = "Auto save",
				Description = "Writes the current config every 30 seconds.",
				Default = false,
				Callback = function(on)
					window:SetAutoSave(on)
				end,
			})
			return {
				RefreshConfigs = function()
					picker:Refresh(window:GetConfigs())
				end,
			}
		end

		return tab
	end

	table.insert(self._sections, section)
	return section
end

local function configFolder()
	if typeof(isfolder) ~= "function" or typeof(makefolder) ~= "function" then
		return false
	end
	if not isfolder("AstelConfigs") then
		makefolder("AstelConfigs")
	end
	return true
end

local function configPath(name)
	return "AstelConfigs/" .. name .. ".json"
end

function Library:GetConfigs()
	local configs = {}
	if typeof(isfolder) ~= "function" or typeof(listfiles) ~= "function" then
		return configs
	end
	if not isfolder("AstelConfigs") then
		return configs
	end
	local ok, files = pcall(listfiles, "AstelConfigs")
	if not ok or type(files) ~= "table" then
		return configs
	end
	for _, file in ipairs(files) do
		local filename = string.match(tostring(file), "([^/\\]+)%.json$")
		if filename then
			table.insert(configs, filename)
		end
	end
	table.sort(configs)
	return configs
end

function Library:SaveConfig(configName, silent)
	local name = cleanName(configName)
	if not name then
		if not silent then
			self:Notify({Title = "Config", Description = "Pick a simple file name", Duration = 3})
		end
		return false
	end
	if typeof(writefile) ~= "function" then
		if not silent then
			self:Notify({Title = "Config", Description = "This client cannot write files", Duration = 3})
		end
		return false
	end
	if not configFolder() then
		if not silent then
			self:Notify({Title = "Config", Description = "Could not create the config folder", Duration = 3})
		end
		return false
	end

	local data = {}
	for id, entry in pairs(self._flags) do
		local ok, value = pcall(entry.get)
		if ok then
			if typeof(value) == "Color3" then
				value = {R = value.R, G = value.G, B = value.B, _type = "Color3"}
			elseif typeof(value) == "EnumItem" then
				value = {_type = "EnumItem", _enum = value.EnumType.Name, _value = value.Name}
			end
			data[id] = value
		end
	end

	local encoded, payload = pcall(function()
		return HttpService:JSONEncode(data)
	end)
	if not encoded then
		if not silent then
			self:Notify({Title = "Config", Description = "Could not encode that config", Duration = 3})
		end
		return false
	end
	local wrote = pcall(writefile, configPath(name), payload)
	if not wrote then
		if not silent then
			self:Notify({Title = "Config", Description = "Save failed", Duration = 3})
		end
		return false
	end
	self._currentConfig = name
	if not silent then
		self:Notify({Title = "Saved", Description = name, Duration = 2})
	end
	return true
end

function Library:LoadConfig(configName)
	local name = cleanName(configName)
	if not name or typeof(readfile) ~= "function" or typeof(isfile) ~= "function" then
		self:Notify({Title = "Config", Description = "Cannot read configs here", Duration = 3})
		return false
	end
	local path = configPath(name)
	if not isfile(path) then
		self:Notify({Title = "Config", Description = "No config named " .. name, Duration = 3})
		return false
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(readfile(path))
	end)
	if not ok or type(data) ~= "table" then
		self:Notify({Title = "Config", Description = "That file is not an Astel config", Duration = 3})
		return false
	end

	self._loading = true
	for id, value in pairs(data) do
		local entry = self._flags[id]
		if entry then
			if type(value) == "table" and value._type == "Color3" then
				value = Color3.new(value.R or 0, value.G or 0, value.B or 0)
			elseif type(value) == "table" and value._type == "EnumItem" then
				local enumType = Enum[value._enum]
				if enumType then
					value = enumType[value._value]
				else
					value = nil
				end
			end
			if value ~= nil then
				pcall(entry.set, value)
			end
		end
	end
	self._loading = false
	self._currentConfig = name
	self:Notify({Title = "Loaded", Description = name, Duration = 2})
	return true
end

function Library:DeleteConfig(configName)
	local name = cleanName(configName)
	if not name or typeof(delfile) ~= "function" or typeof(isfile) ~= "function" then
		return false
	end
	local path = configPath(name)
	if not isfile(path) then
		self:Notify({Title = "Config", Description = "Nothing to delete", Duration = 2})
		return false
	end
	local ok = pcall(delfile, path)
	if ok then
		self:Notify({Title = "Deleted", Description = name, Duration = 2})
	end
	return ok
end

function Library:SetAutoSave(enabled)
	self._autoToken = self._autoToken + 1
	local token = self._autoToken
	self._autoSave = enabled and true or false
	if not self._autoSave then
		return
	end
	task.spawn(function()
		while self._autoSave and token == self._autoToken and not self._dead do
			task.wait(30)
			if self._autoSave and token == self._autoToken and not self._dead then
				self:SaveConfig(self._currentConfig, true)
			end
		end
	end)
end

function Library:Destroy()
	if self._dead then
		return
	end
	self._dead = true
	if Library._active == self then
		Library._active = nil
	end
	local stops = self._bindStops or {}
	self._bindStops = {}
	for _, stop in ipairs(stops) do
		pcall(stop)
	end
	if ENV.__ASTEL_UNLOAD == self._unload then
		ENV.__ASTEL_UNLOAD = nil
	end
	if self._autoSave then
		pcall(function()
			self:SaveConfig(self._currentConfig, true)
		end)
	end
	self:ClosePopups()
	for _, tween in pairs(self._tweens) do
		pcall(function()
			tween:Cancel()
		end)
	end
	for _, connection in ipairs(self._conns) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	self._conns = {}
	self._themeHooks = {}
	self._hotkeys = {}
	if self.gui then
		self.gui:Destroy()
		self.gui = nil
	end
end

function Library.new(title, _configFolder)
	for _, key in ipairs({"__ASTEL_UNLOAD", "__SOLAR_UNLOAD"}) do
		local previous = ENV[key]
		ENV[key] = nil
		if previous then
			pcall(previous)
		end
	end
	scrubStale()

	local self = setmetatable({}, Library)
	self.theme = {}
	for key, value in pairs(THEME) do
		self.theme[key] = value
	end
	self.title = title or "Astel"
	self._conns = {}
	self._tweens = {}
	self._themeHooks = {}
	self._flags = {}
	self._hotkeys = {}
	self._notes = {}
	self._sections = {}
	self._allTabs = {}
	self._id = 0
	self._query = ""
	self._dead = false
	self._visible = true
	self._minimized = false
	self._minToken = 0
	self._locked = false
	self._autoSave = false
	self._autoToken = 0
	self._loading = false
	self._currentConfig = "default"
	self._toggleKey = Enum.KeyCode.RightControl
	self._current = nil
	self._binding = nil
	self._popupClose = nil
	self._drag = nil
	self._dragEnd = nil
	self._bindStops = {}
	self._cardChrome = {}
	Library._active = self

	self._unload = function()
		self:Destroy()
	end
	ENV.__ASTEL_UNLOAD = self._unload

	self:_build(self.title)
	self:_bindInput()
	return self
end

return Library
