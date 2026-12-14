local ProfileRegistry = {}

local Profiles = {}

function ProfileRegistry.GetProfiles()
	return Profiles
end

function ProfileRegistry.GetProfile(Player: Player)
	return Profiles[Player]
end

function ProfileRegistry.AddProfile(Player: Player, Profile)
	Profiles[Player] = Profile
end

function ProfileRegistry.RemoveProfile(Player: Player)
	Profiles[Player] = nil
end




return ProfileRegistry