--!strict
--[[
	Author: Sagaa (@SagaStars)
	Contributors: Evelyn (@cosmental), Sammy (@Mmm_Wafflez), John (@hollowmariofan)
	Date: 28/12/2026
	
	Helper for player data. ProfileStore profiles are created here alongside non-persisting session cache data.
]]

---- Module ----
local DataManager = {}

---- Services ----
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SerializationService = game:GetService("SerializationService")

---- Imports ----
local PlayerAttributeManager = require(script.PlayerAttributeManager)
local ProfileStore = require(script.ProfileStore)
local ReplicaServer = require(game.ServerScriptService._Server.ReplicaServer)

local PetCommon = require(game.ReplicatedStorage:WaitForChild("Common"):WaitForChild("PetCommon"))

local CommonUtils = require(ReplicatedStorage._Shared.CommonUtils)
local QuestTypes = require(ReplicatedStorage._Shared.Types.QuestTypes)
local DataTypes = require(ReplicatedStorage._Shared.Types.DataTypes)

---- Types ----
type ProfileData = DataTypes.ProfileData
export type Profile = ProfileStore.Profile<ProfileData>

export type PlayerSession = {
	Profile: Profile,
	Cache: DataTypes.CacheData,
	Replica: ReplicaServer.Replica & { Data: ProfileData },
	
	GetValue: (path: ReplicaServer.Path) -> any?,
	SetValue: (path: ReplicaServer.Path, value: any) -> (),
	ReplicateValue: (path: ReplicaServer.Path) -> (),
}

---- Constants ----
local profileDataTemplate: ProfileData = {
	experience = 0,
	dye = 0,
	needles = 0,
	threads = 0,
	
	inventory = {
		Colors = {},
		Accessories = {
			Body = {},
			Ears = {},
			Head = {},
			Legs = {},
			Tail = {},
			Paws = {}
		},
		
		Particles = {},
		Patterns = {},
	},

	equippedStitchkinIds = {},
	stitchkin = {},
	
	completedQuestIds = {},
	quests = {},
}

local cacheTemplate: DataTypes.CacheData = {
	dungeons = {
		current = nil,
		sessions = {}
	}
}

local store : any
do
	store = ProfileStore.New("_stitchkins_v1.1", profileDataTemplate :: any)

	if RunService:IsStudio() then
		store = store.Mock
	end
end

local REPLICA_TOKEN = ReplicaServer.Token("PlayerProfileData")

---- States ----
local playerSessions: {	[Player]: PlayerSession } = {}

---// Manager

--[=[

	PROFILE STORE MANAGEMENT
	
]=]

-- Retrieves the ProfileStore key for the passed player
local function playerProfileKey(player: Player): string
	return `_${player.UserId}`
end

-- Returns the player session (if existing)
local function getPlayerSession(player: Player): PlayerSession
	return assert(playerSessions[player])
end

-- TODO: Rewrite with datastore actions
-- Creates a 'Mock' profile for mock sessions
local function createMockData(player: Player, profile: Profile)
	return require(script.MockDebug)(profile, player, DataManager)
end

--[=[
	Attempts to create a new session for the passed 'player'.
	Note that this may not return a session in the event of a loading issue or a ProfileStore session lock.
]=]
function DataManager.tryCreateSession(player: Player): PlayerSession?
	local profileKey: string = playerProfileKey(player)
	local profile: Profile? = store and store:StartSessionAsync(profileKey, {
		Cancel = function()
			return not player:IsDescendantOf(game.Players)
		end,
	})
	
	if profile == nil then
		warn(`Failed to start session for profile key: {profileKey} [{player.UserId}].`)
		player:Kick()
		return nil
	end
	
	-- # ProfileStore Setup
	profile.OnSessionEnd:Connect(function()
		if playerSessions[player] and playerSessions[player].Replica then
			playerSessions[player].Replica:Destroy()
		end
		
		playerSessions[player] = nil
		player:Kick()
	end)

	profile:AddUserId(player.UserId)
	profile:Reconcile()

	if player.Parent == game.Players then
		local replica = ReplicaServer.New({
			Token = REPLICA_TOKEN,
			Tags = { UserId = player.UserId },
			Data = profile.Data,
			UnreplicatedKeys = {},
		})
		
		-- # Create Session
		local session = {
			Profile = profile,
			Cache = table.clone(cacheTemplate),
			Replica = replica,
		}
		
		-- An assertive way to retrieve values from our players session
		function session.GetValue(path: ReplicaServer.Path)
			local pointer, walkedPath = profile.Data, `Session[{player.UserId}].Profile.Data`
			for _, key in path do
				pointer = assert(pointer[key], `Key "{key}" does not exist.\n\t\t\t\t→ Walked data-tree: '{walkedPath}'`)
				walkedPath ..= `.{key}`
			end
			return pointer
		end
		
		-- Mutates 'replica.Data' at 'path' using 'value'
		-- NOTE: This is a raw way to set values. This does not enforce type-safety, security, or other means of data correction.
		function session.SetValue(path: ReplicaServer.Path, value: any?)
			replica:Set(path, value)
		end
		
		-- Replicates the passed path
		-- Useful for when you want to replicate a specific Replica path for an update
		function session.ReplicateValue(path: ReplicaServer.Path)
			replica:Set(path, session.GetValue(path))
		end
		
		-- initial replication/networking:
		if RunService:IsStudio() then
			createMockData(player, profile)
		end
		
		replica:Replicate()
		player:SetAttribute("SessionLoaded", true)
		playerSessions[player] = session :: PlayerSession
	else
		profile:EndSession()
	end

	return playerSessions[player]
end

--[=[
	Retrieves the current player session, useful for interactions with their ProfileStore profile or Replica.
	
	NOTE: Be cautious when working with data mutations. Ideally, you should be using 'GetValue' and 'SetValue' but you may also choose to use
		  the player 'Profile' and 'Replica' independently, although this runs the risk of de-syncing.
]=]
function DataManager.tryGetSession(player: Player): PlayerSession?
	return playerSessions[player]
end

function DataManager.tryRemoveSession(player: Player)
	local key = player
	local session = playerSessions[key]

	if session then
		player:SetAttribute("SessionLoaded", false)
		session.Profile:EndSession()
		session.Replica:Destroy()
		playerSessions[key] = nil
	end
end

--[[

	PROFILE ACTIONS
	
]]
-- transformers:
-- generic transformer type:
type Transformer<T> = (old: T) -> T

-- typically go unused, but can force a set cycle of the current value:
function noop<T>(old: T)
	return old
end

function to<T>(value: T)
	return function()
		return value
	end
end

function increment(by: number)
	return function(old: number)
		return old + by
	end
end

function decrement(by: number, min: number?)
	return function(old: number)
		return math.min(min or math.huge, old - by)
	end
end

local function constrain(min: number?, max: number?)
	return function(value: number)
		return math.clamp(value, min or -math.huge, max or math.huge)
	end
end

local constrainAboveZero = constrain(0) -- AKA: Will not go below '0', although this CAN equal zero

-- action helpers:
local function numericSlice<T>(
	field: string, -- The relevant field correlating to what can be found at shallow-depth in 'ProfileData'
	options: {
		post: Transformer<any>?, -- (opt.) When posting, this is the function that handles what should be done for data validity
		replicate: ((Player, T) -> ())?,
	}
): {
	get: (player: Player) -> ProfileData,
	set: <T>(player: Player, transform: Transformer<T>) -> T
}
	local post = options.post or noop
	
	local function get(player: Player)
		local data : ProfileData = getPlayerSession(player).Profile.Data
		return data[field]
	end

	local function set(player: Player, transform: Transformer<number>)
		local data : ProfileData = getPlayerSession(player).Profile.Data
		local value = post(transform(data[field]))
		data[field] = value

		local replicate = options.replicate
		if replicate ~= nil then
			replicate(player, value)
		end

		return value
	end

	return {
		get = get,
		set = set,
	}
end

-- actions:
local storeActions : any
storeActions = {
	experience = numericSlice("experience", {
		post = constrainAboveZero,
		replicate = function(player, value)
			PlayerAttributeManager.use(player).experience(value)
		end,
	}),
	dye = numericSlice("dye", {
		post = constrainAboveZero,
		replicate = function(player, value)
			PlayerAttributeManager.use(player).dye(value)
		end,
	}),
	needles = numericSlice("needles", {
		post = constrainAboveZero,
		replicate = function(player, value)
			PlayerAttributeManager.use(player).needles(value)
		end,
	}),
	threads = numericSlice("threads", {
		post = constrainAboveZero,
		replicate = function(player, value)
			PlayerAttributeManager.use(player).threads(value)
		end,
	}),

	-- # PETS
	stitchkin = {
		get = function(player: Player, uuid: string?): DataTypes.Stitchkin?
			local pets : any = getPlayerSession(player).Profile.Data.stitchkin
			
			if uuid then
				assert(pets[uuid], `No pet with UUID "{uuid}" exists.`)
				return CommonUtils.deepCopy(pets[uuid])
			else
				return CommonUtils.deepCopy(pets)
			end
		end,
		
		new = function(player: Player, class: string, rigName: string): DataTypes.Stitchkin
			local baseClass = game.ReplicatedStorage.Assets.Bases:FindFirstChild(class)
			assert(baseClass, `Unable to find rig base class named "{class}"`)
			assert(baseClass:FindFirstChild(rigName), `Unable to find rig in class '{class}' named "{rigName}".`)
			
			local petId: string = HttpService:GenerateGUID(false)
			local data: DataTypes.Stitchkin = {
				rig = rigName,
				class = class,
				name = rigName, -- Defaults to the rig name
				description = "",
				equipped = false,

				appearance = {
					Accessories = {
						Body = {},
						Ears = {},
						Head = {},
						Legs = {},
						Tail = {},
						Paws = {}
					},
					
					PrimaryColor = SerializationService:Serialize(PetCommon.APPEARANCE_DEFAULTS.DEFAULT_PRIMARY_COLOR),
					SecondaryColor = SerializationService:Serialize(PetCommon.APPEARANCE_DEFAULTS.DEFAULT_SECONDARY_COLOR),
					Pattern = PetCommon.APPEARANCE_DEFAULTS.DEFAULT_PATTERN,
					Particles = PetCommon.APPEARANCE_DEFAULTS.DEFAULT_PARTICLES,
				},
				
				metadata = {
					createdAt = workspace:GetServerTimeNow(),
					creatorId = player.UserId,
					uuid = petId
				},
				
				stats = {
					likes = 0,
					hunger = 100,
					energy = 100,
					hygine = 100,
					mood = 100
				}
			}
			if storeActions then
				--storeActions.stitchkin.vine:Add(player, petId, data) 
			end
			return data
		end,
		
		remove = function(player: Player, uuid: string)
			local session = getPlayerSession(player)
			local profile = session.Profile.Data
			if not profile.stitchkin[uuid] then
				return
			end
			
			if storeActions then
				--storeActions.stitchkin.vine:Remove(player, uuid)
			end
		end,
		
		--[[ vine = GrapevineServer.new(GrapevineCommon.STITCHKIN, {
			source = function(player: Player)
				return getPlayerSession(player).Profile.Data.stitchkin
			end,
			
			addedConstraint = function(player: Player, new: DataTypes.Stitchkin, full: { [string]: DataTypes.Stitchkin })
				assert(type(new.metadata) == "table", "Metadata table missing from new stitchkin structure.")
				assert(type(new.metadata.uuid) == "string", "Invalid type for pet 'uuid' received.")
				assert(not full[new.metadata.uuid], `Failed to create new pet with uuid "{new.metadata.uuid}". (uuid already occupied)`)
				assert(
					type(new.class) == "string" and game.ReplicatedStorage.Assets.Bases:FindFirstChild(new.class),
					`Pet class "{tostring(new.class)}" was invalid.`
				)
				assert(
					type(new.rig) == "string" and ReplicatedStorage.Assets.Bases[new.class]:FindFirstChild(new.rig), --typesolver nonsense, ignore
					`Pet rig "{tostring(new.rig)}" not found for new stitchkin. [ID: {new.metadata.uuid}]`
				)
				
				if not new.appearance then
					new.appearance = {
						Accessories = {
							Body = {}, Ears = {}, Head = {},
							Legs = {}, Tail = {}, Paws = {}
						},
						
						PrimaryColor = SerializationService:Serialize(PetCommon.APPEARANCE_DEFAULTS.DEFAULT_PRIMARY_COLOR),
						SecondaryColor = SerializationService:Serialize(PetCommon.APPEARANCE_DEFAULTS.DEFAULT_SECONDARY_COLOR),
						Pattern = PetCommon.APPEARANCE_DEFAULTS.DEFAULT_PATTERN,
						Particles = PetCommon.APPEARANCE_DEFAULTS.DEFAULT_PARTICLES,
					}
				end
				
				if not new.stats then
					new.stats = {
						likes = 0,
						hunger = 100,
						energy = 100,
						hygine = 100,
						mood = 100,
					}
				end
				
				new.metadata.createdAt = constrainAboveZero(new.metadata.createdAt)
			end,
		}) *]]
	},
	
	-- # QUESTS
	-- quests = {
	-- 	get = function(player: Player)
	-- 		return deepCopy(getPlayerSession(player).Profile.Data.quests)
	-- 	end,
		
	-- 	-- A default constructure if you would rather just provide the quest instead of creating the structure
	-- 	new = function(player: Player, questId: string, expirationTimestamp: number?): DataTypes.QuestData
	-- 		local session = getPlayerSession(player)
	-- 		local playerQuests = session.Profile.Data.quests
			
	-- 		local questModule = game.ReplicatedStorage.Shared.Quests:FindFirstChild(questId)
	-- 		assert(questModule, `"{questId}" does not have a Quest module.`)
			
	-- 		local configuration = require(questModule) :: QuestTypes.QuestConfiguration
	-- 		local timeNow = workspace:GetServerTimeNow()

	-- 		-- # Create quest data
	-- 		-- NOTE: This will not run without 'QuestManager'
	-- 		local questData = {
	-- 			name = configuration.name,
	-- 			questId = questId,
	-- 			startedAt = timeNow,
	-- 			guid = HttpService:GenerateGUID(false)
	-- 		} :: DataTypes.QuestData

	-- 		if expirationTimestamp then -- You may optionally supply an 'expirationTimestamp' to stop this quest forcefully
	-- 			questData.expiresAt = expirationTimestamp
	-- 		elseif configuration.timeToComplete then -- Otherwise, resort to the quests 'timeToComplete' and append it to timeNow
	-- 			questData.expiresAt = timeNow + configuration.timeToComplete
	-- 		else
	-- 			questData.expiresAt = -1 -- '-1' is the expected value if there is no expiration unix-time
	-- 		end

	-- 		questData.tasks = {}
	-- 		if storeActions then
	-- 			storeActions.quests.vine:Add(player, questId, questData)
	-- 		end
	-- 		return questData
	-- 	end,
	-- }
}

local cacheActions = {
	-- # Dungeons
	dungeons = {
		current = numericSlice("dungeon", {
			replicate = function(player, value)
				PlayerAttributeManager.use(player).dungeon(value)
			end,
		}),
		
		--[[
		sessions = GrapevineServer.new(GrapevineCommon.DUNGEON_SESSIONS, {
			source = function(player: Player)
				return getPlayerSession(player).Cache.dungeons.sessions
			end,
			addedConstraint = nil,
			structureConstraint = nil
		})
		--]]
	}
}

DataManager.Actions = {
	-- simple transformer helpers (mostly basic arithmetic-related; to KISS, avoid chains--write a new, clear transformer):
	Transformers = {
		-- generic transformers:
		to = to,
		increment = increment,
		decrement = decrement,
	},
	Cache = cacheActions,
	Data = storeActions,
}

return DataManager