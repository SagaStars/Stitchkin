--[[

	Name: Evelyn (@cosmental)
	Date: 11/7/2025

	Description: This is a temporary way to spawn stitchkins. This should not be used officially

]]

---- Module ----
local SpawnKin: View = {}

---- Services ----
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

---- Imports ----
local Packages = ReplicatedStorage.Packages
local Common = ReplicatedStorage.Common

local DataTypes = require(game.ReplicatedStorage._Shared.Types.DataTypes)
local PetHelper = require(game.ReplicatedStorage._Shared.PetHelper)

--local LemonSignal = require(Packages.lemonsignal)
local Janitor = require(Packages.Janitor).new()
--local Network = require(Packages.Network)

local ClickObject = require(ReplicatedStorage._Shared.General.ClickObject)
local PetCommon = require(Common:WaitForChild("PetCommon"))

---- Types ----
type View = UITypes.View

---- Constants ----
local Player: Player = game.Players.LocalPlayer
local SpawnButton: TextButton = Player.PlayerGui.GameUI.UIButtons.Spawn

---- States ----
local petEquipListeners: { [string]: any } = {}

---// Functions

local function updateButtonState(ownedStitchkin)
	-- if not next(ProfileReplicaManager.Actions.stitchkin.equipped.GetEquipped()) then
	-- 	SpawnButton.Text = `Equip Pets`
	-- else
	-- 	SpawnButton.Text = `Unequip Pets`
	-- end
end

---// Framework Methods

--[[
	The 'Setup' stage of this UI-View.
	
	This is an optional stage that will always run before ':Init()'. You can choose to build components or connect 'RBXScriptConnection's
	here using the provided 'src'.

	NOTE: You should not yield in this callback as it can cause issues with remotes not being received.
]]
function SpawnKin.Setup(src: UITypes.FrameworkSource)
	-- updateButtonState(src.Replica.Data.stitchkin)
	-- src.ReplicaActions.stitchkin.equipped.Changed:Connect(function()
	-- 	updateButtonState(src.Replica.Data.stitchkin)
	-- end)

	SpawnButton.MouseButton1Click:Connect(function()
		if not Player.Character then
			return
		end
		
		-- if next(src.ReplicaActions.stitchkin.equipped.GetEquipped()) then
		-- 	Network.Pets.UnequipAllPets:FireServer()
		-- 	src.closeTab("Inspector")
		-- else
		-- 	for _, petData: DataTypes.Stitchkin in src.Replica.Data.stitchkin do
		-- 		Network.Pets.EquipPet:FireServer(petData.metadata.uuid)
		-- 	end
		-- end
	end)
end

--[[
	The 'Initialization' stage of this UI-View.
	
	You should be setting up important logic in this stage such as API interactions, interactions with other UI-View's, etc.
]]
function SpawnKin.Init(src: UITypes.FrameworkSource)
	local function initializeKin(stitchkin: PetHelper.GenericStitchkinModel)
		local owner = stitchkin:WaitForChild("Owner", 5) :: ObjectValue?
		if not owner then
			return
		end

		-- # Handle logic per-pet
		stitchkin.Rig:WaitForChild("HumanoidRootPart")
		local petClicker = ClickObject.new(stitchkin.Rig, {
			MaxClickDistance = 20,
			BoundType = "Box",
			TrackDescendants = true,
			CursorIcon = "rbxasset://textures/Cursors/KeyboardMouse/ArrowCursor.png",
			RequiresLineOfSight = false,
		})

		petClicker.Clicked:Connect(function()
			-- if owner.Value == Player then
			-- 	src.Views.Inventory:SetStitchkin(stitchkin.PetId.Value)
			-- else
			-- 	src.Views.StitchkinProfile:Populate(owner.Value, stitchkin.PetId.Value)
			-- end
			
			if owner.Value == Player then
				src.openTab("Inspector", false, stitchkin, true)
			else
				src.Views.PetProfile:Populate(owner.Value, stitchkin.PetId.Value)
			end
		end)
	end

	for _, stitchkin in CollectionService:GetTagged(PetCommon.STITCHKIN_TAG) do
		coroutine.wrap(initializeKin)(stitchkin)
	end

	CollectionService:GetInstanceAddedSignal(PetCommon.STITCHKIN_TAG):Connect(initializeKin)
end

--[[
	The 'Destroy' stage of this UI-View.
	
	You should be destroying all memory-garbage in this callback. The UI Framework can destroy and rebuild views for other reasons
	such as when A/B testing is used.
]]
function SpawnKin.Destroy()
	table.clear(petEquipListeners)
	Janitor:Cleanup()
end

---// Methods

return SpawnKin
