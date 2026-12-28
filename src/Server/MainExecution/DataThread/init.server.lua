--[[

    Name: Evelyn (@Cosmental)
    Date: 6/20/2025

    Description: This script is responsible for appropriately handling player data, ensuring sessions are secured and do not fail to save/load.

]]

---- Imports ----
local DataManager = require(game.ServerScriptService._Server.MainExecution.DataManager)
local Network = require(game.ReplicatedStorage.Packages.Networker)

--local giveAccessories = require(game.ServerScriptService.Controllers.CmdrServer.Commands.giveAccessoriesServer)

---- Types ----
type ProfileHook = {
	onSessionStarted: (player: Player, session: DataManager.PlayerSession) -> (),
	onSessionEnded: (player: Player, session: DataManager.PlayerSession) -> ()
}

---- Constants ----
local IsStudio: boolean = game:GetService("RunService"):IsStudio()
local sessionHooks: {ProfileHook} do
	sessionHooks = {}

	warn(script.Hooks:GetChildren())
	
	for _, module in script.Hooks:GetChildren() do
		if module:IsA("ModuleScript") then
			table.insert(sessionHooks, require(module))
		end
	end
end

---// Functions

local function tryCreateSession(player: Player)
	local session = DataManager.tryCreateSession(player)
	warn("LOADING FOR " .. player.Name)

	if session then
		for _, hook: ProfileHook in sessionHooks do
			hook.onSessionStarted(player, session)
		end
		warn("LOADED FOR " .. player.Name)

		if IsStudio then
			-- We need to grant accessories here because our command 'giveAccessories' depends on the existence of our 'Data' folder
			-- giveAccessories({
			-- 	Executor = player,
			-- })
		end
	end
end

local function tryRemoveSession(player: Player)
	local session = DataManager.tryGetSession(player)

	if session then
		for _, hook: ProfileHook in sessionHooks do
			hook.onSessionEnded(player, session)
		end
		
		if IsStudio then
			warn(`----------------------------------------------------------------\n`)
			warn(`Closing session for {player.Name}:`)
			print(session)
		end
		
		DataManager.tryRemoveSession(player)
	end
end

---// Main
local retrieved_cache: {Player} = {}
-- Network.__data.RequestInitialData.OnServerInvoke = function(player: Player)
-- 	if table.find(retrieved_cache, player) then
-- 		return -- Do not allow more than one retrieval
-- 	end
	
-- 	local session = DataManager.tryGetSession(player)
-- 	if not session then
-- 		warn(`[Datastore] Failed to return initial session for "{player.Name}".`)
-- 		return
-- 	end
	
-- 	table.insert(retrieved_cache, player)
-- 	return session.Profile.Data, session.Cache
-- end

for _, player: Player in pairs(game.Players:GetPlayers()) do
	local success, response = pcall(function()
		tryCreateSession(player)
	end)
	
	if not success then
		warn(`Failed to initialize player: "{player.Name}"[{player.UserId}]: {response}`) 
	end
end

game.Players.PlayerAdded:Connect(tryCreateSession)
game.Players.PlayerRemoving:Connect(tryRemoveSession)

game:BindToClose(function()
	for _, player: Player in pairs(game.Players:GetPlayers()) do
		tryRemoveSession(player)
	end
end)
