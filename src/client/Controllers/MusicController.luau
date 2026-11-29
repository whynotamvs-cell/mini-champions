--!strict
-- Background music: plays the track chosen in Settings.MusicTrack, fading in at the start and cross-fading
-- when the player picks another one. Plays through the "Music" SoundGroup (the music volume in Settings
-- scales it). Silent while the chosen track has no uploaded asset.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Music = require(ReplicatedStorage.Shared.Config.Music)
local DataController = require(script.Parent.DataController)

local MusicController = {}

local currentId: string? = nil
local currentSound: Sound? = nil

local function musicGroup(): SoundGroup
	local existing = SoundService:FindFirstChild("Music")
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = "Music"
	group.Parent = SoundService
	return group
end

local function play(trackId: string, fadeSeconds: number)
	local track = Music.ById[trackId]
	if track == nil or track.Asset == "" or trackId == currentId then
		return
	end
	local old = currentSound
	if old then
		local fade = TweenService:Create(old, TweenInfo.new(Music.crossFadeSec, Enum.EasingStyle.Sine), { Volume = 0 })
		fade.Completed:Once(function()
			old:Destroy()
		end)
		fade:Play()
	end
	local sound = Instance.new("Sound")
	sound.Name = `Music_{trackId}`
	sound.SoundId = track.Asset
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = musicGroup()
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(fadeSeconds, Enum.EasingStyle.Sine), { Volume = track.Volume }):Play()
	currentId = trackId
	currentSound = sound
	-- A track that never loads (rejected by moderation, no network) must not leave the game silent.
	task.delay(10, function()
		if currentSound == sound and not sound.IsLoaded and trackId ~= Music.Default then
			currentId = nil
			play(Music.Default, Music.crossFadeSec)
		end
	end)
end

local function chosen(): string
	local snapshot = DataController:Get()
	local id = if snapshot then snapshot.Settings.MusicTrack else Music.Default
	local track = Music.ById[id]
	if track == nil or track.Asset == "" then
		return Music.Default
	end
	return id
end

function MusicController:Init()
	DataController.Changed:Connect(function()
		play(chosen(), Music.crossFadeSec)
	end)
end

function MusicController:Start()
	play(chosen(), Music.fadeInSec)
end

return MusicController
