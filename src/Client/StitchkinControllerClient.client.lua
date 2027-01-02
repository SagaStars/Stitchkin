--[[

	Name: Evelyn (@cosmental)
	Date: 12/5/2025
	
	Description: Client stitchkin objects will be initialized, managed,	and cleaned up through this script.

]]--

---- Imports ----
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StitchkinController = require(ReplicatedStorage._Shared.StitchkinControllers.StitchkinControl)
local PetHelper = require(ReplicatedStorage._Shared.PetHelper)

---- Constants ----
local Player: Player = game.Players.LocalPlayer

local StitchkinContainer = workspace.Terrain:WaitForChild("PlayerStitchkin")

---- States ----
local activeStitchkin: {[Instance]: StitchkinController.PetController} = {}

---// Main

local function addStitchkin(stitchkin: PetHelper.GenericStitchkinModel)
	if not stitchkin:IsA("Model") or activeStitchkin[stitchkin] then
		return
	end
	
	local owner: ObjectValue? = stitchkin:WaitForChild("Owner", 1) :: ObjectValue
	if not owner or owner.Value ~= Player then
		return
	end
	
	stitchkin:WaitForChild("Rig"):WaitForChild("HumanoidRootPart")
	stitchkin.Rig:WaitForChild("Torso"):WaitForChild("Head")
	
	local controller = StitchkinController.new(stitchkin)
	activeStitchkin[stitchkin] = controller
	
	task.delay(0.5, function() -- Roblox load time delay
		if not stitchkin:IsDescendantOf(workspace) then -- Our stitchkin was destroy upon loading
			return
		end
		
		controller:Enable()
	end)
end

for _, stitchkin in StitchkinContainer:GetChildren() do
	addStitchkin(stitchkin)
end

StitchkinContainer.ChildAdded:Connect(addStitchkin)
StitchkinContainer.ChildRemoved:Connect(function(child : Instance)
	if not child then return end
	activeStitchkin[child]:Destroy()
	activeStitchkin[child] = nil
end)
