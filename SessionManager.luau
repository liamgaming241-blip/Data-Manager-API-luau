
local SessionManager = {}

--==================================================
-- Dependencies
--==================================================

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")

local PlayerDataStore

local function GetPlayerDataStore()
	if not PlayerDataStore then
		PlayerDataStore = DataStoreService:GetDataStore("PlayerData")
	end
	return PlayerDataStore
end

--==================================================
-- Configuration
--==================================================

local LOCK_DURATION = 180
local MAX_RETRIES = 6

--==================================================
-- Internal State
--==================================================

local ActiveSessions = {}

--==================================================
-- Internal Functions
--==================================================

local function GetKey(Player: Player)
	return `Plr_{Player.UserId}`
end

local function DeepCopy(Original)
	local Copy = {}

	for Key, Value in Original do
		if type(Value) == "table" then
			Copy[Key] = DeepCopy(Value)
		else
			Copy[Key] = Value
		end
	end

	return Copy
end

local function CreateSession(Player: Player)
	return {
		SessionId = HttpService:GenerateGUID(false),
		JobId = game.JobId,
		PlaceId = game.PlaceId,
		ExpiresAt = os.time() + LOCK_DURATION
	}
end

--==================================================
-- Public Functions
--==================================================

function SessionManager.GetSessionId(Player: Player)
	local Session = ActiveSessions[Player.UserId]

	return Session and Session.SessionId
end

function SessionManager.GetLockDuration()
	return LOCK_DURATION
end

--==================================================
-- Lock
--==================================================

function SessionManager.Lock(Player: Player)
	local UserId = Player.UserId

	if ActiveSessions[UserId] then
		warn(`Session already exists locally: {Player.Name}`)
		return nil, false
	end

	local Key = GetKey(Player)
	local Session = CreateSession(Player)
	local LockJobId = nil
	local LockExpiresAt = nil

	for Attempt = 1, MAX_RETRIES do
		local Success, Result = pcall(function()
			return GetPlayerDataStore():UpdateAsync(Key, function(Stored)
				local Data

				if Stored == nil then
					Data = {}
				elseif type(Stored.Data) == "table" then
					Data = Stored.Data
				elseif type(Stored) == "table" then
					-- Legacy data migration
					Data = Stored
				else
					return nil
				end

				local ExistingSession = Stored
					and type(Stored.Data) == "table"
					and Stored.Session

				-- Another server owns this profile
				if ExistingSession
					and type(ExistingSession.ExpiresAt) == "number"
					and ExistingSession.ExpiresAt > os.time()
				then
					LockJobId = ExistingSession.JobId
					LockExpiresAt = ExistingSession.ExpiresAt
					return nil
				end

				return {
					Data = Data,
					Session = Session
				}, { UserId }
			end)
		end)

		if Success and Result then
			if Result.Session
				and Result.Session.SessionId == Session.SessionId
			then
				ActiveSessions[UserId] = Session

				print(`Session acquired: {Player.Name}`)

				return Result.Data, true
			end
		elseif not Success then
			warn(`Lock attempt {Attempt} failed: {Result}`)
		end

		if Attempt < MAX_RETRIES then
			task.wait(math.min(2 ^ (Attempt - 1), 15))
		end
	end

	if LockExpiresAt and LockExpiresAt > os.time() then
		local SecondsRemaining = LockExpiresAt - os.time()
		warn(("Profile lock conflict for %s: another server (JobId %s) owns this profile for about %d more seconds."):format(
			Player.Name,
			tostring(LockJobId or "unknown"),
			SecondsRemaining
		))
		return nil, false, {
			Code = "SESSION_LOCKED",
			JobId = LockJobId,
			SecondsRemaining = SecondsRemaining
		}
	end

	warn(`Failed to acquire session: {Player.Name}`)
	return nil, false, { Code = "ACQUIRE_FAILED" }
end

--==================================================
-- Renew
--==================================================

function SessionManager.Renew(Player: Player)
	local Session = ActiveSessions[Player.UserId]

	if not Session then
		return false
	end

	local Key = GetKey(Player)

	local Success, Result = pcall(function()
		return GetPlayerDataStore():UpdateAsync(Key, function(Stored)
			if not Stored or not Stored.Session then
				return nil
			end

			if Stored.Session.SessionId ~= Session.SessionId then
				return nil
			end

			Stored.Session.ExpiresAt = os.time() + LOCK_DURATION

			return Stored, { Player.UserId }
		end)
	end)

	if not Success or not Result then
		warn(`Failed to renew session: {Player.Name}`)
		return false
	end

	return true
end

--==================================================
-- Unlock
--==================================================

function SessionManager.Unlock(Player: Player)
	local Session = ActiveSessions[Player.UserId]

	if not Session then
		return false
	end

	local Key = GetKey(Player)

	local Success, Result = pcall(function()
		return GetPlayerDataStore():UpdateAsync(Key, function(Stored)
			if not Stored or not Stored.Session then
				return nil
			end

			-- Only the session owner can unlock
			if Stored.Session.SessionId ~= Session.SessionId then
				return nil
			end

			Stored.Session = nil

			return Stored, { Player.UserId }
		end)
	end)

	if not Success or not Result or Result.Session ~= nil then
		warn(`Failed to unlock session: {Player.Name}`)
		return false
	end

	ActiveSessions[Player.UserId] = nil

	print(`Session released: {Player.Name}`)

	return true
end

return SessionManager
