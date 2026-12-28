--!strict
-- Lists types for data partaining to both Datastores, and session non-saved data

--[[
	MAIN PROFILE STRUCTURE
]]
--
export type ProfileData = {
	-- # Stats:
	experience: number, -- Level is calculated at runtime
	dye: number,
	needles: number,
	threads: number,
	
	-- # Inventory:
	--[[
		The player's inventory should be thought of as warehouse stocks.
		More complex data for each item exists in places where the items are "equipped" (i.e: Stitchkin equips)
		
		NOTE: Inventory keys are capitalized to match Instance names in ReplicatedStorage.
	]]
	inventory: {
		Colors: { [string]: number },
		Accessories: {
			[AccessoryType]: { [string]: number },
		},
		
		Particles: { [string]: number },
		Patterns: { [string]: number },
	},

	-- # Stitchkin:
	stitchkin: { [string]: Stitchkin }, -- Keys are uuid's

	-- # Quests:
	completedQuestIds: { string },
	quests: { [string]: QuestData }, -- Keys are from quest module names (aka: questId)
}

--[[
	STITCHKIN
]]
--
export type PetAppearance = {
	Accessories: { -- Capitalized to match Instances in ReplicatedStorage
		[AccessoryType]: {
			[string]: { [string]: AccessoryMetadata }
		}
	},

	PrimaryColor: string,
	SecondaryColor: string,
	Pattern: string,
	Particles: string,
}

export type AccessoryType = "Body" | "Ears" | "Head" | "Legs" | "Tail" | "Paws"
export type AccessoryMetadata = {
	color: string?,
	pattern: string?,
}

export type Stitchkin = {
	rig: string, -- Which stitchkin rig is this? (i.e: Dog, Cat, etc.)
	class: string, -- Which stitchkin class is this? (i.e: Biped, Quadruped, etc.)
	
	name: string, -- User assigned name
	description: string, -- User assigned description
	equipped: boolean, -- Is this stitchkin equipped?
	
	-- # Appearance
	appearance: PetAppearance,

	-- # Metadata
	metadata: {
		createdAt: number,
		creatorId: number,
		uuid: string, -- Every stitchkin has a unique UUID granted during generation
	},

	-- # Stats
	stats: {
		likes: number,
		hunger: number,
		energy: number,
		hygine: number,
		mood: number,
	}
}

--[[
	QUESTS
]]
--
export type QuestData = {
	startedAt: number,
	expiresAt: number,
	questId: string, -- Refers to the ModuleScript name that this 'QuestData' was created from
	guid: string,
	tasks: { [string]: QuestTaskData },
}

export type QuestTaskData = {
	count: number,
	goalCount: number,
	description: string,
}

--[[
	SESSION CACHE STRUCTURE
]]
export type CacheData = {
	dungeons: {
		current: Instance?,
		sessions: { [string]: DungeonSession }
	}
}

export type DungeonSession = {
	monuments: {
		[string]: {
			discovered: boolean,
		}
	}
}

return {}