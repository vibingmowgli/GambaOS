-- Spelens egna ljud (Sounds\*.mp3) och bakgrundsmelodier.
-- Allt går via huvudvolymen, så att spelets egna av/på-knappar alltid gäller.
local _, AB = ...

local S = {}
AB.CandySound = S

local PATH = "Interface\\AddOns\\GambaOS\\Sounds\\"
local TRACKS = { music = 64, dmusic = 60, smusic = 60, rmusic = 48, jmusic = 48, vmusic = 48, vrush = 32 } -- melodiernas längd i sekunder
local handles = {} -- [namn] = det som spelas nu
local wanted = {} -- melodier som är på. Den som slogs på sist hörs
local playing, again -- melodin som hörs, och när den ska börja om

function S.Play(name)
	local ok, handle = PlaySoundFile(PATH .. name .. ".mp3", "Master")
	handles[name] = ok and handle or nil
	return ok
end

function S.Stop(name, fade)
	if handles[name] then StopSound(handles[name], fade or 0) end
	handles[name] = nil
end

local function Loop()
	-- Gick det inte att spela nu? Försök igen strax.
	again = GetTime() + (S.Play(playing) and TRACKS[playing] or 2)
end

function S.Music(on, track)
	local at
	for i, name in ipairs(wanted) do
		if name == track then at = i end
	end
	if on and not at then wanted[#wanted + 1] = track elseif not on and at then table.remove(wanted, at) end

	local top = wanted[#wanted]
	if top == playing then return end
	if playing then S.Stop(playing, 500) else PlayMusic(PATH .. "silence.mp3") end -- tystar zonens musik så länge
	playing = top
	if top then
		Loop()
	else
		again = nil
		StopMusic()
	end
end

-- Startar om melodin när ett varv är slut.
function S.Tick()
	if again and GetTime() >= again then Loop() end
end
