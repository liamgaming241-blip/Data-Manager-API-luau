
local Data_Manipulation = {}

--==================================================
-- Dependencies
--==================================================

local Profiles_Registry = require(script.Parent.Profiles_Registry)
local DefaultData = require(script.Parent.DefaultData)

--==================================================
-- Internal Functions
--==================================================

local function GetProfile(Plr: Player)
	local Profile = Profiles_Registry.GetProfile(Plr)

	if not Profile then
		return nil
	end

	if not Profile.Status.Loaded or Profile.Status.Releasing then
		return nil
	end

	return Profile
end

local function ResolvePath(Data, Path: string)
	if type(Path) ~= "string" or Path == "" then
		return nil
	end

	local Current = Data

	for Key in string.gmatch(Path, "[^%.]+") do
		if type(Current) ~= "table" then
			return nil
		end

		Current = Current[Key]

		if Current == nil then
			return nil
		end
	end

	return Current
end

local function GetParentFromPath(Data, Path: string)
	if type(Path) ~= "string" or Path == "" then
		return nil, nil
	end

	local Keys = {}

	for Key in string.gmatch(Path, "[^%.]+") do
		table.insert(Keys, Key)
	end

	if #Keys == 0 then
		return nil, nil
	end

	local Current = Data

	for Index = 1, #Keys - 1 do
		if type(Current) ~= "table" then
			return nil, nil
		end

		Current = Current[Keys[Index]]

		if Current == nil then
			return nil, nil
		end
	end

	if type(Current) ~= "table" then
		return nil, nil
	end

	return Current, Keys[#Keys]
end

local function MarkDirty(Profile)
	Profile.Status.Dirty = true
	Profile.Status.Revision += 1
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

--==================================================
-- Get / Set
--==================================================

function Data_Manipulation.GetValue(Plr: Player, Path: string)
	local Profile = GetProfile(Plr)

	if not Profile then
		return nil
	end

	return ResolvePath(Profile.Data, Path)
end

function Data_Manipulation.SetValue(Plr: Player, Path: string, Value: any)
	local Profile = GetProfile(Plr)

	if not Profile then
		return false
	end

	local Parent, Key = GetParentFromPath(Profile.Data, Path)

	if not Parent then
		return false
	end

	Parent[Key] = Value

	MarkDirty(Profile)

	return true
end

--==================================================
-- Arithmetic
--==================================================

function Data_Manipulation.Increment(Plr: Player, Path: string, Amount: number)
	if type(Amount) ~= "number" then
		return false
	end

	local Profile = GetProfile(Plr)

	if not Profile then
		return false
	end

	local Current = ResolvePath(Profile.Data, Path)

	if type(Current) ~= "number" then
		return false
	end

	return Data_Manipulation.SetValue(
		Plr,
		Path,
		Current + Amount
	)
end

function Data_Manipulation.Decrement(Plr: Player, Path: string, Amount: number)
	if type(Amount) ~= "number" then
		return false
	end

	local Profile = GetProfile(Plr)

	if not Profile then
		return false
	end

	local Current = ResolvePath(Profile.Data, Path)

	if type(Current) ~= "number" then
		return false
	end

	return Data_Manipulation.SetValue(
		Plr,
		Path,
		Current - Amount
	)
end

--==================================================
-- Table Manipulation
--==================================================

function Data_Manipulation.Insert(Plr: Player, Path: string, Value: any)
	local Profile = GetProfile(Plr)

	if not Profile then
		return false
	end

	local Target = ResolvePath(Profile.Data, Path)

	if type(Target) ~= "table" then
		return false
	end

	table.insert(Target, Value)

	MarkDirty(Profile)

	return true
end

function Data_Manipulation.Remove(Plr: Player, Path: string, Value: any)
	local Profile = GetProfile(Plr)

	if not Profile then
		return false
	end

	local Target = ResolvePath(Profile.Data, Path)

	if type(Target) ~= "table" then
		return false
	end

	local Index = table.find(Target, Value)

	if not Index then
		return false
	end

	table.remove(Target, Index)

	MarkDirty(Profile)

	return true
end

--==================================================
-- Update
--==================================================

function Data_Manipulation.Update(Plr: Player, Path: string, Callback)
	if type(Callback) ~= "function" then
		return false
	end

	local Profile = GetProfile(Plr)

	if not Profile then
		return false
	end

	local CurrentValue = ResolvePath(Profile.Data, Path)

	if CurrentValue == nil then
		return false
	end

	local Success, NewValue = pcall(Callback, CurrentValue)

	if not Success or NewValue == nil then
		return false
	end

	return Data_Manipulation.SetValue(
		Plr,
		Path,
		NewValue
	)
end

--==================================================
-- Reset
--==================================================

function Data_Manipulation.ResetData(Plr: Player)
	local Profile = GetProfile(Plr)

	if not Profile then
		return false
	end

	Profile.Data = DeepCopy(DefaultData)

	MarkDirty(Profile)

	return true
end

return Data_Manipulation
