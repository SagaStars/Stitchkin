--[[

	Name: Evelyn (@cosmental)
	Date: 04/16/2026
	
	Description: Manages Stitchkin data, spawning, and player rig setup.

]]

---- Module ----
local StitchkinHook = {}

---- Imports ----
local DataManager = require(game.ServerScriptService._Server.MainExecution.DataManager)
--local PetManager = require(game.ServerScriptService._Server.MainExecution.PetManager)

local ReplicaServer = require(game.ServerScriptService._Server.ReplicaServer)
local DataTypes = require(game.ReplicatedStorage._Shared.Types.DataTypes)

---- Types ----
type ProfileData = DataTypes.ProfileData

---// Functions

-- Set player collision group for any character 'BasePart' descendant
local function setDescendantCollisionGroup(descendant: Instance)
	if descendant:IsA("BasePart") then
		descendant.CollisionGroup = "Players"
	end
end

local function buildPivot(Name: string, CFrame: CFrame, Parent: Instance)
	local newPivot = Instance.new("Attachment") :: Attachment
	newPivot.Name = Name
	newPivot.CFrame = CFrame
	newPivot.Parent = Parent
end

local function onCharacterAdded(character: Model, player: Player)
	for _, descendant in character:GetDescendants() do
		setDescendantCollisionGroup(descendant)
	end

	character.DescendantAdded:Connect(setDescendantCollisionGroup)

	local rootPart: Instance? = character:FindFirstChild("HumanoidRootPart")
    if rootPart == nil then
        warn("[StitchkinHook] Character does not have a HumanoidRootPart. Cannot build pivots.")
        return
    end
    
	local lerpPivots, petPivots =
		rootPart:FindFirstChild("LerpPivots") :: Folder?, rootPart:FindFirstChild("PetPivots") :: Folder?

	if lerpPivots == nil then
		local pivotsFolder = Instance.new("Folder") :: Folder
		pivotsFolder.Name = "LerpPivots"
		pivotsFolder.Parent = rootPart

		buildPivot("LerpBL", CFrame.new(-3.5, -1.876, 3), pivotsFolder)
		buildPivot("LerpBR", CFrame.new(3.5, -1.876, 3), pivotsFolder)
		buildPivot("LerpFL", CFrame.new(-4.5, -1.876, -2.5), pivotsFolder)
		buildPivot("LerpFR", CFrame.new(4.5, -1.876, -2.5), pivotsFolder)
	end

	if petPivots == nil then
		local pivotsFolder = Instance.new("Folder") :: Folder
		pivotsFolder.Name = "PetPivots"
		pivotsFolder.Parent = rootPart

		buildPivot("RightPivot", CFrame.new(3, -1.876, 1), pivotsFolder)
		buildPivot("LeftPivot", CFrame.new(-3, -1.876, 1), pivotsFolder)
		buildPivot("BackPivot", CFrame.new(0, -1.876, 4), pivotsFolder)
		buildPivot("FrontPivot", CFrame.new(0, -1.876, -4), pivotsFolder)
	end
end

---// Methods

function StitchkinHook.onSessionStarted(player: Player, session: DataManager.PlayerSession)
	onCharacterAdded(player.Character or player.CharacterAdded:Wait(), player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(character, player)
	end)
	
	-- # Initialize existing pets
	-- for uuid: string, stitchkin: DataTypes.Stitchkin in session.GetValue({"stitchkin"}) do
	-- 	local pet = PetManager.new(player, stitchkin)
		
	-- 	if stitchkin.equipped then
	-- 		pet:Spawn()
	-- 	end
	-- end
end

function StitchkinHook.onSessionEnded(player: Player, session: DataManager.PlayerSession)
	-- for uuid: string, stitchkin: DataTypes.Stitchkin in session.GetValue({"stitchkin"}) do
	-- 	local pet = PetManager:GetPetFromId(player, uuid)
	-- 	if not pet then
	-- 		continue
	-- 	end
		
	-- 	pet:Destroy()
	-- end
end

return StitchkinHook