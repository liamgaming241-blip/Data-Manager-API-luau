Data Manager API (Luau)

Plug-and-play player data manager for Roblox. Drop it into your game, edit DefaultData, and go. No changes to the internal code needed.

Features
Automatic lifecycle: loads on join, autosaves every 60 seconds, saves and releases on leave and on server shutdown.
Session locking: prevents two servers from owning the same player's data at once.
Retries with backoff when loading and saving.
Data reconciliation: new fields in DefaultData are added to existing players.
Dirty tracking: unchanged data is not rewritten on save.
Path-based access: read and write nested values with strings such as "Stats.Level".
Installation
In ServerScriptService, create a ModuleScript named DataManagerAPI with the contents of init.luau.
Inside it, create ModuleScripts named Core_Data_Management, Data_Manipulation, SessionManager, Profiles_Registry and DefaultData.
Require it from a server Script.
To test in Studio, publish the place and enable Game Settings > Security > Enable Studio Access to API Services.
Configuration

Edit DefaultData.luau:

lua
return {
	Coins = 0,
	Stats = {
		Level = 1,
	},
	Inventory = {},
}

If a saved value has a different type from the one in DefaultData, it is replaced by the default.

Usage

The example below uses the DefaultData shown above.

lua
local ServerScriptService = game:GetService("ServerScriptService")
local DataManager = require(ServerScriptService.DataManagerAPI)

DataManager.OnDataLoaded(function(player, data)
	DataManager.Increment(player, "Coins", 100)
	DataManager.SetValue(player, "Stats.Level", 2)
	DataManager.Insert(player, "Inventory", "Sword")
	print(DataManager.GetValue(player, "Coins"))
end)

DataManager.OnLoadFailed(function(player)
	warn("Could not load data for " .. player.Name)
end)
API
Function	Description
GetData(player)	Returns the data table, or nil if not loaded
WaitForData(player, timeout?)	Yields until the data is loaded
IsLoaded(player) / IsReleasing(player)	Profile state
GetValue(player, path)	Reads a value
SetValue(player, path, value)	Writes a value
Increment / Decrement(player, path, amount)	Changes a number
Insert(player, path, value)	Appends to a list
Remove(player, path, value)	Removes the first matching value from a list
Update(player, path, callback)	Replaces a value with the callback's result
ResetData(player)	Restores the defaults
Save(player)	Saves now
OnDataLoaded(callback) / OnLoadFailed(callback)	Events
Notes
Server-side only. Validate every client request before changing data.
Always change data through the API. Editing the table returned by GetData or GetValue directly does not mark it to be saved.
Paths only work with string keys.
Players whose data cannot be loaded are kicked. After a server crash, the session lock can block rejoining for up to 3 minutes.
License

MIT