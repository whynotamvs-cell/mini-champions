--!strict
-- The Aura counter that hangs above every player (the player attribute "Aura" set by AuraService): the
-- faster you finish tracks, the higher it is and the hotter its colour. Display only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Formulas = require(ReplicatedStorage.Shared.Utilities.Formulas)
local Components = require(script.Parent.Parent.UI.Components)
local Juice = require(script.Parent.Parent.UI.Juice)
local LocalizationController = require(script.Parent.LocalizationController)

local L = LocalizationController.L

local AuraController = {}

type Tag = { gui: BillboardGui, label: TextLabel, total: number }

local TIER_COLORS = {
	Color3.fromRGB(190, 195, 215),
	Color3.fromRGB(90, 170, 255),
	Color3.fromRGB(190, 110, 255),
	Color3.fromRGB(255, 205, 60),
}

local tags: { [Player]: Tag } = {}

local function render(player: Player)
	local tag = tags[player]
	if tag == nil then
		return
	end
	local total = player:GetAttribute("Aura")
	local value = if type(total) == "number" then total else 0
	local tier = Formulas.auraTier(value)
	tag.label.Text = L("Aura.Label", { aura = value })
	tag.label.TextColor3 = TIER_COLORS[tier]
	tag.gui.Enabled = value > 0
	if value ~= tag.total and tag.total > 0 then
		Juice.pop(tag.label, 1.5, 0.45)
	end
	tag.total = value
end

local function attach(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if head == nil or not head:IsA("BasePart") then
		return
	end
	local old = tags[player]
	if old then
		old.gui:Destroy()
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "AuraTag"
	gui.Size = UDim2.fromOffset(190, 34)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 90
	gui.Adornee = head
	gui.Parent = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Components.Theme.Font
	label.TextScaled = true
	label.AutoLocalize = false
	label.TextStrokeColor3 = Components.Theme.TextStroke
	label.TextStrokeTransparency = 0.1
	label.Parent = gui
	tags[player] = { gui = gui, label = label, total = 0 }
	render(player)
end

function AuraController:Init()
	LocalizationController.Changed:Connect(function()
		for player in tags do
			render(player)
		end
	end)
end

function AuraController:Start()
	local function watch(player: Player)
		player:GetAttributeChangedSignal("Aura"):Connect(function()
			render(player)
		end)
		player.CharacterAdded:Connect(function()
			task.wait(0.5)
			attach(player)
		end)
		task.defer(attach, player)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		tags[player] = nil
	end)
end

return AuraController
