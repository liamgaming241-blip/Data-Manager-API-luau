--[[
	Created By Pepeulindo241/ @pedro_lindo_241
	DataManagerAPI
	Place this ModuleScript and its child modules in ServerScriptService.
	The API initializes player loading, autosaving, session renewal and release
	automatically. Only DefaultData needs to be adapted for each experience.
]]

local Players = game:GetService("Players")

local Core = require(script.Core_Data_Management)
local Data = require(script.Data_Manipulation)

local API = {}
local initialized = false
local loadingPlayers = {}
local loadFailed = Instance.new("BindableEvent")
local dataLoaded = Instance.new("BindableEvent")

API.DataLoaded = dataLoaded.Event
API.LoadFailed = loadFailed.Event

local function loadPlayer(player)
	if player.Parent ~= Players then
		return false
	end
	if Core.IsLoaded(player) then
		return true
	end
	-- PlayerAdded and the already-connected-player scan can race at startup.
	if loadingPlayers[player] then
		return false
	end
	loadingPlayers[player] = true

	local callSucceeded, success, failure = pcall(Core.Load, player)
	loadingPlayers[player] = nil
	if not callSucceeded then
		warn(("DataManagerAPI: erro inesperado ao carregar %s: %s"):format(player.Name, tostring(success)))
		failure = { Code = "LOAD_ERROR" }
		success = false
	end
	if success then
		dataLoaded:Fire(player, Core.GetData(player))
	else
		loadFailed:Fire(player, failure)
		if player.Parent == Players then
			if failure and failure.Code == "SESSION_LOCKED" then
				player:Kick(("Seus dados ainda estão abertos em outro servidor. Aguarde cerca de %d segundos e tente novamente."):format(failure.SecondsRemaining or 0))
			else
				player:Kick("Não foi possível carregar seus dados. Verifique o acesso ao DataStore e tente novamente.")
			end
		end
	end

	return success
end

function API.Init()
	if initialized then
		return API
	end
	initialized = true

	Players.PlayerAdded:Connect(function(player)
		task.spawn(loadPlayer, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		if Core.IsLoaded(player) then
			local released = Core.ReleaseProfile(player)
			if not released then
				warn(("DataManagerAPI: falha ao salvar/liberar dados de %s; a sessão expira automaticamente."):format(player.Name))
			end
		end
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end

	-- Save changes and renew session ownership without requiring game scripts.
	task.spawn(function()
		while initialized do
			task.wait(60)
			for _, player in Players:GetPlayers() do
				if Core.IsLoaded(player) then
					task.spawn(function()
						Core.Save(player)
						Core.RenewSession(player)
					end)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for _, player in Players:GetPlayers() do
			if Core.IsLoaded(player) then
				pending += 1
				task.spawn(function()
						Core.ReleaseProfile(player)
						pending -= 1
				end)
			end
		end

		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	return API
end

function API.OnDataLoaded(callback)
	assert(type(callback) == "function", "OnDataLoaded expects a function")
	return dataLoaded.Event:Connect(callback)
end

function API.OnLoadFailed(callback)
	assert(type(callback) == "function", "OnLoadFailed expects a function")
	return loadFailed.Event:Connect(callback)
end

function API.WaitForData(player, timeout)
	if Core.IsLoaded(player) then
		return Core.GetData(player)
	end

	local startedAt = os.clock()
	while player.Parent == Players do
		if Core.IsLoaded(player) then
			return Core.GetData(player)
		end
		if timeout and os.clock() - startedAt >= timeout then
			return nil
		end
		task.wait(0.05)
	end
	return nil
end

function API.GetData(player)
	return Core.GetData(player)
end

function API.IsLoaded(player)
	return Core.IsLoaded(player)
end

function API.IsReleasing(player)
	return Core.IsReleasing(player)
end

function API.Save(player)
	return Core.Save(player)
end

function API.GetValue(player, path)
	return Data.GetValue(player, path)
end

function API.SetValue(player, path, value)
	return Data.SetValue(player, path, value)
end

function API.Increment(player, path, amount)
	return Data.Increment(player, path, amount)
end

function API.Decrement(player, path, amount)
	return Data.Decrement(player, path, amount)
end

function API.Insert(player, path, value)
	return Data.Insert(player, path, value)
end

function API.Remove(player, path, value)
	return Data.Remove(player, path, value)
end

function API.Update(player, path, callback)
	return Data.Update(player, path, callback)
end

function API.ResetData(player)
	return Data.ResetData(player)
end

-- Initialize as soon as the bootstrap Script requires this module.
API.Init()

return API

