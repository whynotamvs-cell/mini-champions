--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local Music = require(ReplicatedStorage.Shared.Config.Music)
local TableUtil = require(ReplicatedStorage.Shared.Utilities.TableUtil)
local Services = ServerScriptService.Server.Services
local SettingsLogic = require(Services.Logic.SettingsLogic)
local Template = require(Services.PlayerData.Template)
local Validate = require(Services.PlayerData.Validate)

describe("Config.Music", function()
	it("has unique ids, a valid asset or an empty one (not uploaded) and a quiet volume", function()
		local seen: { [string]: boolean } = {}
		for _, track in Music.Tracks do
			expect(seen[track.Id]).toBeNil()
			seen[track.Id] = true
			expect(track.Asset == "" or string.match(track.Asset, "^rbxassetid://%d+$") ~= nil).toBe(true)
			expect(track.Volume > 0 and track.Volume <= 0.7).toBe(true)
		end
		expect(Music.ById[Music.Default]).never.toBeNil()
	end)

	it("keeps the fades short", function()
		expect(Music.fadeInSec >= 0 and Music.fadeInSec <= 10).toBe(true)
		expect(Music.crossFadeSec >= 0 and Music.crossFadeSec <= 3).toBe(true)
	end)

	it("the default track is always playable (uploaded)", function()
		expect(Music.ById[Music.Default].Asset ~= "").toBe(true)
		expect(table.find(Music.playableIds(), Music.Default) ~= nil).toBe(true)
	end)

	it("nextId cycles through the playable tracks and wraps around", function()
		local ids = Music.playableIds()
		expect(#ids >= 1).toBe(true)
		local id = ids[1]
		for _ = 1, #ids do
			id = Music.nextId(id)
		end
		expect(id).toBe(ids[1])
		expect(Music.nextId("nonsense")).toBe(ids[1])
	end)
end)

describe("Settings.MusicTrack", function()
	it("accepts a known track id and drops anything else", function()
		expect(SettingsLogic.sanitize({ MusicTrack = "phonk" }).MusicTrack).toBe("phonk")
		expect(SettingsLogic.isEmpty(SettingsLogic.sanitize({ MusicTrack = "evil.mp3" }))).toBe(true)
		expect(SettingsLogic.isEmpty(SettingsLogic.sanitize({ MusicTrack = 5 } :: any))).toBe(true)
	end)

	it("is saved, valid by default and repaired when unknown", function()
		local data = TableUtil.deepCopy(Template)
		expect(data.Settings.MusicTrack).toBe("calm")
		SettingsLogic.apply(data, SettingsLogic.sanitize({ MusicTrack = "lofi" }))
		expect(data.Settings.MusicTrack).toBe("lofi")
		expect(#Validate.issues(data)).toBe(0)
		data.Settings.MusicTrack = "ghost"
		expect(#Validate.repair(data) > 0).toBe(true)
		expect(data.Settings.MusicTrack).toBe("calm")
	end)
end)

return nil
