--!strict
-- Aura: a status counter earned by finishing tracks fast (docs/ECONOMY.md 11). It is derived from the best
-- times (Formulas.auraTotal), never stored or spent, and published as the player attribute "Aura" so every
-- client can show it above the player (AuraController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Formulas = require(ReplicatedStorage.Shared.Utilities.Formulas)

local PlayerDataService = require(script.Parent.PlayerDataService)
local ObstacleDash = require(script.Parent.Minigames.ObstacleDash)

local AuraService = {}

local function publish(player: Player)
	local data = PlayerDataService:Get(player)
	if data and player.Parent == Players then
		player:SetAttribute("Aura", Formulas.auraTotal(data))
	end
end

function AuraService:Init()
	PlayerDataService.Loaded:Connect(publish)
	ObstacleDash.Finished:Connect(publish)
end

function AuraService:Start() end

return AuraService
