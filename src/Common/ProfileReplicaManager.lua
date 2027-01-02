--[=[

	Name: Evelyn (@cosmental)
	Date: 04/29/2026
	
	Description: Exposes 'Replica' externally, allowing the connection to replica objects. We use a signal to track Replica changes for state-managed use
	cases. This module specifically handles our 'PlayerProfileData' token.
	
		NOTE: Remember that Replica self-mutates when server changes are recorded with 'OnSet'. You should not be keeping track independently in external
		scripts or modules.
	
]=]

---- Module ----
local ProfileReplicaManager = {}

---- Imports ----
local Packages = game:GetService("ReplicatedStorage").Packages
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ReplicaClient = require(script.Parent.ReplicaClient)
local LemonSignal = require(Packages.lemonsignal)
local Janitor = require(Packages.Janitor).new()

local QuestTypes = require(ReplicatedStorage._Shared.Types.QuestTypes)
local DataTypes = require(ReplicatedStorage._Shared.Types.DataTypes)

export type ProfileReplica = ReplicaClient.Replica & {
	Data: DataTypes.ProfileData
}

---- States ----
local PlayerProfileReplica: ProfileReplica?
local ReplicaJanitor = Janitor.new()

---// Functions

-- Attempts to retrieve ProfileReplica
-- This is an assertive way to ensure erroring occurs if 'PlayerProfileReplica' does not exist yet
local function tryGetReplica(): ProfileReplica?
	return assert(PlayerProfileReplica, `ProfileReplicaManager does not currently have a 'ProfileReplica'. (did you forget to initialize Replica?)`)
end

local function traversePath(from, path: ReplicaClient.Path): (any, string)
	local pointer: any, walkedPath: string, lastKey: string? = from, `ProfileReplica.Data`, nil
	for _, key in path do
		pointer = assert(pointer[key], `Key "{key}" does not exist.\n\t\t\t\t→ Walked data-tree: '{walkedPath}'`)
		walkedPath ..= `.{key}`
		lastKey = key
	end
	return pointer, lastKey
end

local function getListenerKey(dictionaryKey: string, nestedKey: string, observedKey: string?): string
	return `listener[{dictionaryKey}]-{nestedKey}{observedKey and `<{observedKey}>` or ""}`
end

--[=[
	Attaches ReplicaClient 'OnSet' listeners at the passed path's location.
	You may optionally provided 'observedKey' to listen to a specific value such as progression values, equip states, etc.
	
	Note that this should not be used for all dictionary observations. Some may require custom logic due to the complexity of dynamic keys
	that we can not statically define.
]=]
local function observeDictionary<T, R>(
	path: ReplicaClient.Path,
	onDictionaryChanged: ((new: T, old: R) -> ()),
	onKeyChanged: ((identifierKey: string, new: T, old: R) -> ())?,
	observedNestedSubKey: string?
)
	local listeners: { [string]: LemonSignal.Connection<> } = {}
	local function updateNestedState()
		if not onKeyChanged then
			return -- No need to observe nested keys if they arent requested
		end
		
		local dictionary, dictionaryKey: string = traversePath(PlayerProfileReplica.Data, path)
		
		-- Remove unused listeners
		for nestedKey: string, _ in listeners do
			if not dictionary[nestedKey] then
				listeners[nestedKey] = nil
				ReplicaJanitor:Remove(getListenerKey(dictionaryKey, nestedKey, observedNestedSubKey))
			end
		end

		-- Add new listeners
		for nestedKey: string, _ in dictionary do
			if not listeners[nestedKey] then
				local connection = PlayerProfileReplica:OnSet({dictionaryKey, nestedKey, observedNestedSubKey}, function(new, old)
					onKeyChanged(nestedKey, new, old)
				end)

				listeners[nestedKey] = connection
				ReplicaJanitor:Add(connection, "Disconnect", getListenerKey(dictionaryKey, nestedKey, observedNestedSubKey))
			end
		end
	end

	updateNestedState()
	ReplicaJanitor:Add(PlayerProfileReplica:OnSet(path, function(new, old)
		onDictionaryChanged(new, old)
		updateNestedState()
	end), "Disconnect")
end

-- Hooks signals to our new Replica for our '.Actions' array
local function hookSignalsToReplica()
	if ReplicaJanitor then
		ReplicaJanitor:Cleanup()
	end
	
	-- # Stitchkin
	observeDictionary(
		{"stitchkin"},
		function(new, old)
			ProfileReplicaManager.Actions.stitchkin.Changed:Fire(new, old)
		end,
		function(petUUID: string, isEquipped: boolean, _)
			ProfileReplicaManager.Actions.stitchkin.equipped.Changed:Fire(
				PlayerProfileReplica.Data.stitchkin[petUUID],
				isEquipped
			)
		end,
		"equipped"
	)
end

---// Methods

-- Attempts to retrieve the local replica (if existing) without yielding
function ProfileReplicaManager:Get(): ProfileReplica?
	return PlayerProfileReplica
end

-- Yields until 'PlayerProfileReplica' exists and returns it
function ProfileReplicaManager:WaitForReplica(): ProfileReplica
	if not PlayerProfileReplica then
		return ProfileReplicaManager.ReplicaUpdated:Wait()
	end
	
	return PlayerProfileReplica
end

--[=[
	The idea behind Replica actions is identical to the logic behind Profile actions in the sense that they simplify client state management
	through the use of Signals and getters.
	
	NOTE: Actions will not function properly if a Replica has not been passed down by the server yet.
]=]
ProfileReplicaManager.Actions = {
	stitchkin = {
		Changed = LemonSignal.new() :: LemonSignal.Signal<{ DataTypes.Stitchkin }, { DataTypes.Stitchkin }>,
		
		equipped = {
			GetEquipped = function(): { DataTypes.Stitchkin }
				local equipped = {}
				for _, stitchkin: DataTypes.Stitchkin in tryGetReplica().Data.stitchkin do
					if stitchkin.equipped then
						table.insert(equipped, stitchkin)
					end
				end
				return equipped
			end,
			Changed = LemonSignal.new() :: LemonSignal.Signal<DataTypes.Stitchkin, DataTypes.Stitchkin>
		}
	}
}

---// Replica

ReplicaClient.OnNew("PlayerProfileData", function(replica)
	local playerId = replica.Tags.UserId :: number
	
	if playerId ~= game.Players.LocalPlayer.UserId then -- Safety measure to ensure we dont use someone else's Replica
		return
	end
	
	PlayerProfileReplica = replica
	ProfileReplicaManager.ReplicaUpdated:Fire(replica)
	hookSignalsToReplica()
end)

ProfileReplicaManager.ReplicaUpdated = LemonSignal.new()
ReplicaClient.RequestData()
return ProfileReplicaManager