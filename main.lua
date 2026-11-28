--[[
    Synapse HvH v1.4  |  lean build of Vatom Hub V2.1  (Delta compatible)
    Kept: HvH orbit (smart orbit, walk-to-target, wall break), player ESP, item ESP + alerts + pickup, movement
    Removed: AI assistant, script loader/console, intro + heavy animations, Bypass Anticheat, radar, aim assist, misc extras
    UI: pure black & white, two-column cards, auto-scales for mobile, touch drag
    Window: RightShift (PC) or tap the small logo (mobile)
]]

local Players          = game:GetService("Players")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")
local StarterGui       = game:GetService("StarterGui")
local SoundService     = game:GetService("SoundService")
local HttpService      = game:GetService("HttpService")
local StatsService     = game:GetService("Stats")
local Workspace        = game:GetService("Workspace")
local TeleportService  = game:GetService("TeleportService")
local PFS              = game:GetService("PathfindingService")
local Lighting         = game:GetService("Lighting")
local player           = Players.LocalPlayer

local env = (getgenv and getgenv()) or _G
if env.SynapseHvH_Cleanup then pcall(env.SynapseHvH_Cleanup) end
if env.ItemESP_Cleanup then pcall(env.ItemESP_Cleanup) end

---------------------------------------------------------------------
-- CONFIG (+ save / load)
---------------------------------------------------------------------
local Config = {
	-- item ESP
	Enabled = true, Highlight = true, NameTag = true, CategoryTag = true, Distance = true,
	MaxDistance = 2000, TextSize = 14, FillTransparency = 60,
	ShowExplosive = true, ShowWeapon = true, ShowHealing = true, ShowCursed = true,
	ShowCurrency = true, ShowCustom = true, ShowOther = true,
	ScanMode = "Smart", ScanInterval = 10, ExtraNames = "", HiddenNames = "",

	-- alerts
	AlertEnabled = true, AlertNames = "C4", AlertSound = true, AlertDistance = 0,

	-- pickup
	InstantPrompt = false, AutoPickup = false, AutoPickupRange = 12, AutoPickupAlertOnly = false,
	AutoCollect = false, AutoCollectAlertOnly = true, AutoCollectReturn = true, AutoCollectRange = 1500,
	ExtendPrompts = false, PromptRange = 100,

	-- player ESP
	PlayerESP = false, PBox = true, PGlow = true, PName = true, PHealth = true, PDistance = true,
	PTeamCheck = false, PMaxDistance = 3000,

	-- movement
	SpeedOn = false, WalkSpeedVal = 50, JumpOn = false, JumpPowerVal = 100, InfJump = false,
	Noclip = false, Fly = false, FlySpeed = 80,

	-- HvH
	OrbitOn = false, OrbitMode = "Circle", OrbitSpeed = 2000, OrbitRadius = 8, OrbitHeight = 0,
	OrbitSmart = true, OrbitBreak = true, OrbitStuckTime = 3, OrbitBreakTime = 8,
	M1Method = "Auto", M1X = 75, M1Y = 45,
	OrbitFace = true, OrbitStableCam = true,
	OrbitTargetMode = "Closest", OrbitLock = true, OrbitTeamCheck = true, OrbitTarget = "", OrbitMaxDist = 1000,
	Whitelist = "", WhitelistFriends = true,
	OrbitWalk = true, OrbitEngage = 10, OrbitWalkSpeed = 60,
	OrbitAttack = false, OrbitAttackCPS = 12, HitLock = true, HitRange = 3.5, HitLead = 0.1,
	TargetHUD = true, TargetHL = true, NotifyKill = true,
	SpinOn = false, SpinSpeed = 1500,
	AntiFling = false, VoidSafe = true, VoidY = -500,
	PanicOn = false, PanicHP = 25, PanicHeight = 200,

	-- window
	DragSpeed = 65, LogoSize = 46, UIScalePct = 100, AutoSave = true,
	StatusNotify = true, NotifyDuration = 5,
	StreamerOn = false, StreamerAffects = "All", StreamerNick = "Player", JoinJobId = "",
}
local DEFAULTS = {}
for k, v in pairs(Config) do DEFAULTS[k] = v end
env.SynapseHvH_Config = Config

local FILE = "SynapseHvH_v13.json"

local function saveConfig()
	if not writefile then return false end
	local data = {}
	for k, v in pairs(Config) do
		local t = type(v)
		if t == "boolean" or t == "number" or t == "string" then data[k] = v end
	end
	return (pcall(function() writefile(FILE, HttpService:JSONEncode(data)) end))
end

local function loadConfig()
	if not (readfile and isfile) then return false end
	local ok, raw = pcall(function() if isfile(FILE) then return readfile(FILE) end end)
	if not ok or not raw then return false end
	local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
	if not ok2 or type(data) ~= "table" then return false end
	for k, v in pairs(data) do
		if Config[k] ~= nil and type(v) == type(Config[k]) then Config[k] = v end
	end
	return true
end

loadConfig()
-- risky toggles never start switched on
Config.Fly, Config.Noclip, Config.AutoCollect, Config.OrbitOn = false, false, false, false
Config.SpinOn, Config.OrbitAttack, Config.AntiFling, Config.PanicOn = false, false, false, false

local connections = {}
local running = true
local UI, Actions, Feat = {}, {}, {}

local function conn(sig, fn)
	local c = sig:Connect(fn)
	connections[#connections + 1] = c
	return c
end

---------------------------------------------------------------------
-- SHARED HELPERS + ITEM CATEGORIES
---------------------------------------------------------------------
local function parseList(str)
	local list = {}
	for w in string.gmatch(string.lower(str or ""), "[^,]+") do
		w = string.match(w, "^%s*(.-)%s*$")
		if w ~= "" then list[#list + 1] = w end
	end
	return list
end

local function nameHas(lname, list)
	for _, w in ipairs(list) do
		if string.find(lname, w, 1, true) then return true end
	end
	return false
end

local CATEGORIES = {
	{ id = "Explosive", label = "Explosives", words = { "c4", "bomb", "grenade", "mine", "dynamite", "tnt", "explosive" } },
	{ id = "Weapon", label = "Weapons", words = { "sword", "blade", "katana", "knife", "dagger", "gun", "pistol", "rifle", "bow", "spear", "axe", "weapon", "staff", "scythe" } },
	{ id = "Healing", label = "Healing", words = { "heal", "potion", "medkit", "bandage", "food", "ramen", "soda", "drink", "pill", "snack" } },
	{ id = "Cursed", label = "Cursed", words = { "cursed", "finger", "talisman", "charm", "relic", "orb", "scroll", "seal", "shard", "spirit" } },
	{ id = "Currency", label = "Currency", words = { "coin", "cash", "gold", "money", "gem", "yen", "token" } },
	{ id = "Custom", label = "Custom", words = {} },
	{ id = "Other", label = "Other", words = {} },
}
local CAT = {}
for _, c in ipairs(CATEGORIES) do CAT[c.id] = c end

-- item ESP is monochrome like the rest of the UI; alert items stand out in white
local WHITE, DIMW, ALERTC = Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 170, 170), Color3.fromRGB(255, 255, 255)
local PLAYERC = Color3.fromRGB(255, 255, 255)

local alertList = parseList(Config.AlertNames)
local extraList = parseList(Config.ExtraNames)
local hiddenList = parseList(Config.HiddenNames)

local function categorize(lname)
	if nameHas(lname, extraList) then return CAT.Custom end
	for _, c in ipairs(CATEGORIES) do
		if #c.words > 0 and nameHas(lname, c.words) then return c end
	end
	return CAT.Other
end

local function getGuiParent()
	local ok, result = pcall(function()
		if gethui then return gethui() end
		return game:GetService("CoreGui")
	end)
	if ok and result then return result end
	return player:WaitForChild("PlayerGui")
end

local function notify(title, text, isStatus)
	if isStatus and not Config.StatusNotify then return end
	if UI.toast then
		pcall(UI.toast, title, text)
		return
	end
	task.spawn(function()
		for _ = 1, 6 do
			local ok = pcall(function()
				StarterGui:SetCore("SendNotification", { Title = tostring(title), Text = tostring(text or ""), Duration = Config.NotifyDuration })
			end)
			if ok then return end
			task.wait(0.5)
		end
	end)
end

---------------------------------------------------------------------
-- GUI (Synapse v1.2 look: pure black & white, icon sidebar, cards)
---------------------------------------------------------------------
local C = {
	bg = Color3.fromRGB(4, 4, 4), card = Color3.fromRGB(10, 10, 10), head = Color3.fromRGB(18, 18, 18),
	field = Color3.fromRGB(14, 14, 14), stroke = Color3.fromRGB(44, 44, 44), text = Color3.fromRGB(235, 235, 235),
	dim = Color3.fromRGB(125, 125, 125), white = Color3.fromRGB(255, 255, 255), blue = Color3.fromRGB(90, 130, 255),
	icon = Color3.fromRGB(190, 190, 190),
}
local FONT = Enum.Font.Code

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end
local function stroke(o, col, th) return new("UIStroke", { Color = col or C.stroke, Thickness = th or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o) end
local function pad(o, p) new("UIPadding", { PaddingLeft = UDim.new(0, p), PaddingRight = UDim.new(0, p), PaddingTop = UDim.new(0, p), PaddingBottom = UDim.new(0, p) }, o) end
local function list(o, p) return new("UIListLayout", { Padding = UDim.new(0, p or 4), SortOrder = Enum.SortOrder.LayoutOrder }, o) end
local function label(parent, text, size, col, align)
	return new("TextLabel", { BackgroundTransparency = 1, Text = text, Font = FONT, TextSize = size or 12,
		TextColor3 = col or C.text, TextXAlignment = align or Enum.TextXAlignment.Left }, parent)
end

-- line icons drawn with frames (no asset ids needed) ------------------
local function newIcon(parent, kind, col)
	local ic = { fills = {}, strokes = {}, col = col or C.icon }
	ic.frame = new("Frame", { Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1 }, parent)
	local function part(x, y, w, h, mode, o)
		o = o or {}
		local f = new("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BorderSizePixel = 0,
			BackgroundColor3 = ic.col, BackgroundTransparency = (mode == "fill") and 0 or 1, Rotation = o.rot or 0 }, ic.frame)
		if o.r then corner(f, o.r) end
		if mode == "stroke" then table.insert(ic.strokes, stroke(f, ic.col, o.th or 1.5)) else table.insert(ic.fills, f) end
		return f
	end
	if kind == "home" then
		part(4, 4, 12, 12, "stroke", { rot = 45, r = 3 })
		part(8, 8, 4, 4, "fill", { rot = 45, r = 1 })
	elseif kind == "target" then
		part(3, 3, 14, 14, "stroke", { r = 100 })
		part(9, 9, 2, 2, "fill", { r = 1 })
		part(0, 9, 5, 2, "fill") part(15, 9, 5, 2, "fill") part(9, 0, 2, 5, "fill") part(9, 15, 2, 5, "fill")
	elseif kind == "eye" then
		part(1, 5, 18, 10, "stroke", { r = 100 })
		part(7, 7, 6, 6, "stroke", { r = 100 })
	elseif kind == "server" then
		part(2, 3, 16, 6, "stroke", { r = 2 })
		part(2, 11, 16, 6, "stroke", { r = 2 })
		part(5, 5.5, 2, 2, "fill", { r = 1 }) part(5, 13.5, 2, 2, "fill", { r = 1 })
	elseif kind == "person" then
		part(6, 1, 8, 8, "stroke", { r = 100 })
		part(3, 11, 14, 8, "stroke", { r = 6 })
	elseif kind == "ring" then
		part(2, 2, 16, 16, "stroke", { r = 100 })
		part(7, 7, 6, 6, "stroke", { r = 100 })
		part(9, 0, 2, 3, "fill") part(9, 17, 2, 3, "fill") part(0, 9, 3, 2, "fill") part(17, 9, 3, 2, "fill")
	elseif kind == "bell" then
		part(4, 2, 12, 11, "stroke", { r = 6 })
		part(2, 13, 16, 2, "fill", { r = 1 })
		part(8, 16, 4, 3, "fill", { r = 2 })
	elseif kind == "search" then
		part(2, 2, 11, 11, "stroke", { r = 100 })
		part(11, 14, 8, 2, "fill", { rot = 45, r = 1 })
	elseif kind == "chart" then
		part(3, 10, 4, 8, "fill", { r = 1 }) part(8, 5, 4, 13, "fill", { r = 1 }) part(13, 2, 4, 16, "fill", { r = 1 })
	elseif kind == "camera" then
		part(1, 5, 13, 10, "stroke", { r = 3 })
		part(15, 7, 4, 6, "stroke", { r = 1 })
	elseif kind == "move" then
		part(2, 9, 16, 2, "fill") part(9, 2, 2, 16, "fill")
		part(0, 8, 4, 4, "fill", { rot = 45 }) part(16, 8, 4, 4, "fill", { rot = 45 })
		part(8, 0, 4, 4, "fill", { rot = 45 }) part(8, 16, 4, 4, "fill", { rot = 45 })
	elseif kind == "clock" then
		part(2, 2, 16, 16, "stroke", { r = 100 })
		part(9.2, 5, 1.6, 6, "fill") part(9.2, 9.2, 5, 1.6, "fill")
	elseif kind == "key" then
		part(1, 6, 8, 8, "stroke", { r = 100 })
		part(9, 9.3, 10, 1.6, "fill") part(15, 10, 1.6, 4, "fill") part(18, 10, 1.6, 3, "fill")
	elseif kind == "shuffle" then
		part(2, 5, 16, 2, "fill", { rot = 25, r = 1 })
		part(2, 13, 16, 2, "fill", { rot = -25, r = 1 })
	elseif kind == "star" then
		part(7.5, 0, 5, 20, "fill", { r = 100 })
		part(0, 7.5, 20, 5, "fill", { r = 100 })
		part(8.5, 3, 3, 14, "fill", { rot = 45, r = 100 })
		part(8.5, 3, 3, 14, "fill", { rot = -45, r = 100 })
	elseif kind == "copy" then
		part(6, 6, 11, 11, "stroke", { r = 2 })
		part(2, 2, 11, 11, "stroke", { r = 2 })
	elseif kind == "resize" then
		part(1, 9, 18, 2, "fill", { rot = -45, r = 1 })
		part(8, 13, 10, 2, "fill", { rot = -45, r = 1 })
	elseif kind == "minus" then
		part(4, 9, 12, 2, "fill", { r = 1 })
	elseif kind == "close" then
		part(3, 9, 14, 2, "fill", { rot = 45, r = 1 })
		part(3, 9, 14, 2, "fill", { rot = -45, r = 1 })
	end
	function ic.color(c)
		ic.col = c
		for _, f in ipairs(ic.fills) do f.BackgroundColor3 = c end
		for _, s in ipairs(ic.strokes) do s.Color = c end
	end
	return ic
end

local guiParent = getGuiParent()
local oldGui = guiParent:FindFirstChild("SynapseHvH")
if oldGui then oldGui:Destroy() end
local gui = new("ScreenGui", { Name = "SynapseHvH", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, guiParent)

local WIN_W, WIN_H = 520, 430
local SIDE_W, TOP_H, FOOT_H = 46, 44, 20
local win = new("Frame", { Size = UDim2.fromOffset(WIN_W, WIN_H), AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = C.bg, BorderSizePixel = 0, ClipsDescendants = false }, gui)
corner(win, 14)
stroke(win, Color3.fromRGB(70, 70, 70), 1.5)
local uiscale = new("UIScale", {}, win)
UI.main = win

local function rescale()
	local vp = gui.AbsoluteSize
	if vp.X <= 0 or vp.Y <= 0 then return end
	local s = math.min(vp.X * 0.92 / WIN_W, vp.Y * 0.90 / WIN_H) * (Config.UIScalePct / 100)
	uiscale.Scale = math.clamp(s, 0.35, 1.8)
end
rescale()
conn(gui:GetPropertyChangedSignal("AbsoluteSize"), rescale)

local function makeDraggable(handle, target, scaled, onClick)
	local dragging, startPos, startInput, moved = false, nil, nil, 0
	conn(handle.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startInput, startPos = true, 0, i.Position, target.Position
		end
	end)
	conn(UserInputService.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = (i.Position - startInput) * (Config.DragSpeed / 100)
			moved = math.max(moved, d.Magnitude)
			if scaled then d = d / math.max(uiscale.Scale, 0.01) end
			target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	conn(UserInputService.InputEnded, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			if onClick and moved < 6 then onClick() end
		end
	end)
end

-- sidebar -------------------------------------------------------------
local side = new("Frame", { Size = UDim2.new(0, SIDE_W, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0 }, win)
new("Frame", { Size = UDim2.new(0, 1, 1, -24), Position = UDim2.new(1, -1, 0, 12), BackgroundColor3 = C.stroke, BorderSizePixel = 0 }, side)
do
	local ic = newIcon(side, "star", C.white)
	ic.frame.Position = UDim2.fromOffset(13, 12)
end
local tabList = new("Frame", { Size = UDim2.new(1, 0, 1, -60), Position = UDim2.fromOffset(0, 52), BackgroundTransparency = 1 }, side)
list(tabList, 8).HorizontalAlignment = Enum.HorizontalAlignment.Center

-- top bar -------------------------------------------------------------
local TOP_W = WIN_W - SIDE_W
local top = new("Frame", { Size = UDim2.new(1, -SIDE_W, 0, TOP_H), Position = UDim2.fromOffset(SIDE_W, 0), BackgroundTransparency = 1, Active = true }, win)
local pageTitle = label(top, "Home", 12, C.white)
pageTitle.Position = UDim2.fromOffset(14, 8)
pageTitle.Size = UDim2.fromOffset(190, 14)
local pageSub = label(top, "Overview & Stats", 10, C.dim)
pageSub.Position = UDim2.fromOffset(14, 24)
pageSub.Size = UDim2.fromOffset(190, 12)
new("Frame", { Size = UDim2.new(1, -16, 0, 1), Position = UDim2.new(0, 8, 1, -1), BackgroundColor3 = C.stroke, BorderSizePixel = 0 }, top)
makeDraggable(top, win, true)

local searchWrap = new("Frame", { Size = UDim2.fromOffset(124, 26), Position = UDim2.fromOffset(TOP_W - 262, 9), BackgroundColor3 = C.field, BorderSizePixel = 0 }, top)
corner(searchWrap, 13)
stroke(searchWrap)
do
	local ic = newIcon(searchWrap, "search", C.dim)
	ic.frame.Position = UDim2.fromOffset(8, 3)
	local s = new("UIScale", { Scale = 0.8 }, ic.frame)
end
local searchBox = new("TextBox", { Size = UDim2.new(1, -34, 1, 0), Position = UDim2.fromOffset(28, 0), BackgroundTransparency = 1,
	Text = "", PlaceholderText = "Search", PlaceholderColor3 = C.dim, Font = FONT, TextSize = 11, TextColor3 = C.text,
	ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left }, searchWrap)

local function topBtn(xFromRight, kind)
	local b = new("TextButton", { Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(TOP_W - xFromRight, 10), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, top)
	local ic = newIcon(b, kind, C.icon)
	ic.frame.Position = UDim2.fromOffset(2, 2)
	return b, ic
end
local bellBtn = topBtn(120, "bell")
local minBtn = topBtn(92, "minus")
local moveBtn = topBtn(64, "move")
local closeBtn = topBtn(34, "close")
makeDraggable(moveBtn, win, true)

-- bell badge + notification list
local badge = new("Frame", { Size = UDim2.fromOffset(13, 13), Position = UDim2.fromOffset(13, 0), BackgroundColor3 = C.white, BorderSizePixel = 0, Visible = false, ZIndex = 5 }, bellBtn)
corner(badge, 7)
local badgeTxt = label(badge, "0", 9, C.bg, Enum.TextXAlignment.Center)
badgeTxt.Size = UDim2.fromScale(1, 1)
badgeTxt.Font = Enum.Font.GothamBold
badgeTxt.ZIndex = 6

local notifLog, unread = {}, 0
local notifPanel = new("Frame", { Size = UDim2.fromOffset(230, 180), Position = UDim2.fromOffset(WIN_W - 250, TOP_H + 4), BackgroundColor3 = C.bg, BorderSizePixel = 0, Visible = false, ZIndex = 30 }, win)
corner(notifPanel, 10)
stroke(notifPanel, Color3.fromRGB(80, 80, 80))
local npTitle = label(notifPanel, "Notifications", 12, C.white)
npTitle.Position = UDim2.fromOffset(10, 6)
npTitle.Size = UDim2.fromOffset(120, 16)
npTitle.ZIndex = 31
local npClear = new("TextButton", { Size = UDim2.fromOffset(46, 18), Position = UDim2.new(1, -54, 0, 6), BackgroundTransparency = 1, Text = "clear", Font = FONT, TextSize = 11, TextColor3 = C.dim, ZIndex = 31 }, notifPanel)
local npList = new("ScrollingFrame", { Size = UDim2.new(1, -12, 1, -34), Position = UDim2.fromOffset(6, 28), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 31 }, notifPanel)
list(npList, 4)

local function refreshBadge()
	badge.Visible = unread > 0
	badgeTxt.Text = tostring(math.min(unread, 99))
end
local function refreshNotif()
	for _, c in ipairs(npList:GetChildren()) do if c:IsA("TextLabel") then c:Destroy() end end
	if #notifLog == 0 then
		local e = label(npList, "Nothing yet", 11, C.dim)
		e.Size = UDim2.new(1, 0, 0, 16)
		e.ZIndex = 32
	end
	for i = 1, math.min(#notifLog, 12) do
		local n = notifLog[i]
		local l = label(npList, n.t .. " - " .. n.x, 10, C.text)
		l.Size = UDim2.new(1, 0, 0, 28)
		l.TextWrapped = true
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.ZIndex = 32
		l.LayoutOrder = i
	end
end
conn(bellBtn.MouseButton1Click, function()
	notifPanel.Visible = not notifPanel.Visible
	if notifPanel.Visible then
		unread = 0
		refreshBadge()
		refreshNotif()
	end
end)
conn(npClear.MouseButton1Click, function()
	notifLog = {}
	unread = 0
	refreshBadge()
	refreshNotif()
end)

-- footer: Project Synapse ... + copy icon (copies the Job ID)
local footer = new("Frame", { Size = UDim2.new(1, -SIDE_W - 40, 0, FOOT_H), Position = UDim2.new(0, SIDE_W, 1, -FOOT_H), BackgroundTransparency = 1 }, win)
do
	local fl = new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, footer)
	local ft = label(footer, "Project Synapse v1.2  |  JJS", 10, C.blue, Enum.TextXAlignment.Center)
	ft.Size = UDim2.fromOffset(0, FOOT_H)
	ft.AutomaticSize = Enum.AutomaticSize.X
	local cb = new("TextButton", { Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, Text = "", LayoutOrder = 2 }, footer)
	local ic = newIcon(cb, "copy", C.blue)
	new("UIScale", { Scale = 0.7 }, ic.frame)
	conn(cb.MouseButton1Click, function()
		local ok = pcall(function() setclipboard(game.JobId) end)
		notify("Job ID", ok and "Copied to clipboard" or "No clipboard function", true)
	end)
end

-- resize handle (bottom-right): drag to make the window bigger / smaller
do
	local rz = new("TextButton", { Size = UDim2.fromOffset(20, 20), Position = UDim2.new(1, -22, 1, -22), BackgroundTransparency = 1, Text = "" }, win)
	local ic = newIcon(rz, "resize", C.dim)
	new("UIScale", { Scale = 0.7 }, ic.frame)
	local drag, sx, spct, sw = false, 0, 100, 1
	conn(rz.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			drag, sx, spct, sw = true, i.Position.X, Config.UIScalePct, math.max(win.AbsoluteSize.X, 50)
		end
	end)
	conn(UserInputService.InputChanged, function(i)
		if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			Config.UIScalePct = math.clamp(math.floor(spct * (1 + (i.Position.X - sx) / sw * 1.6)), 50, 160)
			rescale()
		end
	end)
	conn(UserInputService.InputEnded, function(i)
		if drag and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			drag = false
			if UI.syncAll then UI.syncAll() end
		end
	end)
end

local content = new("Frame", { Size = UDim2.new(1, -SIDE_W, 1, -TOP_H - FOOT_H - 2), Position = UDim2.fromOffset(SIDE_W, TOP_H + 2), BackgroundTransparency = 1 }, win)

-- pages ---------------------------------------------------------------
local pages, rows, syncers, toggleKeys = {}, {}, {}, {}
local current

local function openPage(id)
	current = id
	for k, p in pairs(pages) do
		p.frame.Visible = (k == id)
		p.stroke.Enabled = (k == id)
		p.ic.color((k == id) and C.white or C.icon)
	end
	pageTitle.Text = pages[id].title
	pageSub.Text = pages[id].sub
	searchBox.Text = ""
end

local function addPage(id, iconKind, title, sub)
	local page = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, content)
	local cols = {}
	for n = 1, 2 do
		local sf = new("ScrollingFrame", { Size = UDim2.new(0.5, -9, 1, 0), Position = UDim2.new(n == 1 and 0 or 0.5, n == 1 and 8 or 3, 0, 0),
			BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y }, page)
		list(sf, 6)
		cols[n] = sf
	end
	local b = new("TextButton", { Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, tabList)
	corner(b, 9)
	local st = stroke(b, C.white, 1.8)
	st.Enabled = false
	local ic = newIcon(b, iconKind, C.icon)
	ic.frame.Position = UDim2.fromOffset(7, 7)
	pages[id] = { frame = page, cols = cols, title = title, sub = sub, stroke = st, ic = ic }
	rows[id] = {}
	conn(b.MouseButton1Click, function() openPage(id) end)
end

-- card: header bar (icon + title + chevron) with the body below
local function section(pgId, col, title, iconKind, open)
	local card = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C.card, BorderSizePixel = 0 }, pages[pgId].cols[col])
	corner(card, 9)
	stroke(card)
	list(card, 2)
	pad(card, 4)
	local head = new("TextButton", { Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = C.head, Text = "", AutoButtonColor = false, LayoutOrder = 1 }, card)
	corner(head, 7)
	stroke(head, Color3.fromRGB(52, 52, 52))
	local ic = newIcon(head, iconKind or "ring", C.white)
	ic.frame.Position = UDim2.fromOffset(8, 4)
	new("UIScale", { Scale = 0.9 }, ic.frame)
	local t = label(head, title, 12, C.white)
	t.Position = UDim2.fromOffset(34, 0)
	t.Size = UDim2.new(1, -60, 1, 0)
	t.TextTruncate = Enum.TextTruncate.AtEnd
	local chev = label(head, "v", 11, C.dim, Enum.TextXAlignment.Center)
	chev.Position = UDim2.new(1, -26, 0, 0)
	chev.Size = UDim2.fromOffset(20, 28)
	local body = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2 }, card)
	list(body, 4)
	pad(body, 4)
	body:SetAttribute("pg", pgId)
	local isOpen = open ~= false
	body.Visible = isOpen
	chev.Text = isOpen and "v" or ">"
	conn(head.MouseButton1Click, function()
		isOpen = not isOpen
		body.Visible = isOpen
		chev.Text = isOpen and "v" or ">"
	end)
	return body
end

local function reg(body, frame, text)
	local id = body:GetAttribute("pg")
	if id and rows[id] then table.insert(rows[id], { frame = frame, text = string.lower(text) }) end
end

local function enabledCount()
	local n = 0
	for _, k in ipairs(toggleKeys) do if Config[k] then n = n + 1 end end
	return n
end

-- checkbox row (box on the left, like "Enabled" in the reference)
local function toggle(body, text, key, cb)
	local row = new("TextButton", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, body)
	local box = new("Frame", { Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(2, 5), BackgroundColor3 = C.bg, BorderSizePixel = 0 }, row)
	corner(box, 4)
	stroke(box, C.dim)
	local fill = new("Frame", { Size = UDim2.fromOffset(8, 8), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = C.white, BorderSizePixel = 0, Visible = Config[key] }, box)
	corner(fill, 2)
	local l = label(row, text, 11, C.text)
	l.Position = UDim2.fromOffset(24, 0)
	l.Size = UDim2.new(1, -26, 1, 0)
	l.TextTruncate = Enum.TextTruncate.AtEnd
	table.insert(toggleKeys, key)
	table.insert(syncers, function() fill.Visible = Config[key] end)
	conn(row.MouseButton1Click, function()
		Config[key] = not Config[key]
		fill.Visible = Config[key]
		if cb then task.spawn(cb, Config[key]) end
	end)
	reg(body, row, text)
	return function(v)
		Config[key] = v
		fill.Visible = v
		if cb then task.spawn(cb, v) end
	end
end

-- pill button (optionally with an icon on the left)
local function button(body, text, cb, iconKind)
	local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = C.field, Text = text, Font = FONT, TextSize = 11,
		TextColor3 = C.text, AutoButtonColor = true, BorderSizePixel = 0 }, body)
	corner(b, 13)
	stroke(b, Color3.fromRGB(52, 52, 52))
	if iconKind then
		local ic = newIcon(b, iconKind, C.white)
		ic.frame.Position = UDim2.fromOffset(10, 3)
		new("UIScale", { Scale = 0.8 }, ic.frame)
	end
	conn(b.MouseButton1Click, function() if cb then task.spawn(cb, b) end end)
	reg(body, b, text)
	return b
end

local function flash(b, msg, orig)
	b.Text = msg
	task.delay(1.3, function() if b.Parent then b.Text = orig end end)
end

-- dropdown-style field: label on top, current value below (tap = next option)
local function cycle(body, text, key, options, cb)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1 }, body)
	local l = label(row, text, 11, C.text)
	l.Size = UDim2.new(1, 0, 0, 16)
	l.TextTruncate = Enum.TextTruncate.AtEnd
	local f = new("TextButton", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 18), BackgroundColor3 = C.field, Text = "", AutoButtonColor = false, BorderSizePixel = 0 }, row)
	corner(f, 7)
	stroke(f)
	local v = label(f, tostring(Config[key]), 11, C.text)
	v.Position = UDim2.fromOffset(9, 0)
	v.Size = UDim2.new(1, -30, 1, 0)
	v.TextTruncate = Enum.TextTruncate.AtEnd
	local ch = label(f, "v", 10, C.dim, Enum.TextXAlignment.Center)
	ch.Position = UDim2.new(1, -22, 0, 0)
	ch.Size = UDim2.fromOffset(18, 24)
	table.insert(syncers, function() v.Text = tostring(Config[key]) end)
	conn(f.MouseButton1Click, function()
		local idx = table.find(options, Config[key]) or 0
		Config[key] = options[idx % #options + 1]
		v.Text = tostring(Config[key])
		if cb then cb(Config[key]) end
	end)
	reg(body, row, text)
end

local function slider(body, text, key, min, max, cb, zeroText)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1 }, body)
	local l = label(row, text, 11, C.text)
	l.Size = UDim2.new(1, -56, 0, 16)
	l.TextTruncate = Enum.TextTruncate.AtEnd
	local v = label(row, "", 11, C.dim, Enum.TextXAlignment.Right)
	v.Size = UDim2.new(0, 56, 0, 16)
	v.Position = UDim2.new(1, -56, 0, 0)
	local bar = new("Frame", { Size = UDim2.new(1, -4, 0, 4), Position = UDim2.fromOffset(2, 24), BackgroundColor3 = Color3.fromRGB(35, 35, 35), BorderSizePixel = 0 }, row)
	corner(bar, 2)
	local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.white, BorderSizePixel = 0 }, bar)
	corner(fill, 2)
	local knob = new("Frame", { Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = C.white, BorderSizePixel = 0 }, bar)
	corner(knob, 5)
	local function show()
		local a = math.clamp((Config[key] - min) / (max - min), 0, 1)
		fill.Size = UDim2.fromScale(a, 1)
		knob.Position = UDim2.new(a, 0, 0.5, 0)
		v.Text = (Config[key] == 0 and zeroText) or tostring(Config[key])
	end
	show()
	table.insert(syncers, show)
	local hit = new("TextButton", { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 14), BackgroundTransparency = 1, Text = "" }, row)
	local drag = false
	local function setFrom(x)
		local a = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
		local val = min + (max - min) * a
		if max - min >= 20 then val = math.floor(val + 0.5) else val = math.floor(val * 10 + 0.5) / 10 end
		Config[key] = val
		show()
		if cb then cb(val) end
	end
	conn(hit.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			drag = true
			setFrom(i.Position.X)
		end
	end)
	conn(UserInputService.InputChanged, function(i)
		if drag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then setFrom(i.Position.X) end
	end)
	conn(UserInputService.InputEnded, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then drag = false end
	end)
	reg(body, row, text)
end

local function input(body, text, key, placeholder, cb)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1 }, body)
	local l = label(row, text, 11, C.text)
	l.Size = UDim2.new(1, 0, 0, 16)
	l.TextTruncate = Enum.TextTruncate.AtEnd
	local tb = new("TextBox", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 18), BackgroundColor3 = C.field, Text = Config[key],
		PlaceholderText = placeholder or "", PlaceholderColor3 = C.dim, Font = FONT, TextSize = 11, TextColor3 = C.text,
		ClearTextOnFocus = false, BorderSizePixel = 0, TextXAlignment = Enum.TextXAlignment.Left }, row)
	corner(tb, 7)
	stroke(tb)
	pad(tb, 8)
	table.insert(syncers, function() tb.Text = Config[key] end)
	conn(tb.FocusLost, function()
		Config[key] = tb.Text
		if cb then cb(tb.Text) end
	end)
	reg(body, row, text)
end

local function info(body, text, col)
	local l = label(body, text, 11, col or C.dim)
	l.Size = UDim2.new(1, 0, 0, 16)
	l.TextTruncate = Enum.TextTruncate.AtEnd
	return l
end

-- "----- Title -----" divider
local function divider(body, text)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1 }, body)
	new("Frame", { Size = UDim2.new(0.5, -46, 0, 1), Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = C.stroke, BorderSizePixel = 0 }, row)
	local r = new("Frame", { Size = UDim2.new(0.5, -46, 0, 1), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0.5, 0), BackgroundColor3 = C.stroke, BorderSizePixel = 0 }, row)
	local l = label(row, text, 10, C.dim, Enum.TextXAlignment.Center)
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.5)
	l.Size = UDim2.fromOffset(88, 16)
end

-- tabs inside a card (icon + text, white underline on the active one); returns one content frame per tab
local function tabbed(body, defs)
	local bar = new("Frame", { Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, LayoutOrder = 1 }, body)
	new("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.stroke, BorderSizePixel = 0, LayoutOrder = 2 }, body)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder }, bar)
	local contents, btns = {}, {}
	local function pick(n)
		for i, c in ipairs(contents) do c.Visible = (i == n) end
		for i, b in ipairs(btns) do
			b.line.Visible = (i == n)
			b.txt.TextColor3 = (i == n) and C.white or C.dim
			b.ic.color((i == n) and C.white or C.dim)
		end
	end
	for i, d in ipairs(defs) do
		local b = new("TextButton", { Size = UDim2.new(1 / #defs, 0, 1, 0), BackgroundTransparency = 1, Text = "", LayoutOrder = i }, bar)
		local ic = newIcon(b, d[2], C.dim)
		ic.frame.Position = UDim2.fromOffset(4, 7)
		new("UIScale", { Scale = 0.7 }, ic.frame)
		local t = label(b, d[1], 10, C.dim)
		t.Position = UDim2.fromOffset(22, 0)
		t.Size = UDim2.new(1, -22, 1, 0)
		t.TextTruncate = Enum.TextTruncate.AtEnd
		local line = new("Frame", { Size = UDim2.new(1, -4, 0, 2), Position = UDim2.new(0, 2, 1, -2), BackgroundColor3 = C.white, BorderSizePixel = 0, Visible = false }, b)
		btns[i] = { txt = t, ic = ic, line = line }
		local c = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3, Visible = false }, body)
		list(c, 4)
		c:SetAttribute("pg", body:GetAttribute("pg"))
		contents[i] = c
		conn(b.MouseButton1Click, function() pick(i) end)
	end
	pick(1)
	return contents
end

local function applySync()
	for _, f in ipairs(syncers) do pcall(f) end
	rescale()
	if UI.applyLogo then pcall(UI.applyLogo) end
	if UI.applyName then pcall(UI.applyName) end
end
UI.syncAll = function() for _, f in ipairs(syncers) do pcall(f) end end

conn(searchBox:GetPropertyChangedSignal("Text"), function()
	local q = string.lower(searchBox.Text)
	for _, r in ipairs(rows[current] or {}) do r.frame.Visible = (q == "" or string.find(r.text, q, 1, true) ~= nil) end
end)

-- toast cards (bottom-right) + notification log (bell)
local toastHolder = new("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(250, 220), BackgroundTransparency = 1 }, gui)
local tl = list(toastHolder, 6)
tl.VerticalAlignment = Enum.VerticalAlignment.Bottom
tl.HorizontalAlignment = Enum.HorizontalAlignment.Right
local toastN = 0
function UI.toast(title, text)
	table.insert(notifLog, 1, { t = tostring(title), x = tostring(text or "") })
	if #notifLog > 20 then table.remove(notifLog) end
	if not notifPanel.Visible then
		unread = unread + 1
		refreshBadge()
	else
		refreshNotif()
	end
	toastN = toastN + 1
	local card = new("Frame", { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.bg, BorderSizePixel = 0, LayoutOrder = toastN }, toastHolder)
	corner(card, 8)
	stroke(card, Color3.fromRGB(80, 80, 80))
	local a = label(card, tostring(title), 12, C.white)
	a.Position = UDim2.fromOffset(10, 4)
	a.Size = UDim2.new(1, -20, 0, 18)
	a.TextTruncate = Enum.TextTruncate.AtEnd
	local b = label(card, tostring(text or ""), 10, C.dim)
	b.Position = UDim2.fromOffset(10, 23)
	b.Size = UDim2.new(1, -20, 0, 16)
	b.TextTruncate = Enum.TextTruncate.AtEnd
	task.delay(math.max(Config.NotifyDuration, 2), function() if card.Parent then card:Destroy() end end)
	local kids = {}
	for _, k in ipairs(toastHolder:GetChildren()) do if k:IsA("Frame") then kids[#kids + 1] = k end end
	table.sort(kids, function(x, y) return x.LayoutOrder < y.LayoutOrder end)
	while #kids > 3 do
		kids[1]:Destroy()
		table.remove(kids, 1)
	end
end

-- target HUD (bottom centre, draggable)
local hud = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -30), Size = UDim2.fromOffset(240, 46),
	BackgroundColor3 = C.bg, BackgroundTransparency = 0.1, BorderSizePixel = 0, Visible = false, Active = true }, gui)
corner(hud, 10)
stroke(hud, Color3.fromRGB(80, 80, 80))
local hudName = label(hud, "", 12, C.white)
hudName.Position = UDim2.fromOffset(10, 4)
hudName.Size = UDim2.new(1, -20, 0, 18)
hudName.TextTruncate = Enum.TextTruncate.AtEnd
local hudBg = new("Frame", { Size = UDim2.new(1, -20, 0, 8), Position = UDim2.fromOffset(10, 28), BackgroundColor3 = Color3.fromRGB(35, 35, 35), BorderSizePixel = 0 }, hud)
corner(hudBg, 4)
local hudFill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.white, BorderSizePixel = 0 }, hudBg)
corner(hudFill, 4)
makeDraggable(hud, hud, false)
function UI.targetHud(name, hp, mhp, kills)
	if not name or not Config.TargetHUD then
		hud.Visible = false
		return
	end
	hud.Visible = true
	hudName.Text = tostring(name) .. "  |  HP " .. math.floor(hp) .. "/" .. math.floor(mhp) .. "  |  kills " .. tostring(kills or 0)
	hudFill.Size = UDim2.fromScale(math.clamp(hp / math.max(mhp, 1), 0, 1), 1)
end

-- pages
addPage("home", "home", "Home", "Overview & Stats")
addPage("hvh", "target", "HvH", "Orbit & combat")
addPage("esp", "eye", "ESP", "Players & items")
addPage("items", "server", "Items", "Alerts & pickup")
addPage("move", "person", "Movement", "Speed, fly, noclip")
addPage("settings", "ring", "Settings", "Window & config")

-- HOME ----------------------------------------------------------------
do
	local w = section("home", 1, "Welcome Back", "home")
	local avRow = new("Frame", { Size = UDim2.new(1, 0, 0, 66), BackgroundTransparency = 1 }, w)
	local av = new("ImageLabel", { Size = UDim2.fromOffset(64, 64), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), BackgroundTransparency = 1, Image = "" }, avRow)
	task.spawn(function()
		local ok, img = pcall(function() return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size150x150) end)
		if ok and img then av.Image = img end
	end)
	local t = label(w, "Synapse v1.2", 17, C.white)
	t.Size = UDim2.new(1, 0, 0, 22)
	t.Font = Enum.Font.GothamBold
	local hr = tonumber(os.date("%H"))
	local greetWord = hr < 12 and "Good morning" or (hr < 18 and "Good afternoon" or "Good evening")
	local greetLbl = info(w, "", C.text)
	function UI.applyName()
		local nm = (Config.StreamerOn and Config.StreamerNick ~= "") and Config.StreamerNick or (player.DisplayName .. " (@" .. player.Name .. ")")
		greetLbl.Text = greetWord .. ", " .. nm
	end
	UI.applyName()
	info(w, "Made by you. Based on Vatom Hub V2.1")
	info(w, "Thanks for using Synapse!")
	divider(w, "Quick Access")
	local qr = new("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1 }, w)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, qr)
	local function qbtn(text, kind, pg)
		local b = new("TextButton", { Size = UDim2.new(0.5, -3, 1, 0), BackgroundColor3 = C.field, Text = text, Font = FONT, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.text, AutoButtonColor = true, BorderSizePixel = 0 }, qr)
		new("UIPadding", { PaddingLeft = UDim.new(0, 38) }, b)
		corner(b, 13)
		stroke(b, Color3.fromRGB(52, 52, 52))
		local ic = newIcon(b, kind, C.white)
		ic.frame.Position = UDim2.fromOffset(12, 3)
		new("UIScale", { Scale = 0.8 }, ic.frame)
		conn(b.MouseButton1Click, function() openPage(pg) end)
	end
	qbtn("Visuals", "eye", "esp")
	qbtn("Settings", "ring", "settings")

	local s = section("home", 1, "Streamer Mode", "camera")
	toggle(s, "Enabled", "StreamerOn", function() if UI.applyName then UI.applyName() end end)
	cycle(s, "Affects", "StreamerAffects", { "All", "Only You" })
	input(s, "Nickname", "StreamerNick", "shown instead of your name", function() if UI.applyName then UI.applyName() end end)

	local o = section("home", 2, "Overview", "chart")
	local tabs = tabbed(o, { { "Session", "clock" }, { "License", "key" }, { "Usage", "chart" } })
	local banner = new("ImageLabel", { Size = UDim2.new(1, 0, 0, 84), BackgroundColor3 = C.field, BorderSizePixel = 0,
		Image = "rbxthumb://type=GameIcon&id=" .. tostring(game.GameId) .. "&w=150&h=150", ScaleType = Enum.ScaleType.Crop }, tabs[1])
	corner(banner, 6)
	local gl = label(tabs[1], "Jujutsu Shenanigans", 13, C.white)
	gl.Size = UDim2.new(1, 0, 0, 18)
	gl.Font = Enum.Font.GothamBold
	gl.TextTruncate = Enum.TextTruncate.AtEnd
	task.spawn(function()
		local ok, pi = pcall(function() return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId) end)
		if ok and pi and pi.Name then gl.Text = pi.Name end
	end)
	info(tabs[1], "Build:  v1.2", C.text)
	divider(tabs[1], "This Session")
	UI.ov = {}
	UI.ov.lt = info(tabs[1], "", C.text)
	UI.ov.st = info(tabs[1], "", C.text)
	UI.ov.sp = info(tabs[1], "", C.text)
	UI.ov.en = info(tabs[1], "", C.text)
	UI.ov.kd = info(tabs[1], "", C.text)
	info(tabs[2], "Plan:  Free", C.text)
	info(tabs[2], "Key:   not required", C.text)
	info(tabs[2], "Status: active", C.text)
	UI.ov.fp = info(tabs[3], "", C.text)
	UI.ov.it = info(tabs[3], "", C.text)
	info(tabs[3], "Config saves on close", C.dim)

	local sv = section("home", 2, "Server", "server")
	local stabs = tabbed(sv, { { "Actions", "ring" }, { "Server-Hop", "shuffle" } })
	button(stabs[1], "Rejoin", function(b) flash(b, "Rejoining...", "Rejoin") Feat.rejoin() end)
	button(stabs[1], "Copy Job ID", function(b)
		local ok = pcall(function() setclipboard(game.JobId) end)
		flash(b, ok and "Copied!" or "No clipboard", "Copy Job ID")
	end)
	button(stabs[2], "Server-Hop", function(b) flash(b, "Hopping...", "Server-Hop") Feat.hop() end)
	input(stabs[2], "Join Job ID", "JoinJobId", "paste a Job ID...")
	button(stabs[2], "Join this Job ID", function(b)
		local id = string.gsub(Config.JoinJobId or "", "%s", "")
		if id == "" then flash(b, "Type a Job ID", "Join this Job ID") return end
		flash(b, "Joining...", "Join this Job ID")
		pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, id, player) end)
	end)
end

-- HVH -----------------------------------------------------------------
do
	local o = section("hvh", 1, "Orbit", "target")
	UI.orbitInfo = info(o, "Orbit off", C.white)
	UI.setOrbit = toggle(o, "Orbit target", "OrbitOn", function(v) notify("Orbit", v and "ON" or "OFF", true) end)
	cycle(o, "Mode", "OrbitMode", { "Circle", "Behind", "Random", "Vertical" })
	slider(o, "Speed (deg/s)", "OrbitSpeed", 100, 20000)
	slider(o, "Radius", "OrbitRadius", 2, 40)
	slider(o, "Height", "OrbitHeight", -10, 20)
	toggle(o, "Face target", "OrbitFace")
	toggle(o, "Stable camera", "OrbitStableCam")
	toggle(o, "Smart orbit (avoid walls)", "OrbitSmart")

	local t = section("hvh", 1, "Target", "person")
	cycle(t, "Target mode", "OrbitTargetMode", { "Closest", "Lowest HP" })
	toggle(t, "Lock until dead", "OrbitLock")
	toggle(t, "Skip teammates", "OrbitTeamCheck")
	input(t, "Target name (empty = auto)", "OrbitTarget", "player name...")
	input(t, "Whitelist (never target)", "Whitelist", "names, comma separated...")
	toggle(t, "Whitelist friends", "WhitelistFriends")
	button(t, "Next target", function(b) flash(b, Feat.nextTarget() and "Switched!" or "No target", "Next target") end)
	toggle(t, "Walk to next target", "OrbitWalk")
	slider(t, "Engage distance", "OrbitEngage", 4, 40)
	slider(t, "Walk speed to target", "OrbitWalkSpeed", 16, 200)
	toggle(t, "Target HUD", "TargetHUD")
	toggle(t, "Target highlight", "TargetHL")

	local c = section("hvh", 2, "Combat", "ring")
	toggle(c, "Auto attack (M1)", "OrbitAttack")
	slider(c, "Attack speed /s", "OrbitAttackCPS", 1, 30)
	toggle(c, "Hit lock (melee range + aim)", "HitLock")
	slider(c, "Hit range", "HitRange", 2, 8)
	toggle(c, "Break walls when stuck", "OrbitBreak")
	slider(c, "Stuck after (s)", "OrbitStuckTime", 1, 10)
	slider(c, "Give up breaking (s)", "OrbitBreakTime", 3, 20)
	cycle(c, "M1 method", "M1Method", { "Auto", "Screen Button", "All Methods" })
	slider(c, "Button X %", "M1X", 5, 95)
	slider(c, "Button Y %", "M1Y", 5, 95)
	toggle(c, "Notify when target dies", "NotifyKill")

	local s = section("hvh", 2, "Safety & Spin", "shuffle")
	toggle(s, "Spin self", "SpinOn")
	slider(s, "Spin speed", "SpinSpeed", 100, 3000)
	toggle(s, "Anti fling", "AntiFling")
	toggle(s, "Void safe", "VoidSafe")
	toggle(s, "Panic escape (low HP)", "PanicOn")
	slider(s, "Panic below HP %", "PanicHP", 5, 90)
	slider(s, "Escape height", "PanicHeight", 50, 500)
	button(s, "PANIC - everything off", function(b) Feat.panic() flash(b, "Done!", "PANIC - everything off") end)
end

-- ESP -----------------------------------------------------------------
do
	local p = section("esp", 1, "Players", "eye")
	toggle(p, "Player ESP", "PlayerESP")
	toggle(p, "Outline", "PBox")
	toggle(p, "Glow fill", "PGlow")
	toggle(p, "Name", "PName")
	toggle(p, "Health", "PHealth")
	toggle(p, "Distance", "PDistance")
	toggle(p, "Hide teammates", "PTeamCheck")
	slider(p, "Max distance", "PMaxDistance", 100, 5000)

	local i = section("esp", 2, "Item ESP", "server")
	UI.setEnabled = toggle(i, "Item ESP", "Enabled")
	toggle(i, "Highlight glow", "Highlight")
	toggle(i, "Name tag", "NameTag")
	toggle(i, "Category tag", "CategoryTag")
	toggle(i, "Distance", "Distance")
	slider(i, "Max distance", "MaxDistance", 100, 5000)
	slider(i, "Text size", "TextSize", 10, 24)
	slider(i, "Fill transparency", "FillTransparency", 0, 100)
end

-- ITEMS ---------------------------------------------------------------
do
	local c = section("items", 1, "Categories", "server")
	for _, cat in ipairs(CATEGORIES) do toggle(c, "Show " .. cat.label, "Show" .. cat.id) end

	local d = section("items", 1, "Detection", "search", false)
	cycle(d, "Scan mode", "ScanMode", { "Smart", "Pickups", "Aggressive" }, function() Actions.rescan() end)
	slider(d, "Rescan every (s)", "ScanInterval", 3, 30)
	input(d, "Extra item names", "ExtraNames", "comma separated", function() Actions.reapply() end)
	input(d, "Hidden names", "HiddenNames", "never show these", function() Actions.reapply() end)
	button(d, "Rescan map", function(b) Actions.rescan() flash(b, "Scanning...", "Rescan map") end)

	local a = section("items", 2, "Alerts", "bell")
	toggle(a, "Notify when item appears", "AlertEnabled")
	input(a, "Alert item names", "AlertNames", "C4, another item...", function() Actions.reapply() end)
	toggle(a, "Alert sound", "AlertSound")
	slider(a, "Only within (studs)", "AlertDistance", 0, 5000, nil, "any")
	UI.alertInfo = info(a, "Alert items on map: 0")
	button(a, "Re-alert existing", function(b) Actions.realert() flash(b, "Done!", "Re-alert existing") end)

	local p = section("items", 2, "Pickup", "move")
	toggle(p, "Instant prompt (no hold)", "InstantPrompt", function(v) if not v then Actions.restoreHold() end end)
	toggle(p, "Auto pickup", "AutoPickup")
	slider(p, "Pickup range", "AutoPickupRange", 3, 60)
	toggle(p, "Alert items only", "AutoPickupAlertOnly")
	toggle(p, "Extend prompt range", "ExtendPrompts", function(v) if not v then Feat.restorePrompts() end end)
	slider(p, "Prompt range", "PromptRange", 10, 500)
	UI.pickupInfo = info(p, "Auto picked up: 0")

	local ac = section("items", 2, "Auto Collect (TP)", "shuffle", false)
	toggle(ac, "Auto collect (teleports)", "AutoCollect", function(v) notify("Auto Collect", v and "ON" or "OFF", true) end)
	toggle(ac, "Alert items only", "AutoCollectAlertOnly")
	toggle(ac, "Return to start after", "AutoCollectReturn")
	slider(ac, "Max distance", "AutoCollectRange", 50, 5000)
	UI.collectInfo = info(ac, "Auto collected: 0")

	local n = section("items", 1, "Nearby (tap = teleport)", "target")
	UI.listBtns, UI.listEntries = {}, {}
	for i = 1, 8 do
		local b = button(n, "", function() if UI.listEntries[i] then Actions.teleport(UI.listEntries[i]) end end)
		b.Visible = false
		UI.listBtns[i] = b
	end
	UI.listCount = info(n, "0 items")
end

-- MOVEMENT ------------------------------------------------------------
do
	local a = section("move", 1, "Speed & Jump", "person")
	UI.setSpeed = toggle(a, "Walk speed", "SpeedOn")
	slider(a, "Speed value", "WalkSpeedVal", 16, 300)
	toggle(a, "Jump power", "JumpOn")
	slider(a, "Jump value", "JumpPowerVal", 50, 400)
	toggle(a, "Infinite jump", "InfJump")
	local b = section("move", 2, "Fly & Noclip", "move")
	UI.setFly = toggle(b, "Fly (stick to move, look to steer)", "Fly")
	slider(b, "Fly speed", "FlySpeed", 10, 300)
	UI.setNoclip = toggle(b, "Noclip", "Noclip")
end

-- SETTINGS ------------------------------------------------------------
do
	local a = section("settings", 1, "Config", "ring")
	UI.configInfo = info(a, "Config: ready")
	button(a, "Save config", function()
		local ok = saveConfig()
		UI.configInfo.Text = ok and "Config saved" or "Save failed (no writefile)"
	end)
	button(a, "Load config", function()
		if loadConfig() then
			applySync()
			Actions.reapply()
			UI.configInfo.Text = "Config loaded"
		else
			UI.configInfo.Text = "No saved config"
		end
	end)
	button(a, "Reset to default", function()
		for k, v in pairs(DEFAULTS) do Config[k] = v end
		applySync()
		Actions.reapply()
		UI.configInfo.Text = "Reset to default"
	end)
	toggle(a, "Auto save when closing", "AutoSave")

	local w = section("settings", 2, "Window", "home")
	slider(w, "Drag speed %", "DragSpeed", 20, 150)
	slider(w, "UI size %", "UIScalePct", 50, 160, function() rescale() end)
	slider(w, "Minimized logo size", "LogoSize", 30, 120, function() if UI.applyLogo then UI.applyLogo() end end)
	toggle(w, "Status notifications", "StatusNotify")
	button(w, "Minimize", function() if UI.showWin then UI.showWin(false) end end)
	button(w, "Turn off script (unload)", function() Actions.unload() end)
end

openPage("home")

-- minimized logo: the same sparkle as the sidebar, in a black circle (tap = restore, drag = move)
local logo = new("TextButton", { Size = UDim2.fromOffset(Config.LogoSize, Config.LogoSize), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -90, 0, 24),
	BackgroundColor3 = C.bg, Text = "", AutoButtonColor = false, Visible = false, BorderSizePixel = 0, ZIndex = 5 }, gui)
corner(logo, 100)
stroke(logo, Color3.fromRGB(90, 90, 90), 2)
local logoIc = newIcon(logo, "star", C.white)
logoIc.frame.AnchorPoint = Vector2.new(0.5, 0.5)
logoIc.frame.Position = UDim2.fromScale(0.5, 0.5)
local logoScale = new("UIScale", { Scale = 1 }, logoIc.frame)
function UI.applyLogo()
	local s = math.clamp(Config.LogoSize, 30, 120)
	logo.Size = UDim2.fromOffset(s, s)
	logoScale.Scale = s / 34
end
UI.applyLogo()

local function showWin(v)
	win.Visible = v
	logo.Visible = not v
	if not v then notifPanel.Visible = false end
end
UI.showWin = showWin
makeDraggable(logo, logo, false, function() showWin(true) end)
conn(minBtn.MouseButton1Click, function() showWin(false) end)
conn(UserInputService.InputBegan, function(i, gp)
	if not gp and i.KeyCode == Enum.KeyCode.RightShift then showWin(not win.Visible) end
end)

---------------------------------------------------------------------
-- ITEM DETECTION (same rules as Vatom Hub V2.1)
---------------------------------------------------------------------
local EXCLUDE = { "door", "portal", "gate", "npc", "shop", "baseplate", "terrain", "spawnlocation", "wall", "floor", "road", "camera" }
local CONTAINERS = { "item", "drop", "pickup", "loot", "collectible" }
local PICK_WORDS = { "pick", "take", "grab", "collect", "equip", "loot" }

local function inCreature(inst)
	local a = inst.Parent
	while a and a ~= Workspace do
		if a:IsA("Model") and (a:FindFirstChildOfClass("Humanoid") or Players:GetPlayerFromCharacter(a)) then return true end
		a = a.Parent
	end
	return false
end

local function mainPart(root)
	if root:IsA("BasePart") then return root end
	if root:IsA("Tool") then return root:FindFirstChild("Handle") or root:FindFirstChildWhichIsA("BasePart", true) end
	if root:IsA("Model") then return root.PrimaryPart or root:FindFirstChildWhichIsA("BasePart", true) end
	return nil
end

local function finalize(r)
	if not r or r == Workspace or not r.Parent then return nil end
	if r:IsA("Model") and r:FindFirstChildOfClass("Humanoid") then return nil end
	if inCreature(r) then return nil end
	local lname = string.lower(r.Name)
	if nameHas(lname, hiddenList) then return nil end
	if nameHas(lname, EXCLUDE) and not nameHas(lname, alertList) then return nil end
	local part = mainPart(r)
	if not part then return nil end
	local size = part.Size
	if r:IsA("Model") then
		local okSize, ext = pcall(function() return r:GetExtentsSize() end)
		if okSize then size = ext end
	end
	if size.Magnitude > 50 then return nil end
	return r, part
end

local function classify(inst)
	local cn = inst.ClassName
	local mode = Config.ScanMode
	local root, alt, prompt

	if cn == "ProximityPrompt" or (cn == "ClickDetector" and mode == "Aggressive") then
		local par = inst.Parent
		if par and par:IsA("Attachment") then par = par.Parent end
		if not par then return nil end
		root = par
		local m = par:FindFirstAncestorOfClass("Model")
		if par:IsA("Model") then
			root = par
		elseif m and not m:FindFirstChildOfClass("Humanoid") then
			root = m
			if par:IsA("BasePart") then alt = par end
		end
		local lname = string.lower(root.Name)
		local ok = false
		if mode == "Aggressive" then
			ok = true
		else
			local ptxt = ""
			if cn == "ProximityPrompt" then ptxt = string.lower((inst.ActionText or "") .. " " .. (inst.ObjectText or "")) end
			ok = nameHas(ptxt, PICK_WORDS) or nameHas(lname, alertList) or nameHas(lname, extraList)
			if not ok and mode == "Smart" and root.Parent then ok = nameHas(string.lower(root.Parent.Name), CONTAINERS) end
		end
		if not ok then return nil end
		if cn == "ProximityPrompt" then prompt = inst end
	elseif cn == "Tool" then
		root = inst
	elseif cn == "Model" or inst:IsA("BasePart") then
		local lname = string.lower(inst.Name)
		local ok = nameHas(lname, alertList) or nameHas(lname, extraList)
		if not ok and mode ~= "Pickups" and inst.Parent and inst.Parent ~= Workspace then
			if nameHas(string.lower(inst.Parent.Name), CONTAINERS) then
				ok = (cn == "Model") or inst.Parent:IsA("Folder")
			end
		end
		if not ok then return nil end
		root = inst
	else
		return nil
	end

	local r, p = finalize(root)
	if not r and alt then r, p = finalize(alt) end
	if not r then return nil end
	if not prompt then prompt = r:FindFirstChildWhichIsA("ProximityPrompt", true) end
	return r, p, prompt
end

---------------------------------------------------------------------
-- ITEM ESP OBJECTS
---------------------------------------------------------------------
local espFolder = Instance.new("Folder")
espFolder.Name = "SynapseHvH_Objects"
do
	local ok = pcall(function() espFolder.Parent = game:GetService("CoreGui") end)
	if not ok or not espFolder.Parent then espFolder.Parent = getGuiParent() end
end

local tracked = {}
local lastArr, alertArr = {}, {}
local pickedCount = 0

local function currentOrigin()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp then return hrp.Position end
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame.Position or Vector3.zero
end

local DIRS = { "ahead", "ahead-right", "right", "behind-right", "behind", "behind-left", "left", "ahead-left" }
local function directionText(pos)
	local cam = Workspace.CurrentCamera
	if not cam then return "" end
	local look = cam.CFrame.LookVector
	local f = Vector3.new(look.X, 0, look.Z)
	if f.Magnitude < 0.01 then return "" end
	f = f.Unit
	local rgt = f:Cross(Vector3.yAxis)
	local rel = pos - currentOrigin()
	local angle = math.deg(math.atan2(rel:Dot(rgt), rel:Dot(f)))
	return DIRS[math.floor(((angle + 22.5) % 360) / 45) + 1] or ""
end

local function playAlertSound()
	if not Config.AlertSound then return end
	pcall(function()
		local snd = Instance.new("Sound")
		snd.SoundId = "rbxasset://sounds/electronicpingshort.wav"
		snd.Volume = 2.5
		snd.Parent = SoundService
		snd:Play()
		task.delay(4, function() snd:Destroy() end)
	end)
end

local function sendAlert(e)
	local d = math.floor((e.part.Position - currentOrigin()).Magnitude)
	notify(e.name .. " appeared!", d .. " studs | " .. directionText(e.part.Position))
	playAlertSound()
end

local function setFlags(e)
	local lname = string.lower(e.name)
	e.cat = categorize(lname)
	e.alert = nameHas(lname, alertList)
end

local function removeEntry(root, silent)
	local e = tracked[root]
	if not e then return end
	tracked[root] = nil
	pcall(function() e.hl:Destroy() end)
	pcall(function() e.bb:Destroy() end)
	if e.origHold and e.prompt then pcall(function() e.prompt.HoldDuration = e.origHold end) end
end

local function track(root, part, prompt)
	if tracked[root] then return end
	local a = root.Parent
	while a and a ~= Workspace do
		if tracked[a] then return end
		a = a.Parent
	end
	local e = { root = root, part = part, prompt = prompt, name = root.Name, dist = 0, shown = false, alerted = false, lastPick = 0 }
	setFlags(e)

	local hl = Instance.new("Highlight")
	hl.Adornee = root
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Enabled = false
	hl.Parent = espFolder
	e.hl = hl

	local bb = Instance.new("BillboardGui")
	bb.Adornee = part
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(280, 50)
	bb.StudsOffset = Vector3.new(0, 2.5, 0)
	bb.LightInfluence = 0
	bb.Enabled = false
	bb.Parent = espFolder
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.TextStrokeTransparency = 0.35
	lbl.TextWrapped = true
	lbl.Text = e.name
	lbl.Parent = bb
	e.bb, e.lbl = bb, lbl
	tracked[root] = e
end

local function consider(inst)
	if not running then return end
	local ok, root, part, prompt = pcall(classify, inst)
	if ok and root then track(root, part, prompt) end
end

local function fullScan()
	local all = Workspace:GetDescendants()
	for i, inst in ipairs(all) do
		if not running then return end
		consider(inst)
		if i % 1500 == 0 then task.wait() end
	end
end

local function couldBeItem(inst)
	local cn = inst.ClassName
	if cn == "Tool" or cn == "ProximityPrompt" or cn == "ClickDetector" then return true end
	if cn == "Model" or inst:IsA("BasePart") then
		local lname = string.lower(inst.Name)
		if nameHas(lname, alertList) or nameHas(lname, extraList) then return true end
		local par = inst.Parent
		return par ~= nil and par ~= Workspace and nameHas(string.lower(par.Name), CONTAINERS)
	end
	return false
end

conn(Workspace.DescendantAdded, function(inst)
	if couldBeItem(inst) then task.delay(0.3, consider, inst) end
end)

task.spawn(function()
	fullScan()
	while running do
		local waited = 0
		while running and waited < Config.ScanInterval do
			task.wait(0.5)
			waited = waited + 0.5
		end
		if running then fullScan() end
	end
end)

local function firePrompt(prompt)
	if fireproximityprompt then return (pcall(fireproximityprompt, prompt)) end
	return false
end

-- main item update (10x per second)
local frames = 0
local acc, listAcc = 0, 0
local fpsShown = 0
conn(RunService.RenderStepped, function() frames = frames + 1 end)

conn(RunService.Heartbeat, function(dt)
	acc = acc + dt
	if acc < 0.1 then return end
	acc = 0
	listAcc = listAcc + 0.1

	local origin = currentOrigin()
	local arr = {}
	for root, e in pairs(tracked) do
		if not root:IsDescendantOf(Workspace) or not e.part.Parent then
			removeEntry(root)
		else
			e.dist = (e.part.Position - origin).Magnitude
			arr[#arr + 1] = e
		end
	end
	table.sort(arr, function(x, y) return x.dist < y.dist end)

	local counts, alerts, hlCount = {}, {}, 0
	local now = os.clock()
	for _, e in ipairs(arr) do
		local id = e.cat.id
		counts[id] = (counts[id] or 0) + 1
		if e.alert then alerts[#alerts + 1] = e end

		local show = Config.Enabled and e.dist <= Config.MaxDistance and (Config["Show" .. id] ~= false)
		e.shown = show
		local col = e.alert and ALERTC or DIMW

		local wantHl = show and Config.Highlight
		if wantHl then
			hlCount = hlCount + 1
			wantHl = hlCount <= 20 -- Roblox only draws ~31 highlights at once
		end
		e.hl.Enabled = wantHl
		e.hl.FillColor = col
		e.hl.OutlineColor = col
		e.hl.FillTransparency = e.alert and 0.35 or (Config.FillTransparency / 100)

		local line1
		if Config.NameTag then
			line1 = e.name
			if Config.CategoryTag and id ~= "Other" then line1 = "[" .. e.cat.label .. "] " .. line1 end
		end
		local line2 = Config.Distance and ("[" .. math.floor(e.dist) .. " studs]") or nil
		local text = (line1 and line2) and (line1 .. "\n" .. line2) or (line1 or line2)
		e.bb.Enabled = show and text ~= nil
		if text then
			e.lbl.Text = text
			e.lbl.TextColor3 = col
			e.lbl.TextSize = Config.TextSize
			e.bb.Size = UDim2.fromOffset(300, Config.TextSize * 3.4)
		end

		if Config.AlertEnabled and e.alert and not e.alerted then
			if Config.AlertDistance == 0 or e.dist <= Config.AlertDistance then
				e.alerted = true
				sendAlert(e)
			end
		end

		local prompt = e.prompt
		if prompt and prompt.Parent then
			if Config.InstantPrompt and prompt.HoldDuration ~= 0 then
				e.origHold = e.origHold or prompt.HoldDuration
				pcall(function() prompt.HoldDuration = 0 end)
			end
			if Config.ExtendPrompts then
				if not e.origRange then e.origRange = { prompt.MaxActivationDistance, prompt.RequiresLineOfSight } end
				pcall(function()
					prompt.MaxActivationDistance = Config.PromptRange
					prompt.RequiresLineOfSight = false
				end)
			end
			if Config.AutoPickup and e.dist <= Config.AutoPickupRange and (not Config.AutoPickupAlertOnly or e.alert) and now - e.lastPick > 0.4 then
				e.lastPick = now
				if firePrompt(prompt) then pickedCount = pickedCount + 1 end
			end
		end
	end
	lastArr, alertArr = arr, alerts

	if listAcc >= 1 then
		listAcc = 0
		fpsShown = frames
		frames = 0
		if UI.alertInfo then UI.alertInfo.Text = "Alert items on map: " .. #alerts end
		if UI.pickupInfo then UI.pickupInfo.Text = "Auto picked up: " .. pickedCount end
		if UI.listBtns then
			for i, b in ipairs(UI.listBtns) do
				local e = arr[i]
				UI.listEntries[i] = e
				b.Visible = e ~= nil
				if e then b.Text = (e.alert and "! " or "") .. e.name .. "  " .. math.floor(e.dist) .. " st" end
			end
			if UI.listCount then UI.listCount.Text = #arr .. " items tracked" end
		end
	end
end)

---------------------------------------------------------------------
-- ACTIONS
---------------------------------------------------------------------
Actions.rescan = function() task.spawn(fullScan) end

Actions.reapply = function()
	alertList = parseList(Config.AlertNames)
	extraList = parseList(Config.ExtraNames)
	hiddenList = parseList(Config.HiddenNames)
	for root, e in pairs(tracked) do
		if nameHas(string.lower(e.name), hiddenList) then removeEntry(root, true) else setFlags(e) end
	end
	task.spawn(fullScan)
end

Actions.realert = function()
	for _, e in pairs(tracked) do e.alerted = false end
end

Actions.restoreHold = function()
	for _, e in pairs(tracked) do
		if e.origHold and e.prompt then
			pcall(function() e.prompt.HoldDuration = e.origHold end)
			e.origHold = nil
		end
	end
end

Actions.teleport = function(e)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if hrp and e and e.part and e.part.Parent then
		hrp.CFrame = CFrame.new(e.part.Position + Vector3.new(0, 3, 0))
		return true
	end
	return false
end

Feat.restorePrompts = function()
	for _, e in pairs(tracked) do
		if e.origRange and e.prompt then
			pcall(function()
				e.prompt.MaxActivationDistance = e.origRange[1]
				e.prompt.RequiresLineOfSight = e.origRange[2]
			end)
			e.origRange = nil
		end
	end
end

---------------------------------------------------------------------
-- EXTRA STATE / HELPERS
---------------------------------------------------------------------
Feat.pl, Feat.orig, Feat.acc, Feat.errd = {}, {}, 0, {}
Feat.kills, Feat.deaths, Feat.walking = 0, 0, false
Feat.collected = 0
Feat.sessStart = os.clock()

local function guard(name, fn)
	return function(...)
		local ok, err = pcall(fn, ...)
		if not ok and not Feat.errd[name] then
			Feat.errd[name] = true
			warn("Synapse error [" .. name .. "]: " .. tostring(err))
			pcall(notify, "Script error: " .. name, string.sub(tostring(err), 1, 90), true)
		end
	end
end

local function alive(plr)
	local c = plr and plr.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if r and h and h.Health > 0 then return r, h end
end

-- friends cache + whitelist
Feat.friends = {}
local function cacheFriend(plr)
	task.spawn(function()
		local ok, res = pcall(function() return player:IsFriendsWith(plr.UserId) end)
		Feat.friends[plr] = ok and res or false
	end)
end
for _, plr in ipairs(Players:GetPlayers()) do if plr ~= player then cacheFriend(plr) end end
conn(Players.PlayerAdded, cacheFriend)

Feat.isSafe = function(plr)
	if Config.WhitelistFriends and Feat.friends[plr] then return true end
	local n, dn = string.lower(plr.Name), string.lower(plr.DisplayName)
	for _, w in ipairs(parseList(Config.Whitelist)) do
		if n == w or dn == w or string.find(n, w, 1, true) then return true end
	end
	return false
end

-- deaths
local function watchDeath(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum then hum.Died:Connect(function() Feat.deaths = Feat.deaths + 1 end) end
end
if player.Character then task.spawn(watchDeath, player.Character) end
conn(player.CharacterAdded, watchDeath)

---------------------------------------------------------------------
-- PLAYER ESP
---------------------------------------------------------------------
Feat.dropPlayer = function(plr)
	local ent = Feat.pl[plr]
	if not ent then return end
	Feat.pl[plr] = nil
	pcall(function() ent.bb:Destroy() end)
	pcall(function() ent.hl:Destroy() end)
end

Feat.makePlayer = function(plr, char)
	local ent = { char = char }
	local hl = Instance.new("Highlight")
	hl.Adornee = char
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.FillColor, hl.OutlineColor = PLAYERC, PLAYERC
	hl.Parent = espFolder
	local bb = Instance.new("BillboardGui")
	bb.Adornee = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(260, 60)
	bb.StudsOffset = Vector3.new(0, 2.8, 0)
	bb.LightInfluence = 0
	bb.Parent = espFolder
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.TextColor3 = PLAYERC
	lbl.TextStrokeTransparency = 0.35
	lbl.TextWrapped = true
	lbl.Parent = bb
	ent.hl, ent.bb, ent.lbl = hl, bb, lbl
	Feat.pl[plr] = ent
	return ent
end

Feat.updatePlayers = function()
	local origin = currentOrigin()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local hrp, hum = alive(plr)
			local want = Config.PlayerESP and hrp ~= nil
			local dist = 0
			if want then
				dist = (hrp.Position - origin).Magnitude
				if dist > Config.PMaxDistance then want = false end
				if want and Config.PTeamCheck and plr.Team ~= nil and plr.Team == player.Team then want = false end
			end
			local ent = Feat.pl[plr]
			if ent and (not want or ent.char ~= plr.Character) then
				Feat.dropPlayer(plr)
				ent = nil
			end
			if want then
				if not ent then ent = Feat.makePlayer(plr, plr.Character) end
				ent.hl.OutlineTransparency = Config.PBox and 0 or 1
				ent.hl.FillTransparency = Config.PGlow and 0.7 or 1
				local parts = {}
				if Config.PName then
					if Config.StreamerOn and Config.StreamerAffects == "All" then
						parts[#parts + 1] = "Player"
					else
						parts[#parts + 1] = (plr.DisplayName ~= plr.Name) and (plr.DisplayName .. " (@" .. plr.Name .. ")") or plr.Name
					end
				end
				if Config.PHealth then parts[#parts + 1] = "HP " .. math.floor(hum.Health) .. "/" .. math.floor(hum.MaxHealth) end
				if Config.PDistance then parts[#parts + 1] = "[" .. math.floor(dist) .. " studs]" end
				ent.bb.Enabled = #parts > 0
				ent.lbl.Text = table.concat(parts, "\n")
				ent.bb.Size = UDim2.fromOffset(280, 19 * math.max(#parts, 1) + 8)
			end
		end
	end
	for plr in pairs(Feat.pl) do
		if not plr.Parent then Feat.dropPlayer(plr) end
	end
end

---------------------------------------------------------------------
-- MOVEMENT (speed, jump, fly, noclip) + void safe + panic
---------------------------------------------------------------------
Feat.stopFly = function()
	if Feat.bv then pcall(function() Feat.bv:Destroy() end) Feat.bv = nil end
	if Feat.bg then pcall(function() Feat.bg:Destroy() end) Feat.bg = nil end
	if Feat.flyStand then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then pcall(function() hum.PlatformStand = false end) end
		Feat.flyStand = false
	end
end

Feat.panic = function()
	for _, k in ipairs({ "Fly", "Noclip", "OrbitOn", "SpinOn", "AutoCollect", "OrbitAttack", "AntiFling", "PanicOn" }) do
		if Config[k] then Config[k] = false end
	end
	pcall(Feat.stopFly)
	pcall(Feat.orbitStop)
	pcall(applySync)
	notify("Panic", "Every feature was switched off", true)
end

Feat.step = function(dt)
	Feat.acc = Feat.acc + dt
	if Feat.acc >= 0.1 then
		Feat.acc = 0
		pcall(Feat.updatePlayers)
	end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and hrp) then return end

	-- void safe: remember the last safe spot, return there when falling out of the map
	if Config.VoidSafe then
		local now = os.clock()
		if hrp.Position.Y > Config.VoidY + 40 and hum.FloorMaterial ~= Enum.Material.Air and now - (Feat.safeT or 0) > 1 then
			Feat.safeT, Feat.safePos = now, hrp.CFrame
		end
		if hrp.Position.Y < Config.VoidY and Feat.safePos and not Config.OrbitOn then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = Feat.safePos + Vector3.new(0, 4, 0)
			notify("Void Safe", "Returned to the last safe spot", true)
		end
	end

	-- panic escape: at low HP go high up and freeze for a few seconds
	if Config.PanicOn and hum.Health > 0 and hum.MaxHealth > 0 and (hum.Health / hum.MaxHealth * 100) <= Config.PanicHP
		and os.clock() - (Feat.panicT or 0) > 10 then
		Feat.panicT = os.clock()
		if Config.OrbitOn and UI.setOrbit then UI.setOrbit(false) end
		hrp.CFrame = hrp.CFrame + Vector3.new(0, Config.PanicHeight, 0)
		hrp.Anchored = true
		notify("Panic Escape", "Low HP - teleported up", true)
		task.delay(4, function() if hrp.Parent then hrp.Anchored = false end end)
	end

	-- anti fling: clamp crazy velocities on your own character
	if Config.AntiFling and not Config.Fly and not Config.OrbitOn then
		if hrp.AssemblyLinearVelocity.Magnitude > 160 or hrp.AssemblyAngularVelocity.Magnitude > 60 then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end
	end

	if Config.SpeedOn and not Feat.walking and not Feat.orbit.oldSpeed then
		if not Feat.orig.speed then Feat.orig.speed = hum.WalkSpeed end
		hum.WalkSpeed = Config.WalkSpeedVal
	elseif Feat.orig.speed and not Feat.walking and not Feat.orbit.oldSpeed then
		hum.WalkSpeed = Feat.orig.speed
		Feat.orig.speed = nil
	end

	if Config.JumpOn then
		if not Feat.orig.jump then Feat.orig.jump = { hum.UseJumpPower, hum.JumpPower } end
		hum.UseJumpPower = true
		hum.JumpPower = Config.JumpPowerVal
	elseif Feat.orig.jump then
		hum.UseJumpPower = Feat.orig.jump[1]
		hum.JumpPower = Feat.orig.jump[2]
		Feat.orig.jump = nil
	end

	if Config.Fly and hum.Health > 0 then
		if not Feat.bv or Feat.bv.Parent ~= hrp then
			if Feat.bv then pcall(function() Feat.bv:Destroy() end) end
			if Feat.bg then pcall(function() Feat.bg:Destroy() end) end
			local bv = Instance.new("BodyVelocity")
			bv.MaxForce = Vector3.new(1e9, 1e9, 1e9)
			bv.Velocity = Vector3.zero
			bv.Parent = hrp
			local bg = Instance.new("BodyGyro")
			bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
			bg.P = 9e4
			bg.CFrame = hrp.CFrame
			bg.Parent = hrp
			Feat.bv, Feat.bg = bv, bg
		end
		hum.PlatformStand = true
		Feat.flyStand = true
		local cam = Workspace.CurrentCamera
		if cam then
			local look = cam.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.01 then Feat.bg.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat) end
			local md = hum.MoveDirection
			if md.Magnitude > 0.05 then
				local o = cam.CFrame:VectorToObjectSpace(md)
				local dir = cam.CFrame.LookVector * (-o.Z) + cam.CFrame.RightVector * o.X
				Feat.bv.Velocity = dir.Magnitude > 0.01 and dir.Unit * Config.FlySpeed or Vector3.zero
			else
				Feat.bv.Velocity = Vector3.zero
			end
		end
	elseif Feat.bv or Feat.flyStand then
		Feat.stopFly()
	end
end
conn(RunService.Heartbeat, guard("step", Feat.step))

conn(RunService.Stepped, function()
	if Config.Noclip and player.Character then
		for _, part in ipairs(player.Character:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide then part.CanCollide = false end
		end
	end
	if Config.AntiFling then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player and plr.Character then
				for _, part in ipairs(plr.Character:GetChildren()) do
					if part:IsA("BasePart") and part.CanCollide then part.CanCollide = false end
				end
			end
		end
	end
end)

conn(UserInputService.JumpRequest, function()
	if not Config.InfJump then return end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end)

-- anti AFK (always on)
conn(player.Idled, function()
	pcall(function()
		local vu = game:GetService("VirtualUser")
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end)
end)

-- auto collect (teleport to the item, fire its prompt, optionally come back)
task.spawn(function()
	while running do
		task.wait(0.4)
		if running and Config.AutoCollect and not Feat.walking and not Config.OrbitOn then
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hum.Health > 0 then
				local now = os.clock()
				local target
				for _, e in ipairs(lastArr) do
					if e.part.Parent and e.prompt and e.prompt.Parent and e.dist <= Config.AutoCollectRange
						and (not Config.AutoCollectAlertOnly or e.alert) and now - (e.lastCollect or 0) > 4 then
						target = e
						break
					end
				end
				if target then
					target.lastCollect = now
					local home = hrp.CFrame
					local prompt = target.prompt
					local oldHold = prompt.HoldDuration
					pcall(function() prompt.HoldDuration = 0 end)
					hrp.CFrame = CFrame.new(target.part.Position + Vector3.new(0, 3, 0))
					task.wait(0.15)
					for _ = 1, 4 do
						if not (prompt.Parent and target.part.Parent) then break end
						firePrompt(prompt)
						task.wait(0.1)
					end
					task.wait(0.2)
					pcall(function() prompt.HoldDuration = oldHold end)
					if Config.AutoCollectReturn and hrp.Parent then hrp.CFrame = home end
					if not target.root.Parent or not target.part.Parent then
						Feat.collected = Feat.collected + 1
						pickedCount = pickedCount + 1
						if UI.collectInfo then UI.collectInfo.Text = "Auto collected: " .. Feat.collected end
						notify("Auto Collect", target.name .. " collected", true)
					end
				end
			end
		end
	end
end)

-- server helpers
Feat.hop = function()
	notify("Server Hop", "Looking for another server...", true)
	task.spawn(function()
		local ok, body = pcall(function()
			return game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100")
		end)
		if ok and body then
			local ok2, data = pcall(function() return HttpService:JSONDecode(body) end)
			if ok2 and type(data) == "table" and type(data.data) == "table" then
				local cands = {}
				for _, sv in ipairs(data.data) do
					if sv.id ~= game.JobId and sv.playing and sv.maxPlayers and sv.playing < sv.maxPlayers - 1 then cands[#cands + 1] = sv.id end
				end
				if #cands > 0 then
					pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, cands[math.random(#cands)], player) end)
					return
				end
			end
		end
		pcall(function() TeleportService:Teleport(game.PlaceId, player) end)
	end)
end

Feat.rejoin = function()
	notify("Rejoin", "Rejoining this server...", true)
	if #Players:GetPlayers() <= 1 then
		task.spawn(function() pcall(function() TeleportService:Teleport(game.PlaceId, player) end) end)
	else
		pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, player) end)
	end
end

---------------------------------------------------------------------
-- HvH: ORBIT (smart orbit v2: walk to target, stuck detection, wall breaking with M1) + SPIN
---------------------------------------------------------------------
Feat.orbit = { angle = 0, target = nil, hum = nil, lastPick = 0, cf = nil, stand = false, lastClip = 0, lastAtk = 0, lastInfo = 0, skip = {} }

Feat.pickOrbit = function(origin, ignoreSkip)
	local want = string.lower(Config.OrbitTarget or "")
	local lowHp = Config.OrbitTargetMode == "Lowest HP"
	local best, bestScore, bestHum
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local r, h = alive(plr)
			if r then
				local okName = want == "" or string.find(string.lower(plr.Name), want, 1, true) or string.find(string.lower(plr.DisplayName), want, 1, true)
				local skipUntil = Feat.orbit.skip[plr.Name]
				local okTeam = not (Config.OrbitTeamCheck and plr.Team ~= nil and plr.Team == player.Team)
					and not Feat.isSafe(plr) and (ignoreSkip or not (skipUntil and skipUntil > os.clock()))
				local d = (r.Position - origin).Magnitude
				if okName and okTeam and d <= Config.OrbitMaxDist then
					local score = lowHp and h.Health or d
					if not bestScore or score < bestScore then best, bestScore, bestHum = r, score, h end
				end
			end
		end
	end
	return best, bestHum
end

Feat.orbitInfo = function(text)
	if UI.orbitInfo then UI.orbitInfo.Text = text end
end

Feat.orbitStop = function()
	local o = Feat.orbit
	o.target, o.hum, o.cf, o.engaged, o.breaking = nil, nil, nil, false, false
	if o.hl then pcall(function() o.hl:Destroy() end) o.hl = nil end
	if o.oldSpeed then
		local h0 = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if h0 then pcall(function() h0.WalkSpeed = o.oldSpeed end) end
		o.oldSpeed = nil
	end
	if UI.targetHud then UI.targetHud(nil) end
	Feat.orbitInfo("Orbit off")
	if o.stand then
		o.stand = false
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			pcall(function()
				hum.PlatformStand = false
				hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		end
	end
end

Feat.orbitApply = function()
	local o = Feat.orbit
	if not o.cf then return end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	hrp.CFrame = o.cf
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
end

-- raycast / overlap filters (all characters + the ESP folder are ignored; non-solid parts are ignored)
Feat.orbitRP = function(char)
	local o = Feat.orbit
	local now = os.clock()
	if o.rp and now - (o.rpT or 0) <= 0.5 then return end
	local fl = { char }
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then table.insert(fl, pl.Character) end
	end
	table.insert(fl, espFolder)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = fl
	pcall(function() rp.RespectCanCollide = true end)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = fl
	o.rp, o.op, o.rpT = rp, op, now
end

-- smart orbit: keep the orbit point out of walls / buildings
Feat.orbitClear = function(tp, pos, dt, char)
	local o = Feat.orbit
	Feat.orbitRP(char)
	o.k = o.k or 1
	local origin = tp + Vector3.new(0, 1.5, 0)
	local want = pos - origin
	local dist = want.Magnitude
	if dist < 0.1 then return pos end
	local res = Workspace:Raycast(origin, want + want.Unit * 1.5, o.rp)
	local k = 1
	if res then k = math.clamp(((res.Position - origin).Magnitude - 1.5) / dist, 0.2, 1) end
	if k < o.k then o.k = k else o.k = math.min(k, o.k + dt * 3) end
	local p = origin + want * o.k
	for _ = 1, 4 do
		local solid = false
		for _, part in ipairs(Workspace:GetPartBoundsInRadius(p, 1.3, o.op)) do
			if part.CanCollide then solid = true break end
		end
		if not solid then break end
		p = p + Vector3.new(0, 3, 0)
	end
	return p
end

-- M1 (basic attack): tool, virtual click, or a tap on a screen point (the fist button)
Feat.m1 = function(char)
	local m = Config.M1Method
	if m ~= "Screen Button" then
		local tool = char and char:FindFirstChildOfClass("Tool")
		if tool then pcall(function() tool:Activate() end) end
		pcall(function() game:GetService("VirtualUser"):ClickButton1(Vector2.new(0, 0)) end)
	end
	if m == "Screen Button" or m == "All Methods" then
		pcall(function()
			local vim = game:GetService("VirtualInputManager")
			local vp = Workspace.CurrentCamera.ViewportSize
			local x, y = vp.X * Config.M1X / 100, vp.Y * Config.M1Y / 100
			vim:SendTouchEvent(7, 0, x, y)
			vim:SendTouchEvent(7, 2, x, y)
			vim:SendMouseButtonEvent(x, y, 0, true, game, 0)
			vim:SendMouseButtonEvent(x, y, 0, false, game, 0)
		end)
	end
end

-- finds the wall that is most in the way
Feat.scanWall = function(from, to)
	local o = Feat.orbit
	local toVec = to - from
	local toU = toVec.Magnitude > 0.1 and toVec.Unit or Vector3.zero
	local best, bestScore
	local direct = Workspace:Raycast(from + Vector3.new(0, 1, 0), toVec, o.rp)
	if direct then best, bestScore = direct, (direct.Position - from).Magnitude * 0.5 - 12 end
	for x = -1, 1 do
		for y = -1, 1 do
			for z = -1, 1 do
				if x ~= 0 or y ~= 0 or z ~= 0 then
					local d = Vector3.new(x, y, z).Unit
					local res = Workspace:Raycast(from, d * 14, o.rp)
					if res then
						local score = (res.Position - from).Magnitude * 0.5 - d:Dot(toU) * 8
						if not bestScore or score < bestScore then best, bestScore = res, score end
					end
				end
			end
		end
	end
	return best
end

-- returns true when it took control of the character this frame
Feat.orbitBreak = function(dt, hrp, t, char, now)
	local o = Feat.orbit
	if not Config.OrbitBreak or not o.engaged or not o.hum then
		o.breaking = false
		return false
	end
	Feat.orbitRP(char)
	local hp = o.hum.Health
	if o.hpT ~= t or not o.lastHP then
		o.hpT, o.lastHP, o.lastDmg, o.breaking, o.blocked = t, hp, now, false, false
	end
	if hp < o.lastHP - 0.01 then o.lastDmg = now end
	o.lastHP = hp

	if o.breaking then
		local w = o.wallPart
		local broken = (not w) or (not w.Parent) or (not w.CanCollide) or w.Transparency > 0.95
		local clear = not Workspace:Raycast(hrp.Position + Vector3.new(0, 1, 0), t.Position - hrp.Position, o.rp)
		if broken or clear then
			o.breaking = false
			o.lastDmg = now
			notify("Smart Orbit", "Wall is gone - back to the target", true)
		elseif now - o.lastDmg < 1.2 then
			o.breaking = false
		elseif now - o.breakStart > Config.OrbitBreakTime then
			o.breaking = false
			o.skip[t.Parent and t.Parent.Name or "?"] = now + 20
			o.target = nil
			notify("Smart Orbit", "Cannot break this wall - switching target", true)
			return true
		else
			o.cf = o.breakCF
			if now - (o.lastM1 or 0) > 1 / 12 then
				o.lastM1 = now
				Feat.m1(char)
			end
			if now - o.lastInfo > 0.3 then
				o.lastInfo = now
				Feat.orbitInfo("Breaking wall (M1)... " .. math.max(0, math.floor(Config.OrbitBreakTime - (now - o.breakStart))) .. "s")
			end
			return true
		end
	end

	if now - (o.lastBlk or 0) > 0.2 then
		o.lastBlk = now
		o.blocked = Workspace:Raycast(hrp.Position + Vector3.new(0, 1, 0), t.Position - hrp.Position, o.rp) ~= nil
	end
	if o.blocked and now - o.lastDmg >= Config.OrbitStuckTime then
		local hit = Feat.scanWall(hrp.Position, t.Position)
		if hit then
			o.breaking, o.breakStart, o.wallPart = true, now, hit.Instance
			local stand = hit.Position + hit.Normal * 2.4
			o.breakCF = CFrame.lookAt(stand, Vector3.new(hit.Position.X, stand.Y, hit.Position.Z))
			notify("Smart Orbit", "Stuck behind a wall - breaking it with M1", true)
		end
	end
	return false
end

-- a target that leaves / rage quits counts as dead
Feat.orbitGone = function(plr)
	local o = Feat.orbit
	if o.tplr ~= plr then return end
	if o.hum and o.hum.Health > 0 and o.lastDead ~= o.hum then
		o.lastDead = o.hum
		Feat.kills = Feat.kills + 1
		if Config.NotifyKill then notify("Target left", plr.Name .. " left - counted as dead, switching target", true) end
	end
	o.target, o.hum, o.tplr, o.engaged, o.breaking = nil, nil, nil, false, false
	o.navId = (o.navId or 0) + 1
	o.lastPick = 0
end
conn(Players.PlayerRemoving, function(plr)
	Feat.orbitGone(plr)
	Feat.dropPlayer(plr)
end)

-- approach: walk a real path (with unstuck tricks) until within the engage distance
Feat.groundBelow = function(pos, char)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { char }
	local r = Workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -40, 0), rp)
	return r and r.Position or nil
end

Feat.orbitNavOK = function(t, id)
	local o = Feat.orbit
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return Config.OrbitOn and not o.engaged and o.navId == id and o.target == t and t.Parent ~= nil and o.hum ~= nil and o.hum.Health > 0
		and hrp ~= nil and hum ~= nil and hum.Health > 0 and not Feat.walking and not Config.Fly
end

Feat.orbitWalk = function(t, id, deadline)
	local o = Feat.orbit
	local char = player.Character
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	local fails = 0
	local function near() return (t.Position - hrp.Position).Magnitude <= Config.OrbitEngage end
	while Feat.orbitNavOK(t, id) and os.clock() < deadline do
		if near() then return true end
		local goal = Feat.groundBelow(t.Position, char) or t.Position
		local path = PFS:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = true, WaypointSpacing = 6 })
		local okp = pcall(function() path:ComputeAsync(hrp.Position, goal) end)
		if not okp or path.Status ~= Enum.PathStatus.Success then
			fails = fails + 1
			if fails >= 2 then return false end
			task.wait(0.25)
		else
			local wps = path:GetWaypoints()
			local started, pathGoal = os.clock(), t.Position
			local i, best, lastProg, stuck = 2, math.huge, os.clock(), 0
			while Feat.orbitNavOK(t, id) and os.clock() < deadline do
				if near() then return true end
				if (t.Position - pathGoal).Magnitude > 10 or os.clock() - started > 2.5 then break end
				local wp = wps[i]
				if not wp then break end
				if hum.Sit then hum.Sit = false end
				if not o.oldSpeed then o.oldSpeed = hum.WalkSpeed end
				hum.WalkSpeed = Config.OrbitWalkSpeed
				if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
				hum:MoveTo(wp.Position)
				local dx, dz = hrp.Position.X - wp.Position.X, hrp.Position.Z - wp.Position.Z
				local flat = math.sqrt(dx * dx + dz * dz)
				local now = os.clock()
				if flat <= 3.5 then
					i = i + 1
					best, lastProg, stuck = math.huge, now, 0
				else
					if flat < best - 0.8 then best, lastProg = flat, now end
					if now - lastProg > 0.5 then
						stuck = stuck + 1
						lastProg, best = now, math.huge
						if stuck == 1 then
							hum.Jump = true
						elseif stuck == 2 then
							local dir = wp.Position - hrp.Position
							local sideV = Vector3.new(-dir.Z, 0, dir.X)
							if sideV.Magnitude > 0.1 then
								hum:MoveTo(hrp.Position + sideV.Unit * 6 * (math.random() < 0.5 and 1 or -1))
								task.wait(0.35)
							end
						elseif stuck == 3 then
							break
						elseif stuck == 4 then
							local dir = Vector3.new(-dx, 0, -dz)
							if dir.Magnitude > 0.1 then hrp.CFrame = hrp.CFrame + dir.Unit * math.min(7, dir.Magnitude) + Vector3.new(0, 3, 0) end
						else
							fails = fails + 2
							break
						end
					end
				end
				RunService.Heartbeat:Wait()
			end
			if fails >= 2 then return false end
		end
	end
	return near()
end

Feat.orbitNav = function(t, id)
	local o = Feat.orbit
	local ok = Feat.orbitWalk(t, id, os.clock() + 14)
	if not ok and Feat.orbitNavOK(t, id) then
		o.skip[t.Parent and t.Parent.Name or "?"] = os.clock() + 20
		o.target = nil
		notify("Orbit", "No way to reach that player - switching target", true)
	end
	task.wait(0.15)
end

Feat.orbitUpdate = function(dt)
	local o = Feat.orbit
	if not Config.OrbitOn or Feat.walking or Config.Fly then
		if o.cf or o.stand or o.target then Feat.orbitStop() end
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum and hum.Health > 0) then
		o.cf = nil
		return
	end
	local now = os.clock()

	if o.hum and o.hum.Parent and o.hum.Health <= 0 and o.lastDead ~= o.hum then
		o.lastDead = o.hum
		Feat.kills = Feat.kills + 1
		if Config.NotifyKill then notify("Target down", (o.target and o.target.Parent and o.target.Parent.Name or "player") .. (Config.OrbitWalk and " died - next target" or " died"), true) end
	end

	local prevT = o.target
	if o.tplr and o.tplr.Parent ~= Players then Feat.orbitGone(o.tplr) end
	local valid = o.target and o.target.Parent and o.hum and o.hum.Parent and o.hum.Health > 0
	if not valid or (not Config.OrbitLock and now - o.lastPick > 0.2) then
		o.lastPick = now
		local cand, candHum = Feat.pickOrbit(hrp.Position)
		if not cand and not valid then cand, candHum = Feat.pickOrbit(hrp.Position, true) end
		if cand then
			if not valid then
				o.target, o.hum = cand, candHum
			elseif cand ~= o.target then
				if Config.OrbitTargetMode == "Lowest HP" or (cand.Position - hrp.Position).Magnitude < (o.target.Position - hrp.Position).Magnitude - 1.5 then
					o.target, o.hum = cand, candHum
				end
			end
		elseif not valid then
			o.target, o.hum = nil, nil
		end
	end
	if o.target ~= prevT then o.engaged = false end
	if o.target and o.target.Parent then o.tplr = Players:GetPlayerFromCharacter(o.target.Parent) end
	local t = o.target
	if not t then
		o.cf = nil
		if now - o.lastInfo > 0.3 then
			o.lastInfo = now
			Feat.orbitInfo("No target")
			if UI.targetHud then UI.targetHud(nil) end
		end
		return
	end

	local far = (t.Position - hrp.Position).Magnitude
	local engage = Config.OrbitEngage
	if o.engaged then
		if far > math.max(engage, Config.OrbitRadius) + 30 then o.engaged = false end
	elseif far <= engage then
		o.engaged = true
	end
	if not o.engaged then
		o.cf = nil
		if o.stand then
			o.stand = false
			pcall(function()
				hum.PlatformStand = false
				hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		end
		if not Config.OrbitWalk and now - (o.lastTP or 0) > 5 then
			o.lastTP = now
			hrp.CFrame = CFrame.new(t.Position + Vector3.new(engage * 0.5, Config.OrbitHeight + 2, 0))
			return
		end
		if not o.navRun and Config.OrbitWalk then
			o.navRun, o.navId = true, (o.navId or 0) + 1
			local nid, nt = o.navId, t
			task.spawn(function()
				pcall(Feat.orbitNav, nt, nid)
				o.navRun = false
			end)
		end
		if now - o.lastInfo > 0.3 then
			o.lastInfo = now
			local tn = t.Parent and t.Parent.Name or "?"
			Feat.orbitInfo("Walking to " .. tn .. "... " .. math.floor(far) .. " st")
			if UI.targetHud then UI.targetHud(tn, o.hum and o.hum.Health or 0, o.hum and o.hum.MaxHealth or 100, Feat.kills) end
		end
		return
	end
	if o.oldSpeed then
		pcall(function() hum.WalkSpeed = o.oldSpeed end)
		o.oldSpeed = nil
	end

	if not o.stand then
		o.stand = true
		hum.PlatformStand = true
	end
	if Config.TargetHL and t.Parent then
		if not o.hl then
			o.hl = Instance.new("Highlight")
			o.hl.FillTransparency = 0.6
			o.hl.OutlineColor, o.hl.FillColor = WHITE, WHITE
			o.hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			o.hl.Parent = espFolder
		end
		if o.hl.Adornee ~= t.Parent then o.hl.Adornee = t.Parent end
	elseif o.hl then
		o.hl:Destroy()
		o.hl = nil
	end
	if now - o.lastClip > 0.25 then
		o.lastClip = now
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide then part.CanCollide = false end
		end
	end

	if Feat.orbitBreak(dt, hrp, t, char, now) then
		Feat.orbitApply()
		return
	end
	o.angle = (o.angle + math.rad(Config.OrbitSpeed) * dt) % (math.pi * 2)
	local tp = t.Position
	local R, H = Config.OrbitRadius, Config.OrbitHeight
	local lock = Config.OrbitAttack and Config.HitLock
	if lock then
		R, H = math.min(R, Config.HitRange), 0
		tp = tp + t.AssemblyLinearVelocity * Config.HitLead
	end
	local mode = Config.OrbitMode
	local pos, up = nil, Vector3.yAxis
	if mode == "Behind" then
		local lv = t.CFrame.LookVector
		local flat = Vector3.new(lv.X, 0, lv.Z)
		flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
		pos = tp - flat * R + Vector3.new(0, H, 0)
	elseif mode == "Random" then
		local a = math.random() * math.pi * 2
		pos = tp + Vector3.new(math.cos(a) * R, H, math.sin(a) * R)
	elseif mode == "Vertical" then
		pos = tp + Vector3.new(math.cos(o.angle) * R, math.sin(o.angle) * R + H, 0)
		up = Vector3.zAxis
	else
		pos = tp + Vector3.new(math.cos(o.angle) * R, H, math.sin(o.angle) * R)
	end
	if Config.OrbitSmart then
		local okc, np = pcall(Feat.orbitClear, tp, pos, dt, char)
		if okc and np then pos = np end
	end
	if Config.OrbitFace or lock then
		o.cf = CFrame.lookAt(pos, tp, up)
	else
		o.cf = CFrame.lookAt(pos, Vector3.new(tp.X, pos.Y, tp.Z))
	end
	Feat.orbitApply()

	if Config.OrbitAttack and now - o.lastAtk >= 1 / math.max(Config.OrbitAttackCPS, 1) then
		o.lastAtk = now
		Feat.m1(char)
	end

	if now - o.lastInfo > 0.3 then
		o.lastInfo = now
		local tname = t.Parent and t.Parent.Name or "?"
		local hp = o.hum and math.floor(o.hum.Health) or 0
		local mhp = o.hum and math.floor(o.hum.MaxHealth) or 0
		Feat.orbitInfo(tname .. " | HP " .. hp .. "/" .. mhp .. " | " .. math.floor((tp - hrp.Position).Magnitude) .. " st")
		if UI.targetHud then UI.targetHud(tname, hp, mhp, Feat.kills) end
	end
end

conn(RunService.Stepped, guard("orbit-apply", Feat.orbitApply))
conn(RunService.Heartbeat, guard("orbit", Feat.orbitUpdate))
conn(RunService.RenderStepped, guard("orbit-apply", Feat.orbitApply))

-- spin in place
conn(RunService.Heartbeat, guard("spin", function(dt)
	if not Config.SpinOn or Config.OrbitOn or Config.Fly or Feat.walking then return end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if hrp then hrp.CFrame = hrp.CFrame * CFrame.Angles(0, math.rad(Config.SpinSpeed) * dt, 0) end
end))

-- stable camera while orbiting (watch the target)
conn(RunService.RenderStepped, guard("camera", function()
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local want
	local o = Feat.orbit
	if Config.OrbitOn and Config.OrbitStableCam and o.target and o.target.Parent and o.cf then
		want = o.target.Parent:FindFirstChildOfClass("Humanoid")
	end
	if want then
		Feat.camOwned = true
		if cam.CameraSubject ~= want then cam.CameraSubject = want end
	elseif Feat.camOwned then
		Feat.camOwned = false
		local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if h then cam.CameraSubject = h end
	end
end))

Feat.joinJob = function(id)
	id = string.gsub(tostring(id or ""), "%s", "")
	if id == "" then
		notify("Join Job ID", "Type a Job ID first", true)
		return
	end
	pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, id, player) end)
end

-- cycle the orbit target: closest -> next closest -> ...
Feat.nextTarget = function()
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	local cands = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local r = plr ~= player and alive(plr)
		if r and not Feat.isSafe(plr) then cands[#cands + 1] = { plr = plr, d = (r.Position - hrp.Position).Magnitude } end
	end
	if #cands == 0 then return nil end
	table.sort(cands, function(a, b) return a.d < b.d end)
	local cur = string.lower(Config.OrbitTarget or "")
	local idx = 0
	for i, e in ipairs(cands) do
		if cur ~= "" and string.lower(e.plr.Name) == cur then idx = i end
	end
	local nxt = cands[idx % #cands + 1].plr
	Config.OrbitTarget = nxt.Name
	Feat.orbit.target = nil
	pcall(applySync)
	notify("Target", "Now targeting " .. nxt.DisplayName, true)
	return nxt
end

---------------------------------------------------------------------
-- HOME STATS (1x per second)
---------------------------------------------------------------------
task.spawn(function()
	while running do
		local ov = UI.ov
		if ov then
			local ping = 0
			pcall(function() ping = math.floor(StatsService.Network.ServerStatsItem["Data Ping"]:GetValue()) end)
			local s = math.floor(os.clock() - Feat.sessStart)
			ov.lt.Text = "Local time:    " .. os.date("%H:%M:%S")
			ov.st.Text = string.format("Session time:  %d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
			ov.sp.Text = "Server players: " .. #Players:GetPlayers() .. " / " .. Players.MaxPlayers
			ov.en.Text = "Enabled toggles: " .. enabledCount()
			ov.fp.Text = "FPS " .. fpsShown .. " | Ping " .. ping .. " ms"
			ov.it.Text = "Items " .. #lastArr .. " | Alerts " .. #alertArr .. " | Picked " .. pickedCount
			ov.kd.Text = "Kills " .. Feat.kills .. " | Deaths " .. Feat.deaths
		end
		task.wait(1)
	end
end)

---------------------------------------------------------------------
-- CLOSE / CLEANUP
---------------------------------------------------------------------
local function cleanup()
	if not running then return end
	running = false
	Config.OrbitOn, Config.SpinOn, Config.OrbitAttack, Config.Fly, Config.Noclip = false, false, false, false, false
	if Config.AutoSave then saveConfig() end
	pcall(Feat.orbitStop)
	pcall(Feat.stopFly)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and Feat.orig.speed then pcall(function() hum.WalkSpeed = Feat.orig.speed end) end
	if hum and Feat.orig.jump then
		pcall(function()
			hum.UseJumpPower = Feat.orig.jump[1]
			hum.JumpPower = Feat.orig.jump[2]
		end)
	end
	pcall(Feat.restorePrompts)
	pcall(Actions.restoreHold)
	local cam = Workspace.CurrentCamera
	local h2 = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if cam and h2 and Feat.camOwned then pcall(function() cam.CameraSubject = h2 end) end
	for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
	for root in pairs(tracked) do removeEntry(root, true) end
	for plr in pairs(Feat.pl) do Feat.dropPlayer(plr) end
	pcall(function() espFolder:Destroy() end)
	pcall(function() gui:Destroy() end)
	env.SynapseHvH_Cleanup = nil
end

Actions.unload = cleanup
env.SynapseHvH_Cleanup = cleanup
conn(closeBtn.MouseButton1Click, cleanup)

print("Synapse HvH v1.4 loaded")
notify("Synapse HvH v1.4", "Loaded - alerts for: " .. Config.AlertNames, true)
