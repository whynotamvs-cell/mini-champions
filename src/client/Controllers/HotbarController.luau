--!strict
-- The hotbar at the bottom of the screen: your gear at a glance and one tap away.
--   1 Spring Boots: tap to switch them on/off (a purchase prompt if you do not own them yet)
--   2 Skip: how many skips you hold; tap during a run to skip to the next checkpoint
--   3 Pet: your equipped pet; tap to open the pets screen
--   4 Style: trail and finish effect; tap to open the shop
--   5 Music: tap to switch to the next background track (the choice is saved in Settings)
-- Keys 1-5 do the same on a keyboard. Only intents go to the server; it owns every item (docs/ECONOMY.md 9).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Music = require(ReplicatedStorage.Shared.Config.Music)
local Pets = require(ReplicatedStorage.Shared.Config.Pets)
local Components = require(script.Parent.Parent.UI.Components)
local Juice = require(script.Parent.Parent.UI.Juice)
local Net = require(script.Parent.Parent.Net)
local PetModel = require(script.Parent.Parent.UI.PetModel)
local DashController = require(script.Parent.DashController)
local DataController = require(script.Parent.DataController)
local LocalizationController = require(script.Parent.LocalizationController)
local PetsMenuController = require(script.Parent.PetsMenuController)
local ShopController = require(script.Parent.ShopController)
local UIController = require(script.Parent.UIController)

local L = LocalizationController.L
local Theme = Components.Theme

local HotbarController = {}

type Slot = {
	frame: TextButton,
	icon: Frame,
	badge: TextLabel,
	caption: TextLabel,
}

local SLOT_SIZE = 62
local SLOT_GAP = 8

local slots: { Slot } = {}
local running = false
local petIconId = ""
local petViewport: ViewportFrame? = nil
local petBuilt: PetModel.Built? = nil

local function snapshot()
	return DataController:Get()
end

local function slotButton(index: number, parent: Frame, onActivated: () -> ()): Slot
	local button = Components.button({
		Name = `Slot{index}`,
		Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE),
		Position = UDim2.fromOffset((index - 1) * (SLOT_SIZE + SLOT_GAP), 0),
		BackgroundColor3 = Theme.Panel,
		ZIndex = 21,
		Parent = parent,
	}, onActivated)
	button.Text = ""
	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.new(1, -10, 1, -22)
	icon.Position = UDim2.fromOffset(5, 3)
	icon.ZIndex = 22
	icon.Parent = button
	local badge = Components.label({
		Name = "Badge",
		Size = UDim2.fromOffset(26, 22),
		Position = UDim2.new(1, -2, 0, 2),
		AnchorPoint = Vector2.new(1, 0),
		MaxTextSize = 18,
		ZIndex = 24,
		Parent = button,
	})
	local caption = Components.label({
		Name = "Caption",
		Size = UDim2.new(1, -6, 0, 16),
		Position = UDim2.new(0, 3, 1, -18),
		MaxTextSize = 14,
		ZIndex = 23,
		Parent = button,
	})
	local key = Components.label({
		Name = "Key",
		Size = UDim2.fromOffset(18, 16),
		Position = UDim2.fromOffset(4, 2),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.AccentDark,
		MaxTextSize = 14,
		ZIndex = 24,
		Parent = button,
	})
	key.Text = tostring(index)
	return { frame = button, icon = icon, badge = badge, caption = caption }
end

-- A spring coil drawn from bars: a gold plate, three silver rings, a red pad.
local function drawSpring(icon: Frame)
	local function bar(y: number, width: number, height: number, color: Color3)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0)
		f.Position = UDim2.new(0.5, 0, 0, y)
		f.Size = UDim2.fromOffset(width, height)
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.ZIndex = 23
		f.Parent = icon
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = f
		local stroke = Instance.new("UIStroke")
		stroke.Color = Theme.Outline
		stroke.Thickness = 2
		stroke.Parent = f
	end
	bar(2, 30, 7, Color3.fromRGB(255, 205, 60))
	bar(11, 22, 5, Color3.fromRGB(215, 220, 235))
	bar(18, 26, 5, Color3.fromRGB(215, 220, 235))
	bar(25, 22, 5, Color3.fromRGB(215, 220, 235))
	bar(32, 32, 8, Color3.fromRGB(235, 70, 80))
end

local function drawText(icon: Frame, text: string, size: number, color: Color3)
	local label = Components.label({
		Size = UDim2.fromScale(1, 1),
		Text = text,
		TextColor3 = color,
		MaxTextSize = size,
		ZIndex = 23,
		Parent = icon,
	})
	label.TextStrokeTransparency = 0
end

-- The equipped pet as a tiny 3D head-and-shoulders preview.
local function refreshPetIcon(icon: Frame, petId: string)
	if petId == petIconId then
		return
	end
	petIconId = petId
	if petViewport then
		petViewport:Destroy()
		petViewport = nil
		petBuilt = nil
	end
	local pet = Pets.ById[petId]
	if pet == nil then
		return
	end
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(150, 150, 160)
	viewport.LightColor = Color3.fromRGB(255, 255, 255)
	viewport.ZIndex = 23
	viewport.Parent = icon
	local built = PetModel.build(pet, viewport)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 45
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.7, -3.8), Vector3.new(0, 0.3, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	petViewport = viewport
	petBuilt = built
	PetModel.place(built, CFrame.Angles(0, math.rad(-20), 0), 0, { moving = false, air = false, joy = false })
end

local function render()
	local data = snapshot()
	if #slots < 5 then
		return
	end
	local shop = if data then data.Shop else nil
	-- 1: Spring Boots
	local boots = slots[1]
	local owned = shop ~= nil and shop.SpringBoots
	local on = shop ~= nil and owned and shop.SpringOn
	boots.caption.Text = L(if on then "Hotbar.BootsOn" elseif owned then "Hotbar.Boots" else "Hotbar.BootsBuy")
	boots.badge.Text = ""
	boots.frame.BackgroundColor3 = if on then Theme.Good elseif owned then Theme.Panel else Theme.Muted
	-- 2: Skip
	local skip = slots[2]
	local tokens = if shop then shop.SkipTokens else 0
	skip.caption.Text = L("Hotbar.Skip")
	skip.badge.Text = tostring(tokens)
	skip.frame.BackgroundColor3 = if running and tokens > 0 then Theme.Good else Theme.Panel
	-- 3: Pet
	local pet = slots[3]
	local petId = if data then data.Pets.Equipped else ""
	pet.caption.Text = L("Hotbar.Pet")
	pet.badge.Text = ""
	refreshPetIcon(pet.icon, petId)
	local plus = pet.icon:FindFirstChild("Plus")
	if plus and plus:IsA("GuiObject") then
		plus.Visible = petId == ""
	end
	-- 4: Style
	local style = slots[4]
	style.caption.Text = L("Hotbar.Style")
	style.badge.Text = ""
	-- 5: Music
	local music = slots[5]
	local trackId = if data then data.Settings.MusicTrack else Music.Default
	music.caption.Text = L(`Music.Track.{trackId}`)
	music.badge.Text = ""
end

local function onBoots()
	local data = snapshot()
	if data == nil then
		return
	end
	if data.Shop.SpringBoots then
		Net.fireServer("SetSpring", not data.Shop.SpringOn)
	else
		ShopController:Prompt("spring")
	end
end

local function onSkip()
	local data = snapshot()
	if data == nil then
		return
	end
	if not running then
		UIController:Toast("Shop.Skip.NoRun")
	elseif data.Shop.SkipTokens > 0 then
		Net.fireServer("UseSkip")
	else
		ShopController:Prompt("skip")
	end
end

local function onMusic()
	local data = snapshot()
	if data == nil then
		return
	end
	local nextId = Music.nextId(data.Settings.MusicTrack)
	if nextId ~= data.Settings.MusicTrack then
		Net.fireServer("UpdateSettings", { MusicTrack = nextId })
		UIController:Toast("Music.Changed", { name = L(`Music.Track.{nextId}`) })
	end
end

local function build(canvas: Frame)
	local width = 5 * SLOT_SIZE + 4 * SLOT_GAP
	local bar = Instance.new("Frame")
	bar.Name = "Hotbar"
	bar.BackgroundTransparency = 1
	bar.Size = UDim2.fromOffset(width, SLOT_SIZE)
	bar.Position = UDim2.new(0.5, 0, 1, -10)
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.ZIndex = 20
	bar.Parent = canvas
	slots = {
		slotButton(1, bar, onBoots),
		slotButton(2, bar, onSkip),
		slotButton(3, bar, function()
			PetsMenuController:Toggle()
		end),
		slotButton(4, bar, function()
			ShopController:Toggle()
		end),
		slotButton(5, bar, onMusic),
	}
	drawSpring(slots[1].icon)
	drawText(slots[2].icon, "»", 38, Color3.fromRGB(120, 255, 160))
	drawText(slots[4].icon, "★", 34, Color3.fromRGB(255, 205, 60))
	drawText(slots[5].icon, "♪", 36, Color3.fromRGB(120, 200, 255))
	local plus = Components.label({
		Name = "Plus",
		Size = UDim2.fromScale(1, 1),
		Text = "+",
		MaxTextSize = 34,
		ZIndex = 22,
		Parent = slots[3].icon,
	})
	plus.TextTransparency = 0.5
end

function HotbarController:Init()
	DataController.Changed:Connect(render)
	LocalizationController.Changed:Connect(render)
	DashController.Event:Connect(function(event)
		local kind = event.kind
		if kind == "start" then
			running = true
		elseif kind == "finish" or kind == "abandon" or kind == "cancel" then
			running = false
		end
		render()
	end)
end

function HotbarController:Start()
	build(UIController:GetCanvas())
	render()
	-- Keys 1-4 on a keyboard.
	local handlers: { [Enum.KeyCode]: () -> () } = {
		[Enum.KeyCode.One] = onBoots,
		[Enum.KeyCode.Two] = onSkip,
		[Enum.KeyCode.Three] = function()
			PetsMenuController:Toggle()
		end,
		[Enum.KeyCode.Four] = function()
			ShopController:Toggle()
		end,
		[Enum.KeyCode.Five] = onMusic,
	}
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local handler = handlers[input.KeyCode]
		if handler then
			handler()
			local slotIndex = if input.KeyCode == Enum.KeyCode.One
				then 1
				elseif input.KeyCode == Enum.KeyCode.Two then 2
				elseif input.KeyCode == Enum.KeyCode.Three then 3
				elseif input.KeyCode == Enum.KeyCode.Four then 4
				else 5
			Juice.pop(slots[slotIndex].frame, 0.92, 0.2)
		end
	end)
	-- The pet icon turns slowly.
	game:GetService("RunService").RenderStepped:Connect(function()
		local built = petBuilt
		if built then
			local t = os.clock()
			PetModel.place(
				built,
				CFrame.Angles(0, math.sin(t * 1.2) * 0.7, 0),
				t,
				{ moving = true, air = false, joy = false }
			)
		end
	end)
end

return HotbarController
