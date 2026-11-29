--!strict
-- Background music: our own looping tracks (assets/audio/*.wav, composed and rendered by tools/gen_music.py
-- and tools/gen_music_styles.py: own work, no samples or third-party audio). The player picks one from the
-- hotbar; the choice is saved in Settings.MusicTrack. Tracks play through the "Music" SoundGroup, so the
-- music volume in Settings applies. A track whose `Asset` is "" is not uploaded yet and is skipped.

export type Track = {
	Id: string,
	-- "rbxassetid://<id>" once the file is uploaded as an Audio asset.
	Asset: string,
	-- Volume of the track itself (the player's Settings volume scales it further).
	Volume: number,
}

local function track(id: string, asset: string, volume: number): Track
	return table.freeze({ Id = id, Asset = asset, Volume = volume }) :: Track
end

local Tracks: { Track } = {
	track("calm", "rbxassetid://122894863225960", 0.55),
	track("phonk", "rbxassetid://103887151029107", 0.5),
	track("lofi", "rbxassetid://87382287726362", 0.55),
	track("chiptune", "rbxassetid://125727756214678", 0.45),
}

local ById: { [string]: Track } = {}
for _, entry in Tracks do
	ById[entry.Id] = entry
end

local Music = {}

Music.Tracks = table.freeze(Tracks)
Music.ById = table.freeze(ById)
Music.Default = "calm"
-- Seconds of fade-in when the game starts, and of the cross-fade when the track changes.
Music.fadeInSec = 4
Music.crossFadeSec = 0.8

-- Ids that can be chosen: the tracks that are uploaded.
function Music.playableIds(): { string }
	local ids = {}
	for _, entry in Tracks do
		if entry.Asset ~= "" then
			table.insert(ids, entry.Id)
		end
	end
	return ids
end

-- Every id, for validating what the client sends.
function Music.allIds(): { string }
	local ids = {}
	for _, entry in Tracks do
		table.insert(ids, entry.Id)
	end
	return ids
end

-- The track after `currentId` among the playable ones (wraps around); the default when nothing is playable.
function Music.nextId(currentId: string): string
	local ids = Music.playableIds()
	if #ids == 0 then
		return Music.Default
	end
	local index = table.find(ids, currentId)
	return ids[if index then index % #ids + 1 else 1]
end

return Music
