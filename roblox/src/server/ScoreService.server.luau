-- Server: keeps each player's best score in a DataStore and shows it on the
-- leaderboard. The game itself runs on the client, so scores are reported by
-- the client; the server only sanity-checks and rate-limits them.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- The game is GUI-only, so no character is needed.
Players.CharacterAutoLoads = false

local SubmitScore = Instance.new("RemoteEvent")
SubmitScore.Name = "SubmitScore"
SubmitScore.Parent = ReplicatedStorage

local GetBestScore = Instance.new("RemoteFunction")
GetBestScore.Name = "GetBestScore"
GetBestScore.Parent = ReplicatedStorage

local MAX_SCORE = 10_000_000
local MIN_SUBMIT_INTERVAL = 2

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore("GridPuzzleBestScores")
	end)
	if ok then
		store = result
	else
		warn("[ScoreService] DataStore unavailable, best scores won't be saved:", result)
	end
end

local best: { [Player]: number } = {}
local dirty: { [Player]: boolean } = {}
local lastSubmit: { [Player]: number } = {}

local function key(p: Player): string
	return "u_" .. p.UserId
end

local function setLeaderstat(p: Player, value: number)
	local stats = p:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild("Kỷ lục")
	if v then
		(v :: IntValue).Value = value
	end
end

local function load(p: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local v = Instance.new("IntValue")
	v.Name = "Kỷ lục"
	v.Parent = stats
	stats.Parent = p

	best[p] = 0
	if store then
		local ok, value = pcall(function()
			return (store :: DataStore):GetAsync(key(p))
		end)
		if ok and typeof(value) == "number" then
			best[p] = value
		elseif not ok then
			warn("[ScoreService] load failed for", p.Name, value)
		end
	end
	setLeaderstat(p, best[p])
end

local function save(p: Player)
	if not store or not dirty[p] then
		return
	end
	local value = best[p]
	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(key(p), function(old)
			if typeof(old) == "number" and old >= value then
				return nil -- keep the higher stored score
			end
			return value
		end)
	end)
	if ok then
		dirty[p] = nil
	else
		warn("[ScoreService] save failed for", p.Name, err)
	end
end

Players.PlayerAdded:Connect(load)
for _, p in Players:GetPlayers() do
	task.spawn(load, p)
end

Players.PlayerRemoving:Connect(function(p)
	save(p)
	best[p] = nil
	dirty[p] = nil
	lastSubmit[p] = nil
end)

game:BindToClose(function()
	for _, p in Players:GetPlayers() do
		task.spawn(save, p)
	end
	task.wait(2)
end)

SubmitScore.OnServerEvent:Connect(function(p, score)
	if typeof(score) ~= "number" or score ~= score or score < 0 or score > MAX_SCORE then
		return
	end
	local now = os.clock()
	if lastSubmit[p] and now - lastSubmit[p] < MIN_SUBMIT_INTERVAL then
		return
	end
	lastSubmit[p] = now
	score = math.floor(score)
	if score > (best[p] or 0) then
		best[p] = score
		dirty[p] = true
		setLeaderstat(p, score)
	end
end)

GetBestScore.OnServerInvoke = function(p)
	-- Wait briefly for the initial load if it is still running.
	local t = 0
	while best[p] == nil and t < 5 do
		t += task.wait(0.1)
	end
	return best[p] or 0
end

-- Save periodically so a crash loses little.
task.spawn(function()
	while true do
		task.wait(60)
		for _, p in Players:GetPlayers() do
			task.spawn(save, p)
		end
	end
end)
