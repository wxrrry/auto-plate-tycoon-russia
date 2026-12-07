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

-- Must match RussianGarageBuilder rack (125 facing slots: 5 bays x 5 shelves x 5) and wall plaque (6) capacities
ProfileConfig.MAX_RACK_SLOTS = 125
ProfileConfig.MAX_WALL_SLOTS = 6
ProfileConfig.MAX_COLLECTION_SIZE = 200
ProfileConfig.MAX_BASEMENT_CRATES = 4
ProfileConfig.MAX_PLATES_PER_CRATE = 100

return table.freeze(ProfileConfig)
