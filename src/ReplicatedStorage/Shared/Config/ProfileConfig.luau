--!strict
--[[
	ProfileConfig: Constants for player profile schema versioning, ProfileStore
	name, and garage storage capacities.
]]

local ProfileConfig = {}

ProfileConfig.DATA_VERSION = 1
ProfileConfig.DATASTORE_NAME = "AutoPlateTycoon_ProfileStore_v1"

ProfileConfig.STARTING_LEVEL = 1
ProfileConfig.STARTING_XP = 0

-- Must match RussianGarageBuilder rack (150) and wall plaque (6) capacities
ProfileConfig.MAX_RACK_SLOTS = 150
ProfileConfig.MAX_WALL_SLOTS = 6
ProfileConfig.MAX_COLLECTION_SIZE = 200

return table.freeze(ProfileConfig)
