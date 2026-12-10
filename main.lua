--[[
    Nova UI  -  Monochrome Black & White Script Interface Library
    Version 1.0.0

    API:
        local Nova   = loadstring(readfile("NovaUI.lua"))()
        local Window = Nova:CreateWindow({Title = "..", Description = "..", ToggleKey = Enum.KeyCode.RightShift})
        local Tab    = Window:CreateTab({Name = "Main", Icon = "dot"})
        local Sec    = Tab:CreateSection({Name = "General"})
        Sec:CreateButton / CreateToggle / CreateSlider / CreateDropdown / CreateTextbox
        Sec:CreateKeybind / CreateColorPicker / CreateLabel / CreateParagraph / CreateDivider / CreateImage

        Nova:Notify({...})  Nova:Toast({...})  Window:Confirm({...})
        Nova:SetTheme("Dark" | "Light" | {..})  Nova:SetAccent(Color3)
        Window:SaveConfig(name)  Window:LoadConfig(name)

    Icons:
        Built-in vector icons are drawn with Frames (no asset ids needed):
        close, minimize, info, search, chevron, dot, image, logo, grip.
        To use Lucide (or any) image icons, register them by name:
            Nova:SetIcons({ settings = "rbxassetid://<id>" })
        If an image icon fails to load, a vector fallback is drawn instead.
]]

local Nova = {Version = "1.1.0", Flags = {}, Windows = {}, Icons = {}}

-- re-execution safety: destroy the previous instance
local genv = (type(getgenv) == "function" and getgenv()) or _G
if genv.__NovaUI and type(genv.__NovaUI.Destroy) == "function" then
	pcall(function() genv.__NovaUI:Destroy() end)
end
genv.__NovaUI = Nova

--------------------------------------------------------------------------------
-- Services
--------------------------------------------------------------------------------
local function service(name)
	local s = game:GetService(name)
	if type(cloneref) == "function" then
		local ok, c = pcall(cloneref, s)
		if ok and c then return c end
	end
	return s
end

local Players         = service("Players")
local UIS             = service("UserInputService")
local TweenService    = service("TweenService")
local HttpService     = service("HttpService")
local GuiService      = service("GuiService")
local ContentProvider = service("ContentProvider")

-- Fonts: Roblox's modern UI font family (BuilderSans), Gotham as a fallback
local function pickFont(name, fallback)
	local ok, f = pcall(function() return Enum.Font[name] end)
	if ok and f then return f end
	return fallback
end
local F = {
	Regular = pickFont("BuilderSans", Enum.Font.Gotham),
	Medium  = pickFont("BuilderSansMedium", Enum.Font.GothamMedium),
	Bold    = pickFont("BuilderSansBold", Enum.Font.GothamBold),
}

--------------------------------------------------------------------------------
-- Utilities
--------------------------------------------------------------------------------
local function safeCall(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, err = pcall(fn, ...)
	if not ok then warn("[Nova UI] callback error: " .. tostring(err)) end
end

local function clamp(v, a, b)
	if v < a then return a end
	if v > b then return b end
	return v
end

local function round(v, dec)
	local m = 10 ^ (dec or 0)
	return math.floor(v * m + 0.5) / m
end

local function luminance(c) return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B end

local function toHex(c)
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function fromHex(s)
	s = tostring(s or ""):gsub("#", ""):gsub("%s", "")
	if #s == 3 then s = s:sub(1, 1):rep(2) .. s:sub(2, 2):rep(2) .. s:sub(3, 3):rep(2) end
	if not s:match("^%x%x%x%x%x%x$") then return nil end
	return Color3.fromRGB(tonumber(s:sub(1, 2), 16), tonumber(s:sub(3, 4), 16), tonumber(s:sub(5, 6), 16))
end

local function tween(inst, props, t, style, dir)
	local ok, tw = pcall(function()
		return TweenService:Create(inst, TweenInfo.new(t or 0.15, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	end)
	if ok and tw then tw:Play() return tw end
end

local function resolveKey(k)
	if typeof(k) == "EnumItem" then return k end
	if type(k) == "string" and k ~= "" then
		local ok, v = pcall(function() return Enum.KeyCode[k] end)
		if ok then return v end
	end
	return nil
end

local TEXT_CLASSES = {TextLabel = true, TextButton = true, TextBox = true}

local function new(class, props)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
	if TEXT_CLASSES[class] then
		o.BackgroundTransparency = 1
		o.Font = F.Regular
		o.TextSize = 13
		if class == "TextButton" then o.AutoButtonColor = false o.Text = "" end
		if class == "TextBox" then o.ClearTextOnFocus = false o.Text = "" end
	elseif class == "ImageLabel" or class == "ImageButton" then
		o.BackgroundTransparency = 1
	elseif class == "ScrollingFrame" then
		o.BackgroundTransparency = 1
		o.ScrollBarThickness = 3
	end
	local parent
	if props then
		for k, v in pairs(props) do
			if k == "Parent" then parent = v else o[k] = v end
		end
	end
	if parent then o.Parent = parent end
	return o
end

--------------------------------------------------------------------------------
-- Compat layer (GuiParent / viewport / protect / pointer)
--------------------------------------------------------------------------------
local Compat = {}

function Compat.getGuiParent()
	local okH, h = pcall(function() return type(gethui) == "function" and gethui() or nil end)
	if okH and typeof(h) == "Instance" then return h end

	local okC, core = pcall(function() return game:GetService("CoreGui") end)
	if okC and core then
		local test = Instance.new("ScreenGui")
		local okP = pcall(function() test.Parent = core end)
		local good = okP and test.Parent == core
		pcall(function() test:Destroy() end)
		if good then return core end
	end

	local lp = Players.LocalPlayer
	if lp then
		return lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
	end
	return nil
end

function Compat.protect(gui)
	pcall(function()
		if type(syn) == "table" and type(syn.protect_gui) == "function" then
			syn.protect_gui(gui)
		elseif type(protect_gui) == "function" then
			protect_gui(gui)
		elseif type(protectgui) == "function" then
			protectgui(gui)
		end
	end)
end

function Compat.getViewport()
	local cam = workspace.CurrentCamera
	local vs = cam and cam.ViewportSize
	if not vs or vs.X < 100 or vs.Y < 100 then return Vector2.new(1280, 720) end
	return vs
end

function Compat.waitViewport(timeout)
	local waited = 0
	while waited < (timeout or 2) do
		local cam = workspace.CurrentCamera
		if cam and cam.ViewportSize.X >= 100 and cam.ViewportSize.Y >= 100 then return cam.ViewportSize end
		waited = waited + task.wait(0.1)
	end
	return Vector2.new(1280, 720)
end

-- input position in the ScreenGui space (IgnoreGuiInset = true)
function Compat.pointer(input)
	local p = input.Position
	local inset = GuiService:GetGuiInset()
	return Vector2.new(p.X + inset.X, p.Y + inset.Y)
end

Nova.Compat = Compat

--------------------------------------------------------------------------------
-- Storage layer (writefile/readfile with in-memory fallback)
--------------------------------------------------------------------------------
local Storage = {Memory = {}}
local hasFS = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
Storage.Persistent = hasFS

function Storage.mkdir(path)
	if type(makefolder) == "function" then
		local exists = false
		if type(isfolder) == "function" then
			local ok, r = pcall(isfolder, path)
			exists = ok and r
		end
		if not exists then pcall(makefolder, path) end
	end
end

function Storage.write(path, data)
	if hasFS then
		if pcall(writefile, path, data) then return true end
	end
	Storage.Memory[path] = data
	return true
end

function Storage.read(path)
	if hasFS then
		local ok, ex = pcall(isfile, path)
		if ok and ex then
			local ok2, d = pcall(readfile, path)
			if ok2 then return d end
		end
	end
	return Storage.Memory[path]
end

function Storage.delete(path)
	if hasFS and type(delfile) == "function" then pcall(delfile, path) end
	Storage.Memory[path] = nil
end

function Storage.list(folder)
	local out, seen = {}, {}
	local function add(full)
		local name = tostring(full):match("([^/\\]+)%.json$")
		if name and not seen[name] then seen[name] = true out[#out + 1] = name end
	end
	if hasFS and type(listfiles) == "function" then
		local ok, files = pcall(listfiles, folder)
		if ok and type(files) == "table" then for _, f in ipairs(files) do add(f) end end
	end
	for path in pairs(Storage.Memory) do
		if path:sub(1, #folder + 1) == folder .. "/" then add(path) end
	end
	table.sort(out)
	return out
end

Nova.Storage = Storage

--------------------------------------------------------------------------------
-- Theme
--------------------------------------------------------------------------------
Nova.Themes = {
	Dark = {
		Background = Color3.fromRGB(11, 11, 12),
		Surface    = Color3.fromRGB(20, 20, 22),
		Surface2   = Color3.fromRGB(28, 28, 31),
		Surface3   = Color3.fromRGB(39, 39, 43),
		Stroke     = Color3.fromRGB(42, 42, 47),
		Text       = Color3.fromRGB(245, 245, 246),
		TextDim    = Color3.fromRGB(136, 136, 143),
		Accent     = Color3.fromRGB(255, 255, 255),
		AccentText = Color3.fromRGB(11, 11, 12),
		Danger     = Color3.fromRGB(176, 58, 58),
		DangerText = Color3.fromRGB(255, 255, 255),
	},
	Light = {
		Background = Color3.fromRGB(238, 238, 241),
		Surface    = Color3.fromRGB(255, 255, 255),
		Surface2   = Color3.fromRGB(245, 245, 247),
		Surface3   = Color3.fromRGB(230, 230, 234),
		Stroke     = Color3.fromRGB(222, 222, 227),
		Text       = Color3.fromRGB(17, 17, 19),
		TextDim    = Color3.fromRGB(112, 112, 120),
		Accent     = Color3.fromRGB(17, 17, 19),
		AccentText = Color3.fromRGB(255, 255, 255),
		Danger     = Color3.fromRGB(200, 62, 62),
		DangerText = Color3.fromRGB(255, 255, 255),
	},
}

Nova.Theme = {}
Nova.ThemeName = "Dark"
Nova._themeHooks = {}
Nova._conns = {}

local function copyInto(dst, src) for k, v in pairs(src) do dst[k] = v end end
copyInto(Nova.Theme, Nova.Themes.Dark)

local Themed = setmetatable({}, {__mode = "k"})

local function themed(inst, map)
	local reg = Themed[inst]
	if not reg then reg = {} Themed[inst] = reg end
	for prop, key in pairs(map) do
		reg[prop] = key
		inst[prop] = Nova.Theme[key]
	end
	return inst
end

local function onTheme(inst, fn, skipInitial)
	table.insert(Nova._themeHooks, {inst = inst, fn = fn})
	if not skipInitial then fn() end
end

function Nova:_applyTheme()
	for inst, reg in pairs(Themed) do
		for prop, key in pairs(reg) do
			local c = self.Theme[key]
			if c then
				pcall(function() TweenService:Create(inst, TweenInfo.new(0.2), {[prop] = c}):Play() end)
			end
		end
	end
	local hooks = self._themeHooks
	for i = #hooks, 1, -1 do
		local h = hooks[i]
		if h.inst and h.inst.Parent and (not self._gui or h.inst:IsDescendantOf(self._gui)) then
			safeCall(h.fn)
		else
			table.remove(hooks, i)
		end
	end
end

function Nova:_rebuildTheme()
	local base = {}
	copyInto(base, self.Themes.Dark)
	if type(self._themeSource) == "table" then copyInto(base, self._themeSource) end
	for k in pairs(self.Theme) do self.Theme[k] = nil end
	copyInto(self.Theme, base)
	if self._accent then
		self.Theme.Accent = self._accent
		self.Theme.AccentText = luminance(self._accent) > 0.5 and Color3.fromRGB(10, 10, 10) or Color3.fromRGB(255, 255, 255)
	end
end

function Nova:SetTheme(theme)
	if type(theme) == "string" then
		assert(self.Themes[theme], "Nova: unknown theme '" .. theme .. "'")
		self._themeSource = self.Themes[theme]
		self.ThemeName = theme
	elseif type(theme) == "table" then
		self._themeSource = theme
		self.ThemeName = "Custom"
	else
		return
	end
	self:_rebuildTheme()
	self:_applyTheme()
end

function Nova:SetAccent(color)
	self._accent = typeof(color) == "Color3" and color or nil
	self:_rebuildTheme()
	self:_applyTheme()
end

function Nova:SetIcons(map)
	if type(map) == "table" then for k, v in pairs(map) do self.Icons[k] = v end end
end

--------------------------------------------------------------------------------
-- Decorators
--------------------------------------------------------------------------------
local function corner(p, r) return new("UICorner", {CornerRadius = UDim.new(0, r or 6), Parent = p}) end

local function stroke(p, key, th, tr)
	local s = new("UIStroke", {Thickness = th or 1, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = p})
	themed(s, {Color = key or "Stroke"})
	return s
end

local function pad(p, l, t, r, b)
	t = t or l r = r or l b = b or t
	return new("UIPadding", {
		PaddingLeft = UDim.new(0, l), PaddingTop = UDim.new(0, t),
		PaddingRight = UDim.new(0, r), PaddingBottom = UDim.new(0, b), Parent = p,
	})
end

local function list(p, gap, dir)
	return new("UIListLayout", {
		Padding = UDim.new(0, gap or 0), SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = dir or Enum.FillDirection.Vertical, Parent = p,
	})
end

local function label(parent, text, size, key, font, props)
	local l = new("TextLabel", {Text = text or "", TextSize = size or 13, Font = font or F.Regular, Parent = parent})
	if props then for k, v in pairs(props) do l[k] = v end end
	themed(l, {TextColor3 = key or "Text"})
	return l
end

--------------------------------------------------------------------------------
-- Vector icons (drawn with Frames - no assets required)
--------------------------------------------------------------------------------
local VectorIcons = {}

local function bar(root, add, w, h, x, y, rot)
	local f = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y),
		Size = UDim2.new(w, 0, 0, h), Rotation = rot or 0, Parent = root,
	})
	corner(f, 1)
	add(f, "BackgroundColor3")
	return f
end

VectorIcons.close = function(root, add)
	bar(root, add, 0.95, 2, 0.5, 0.5, 45)
	bar(root, add, 0.95, 2, 0.5, 0.5, -45)
end

VectorIcons.minimize = function(root, add)
	bar(root, add, 0.8, 2, 0.5, 0.5, 0)
end

VectorIcons.dot = function(root, add)
	local f = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.4, 0.4), Parent = root})
	corner(f, 100)
	add(f, "BackgroundColor3")
end

VectorIcons.info = function(root, add)
	local ring = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = root})
	corner(ring, 100)
	local s = new("UIStroke", {Thickness = 1.5, Parent = ring})
	add(s, "Color")
	local d = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromOffset(2, 2), Parent = root})
	add(d, "BackgroundColor3")
	local stem = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.62), Size = UDim2.new(0, 2, 0.32, 0), Parent = root})
	add(stem, "BackgroundColor3")
end

VectorIcons.search = function(root, add)
	local ring = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(0.68, 0.68), Parent = root})
	corner(ring, 100)
	local s = new("UIStroke", {Thickness = 1.5, Parent = ring})
	add(s, "Color")
	bar(root, add, 0.42, 2, 0.8, 0.8, 45)
end

VectorIcons.chevron = function(root, add)
	bar(root, add, 0.566, 2, 0.3, 0.5, 45)
	bar(root, add, 0.566, 2, 0.7, 0.5, -45)
end

VectorIcons.grip = function(root, add)
	bar(root, add, 0.6, 1.5, 0.62, 0.62, -45)
	bar(root, add, 0.3, 1.5, 0.82, 0.82, -45)
end

VectorIcons.image = function(root, add)
	local box = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = root})
	corner(box, 3)
	local s = new("UIStroke", {Thickness = 1.5, Parent = box})
	add(s, "Color")
	local c = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.32, 0.36), Size = UDim2.fromScale(0.14, 0.14), Parent = root})
	corner(c, 100)
	add(c, "BackgroundColor3")
	bar(root, add, 0.5, 2, 0.58, 0.7, -35)
end

VectorIcons.logo = function(root)
	local outer = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.7, 0.7), Rotation = 45, Parent = root})
	themed(outer, {BackgroundColor3 = "Accent"})
	corner(outer, 2)
	local hole = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.42, 0.42), Rotation = 45, Parent = root})
	themed(hole, {BackgroundColor3 = "Background"})
	local core = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.18, 0.18), Rotation = 45, Parent = root})
	themed(core, {BackgroundColor3 = "Accent"})
end

local function buildVector(name, holder, key)
	local builder = VectorIcons[name]
	if not builder then return nil end
	local root = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = holder})
	local parts = {}
	local function add(inst, prop) table.insert(parts, {inst = inst, prop = prop}) end
	builder(root, add)
	local function setKey(k)
		for _, p in ipairs(parts) do themed(p.inst, {[p.prop] = k}) end
	end
	setKey(key or "Text")
	return root, setKey
end

local function resolveAsset(spec)
	if type(spec) == "number" then return "rbxassetid://" .. spec end
	if type(spec) ~= "string" or spec == "" then return nil end
	local a = Nova.Icons[spec]
	if a then
		if type(a) == "number" then return "rbxassetid://" .. a end
		return a
	end
	if spec:match("^rbxassetid://") or spec:match("^rbxasset://") then return spec end
	if spec:match("^%d+$") then return "rbxassetid://" .. spec end
	return nil
end

-- icon spec: registered name | vector name | asset id | nil (fallback vector)
local function buildIcon(parent, spec, size, key, fallback)
	local holder = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Parent = parent})
	local icon = {Frame = holder}
	local curSetKey, img, vroot

	local function useVector(name)
		if vroot then vroot:Destroy() vroot = nil end
		local root, setKey = buildVector(name, holder, key)
		if not root then root, setKey = buildVector("dot", holder, key) end
		vroot, curSetKey = root, setKey
		icon.Root = root
	end

	local asset = resolveAsset(spec)
	local vname = (type(spec) == "string" and VectorIcons[spec]) and spec or fallback or "dot"
	if asset then
		img = new("ImageLabel", {Size = UDim2.fromScale(1, 1), Image = asset, Parent = holder})
		themed(img, {ImageColor3 = key or "Text"})
		task.spawn(function()
			pcall(function() ContentProvider:PreloadAsync({img}) end)
			if img.Parent and not img.IsLoaded then
				img:Destroy()
				img = nil
				useVector(vname)
			end
		end)
	else
		useVector(vname)
	end

	function icon.SetKey(k)
		key = k
		if curSetKey then curSetKey(k) elseif img then themed(img, {ImageColor3 = k}) end
	end
	return icon
end

--------------------------------------------------------------------------------
-- Styled button (used by Button component, dialogs, color picker)
--------------------------------------------------------------------------------
local function btnColors(style, hover)
	local T = Nova.Theme
	if style == "Primary" then
		local bg = T.Accent
		return hover and bg:Lerp(T.TextDim, 0.3) or bg, T.AccentText, T.Accent
	elseif style == "Accent" then
		if hover then return T.Accent, T.AccentText, T.Accent end
		return T.Surface2, T.Accent, T.Accent
	elseif style == "Danger" then
		local bg = T.Danger
		return hover and bg:Lerp(Color3.new(1, 1, 1), 0.15) or bg, T.DangerText, bg
	end
	-- Secondary
	return hover and T.Surface3 or T.Surface2, T.Text, T.Stroke
end

local function styledButton(parent, text, style, size, pos)
	local btn = new("TextButton", {
		Text = text or "", Font = F.Medium, TextSize = 13,
		BackgroundTransparency = 0, Size = size or UDim2.new(1, 0, 1, 0), Parent = parent,
	})
	if pos then btn.Position = pos end
	corner(btn, 10)
	local st = new("UIStroke", {Thickness = 1, Parent = btn})
	local sc = new("UIScale", {Parent = btn})
	local state = {style = style or "Secondary", hover = false}

	local function paint(instant)
		local bg, fg, sk = btnColors(state.style, state.hover)
		if instant then
			btn.BackgroundColor3 = bg btn.TextColor3 = fg
		else
			tween(btn, {BackgroundColor3 = bg, TextColor3 = fg}, 0.12)
		end
		st.Color = sk
		st.Thickness = (state.style == "Accent") and 1 or 0
	end
	paint(true)
	onTheme(btn, function() paint(true) end, true)

	btn.MouseEnter:Connect(function() state.hover = true paint() end)
	btn.MouseLeave:Connect(function() state.hover = false paint() tween(sc, {Scale = 1}, 0.1) end)
	btn.InputBegan:Connect(function(i)
		local t = i.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then tween(sc, {Scale = 0.96}, 0.08) end
	end)
	btn.InputEnded:Connect(function(i)
		local t = i.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then tween(sc, {Scale = 1}, 0.1) end
	end)
	return btn, state, paint
end

--------------------------------------------------------------------------------
-- Root GUI (layers, notifications, toasts)
--------------------------------------------------------------------------------
function Nova:_ensureGui()
	if self._gui and self._gui.Parent then return self._gui end
	local parent = Compat.getGuiParent()
	assert(parent, "Nova UI: could not find a GUI parent (gethui / CoreGui / PlayerGui)")

	local gui = new("ScreenGui", {
		Name = "NovaUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true, DisplayOrder = 999999,
	})
	Compat.protect(gui)
	gui.Parent = parent
	self._gui = gui

	local function layer(name, z)
		return new("Frame", {Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = gui})
	end
	self._layers = {
		Windows = layer("Windows", 1),
		Overlay = layer("OverlayLayer", 50),
		Modal   = layer("Modal", 60),
		Notify  = layer("Notify", 80),
		Toast   = layer("Toast", 90),
	}

	local nh = new("Frame", {
		Name = "Holder", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12), Size = UDim2.new(0, 280, 1, -24), Parent = self._layers.Notify,
	})
	local nl = list(nh, 8)
	nl.VerticalAlignment = Enum.VerticalAlignment.Top
	nl.HorizontalAlignment = Enum.HorizontalAlignment.Right

	local th = new("Frame", {
		Name = "Holder", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.new(0, 360, 0, 200), Parent = self._layers.Toast,
	})
	local tl = list(th, 6)
	tl.VerticalAlignment = Enum.VerticalAlignment.Bottom
	tl.HorizontalAlignment = Enum.HorizontalAlignment.Center

	return gui
end

local notifyCounter = 0

function Nova:Notify(o)
	o = o or {}
	self:_ensureGui()
	local holder = self._layers.Notify.Holder
	notifyCounter = notifyCounter + 1
	local duration = o.Duration or 4
	local T = self.Theme
	local kind = o.Type or "Info"
	local stripeKey = (kind == "Error" and "Danger") or (kind == "Warning" and "TextDim") or (kind == "Success" and "Text") or "Accent"

	local wrap = new("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = notifyCounter, Parent = holder})
	local card = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 0,
		Position = UDim2.new(0, 300, 0, 0), ClipsDescendants = true, Parent = wrap,
	})
	themed(card, {BackgroundColor3 = "Surface"})
	corner(card, 12) stroke(card, "Stroke", 1, 0.3)
	local body = new("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card})
	pad(body, 14, 12, 14, 14) list(body, 3)
	if o.Title then
		label(body, o.Title, 13, "Text", F.Bold, {Size = UDim2.new(1, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = 1})
	end
	if o.Content then
		label(body, o.Content, 12, "TextDim", F.Regular, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 2})
	end
	local prog = new("Frame", {AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 2), Parent = card})
	themed(prog, {BackgroundColor3 = stripeKey})

	local closed = false
	local function dismiss()
		if closed then return end
		closed = true
		tween(card, {Position = UDim2.new(0, 300, 0, 0)}, 0.2)
		task.delay(0.25, function() if wrap.Parent then wrap:Destroy() end end)
		if o.Callback then safeCall(o.Callback) end
	end
	card.Activated:Connect(dismiss)
	tween(card, {Position = UDim2.new(0, 0, 0, 0)}, 0.25, Enum.EasingStyle.Quint)
	tween(prog, {Size = UDim2.new(0, 0, 0, 2)}, duration, Enum.EasingStyle.Linear)
	task.delay(duration, dismiss)
	return {Close = dismiss}
end

function Nova:Toast(o)
	if type(o) == "string" then o = {Text = o} end
	o = o or {}
	self:_ensureGui()
	local holder = self._layers.Toast.Holder
	notifyCounter = notifyCounter + 1
	local group = new("CanvasGroup", {
		BackgroundTransparency = 0, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0),
		GroupTransparency = 1, LayoutOrder = notifyCounter, Parent = holder,
	})
	themed(group, {BackgroundColor3 = "Surface3"})
	corner(group, 16) stroke(group, "Stroke")
	pad(group, 16, 8, 16, 8)
	local l = label(group, o.Text or o.Content or "", 13, "Text", F.Medium, {AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0)})
	l.TextWrapped = false
	tween(group, {GroupTransparency = 0}, 0.2)
	task.delay(o.Duration or 2.5, function()
		if not group.Parent then return end
		tween(group, {GroupTransparency = 1}, 0.25)
		task.delay(0.3, function() if group.Parent then group:Destroy() end end)
	end)
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------
local Window = {}
Window.__index = Window
local Tab = {}
Tab.__index = Tab
local Section = {}
Section.__index = Section
local Element = {}
Element.__index = Element

local TOP_H, FOOT_H, ROW_H = 46, 26, 40

function Window:Connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(self._conns, c)
	return c
end

function Window:_register(flag, el, ser, deser)
	if flag then self._flagged[flag] = {el = el, serialize = ser, deserialize = deser} end
end

function Window:_dismissOverlay()
	local c = self._overlayClose
	if c then
		self._overlayClose = nil
		pcall(c)
	end
end

function Window:_startDrag(input, onMove, onEnd)
	self:_dismissOverlay()
	local page = self._tab and self._tab.Page
	if page then page.ScrollingEnabled = false end
	self._drag = {input = input, onMove = onMove, onEnd = onEnd, page = page}
end

function Window:_endDrag()
	local d = self._drag
	if not d then return end
	self._drag = nil
	if d.page and d.page.Parent then d.page.ScrollingEnabled = true end
	if d.onEnd then safeCall(d.onEnd) end
end

function Window:_bindDrag(gui, onStart, onMove, onEnd)
	gui.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			if self._drag then return end
			self:_startDrag(input, onMove, onEnd)
			if onStart then safeCall(onStart, Compat.pointer(input)) end
		end
	end)
end

function Window:_apply(animate)
	local vp = Compat.getViewport()
	local w, h = self._w, self._h
	local x = clamp(self._tl.X, 0, math.max(0, vp.X - w))
	local y = clamp(self._tl.Y, 0, math.max(0, vp.Y - h))
	self._tl = Vector2.new(x, y)
	local size = UDim2.fromOffset(w, h)
	local pos = UDim2.fromOffset(x + w / 2, y + h / 2)
	if animate then
		tween(self.Main, {Size = size, Position = pos}, 0.2)
	else
		self.Main.Size = size
		self.Main.Position = pos
	end
end

function Window:_fitToViewport()
	local vp = Compat.getViewport()
	self._w = math.min(self._w, vp.X - 8)
	self._fullH = math.min(self._fullH, vp.Y - 8)
	self._h = self.Minimized and TOP_H or self._fullH
	self:_apply(false)
end

function Window:SetVisible(v)
	v = v and true or false
	if v == self.Visible then return end
	self.Visible = v
	self:_dismissOverlay()
	if v then
		self.Main.Visible = true
		self._scale.Scale = 0.94
		tween(self._scale, {Scale = 1}, 0.18)
	else
		tween(self._scale, {Scale = 0.94}, 0.12)
		task.delay(0.12, function()
			if not self.Visible and self.Main.Parent then self.Main.Visible = false end
		end)
	end
end

function Window:Toggle() self:SetVisible(not self.Visible) end

function Window:SetMinimized(v)
	v = v and true or false
	if v == self.Minimized then return end
	self.Minimized = v
	self:_dismissOverlay()
	self._h = v and TOP_H or self._fullH
	self.Body.Visible = not v
	self:_apply(true)
end

function Window:SetToggleKey(key)
	local k = resolveKey(key)
	if k then self.ToggleKey = k end
end

function Window:SetStatus(text)
	if self._status then self._status.Text = tostring(text) end
end

function Window:Notify(o) return Nova:Notify(o) end
function Window:Toast(o) return Nova:Toast(o) end

function Window:SelectTab(tab)
	if type(tab) == "string" then
		for _, t in ipairs(self.Tabs) do if t.Name == tab then tab = t break end end
	end
	if type(tab) ~= "table" or self._tab == tab then return end
	self:_dismissOverlay()
	self._tab = tab
	for _, t in ipairs(self.Tabs) do
		t.Page.Visible = (t == tab)
		if t == tab then
			t.Page.Position = UDim2.new(0, 0, 0, 12)
			tween(t.Page, {Position = UDim2.new(0, 0, 0, 0)}, 0.22, Enum.EasingStyle.Quint)
		end
		t:_paint()
	end
end

function Window:_applySearch(q)
	q = (q or ""):lower()
	local firstMatch
	for _, tab in ipairs(self.Tabs) do
		local tabHas = false
		for _, sec in ipairs(tab.Sections) do
			local secHit = (q == "") or (sec.Name:lower():find(q, 1, true) ~= nil)
			local secHas = false
			for _, el in ipairs(sec.Elements) do
				el._searchOk = secHit or (el.Search:find(q, 1, true) ~= nil)
				el:_updateVis()
				if el._searchOk and el._userVisible then secHas = true end
			end
			if q == "" then secHas = true end
			sec.Frame.Visible = secHas
			if secHas then tabHas = true end
		end
		tab._has = tabHas
		tab.Button.Visible = (q == "") or tabHas
		if tabHas and not firstMatch then firstMatch = tab end
	end
	if q ~= "" and self._tab and not self._tab._has and firstMatch then
		self:SelectTab(firstMatch)
	end
	self._empty.Visible = (q ~= "" and not firstMatch)
end

-- modal dialog: o.Title, o.Content, o.Buttons = {{Text, Style, Value}}, o.Callback(value)
function Window:_dialog(o)
	Nova:_ensureGui()
	local vp = Compat.getViewport()
	local layer = Nova._layers.Modal
	local dim = new("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BackgroundColor3 = Color3.new(0, 0, 0), Parent = layer})
	tween(dim, {BackgroundTransparency = 0.45}, 0.15)
	local card = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, math.min(340, vp.X - 32), 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = dim,
	})
	themed(card, {BackgroundColor3 = "Surface"})
	corner(card, 14) stroke(card, "Stroke", 1, 0.3)
	local sc = new("UIScale", {Scale = 0.92, Parent = card})
	tween(sc, {Scale = 1}, 0.18)
	pad(card, 16) list(card, 10)
	label(card, o.Title or "", 15, "Text", F.Bold, {Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1})
	if o.Content and o.Content ~= "" then
		label(card, o.Content, 13, "TextDim", F.Regular, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 2})
	end
	local row = new("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 3, Parent = card})
	local rl = list(row, 8, Enum.FillDirection.Horizontal)
	rl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local done = false
	local function finish(value)
		if done then return end
		done = true
		tween(dim, {BackgroundTransparency = 1}, 0.12)
		tween(sc, {Scale = 0.92}, 0.12)
		task.delay(0.14, function() if dim.Parent then dim:Destroy() end end)
		safeCall(o.Callback, value)
	end
	for i, b in ipairs(o.Buttons or {}) do
		local btn = styledButton(row, b.Text, b.Style, UDim2.new(0, math.max(80, #tostring(b.Text) * 9 + 28), 1, 0))
		btn.LayoutOrder = i
		btn.Activated:Connect(function() finish(b.Value) end)
	end
	self._closeDialog = function() finish(nil) end
end

function Window:Confirm(o)
	o = o or {}
	self:_dialog({
		Title = o.Title or "Confirm", Content = o.Content or o.Description or "",
		Buttons = {
			{Text = o.CancelText or "Cancel", Style = "Secondary", Value = false},
			{Text = o.ConfirmText or "Confirm", Style = o.Danger and "Danger" or "Primary", Value = true},
		},
		Callback = function(v)
			v = v == true
			safeCall(o.Callback, v)
			if v then safeCall(o.OnConfirm) else safeCall(o.OnCancel) end
		end,
	})
end

function Window:About()
	local lines = {}
	if self.Description and self.Description ~= "" then table.insert(lines, self.Description) end
	table.insert(lines, "Nova UI v" .. Nova.Version)
	self:_dialog({Title = self.Title, Content = table.concat(lines, "\n"), Buttons = {{Text = "OK", Style = "Primary", Value = true}}})
end

function Window:Destroy()
	if self._destroyed then return end
	self._destroyed = true
	self:_dismissOverlay()
	for _, fn in ipairs(self._cleanups) do pcall(fn) end
	for _, c in ipairs(self._conns) do pcall(function() c:Disconnect() end) end
	self._conns = {}
	pcall(function() self.Main:Destroy() end)
	pcall(function() if self._float then self._float:Destroy() end end)
	for i, w in ipairs(Nova.Windows) do
		if w == self then table.remove(Nova.Windows, i) break end
	end
end

-- config -----------------------------------------------------------------------
function Window:_configPath(name)
	name = tostring(name or "default"):gsub("[^%w%-_ ]", "_")
	return self.ConfigFolder .. "/" .. name .. ".json"
end

function Window:SaveConfig(name)
	local data = {}
	for flag, rec in pairs(self._flagged) do
		local ok, v = pcall(rec.serialize)
		if ok and v ~= nil then data[flag] = v end
	end
	local ok, json = pcall(function() return HttpService:JSONEncode(data) end)
	if not ok then return false, "encode failed" end
	Storage.mkdir("NovaUI")
	Storage.mkdir(self.ConfigFolder)
	Storage.write(self:_configPath(name), json)
	return true
end

function Window:LoadConfig(name)
	local raw = Storage.read(self:_configPath(name))
	if not raw then return false, "config not found" end
	local ok, data = pcall(function() return HttpService:JSONDecode(raw) end)
	if not ok or type(data) ~= "table" then return false, "invalid config" end
	for flag, value in pairs(data) do
		local rec = self._flagged[flag]
		if rec then pcall(rec.deserialize, value) end
	end
	return true
end

function Window:ListConfigs() return Storage.list(self.ConfigFolder) end
function Window:DeleteConfig(name) Storage.delete(self:_configPath(name)) return true end

-- creation ---------------------------------------------------------------------
function Nova:CreateWindow(opts)
	opts = opts or {}
	self:_ensureGui()
	local vp = Compat.waitViewport(1.5)
	local compact = vp.X < 900 or vp.Y < 520

	local win = setmetatable({}, Window)
	win.Title = opts.Title or "Nova UI"
	win.Description = opts.Description
	win.Tabs, win._conns, win._cleanups, win._elements = {}, {}, {}, {}
	win._flagged, win._keybinds = {}, {}
	win.ToggleKey = resolveKey(opts.ToggleKey) or Enum.KeyCode.RightShift
	win.ConfigFolder = opts.ConfigFolder or "NovaUI/Configs"
	win.Visible, win.Minimized, win._compact = true, false, compact

	if opts.Theme then self:SetTheme(opts.Theme) end
	if opts.Accent then self:SetAccent(opts.Accent) end

	local w, h
	local sz = opts.Size
	if typeof(sz) == "Vector2" then w, h = sz.X, sz.Y
	elseif typeof(sz) == "UDim2" then w, h = sz.X.Offset, sz.Y.Offset
	elseif compact then w, h = 740, 360
	else w, h = 680, 440 end
	w = math.min(w, vp.X - 16)
	h = math.min(h, vp.Y - 16)
	win._w, win._h, win._fullH = w, h, h
	win._tl = Vector2.new(math.floor((vp.X - w) / 2), math.floor((vp.Y - h) / 2))
	win._minW, win._minH = math.min(420, w), math.min(240, h)
	local sideW = vp.X < 700 and 132 or 172

	-- main frame
	local main = new("Frame", {Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), ClipsDescendants = true, Parent = self._layers.Windows})
	themed(main, {BackgroundColor3 = "Background"})
	corner(main, 14) stroke(main, "Stroke", 1, 0.25)
	win.Main = main
	win._scale = new("UIScale", {Parent = main})
	win:_apply(false)

	-- top bar (no divider lines: tone and spacing do the separation)
	local top = new("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, TOP_H), Parent = main})
	local logoHolder = new("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0, 18, 0.5, -11), Size = UDim2.fromOffset(22, 22), Parent = top})
	buildVector("logo", logoHolder, "Accent")
	local hasDesc = win.Description and win.Description ~= ""
	label(top, win.Title, 15, "Text", F.Bold, {
		Position = UDim2.new(0, 50, 0, hasDesc and 7 or 0), Size = UDim2.new(1, -180, 0, hasDesc and 18 or TOP_H),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	})
	if hasDesc then
		label(top, win.Description, 11, "TextDim", F.Regular, {
			Position = UDim2.new(0, 50, 0, 25), Size = UDim2.new(1, -180, 0, 14),
			TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
		})
	end

	local dragZone = new("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, -124, 1, 0), Parent = top})
	local dragOff
	win:_bindDrag(dragZone, function(p) dragOff = p - win._tl end, function(p)
		win._tl = p - dragOff
		win:_apply(false)
	end)

	local function topButton(iconName, xOff, cb, name)
		local b = new("TextButton", {Name = name, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xOff, 0.5, 0), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, Parent = top})
		themed(b, {BackgroundColor3 = "Surface2"})
		corner(b, 14)
		local ic = buildIcon(b, iconName, 13, "TextDim", iconName)
		ic.Frame.Position = UDim2.new(0.5, -6, 0.5, -6)
		b.MouseEnter:Connect(function() tween(b, {BackgroundTransparency = 0}, 0.1) ic.SetKey("Text") end)
		b.MouseLeave:Connect(function() tween(b, {BackgroundTransparency = 1}, 0.1) ic.SetKey("TextDim") end)
		b.Activated:Connect(cb)
		return b
	end
	topButton("close", -12, function()
		win:Confirm({Title = "Close", Content = "Close " .. win.Title .. "?", ConfirmText = "Close", Danger = true, OnConfirm = function() win:Destroy() end})
	end, "Close")
	topButton("minimize", -46, function() win:SetMinimized(not win.Minimized) end, "Minimize")
	topButton("info", -80, function() win:About() end, "About")

	-- body
	local body = new("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, TOP_H), Size = UDim2.new(1, 0, 1, -TOP_H), ClipsDescendants = true, Parent = main})
	win.Body = body

	-- floating sidebar panel
	local side = new("Frame", {Position = UDim2.new(0, 10, 0, 0), Size = UDim2.new(0, sideW, 1, -(FOOT_H + 4)), Parent = body})
	themed(side, {BackgroundColor3 = "Surface"})
	corner(side, 12)
	local searchBox = new("Frame", {Position = UDim2.new(0, 8, 0, 8), Size = UDim2.new(1, -16, 0, 32), Parent = side})
	themed(searchBox, {BackgroundColor3 = "Surface2"})
	corner(searchBox, 9)
	local sIcon = buildIcon(searchBox, "search", 14, "TextDim", "search")
	sIcon.Frame.Position = UDim2.new(0, 10, 0.5, -7)
	local search = new("TextBox", {Position = UDim2.new(0, 32, 0, 0), Size = UDim2.new(1, -38, 1, 0), PlaceholderText = "Search", TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, Parent = searchBox})
	themed(search, {TextColor3 = "Text", PlaceholderColor3 = "TextDim"})
	win:Connect(search:GetPropertyChangedSignal("Text"), function() win:_applySearch(search.Text) end)

	local tabList = new("ScrollingFrame", {
		Position = UDim2.new(0, 0, 0, 48), Size = UDim2.new(1, 0, 1, -48), CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 0, Parent = side,
	})
	pad(tabList, 8, 2, 8, 8) list(tabList, 4)
	win._tabList = tabList

	-- content
	local contentX = 10 + sideW + 12
	local content = new("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0, contentX, 0, 0), Size = UDim2.new(1, -contentX, 1, -FOOT_H), Parent = body})
	win._content = content
	win._empty = label(content, "No results", 13, "TextDim", F.Medium, {Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 2})

	-- footer
	local foot = new("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, FOOT_H), Parent = body})
	label(foot, "Nova UI  v" .. Nova.Version, 11, "TextDim", F.Regular, {Position = UDim2.new(0, 18, 0, 0), Size = UDim2.new(0.5, -18, 1, 0), TextXAlignment = Enum.TextXAlignment.Left})
	win._status = label(foot, "Ready", 11, "TextDim", F.Medium, {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -34, 0, 0), Size = UDim2.new(0.5, -34, 1, 0), TextXAlignment = Enum.TextXAlignment.Right})

	-- resize handle
	local grip = new("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -6, 1, -4), Size = UDim2.fromOffset(22, 22), ZIndex = 5, Parent = body})
	buildIcon(grip, "grip", 14, "TextDim", "grip").Frame.Position = UDim2.new(0.5, -7, 0.5, -7)
	local rsStart, rsSize
	win:_bindDrag(grip, function(p) rsStart = p rsSize = Vector2.new(win._w, win._fullH) end, function(p)
		local v = Compat.getViewport()
		local d = p - rsStart
		win._w = clamp(rsSize.X + d.X, win._minW, math.max(win._minW, v.X - win._tl.X))
		win._fullH = clamp(rsSize.Y + d.Y, win._minH, math.max(win._minH, v.Y - win._tl.Y))
		win._h = win._fullH
		win:_apply(false)
	end)

	-- window-level input
	win:Connect(UIS.InputChanged, function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseWheel then win:_dismissOverlay() return end
		local d = win._drag
		if d and (t == Enum.UserInputType.MouseMovement or (t == Enum.UserInputType.Touch and input == d.input)) then
			safeCall(d.onMove, Compat.pointer(input))
		end
	end)
	win:Connect(UIS.InputEnded, function(input)
		local d = win._drag
		if not d then return end
		local t = input.UserInputType
		if input == d.input or (t == Enum.UserInputType.MouseButton1 and d.input.UserInputType == Enum.UserInputType.MouseButton1) then
			win:_endDrag()
		end
	end)
	win:Connect(UIS.InputBegan, function(input, gp)
		if gp or win._listening or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
		if input.KeyCode == win.ToggleKey then win:Toggle() return end
		for _, kb in ipairs(win._keybinds) do
			if kb.Value and kb.Value == input.KeyCode then safeCall(kb._onPress, kb.Value) end
		end
	end)
	local cam = workspace.CurrentCamera
	if cam then win:Connect(cam:GetPropertyChangedSignal("ViewportSize"), function() win:_fitToViewport() end) end

	-- floating toggle button (touch friendly)
	local showFloat = opts.FloatingButton
	if showFloat == nil then showFloat = UIS.TouchEnabled end
	if showFloat then
		local fb = new("TextButton", {Name = "NovaToggle", BackgroundTransparency = 0, Position = UDim2.new(0, 12, 0.5, -22), Size = UDim2.fromOffset(44, 44), ZIndex = 3, Parent = self._layers.Windows})
		themed(fb, {BackgroundColor3 = "Background"})
		corner(fb, 22) stroke(fb, "Accent", 1.5)
		local fh = new("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0.5, -11, 0.5, -11), Size = UDim2.fromOffset(22, 22), Parent = fb})
		buildVector("logo", fh, "Accent")
		local fStart, fOrigin, moved
		win:_bindDrag(fb, function(p) fStart = p fOrigin = fb.Position moved = false end, function(p)
			local d = p - fStart
			if d.Magnitude > 6 then moved = true end
			if moved then
				local v = Compat.getViewport()
				local nx = clamp(fOrigin.X.Offset + d.X, 0, v.X - 44)
				local ny = clamp(fOrigin.Y.Offset + d.Y + v.Y * fOrigin.Y.Scale, 0, v.Y - 44)
				fb.Position = UDim2.fromOffset(nx, ny)
			end
		end, function()
			if not moved then win:Toggle() end
		end)
		win._float = fb
	end

	table.insert(Nova.Windows, win)
	return win
end

--------------------------------------------------------------------------------
-- Tabs
--------------------------------------------------------------------------------
function Window:CreateTab(o)
	o = o or {}
	local win = self
	local tab = setmetatable({Window = win, Name = o.Name or "Tab", Sections = {}, _has = true}, Tab)

	local hasIcon = o.Icon ~= nil
	local btn = new("TextButton", {Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, LayoutOrder = #win.Tabs + 1, Parent = win._tabList})
	corner(btn, 9)
	local icon = {SetKey = function() end}
	if hasIcon then
		icon = buildIcon(btn, o.Icon, 16, "TextDim", "dot")
		icon.Frame.Position = UDim2.new(0, 12, 0.5, -8)
	end
	local lbl = new("TextLabel", {
		Position = UDim2.new(0, hasIcon and 36 or 14, 0, 0), Size = UDim2.new(1, hasIcon and -42 or -20, 1, 0),
		Text = tab.Name, Font = F.Medium, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = btn,
	})

	local page = new("ScrollingFrame", {
		Name = tab.Name, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3, Visible = false, Parent = win._content,
	})
	themed(page, {ScrollBarImageColor3 = "Stroke"})
	pad(page, 2, 2, 12, 14) list(page, 16)
	win:Connect(page:GetPropertyChangedSignal("CanvasPosition"), function() win:_dismissOverlay() end)

	tab.Button, tab.Page, tab._icon, tab._label = btn, page, icon, lbl
	local hover = false
	function tab:_paint(instant)
		local sel = (win._tab == self)
		local C = Nova.Theme
		local bg = sel and C.Accent or C.Surface2
		local tr = sel and 0 or (hover and 0.35 or 1)
		local fg = sel and C.AccentText or (hover and C.Text or C.TextDim)
		if instant then
			btn.BackgroundColor3 = bg btn.BackgroundTransparency = tr lbl.TextColor3 = fg
		else
			tween(btn, {BackgroundColor3 = bg, BackgroundTransparency = tr}, 0.15)
			tween(lbl, {TextColor3 = fg}, 0.15)
		end
		icon.SetKey(sel and "AccentText" or "TextDim")
	end
	btn.MouseEnter:Connect(function() hover = true tab:_paint() end)
	btn.MouseLeave:Connect(function() hover = false tab:_paint() end)
	btn.Activated:Connect(function() win:SelectTab(tab) end)
	onTheme(btn, function() tab:_paint(true) end)

	table.insert(win.Tabs, tab)
	if not win._tab then win:SelectTab(tab) end
	return tab
end

function Tab:Select() self.Window:SelectTab(self) end

function Tab:CreateSection(o)
	if type(o) == "string" then o = {Name = o} end
	o = o or {}
	local sec = setmetatable({Window = self.Window, Tab = self, Name = o.Name or "", Elements = {}, _order = 0}, Section)
	local f = new("Frame", {Name = "Section", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = #self.Sections + 1, Parent = self.Page})
	list(f, 8)
	if sec.Name ~= "" then
		local h = label(f, sec.Name:upper(), 11, "TextDim", F.Bold, {Size = UDim2.new(1, 0, 0, 14), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 0})
		pad(h, 4, 0, 0, 0)
	end
	local body = new("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = f})
	list(body, 6)
	sec.Frame, sec.Body = f, body
	table.insert(self.Sections, sec)
	return sec
end

--------------------------------------------------------------------------------
-- Section helpers / elements
--------------------------------------------------------------------------------
function Section:_nextOrder()
	self._order = self._order + 1
	return self._order
end

function Section:_addElement(frame, searchText)
	local el = setmetatable({
		Frame = frame, Section = self, Window = self.Window, Search = tostring(searchText or ""):lower(),
		_userVisible = true, _searchOk = true,
	}, Element)
	table.insert(self.Elements, el)
	table.insert(self.Window._elements, el)
	return el
end

function Element:_updateVis()
	self.Frame.Visible = self._userVisible and self._searchOk
end

function Element:SetVisible(v)
	self._userVisible = v and true or false
	self:_updateVis()
end

function Element:Destroy()
	for _, list_ in ipairs({self.Section.Elements, self.Window._elements}) do
		for i, e in ipairs(list_) do if e == self then table.remove(list_, i) break end end
	end
	for i, k in ipairs(self.Window._keybinds) do if k == self then table.remove(self.Window._keybinds, i) break end end
	if self._cleanup then pcall(self._cleanup) end
	if self.Frame then self.Frame:Destroy() end
end

local function makeRow(section, height, name)
	local row = new("Frame", {Name = name or "Row", Size = UDim2.new(1, 0, 0, height), LayoutOrder = section:_nextOrder(), Parent = section.Body})
	themed(row, {BackgroundColor3 = "Surface"})
	corner(row, 10)
	return row
end

local function rowLabel(row, text, rightPad)
	return label(row, text or "", 13, "Text", F.Medium, {
		Position = UDim2.new(0, 12, 0, 0), Size = UDim2.new(1, -(12 + (rightPad or 12)), 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	})
end

local function hitArea(parent, h)
	local b = new("TextButton", {Size = h and UDim2.new(1, 0, 0, h) or UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5, Parent = parent})
	if parent.BackgroundTransparency == 0 then
		b.MouseEnter:Connect(function() tween(parent, {BackgroundColor3 = Nova.Theme.Surface2}, 0.12) end)
		b.MouseLeave:Connect(function() tween(parent, {BackgroundColor3 = Nova.Theme.Surface}, 0.12) end)
	end
	return b
end

local function setFlag(flag, value)
	if flag then Nova.Flags[flag] = value end
end

-- Button ---------------------------------------------------------------------------
function Section:CreateButton(o)
	o = o or {}
	local holder = new("Frame", {Name = "Button", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = self:_nextOrder(), Parent = self.Body})
	local btn, state, paint = styledButton(holder, o.Name or "Button", o.Style or "Secondary")
	local el = self:_addElement(holder, o.Name)
	el.Button = btn
	btn.Activated:Connect(function() safeCall(o.Callback) end)
	function el:Set(text) btn.Text = tostring(text) self.Search = tostring(text):lower() end
	function el:Get() return btn.Text end
	function el:SetText(text) self:Set(text) end
	function el:SetStyle(s) state.style = s paint() end
	function el:Fire() safeCall(o.Callback) end
	return el
end

-- Toggle -----------------------------------------------------------------------------
function Section:CreateToggle(o)
	o = o or {}
	local row = makeRow(self, ROW_H, "Toggle")
	rowLabel(row, o.Name or "Toggle", 68)
	local track = new("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(44, 24), Parent = row})
	corner(track, 12)
	local knob = new("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 3, 0.5, 0), Size = UDim2.fromOffset(18, 18), Parent = track})
	corner(knob, 9)
	local hit = hitArea(row)
	local el = self:_addElement(row, o.Name)
	el.Value = o.Default == true

	local function paint(animate)
		local T = Nova.Theme
		local on = el.Value
		local props = {BackgroundColor3 = on and T.Accent or T.Surface3}
		local kprops = {BackgroundColor3 = on and T.AccentText or T.TextDim, Position = UDim2.new(0, on and 23 or 3, 0.5, 0)}
		if animate then tween(track, props, 0.15) tween(knob, kprops, 0.15)
		else for k, v in pairs(props) do track[k] = v end for k, v in pairs(kprops) do knob[k] = v end end
	end
	onTheme(row, function() paint(false) end)

	function el:Set(v, silent)
		v = v and true or false
		local changed = v ~= self.Value
		self.Value = v
		setFlag(o.Flag, v)
		paint(true)
		if changed and not silent then safeCall(o.Callback, v) end
	end
	function el:Get() return self.Value end
	function el:Toggle() self:Set(not self.Value) end
	hit.Activated:Connect(function() el:Set(not el.Value) end)
	setFlag(o.Flag, el.Value)
	self.Window:_register(o.Flag, el, function() return el.Value end, function(v) el:Set(v == true) end)
	return el
end

-- Slider -----------------------------------------------------------------------------
function Section:CreateSlider(o)
	o = o or {}
	local min, max = o.Min or 0, o.Max or 100
	local inc = o.Increment or o.Step or 1
	local dec = o.Decimals
	if not dec then
		local d = tostring(inc):match("%.(%d+)")
		dec = d and #d or 0
	end
	local suffix = o.Suffix or ""
	local row = makeRow(self, 60, "Slider")
	local nameLbl = rowLabel(row, o.Name or "Slider", 100)
	nameLbl.Position = UDim2.new(0, 12, 0, 9)
	nameLbl.Size = UDim2.new(1, -104, 0, 18)
	local valLbl = label(row, "", 12, "TextDim", F.Bold, {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 9), Size = UDim2.fromOffset(88, 18), TextXAlignment = Enum.TextXAlignment.Right})
	local hit = new("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0, 12, 0, 34), Size = UDim2.new(1, -24, 0, 20), Parent = row})
	local track = new("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(1, 0, 0, 6), Parent = hit})
	themed(track, {BackgroundColor3 = "Surface3"})
	corner(track, 3)
	local fill = new("Frame", {Size = UDim2.fromScale(0, 1), Parent = track})
	themed(fill, {BackgroundColor3 = "Accent"})
	corner(fill, 3)
	local knob = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(16, 16), ZIndex = 2, Parent = track})
	themed(knob, {BackgroundColor3 = "Accent"})
	corner(knob, 8)

	local el = self:_addElement(row, o.Name)
	local function snap(v)
		v = clamp(v, min, max)
		v = min + math.floor((v - min) / inc + 0.5) * inc
		return clamp(round(v, dec), min, max)
	end
	local function show(v, animate)
		local r = (max > min) and (v - min) / (max - min) or 0
		valLbl.Text = string.format("%." .. dec .. "f", v) .. suffix
		if animate then
			tween(fill, {Size = UDim2.fromScale(r, 1)}, 0.1)
			tween(knob, {Position = UDim2.fromScale(r, 0.5)}, 0.1)
		else
			fill.Size = UDim2.fromScale(r, 1)
			knob.Position = UDim2.fromScale(r, 0.5)
		end
	end
	el.Value = snap(o.Default or min)
	show(el.Value, false)

	function el:Set(v, silent)
		v = snap(tonumber(v) or self.Value)
		local changed = v ~= self.Value
		self.Value = v
		setFlag(o.Flag, v)
		show(v, true)
		if changed and not silent then safeCall(o.Callback, v) end
	end
	function el:Get() return self.Value end
	function el:SetRange(a, b) min, max = a, b self:Set(self.Value) end

	local function fromPos(p)
		local r = clamp((p.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		local v = snap(min + r * (max - min))
		if v ~= el.Value then
			el.Value = v
			setFlag(o.Flag, v)
			show(v, false)
			safeCall(o.Callback, v)
		end
	end
	self.Window:_bindDrag(hit, fromPos, fromPos)
	setFlag(o.Flag, el.Value)
	self.Window:_register(o.Flag, el, function() return el.Value end, function(v) el:Set(v) end)
	return el
end

-- Dropdown ---------------------------------------------------------------------------
function Section:CreateDropdown(o)
	o = o or {}
	local window = self.Window
	local multi = o.Multi == true
	local values = {}
	for _, v in ipairs(o.Values or o.Options or {}) do values[#values + 1] = tostring(v) end
	local selected = {}  -- set of selected values
	local BOX_W = 150

	local row = makeRow(self, ROW_H, "Dropdown")
	rowLabel(row, o.Name or "Dropdown", BOX_W + 20)
	local box = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(BOX_W, 26),
		BackgroundTransparency = 0, Font = F.Medium, TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
	})
	themed(box, {BackgroundColor3 = "Surface3", TextColor3 = "Text"})
	corner(box, 6)
	pad(box, 8, 0, 26, 0)
	local arrow = buildIcon(row, "chevron", 12, "TextDim", "chevron")
	arrow.Frame.AnchorPoint = Vector2.new(1, 0.5)
	arrow.Frame.Position = UDim2.new(1, -16, 0.5, 0)
	arrow.Frame.ZIndex = 3
	if arrow.Root then arrow.Root.ZIndex = 3 end

	local el = self:_addElement(row, o.Name)

	local function getValue()
		if multi then
			local out = {}
			for _, v in ipairs(values) do if selected[v] then out[#out + 1] = v end end
			return out
		end
		for _, v in ipairs(values) do if selected[v] then return v end end
		return nil
	end
	local function refreshText()
		local val = getValue()
		if multi then
			if #val == 0 then box.Text = "None"
			elseif #val <= 2 then box.Text = table.concat(val, ", ")
			else box.Text = #val .. " selected" end
		else
			box.Text = val or "Select..."
		end
	end
	local function commit(silent)
		local val = getValue()
		setFlag(o.Flag, val)
		refreshText()
		if not silent then safeCall(o.Callback, val) end
	end

	local function applyValue(v)
		selected = {}
		if multi then
			if type(v) == "table" then for _, x in ipairs(v) do selected[tostring(x)] = true end
			elseif v ~= nil then selected[tostring(v)] = true end
		elseif v ~= nil then
			if type(v) == "table" then v = v[1] end
			if v ~= nil then selected[tostring(v)] = true end
		end
		-- drop values that are not in the list
		local valid = {}
		for _, x in ipairs(values) do valid[x] = true end
		for k in pairs(selected) do if not valid[k] then selected[k] = nil end end
	end
	applyValue(o.Default)
	setFlag(o.Flag, getValue())
	refreshText()

	local function close()
		local c = el._closeFn
		if not c then return end
		el._closeFn = nil
		window._overlayClose = nil
		tween(arrow.Frame, {Rotation = 0}, 0.15)
		pcall(c)
	end

	local function open()
		window:_dismissOverlay()
		local layer = Nova._layers.Overlay
		local catcher = new("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1, Parent = layer})
		local ITEM_H = 28
		local count = #values
		local height = count == 0 and 36 or math.min(count * ITEM_H + 8 + (count - 1) * 2, 190)
		local vp = Compat.getViewport()
		local abs, sz = box.AbsolutePosition, box.AbsoluteSize
		local width = math.max(sz.X, 150)
		local x = clamp(abs.X + sz.X - width, 6, math.max(6, vp.X - width - 6))
		local y = abs.Y + sz.Y + 4
		if y + height > vp.Y - 6 then y = abs.Y - height - 4 end
		y = clamp(y, 6, math.max(6, vp.Y - height - 6))

		local popup = new("Frame", {Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(width, 0), ClipsDescendants = true, ZIndex = 2, Parent = layer})
		themed(popup, {BackgroundColor3 = "Surface"})
		corner(popup, 8) stroke(popup, "Stroke")
		local scroll = new("ScrollingFrame", {Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, Parent = popup})
		themed(scroll, {ScrollBarImageColor3 = "Stroke"})
		pad(scroll, 4) list(scroll, 2)
		tween(popup, {Size = UDim2.fromOffset(width, height)}, 0.14)
		tween(arrow.Frame, {Rotation = 180}, 0.15)

		local items = {}
		local function paintItems()
			local T = Nova.Theme
			for _, it in ipairs(items) do
				local sel = selected[it.value] == true
				it.btn.TextColor3 = sel and T.Text or T.TextDim
				it.mark.Visible = sel
				it.mark.BackgroundColor3 = T.Accent
			end
		end
		if count == 0 then
			label(scroll, "No options", 12, "TextDim", F.Regular, {Size = UDim2.new(1, 0, 0, 28)})
		end
		for i, val in ipairs(values) do
			local b = new("TextButton", {
				Size = UDim2.new(1, 0, 0, ITEM_H), LayoutOrder = i, Text = val, Font = F.Medium,
				TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = scroll,
			})
			themed(b, {BackgroundColor3 = "Surface3"})
			corner(b, 5)
			pad(b, 24, 0, 8, 0)
			local mark = new("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -14, 0.5, 0), Size = UDim2.fromOffset(8, 8), Parent = b})
			corner(mark, multi and 2 or 4)
			b.MouseEnter:Connect(function() tween(b, {BackgroundTransparency = 0.4}, 0.08) end)
			b.MouseLeave:Connect(function() tween(b, {BackgroundTransparency = 1}, 0.08) end)
			b.Activated:Connect(function()
				if multi then
					selected[val] = (not selected[val]) or nil
					commit(false)
					paintItems()
				else
					selected = {[val] = true}
					commit(false)
					close()
				end
			end)
			items[#items + 1] = {btn = b, mark = mark, value = val}
		end
		paintItems()

		catcher.Activated:Connect(close)
		el._closeFn = function()
			if popup.Parent then popup:Destroy() end
			if catcher.Parent then catcher:Destroy() end
		end
		window._overlayClose = close
	end

	local hit = hitArea(row)
	hit.Activated:Connect(function()
		if el._closeFn then close() else open() end
	end)
	el._cleanup = function() close() end

	function el:Set(v, silent)
		applyValue(v)
		commit(silent)
	end
	function el:Get() return getValue() end
	function el:Refresh(newValues, keep)
		close()
		values = {}
		for _, v in ipairs(newValues or {}) do values[#values + 1] = tostring(v) end
		if keep == false then selected = {} else applyValue(getValue()) end
		commit(true)
	end

	self.Window:_register(o.Flag, el, function() return getValue() end, function(v) el:Set(v) end)
	return el
end

-- Textbox ----------------------------------------------------------------------------
function Section:CreateTextbox(o)
	o = o or {}
	local numeric = o.Numeric == true
	local row = makeRow(self, ROW_H, "Textbox")
	rowLabel(row, o.Name or "Textbox", 170)
	local wrapper = new("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.new(0, 150, 0, 26), Parent = row})
	themed(wrapper, {BackgroundColor3 = "Surface3"})
	corner(wrapper, 6)
	local st = stroke(wrapper, "Stroke")
	local tb = new("TextBox", {Size = UDim2.new(1, -16, 1, 0), Position = UDim2.new(0, 8, 0, 0), PlaceholderText = o.Placeholder or "", TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, Text = tostring(o.Default or ""), Parent = wrapper})
	themed(tb, {TextColor3 = "Text", PlaceholderColor3 = "TextDim"})
	local el = self:_addElement(row, o.Name)

	local function currentValue()
		if numeric then return tonumber(tb.Text) end
		return tb.Text
	end
	tb.Focused:Connect(function() themed(st, {Color = "Accent"}) end)
	tb:GetPropertyChangedSignal("Text"):Connect(function()
		if numeric then
			local f = tb.Text:gsub("[^%d%.%-]", "")
			if f ~= tb.Text then tb.Text = f return end
		end
		setFlag(o.Flag, currentValue())
		if o.Live then safeCall(o.Callback, currentValue()) end
	end)
	tb.FocusLost:Connect(function(enter)
		themed(st, {Color = "Stroke"})
		if numeric then
			local n = tonumber(tb.Text)
			if n then
				if o.Min then n = math.max(o.Min, n) end
				if o.Max then n = math.min(o.Max, n) end
				tb.Text = tostring(n)
			end
		end
		setFlag(o.Flag, currentValue())
		if not o.Live then safeCall(o.Callback, currentValue(), enter) end
	end)
	function el:Set(v, silent)
		tb.Text = tostring(v == nil and "" or v)
		setFlag(o.Flag, currentValue())
		if not silent and not o.Live then safeCall(o.Callback, currentValue(), false) end
	end
	function el:Get() return currentValue() end
	function el:SetPlaceholder(t) tb.PlaceholderText = tostring(t) end
	setFlag(o.Flag, currentValue())
	self.Window:_register(o.Flag, el, function() return tb.Text end, function(v) el:Set(v) end)
	return el
end

-- Keybind ----------------------------------------------------------------------------
function Section:CreateKeybind(o)
	o = o or {}
	local window = self.Window
	local row = makeRow(self, ROW_H, "Keybind")
	rowLabel(row, o.Name or "Keybind", 110)
	local box = styledButton(row, "None", "Secondary", UDim2.fromOffset(92, 26), UDim2.new(1, -92 - 8, 0.5, -13))
	box.ZIndex = 3
	local el = self:_addElement(row, o.Name)
	el.Value = resolveKey(o.Default)
	el._onPress = o.Callback
	table.insert(window._keybinds, el)

	local listenConn
	local function show() box.Text = el.Value and el.Value.Name or "None" end
	local function stopListening()
		window._listening = false
		if listenConn then listenConn:Disconnect() listenConn = nil end
		show()
	end

	function el:Set(key, silent)
		local k = resolveKey(key)
		if k and k == window.ToggleKey then
			Nova:Toast({Text = "That key is reserved for showing/hiding the UI"})
			return false
		end
		self.Value = k
		setFlag(o.Flag, k)
		show()
		if not silent then safeCall(o.Changed, k) end
		return true
	end
	function el:Get() return self.Value end

	box.Activated:Connect(function()
		if listenConn then stopListening() return end
		window._listening = true
		box.Text = "..."
		listenConn = UIS.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
			local k = input.KeyCode
			if k == Enum.KeyCode.Escape then
				stopListening()
			elseif k == Enum.KeyCode.Backspace or k == Enum.KeyCode.Delete then
				el:Set(nil)
				stopListening()
			elseif k == window.ToggleKey then
				Nova:Toast({Text = "That key is reserved for showing/hiding the UI"})
				stopListening()
			else
				el:Set(k)
				stopListening()
			end
		end)
	end)
	el._cleanup = function() if listenConn then listenConn:Disconnect() end window._listening = false end
	table.insert(window._cleanups, function() if listenConn then listenConn:Disconnect() end end)

	if el.Value == window.ToggleKey then el.Value = nil end
	show()
	setFlag(o.Flag, el.Value)
	window:_register(o.Flag, el, function() return el.Value and el.Value.Name or "" end, function(v) el:Set(v ~= "" and v or nil, true) end)
	return el
end

-- ColorPicker ------------------------------------------------------------------------
function Section:CreateColorPicker(o)
	o = o or {}
	local HEAD = ROW_H
	local PANEL = HEAD + 142
	local default = typeof(o.Default) == "Color3" and o.Default or Color3.fromRGB(255, 255, 255)
	local row = makeRow(self, HEAD, "ColorPicker")
	row.ClipsDescendants = true
	rowLabel(row, o.Name or "Color", 90)
	local swatch = new("Frame", {AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -34, 0, HEAD / 2), Size = UDim2.fromOffset(36, 20), Parent = row})
	corner(swatch, 4) stroke(swatch, "Stroke")
	local arrow = buildIcon(row, "chevron", 12, "TextDim", "chevron")
	arrow.Frame.AnchorPoint = Vector2.new(1, 0.5)
	arrow.Frame.Position = UDim2.new(1, -12, 0, HEAD / 2)
	local head = hitArea(row, HEAD)

	local panel = new("Frame", {BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, HEAD), Size = UDim2.new(1, 0, 0, PANEL - HEAD), Visible = false, Parent = row})

	local sv = new("Frame", {Position = UDim2.new(0, 10, 0, 2), Size = UDim2.new(1, -44, 0, 100), BackgroundColor3 = Color3.new(1, 0, 0), Parent = panel})
	corner(sv, 4)
	local white = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Parent = sv})
	corner(white, 4)
	new("UIGradient", {Transparency = NumberSequence.new(0, 1), Parent = white})
	local black = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), Parent = sv})
	corner(black, 4)
	new("UIGradient", {Rotation = 90, Transparency = NumberSequence.new(1, 0), Parent = black})
	local svCur = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, ZIndex = 3, Parent = sv})
	corner(svCur, 5)
	new("UIStroke", {Thickness = 2, Color = Color3.new(1, 1, 1), Parent = svCur})

	local hue = new("Frame", {AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 2), Size = UDim2.fromOffset(14, 100), BackgroundColor3 = Color3.new(1, 1, 1), Parent = panel})
	corner(hue, 4)
	local kps = {}
	for i = 0, 6 do kps[#kps + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i == 6 and 0 or i / 6, 1, 1)) end
	new("UIGradient", {Rotation = 90, Color = ColorSequence.new(kps), Parent = hue})
	local hueCur = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(1, 4, 0, 4), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 3, Parent = hue})
	corner(hueCur, 2)
	new("UIStroke", {Thickness = 1, Color = Color3.new(0, 0, 0), Parent = hueCur})

	local hexWrap = new("Frame", {Position = UDim2.new(0, 10, 0, 108), Size = UDim2.new(1, -104, 0, 26), Parent = panel})
	themed(hexWrap, {BackgroundColor3 = "Surface3"})
	corner(hexWrap, 6)
	local hexStroke = stroke(hexWrap, "Stroke")
	local hexBox = new("TextBox", {Position = UDim2.new(0, 8, 0, 0), Size = UDim2.new(1, -16, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, PlaceholderText = "#FFFFFF", Parent = hexWrap})
	themed(hexBox, {TextColor3 = "Text", PlaceholderColor3 = "TextDim"})
	local resetBtn = styledButton(panel, "Reset", "Secondary", UDim2.fromOffset(80, 26), UDim2.new(1, -90, 0, 108))

	local el = self:_addElement(row, o.Name)
	local h, s, v = default:ToHSV()
	el.Value = default

	local function refresh(silent)
		local c = Color3.fromHSV(h, s, v)
		el.Value = c
		swatch.BackgroundColor3 = c
		sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		svCur.Position = UDim2.fromScale(s, 1 - v)
		hueCur.Position = UDim2.fromScale(0.5, h)
		hexBox.Text = toHex(c)
		setFlag(o.Flag, c)
		if not silent then safeCall(o.Callback, c) end
	end
	refresh(true)

	function el:Set(c, silent)
		if typeof(c) == "string" then c = fromHex(c) end
		if typeof(c) ~= "Color3" then return end
		h, s, v = c:ToHSV()
		refresh(silent)
	end
	function el:Get() return self.Value end

	local function svMove(p)
		s = clamp((p.X - sv.AbsolutePosition.X) / math.max(sv.AbsoluteSize.X, 1), 0, 1)
		v = 1 - clamp((p.Y - sv.AbsolutePosition.Y) / math.max(sv.AbsoluteSize.Y, 1), 0, 1)
		refresh(false)
	end
	local function hueMove(p)
		h = clamp((p.Y - hue.AbsolutePosition.Y) / math.max(hue.AbsoluteSize.Y, 1), 0, 1)
		refresh(false)
	end
	self.Window:_bindDrag(sv, svMove, svMove)
	self.Window:_bindDrag(hue, hueMove, hueMove)

	hexBox.Focused:Connect(function() themed(hexStroke, {Color = "Accent"}) end)
	hexBox.FocusLost:Connect(function()
		themed(hexStroke, {Color = "Stroke"})
		local c = fromHex(hexBox.Text)
		if c then el:Set(c) else hexBox.Text = toHex(el.Value) end
	end)
	resetBtn.Activated:Connect(function() el:Set(default) end)

	local open = false
	head.Activated:Connect(function()
		open = not open
		self.Window:_dismissOverlay()
		if open then
			panel.Visible = true
			tween(row, {Size = UDim2.new(1, 0, 0, PANEL)}, 0.18)
		else
			tween(row, {Size = UDim2.new(1, 0, 0, HEAD)}, 0.18)
			task.delay(0.19, function() if not open and panel.Parent then panel.Visible = false end end)
		end
		tween(arrow.Frame, {Rotation = open and 180 or 0}, 0.18)
	end)

	self.Window:_register(o.Flag, el, function() return toHex(el.Value) end, function(x) el:Set(x) end)
	return el
end

-- Label ------------------------------------------------------------------------------
function Section:CreateLabel(o)
	if type(o) == "string" then o = {Text = o} end
	o = o or {}
	local style = o.Style or "Normal"
	local l = new("TextLabel", {
		Name = "Label", Size = UDim2.new(1, 0, 0, 20), AutomaticSize = Enum.AutomaticSize.Y, Text = o.Text or "",
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = self:_nextOrder(), Parent = self.Body,
	})
	pad(l, 4, 2, 4, 2)
	local el = self:_addElement(l, o.Text)
	local function paint()
		l.Font = style == "Bold" and F.Bold or F.Medium
		l.TextColor3 = (style == "Colored" and (o.Color or Nova.Theme.Accent)) or Nova.Theme.Text
	end
	onTheme(l, paint)
	function el:Set(t) l.Text = tostring(t) self.Search = tostring(t):lower() end
	function el:Get() return l.Text end
	function el:SetColor(c) o.Color = c style = "Colored" paint() end
	function el:SetStyle(s) style = s paint() end
	return el
end

-- Paragraph --------------------------------------------------------------------------
function Section:CreateParagraph(o)
	o = o or {}
	local f = new("Frame", {Name = "Paragraph", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = self:_nextOrder(), Parent = self.Body})
	themed(f, {BackgroundColor3 = "Surface"})
	corner(f, 10)
	pad(f, 10) list(f, 4)
	local title = label(f, o.Title or "", 13, "Text", F.Bold, {Size = UDim2.new(1, 0, 0, 16), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, Visible = (o.Title ~= nil and o.Title ~= "")})
	local body = label(f, o.Content or o.Text or "", 12, "TextDim", F.Regular, {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = 2})
	local el = self:_addElement(f, (o.Title or "") .. " " .. (o.Content or o.Text or ""))
	function el:Set(v)
		if type(v) == "table" then
			if v.Title ~= nil then title.Text = v.Title title.Visible = v.Title ~= "" end
			if v.Content ~= nil then body.Text = v.Content end
		else
			body.Text = tostring(v)
		end
		self.Search = (title.Text .. " " .. body.Text):lower()
	end
	function el:Get() return {Title = title.Text, Content = body.Text} end
	return el
end

-- Divider ----------------------------------------------------------------------------
function Section:CreateDivider(o)
	if type(o) == "string" then o = {Name = o} end
	o = o or {}
	local f = new("Frame", {Name = "Divider", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = self:_nextOrder(), Parent = self.Body})
	local line = new("Frame", {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(1, 0, 0, 1), Parent = f})
	themed(line, {BackgroundColor3 = "Stroke"})
	local t
	if o.Name and o.Name ~= "" then
		t = label(f, o.Name, 11, "TextDim", F.Bold, {AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0})
		themed(t, {BackgroundColor3 = "Background"})
		pad(t, 6, 0, 6, 0)
	end
	local el = self:_addElement(f, o.Name or "")
	function el:Set(text) if t then t.Text = tostring(text) self.Search = tostring(text):lower() end end
	function el:Get() return t and t.Text or "" end
	return el
end

-- Image ------------------------------------------------------------------------------
function Section:CreateImage(o)
	if type(o) == "string" or type(o) == "number" then o = {Image = o} end
	o = o or {}
	local height = o.Height or 120
	local f = new("Frame", {Name = "Image", Size = UDim2.new(1, 0, 0, height), LayoutOrder = self:_nextOrder(), ClipsDescendants = true, Parent = self.Body})
	themed(f, {BackgroundColor3 = "Surface"})
	corner(f, 10)
	local img = new("ImageLabel", {Size = UDim2.fromScale(1, 1), ScaleType = o.ScaleType or Enum.ScaleType.Fit, Parent = f})
	corner(img, 6)
	local fail = new("Frame", {BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = f})
	local fi = buildIcon(fail, "image", 24, "TextDim", "image")
	fi.Frame.AnchorPoint = Vector2.new(0.5, 0.5)
	fi.Frame.Position = UDim2.new(0.5, 0, 0.5, -10)
	label(fail, "Image unavailable", 11, "TextDim", F.Regular, {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.new(1, 0, 0, 14)})
	local el = self:_addElement(f, o.Name or "image")

	local function resolve(src)
		if type(src) == "number" then return "rbxassetid://" .. src end
		if type(src) ~= "string" then return "" end
		if src:match("^%d+$") then return "rbxassetid://" .. src end
		if not src:match("^rbxasset") and type(isfile) == "function" and type(getcustomasset) == "function" then
			local okf, ex = pcall(isfile, src)
			if okf and ex then
				local oka, a = pcall(getcustomasset, src)
				if oka and a then return a end
			end
		end
		return src
	end

	local token = 0
	function el:Set(src)
		token = token + 1
		local my = token
		img.Image = resolve(src)
		fail.Visible = false
		img.Visible = true
		if img.Image == "" then fail.Visible = true img.Visible = false return end
		task.spawn(function()
			pcall(function() ContentProvider:PreloadAsync({img}) end)
			if my == token and img.Parent and not img.IsLoaded then
				img.Visible = false
				fail.Visible = true
			end
		end)
	end
	function el:Get() return img.Image end
	el:Set(o.Image or o.Source)
	return el
end

--------------------------------------------------------------------------------
-- Global destroy
--------------------------------------------------------------------------------
function Nova:Destroy()
	for _, w in ipairs({table.unpack(self.Windows)}) do pcall(function() w:Destroy() end) end
	for _, c in ipairs(self._conns) do pcall(function() c:Disconnect() end) end
	self._conns = {}
	self._themeHooks = {}
	if self._gui then pcall(function() self._gui:Destroy() end) end
	self._gui, self._layers = nil, nil
	if genv.__NovaUI == self then genv.__NovaUI = nil end
end

return Nova
