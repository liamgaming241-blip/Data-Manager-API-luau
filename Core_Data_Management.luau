
local DataManager = {}

--==================================================
-- Services
--==================================================

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

--==================================================
-- Dependencies
--==================================================

local Profiles_Registry = require(script.Parent.Profiles_Registry)
local DefaultData = require(script.Parent.DefaultData)
local SessionManager = require(script.Parent.SessionManager)

--==================================================
-- DataStore
--==================================================

local PlayerDataStore

local function GetPlayerDataStore()
	if not PlayerDataStore then
		PlayerDataStore = DataStoreService:GetDataStore("PlayerData")
	end
	return PlayerDataStore
end

--==================================================
-- Constants
--==================================================

local MAX_RETRIES = 3

--==================================================
-- Internal Functions
--==================================================

local function GetKey(Player: Player)
	return `Plr_{Player.UserId}`
end

local function DeepCopy(Original)
	if type(Original) ~= "table" then
		return Original
	end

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

local function Reconcile(Data, Template)
	for Key, Value in Template do
		if Data[Key] == nil or type(Data[Key]) ~= type(Value) then
			Data[Key] = DeepCopy(Value)

		elseif type(Value) == "table" then
			Reconcile(Data[Key], Value)
		end
	end

	return Data
end

local function CreateProfile(Data)
	return {
		Data = Data,

		Status = {
			Loaded = true,
			Releasing = false,
			Dirty = false,
			Revision = 0
		}
	}
end

local function IsPlayerPresent(Player: Player)
	return Player.Parent == Players
end

--==================================================
-- Data Loading
--==================================================

function DataManager.Load(Player: Player)
	if Profiles_Registry.GetProfile(Player) then
		warn(`Profile already exists: {Player.Name}`)
		return false
	end

	local Data, Success, Failure = SessionManager.Lock(Player)

	if not Success then
		return false, Failure
	end

	-- Player may have left during loading
	if not IsPlayerPresent(Player) then
		SessionManager.Unlock(Player)
		return false
	end

	if type(Data) ~= "table" then
		warn(`Invalid data received for: {Player.Name}`)
		SessionManager.Unlock(Player)
		return false
	end

	local ReconcileSuccess, ReconciledData = pcall(Reconcile, Data, DefaultData)
	if not ReconcileSuccess then
		warn(`Failed to reconcile data for {Player.Name}: {ReconciledData}`)
		SessionManager.Unlock(Player)
		return false, { Code = "RECONCILE_FAILED" }
	end
	Data = ReconciledData

	local Profile = CreateProfile(Data)

	Profiles_Registry.AddProfile(Player, Profile)

	print(`Successfully loaded {Player.Name}`)
	return true
end

--==================================================
-- Data Saving
--==================================================

function DataManager.Save(Player: Player)
	local Profile = Profiles_Registry.GetProfile(Player)

	if not Profile or not Profile.Status.Loaded then
		return false
	end

	local SessionId = SessionManager.GetSessionId(Player)

	if not SessionId then
		warn(`Session not found: {Player.Name}`)
		return false
	end

	-- Avoid unnecessary writes
	if not Profile.Status.Dirty then
		return true
	end

	local DataToSave = DeepCopy(Profile.Data)
	local SaveRevision = Profile.Status.Revision
	local Key = GetKey(Player)

	for Attempt = 1, MAX_RETRIES do

		local Success, Result = pcall(function()
			return GetPlayerDataStore():UpdateAsync(Key, function(Stored)

				if not Stored or not Stored.Session then
					return nil
				end

				if Stored.Session.SessionId ~= SessionId then
					return nil
				end

				Stored.Data = DataToSave

				Stored.Session.ExpiresAt =
					os.time() + SessionManager.GetLockDuration()

				return Stored, { Player.UserId }
			end)
		end)

		if Success and Result then
			if Profile.Status.Revision == SaveRevision then
				Profile.Status.Dirty = false
			end

			print(`Successfully saved {Player.Name}`)

			return true
		end

		warn(`Save attempt {Attempt} failed for {Player.Name}: {Result}`)

		if Attempt < MAX_RETRIES then
			task.wait(2 ^ (Attempt - 1))
		end
	end

	return false
end

--==================================================
-- Profile Lifecycle
--==================================================

function DataManager.UnloadData(Player: Player)
	local Profile = Profiles_Registry.GetProfile(Player)

	if not Profile then
		return false
	end

	if not Profile.Status.Releasing then
		warn(`Cannot unload active profile: {Player.Name}`)
		return false
	end

	Profile.Status.Loaded = false

	Profiles_Registry.RemoveProfile(Player)

	return true
end

function DataManager.ReleaseProfile(Player: Player)
	local Profile = Profiles_Registry.GetProfile(Player)

	if not Profile then
		warn(`No profile found: {Player.Name}`)
		return false
	end

	if Profile.Status.Releasing then
		return false
	end

	-- Block further modifications
	Profile.Status.Releasing = true

	-- Save final data
	local Success = DataManager.Save(Player)

	if not Success then
		warn(`Failed to save before release: {Player.Name}`)

		Profile.Status.Releasing = false
		return false
	end

	-- Release session ownership
	local Unlocked = SessionManager.Unlock(Player)

	if not Unlocked then
		warn(`Failed to unlock session: {Player.Name}`)

		Profile.Status.Releasing = false
		return false
	end

	-- Remove profile from memory
	DataManager.UnloadData(Player)

	print(`Successfully released {Player.Name}`)

	return true
end

--==================================================
-- Public Getters
--==================================================

function DataManager.GetData(Player: Player)
	local Profile = Profiles_Registry.GetProfile(Player)

	if not Profile or not Profile.Status.Loaded then
		return nil
	end

	return Profile.Data
end

function DataManager.RenewSession(Player: Player)
	if not Profiles_Registry.GetProfile(Player) then
		return false
	end

	return SessionManager.Renew(Player)
end

function DataManager.IsLoaded(Player: Player)
	local Profile = Profiles_Registry.GetProfile(Player)

	return Profile ~= nil and Profile.Status.Loaded
end

function DataManager.IsReleasing(Player: Player)
	local Profile = Profiles_Registry.GetProfile(Player)

	return Profile ~= nil and Profile.Status.Releasing
end

return DataManager
