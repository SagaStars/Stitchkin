--[[

	Name: Evelyn & Sammy
	Date: 12/6/2025
	
	Description: This is a modular implementation of Sammys 'FollowScript'. This should control pet states, movement, and acts as a client-network receiver.

]]

---- Module ----
local StitchkinController = {}
local Stitchkin = {}
Stitchkin.__index = Stitchkin

---- Services ----
local TextChatService = game:GetService("TextChatService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

---- Imports ----
local Packages = ReplicatedStorage.Packages
local DataTypes = require(game.ReplicatedStorage._Shared.Types.DataTypes)
local PetHelper = require(game.ReplicatedStorage._Shared.PetHelper)

local LemonSignal = require(Packages.lemonsignal)
local Janitor = require(Packages.Janitor).new()

---- Types ----
export type PetController = typeof(setmetatable(
	{} :: {
		-- # Properties
		Instance: PetHelper.GenericStitchkinModel,
		Neck: Motor6D,
		Animator: Animator,
		RootPart: BasePart,
		
		-- These are helpful for scripts outside of the controller that utilize the controller for data access
		petData: DataTypes.Stitchkin,
		UUID: string,

		__animationTracks: { [string]: AnimationTrack },
		__baseNeckPos: Vector3,

		-- # Objects
		Cleaner: Janitor.Janitor,

		-- # Events
		WaypointReached: LemonSignal.Signal<any>,

		-- # States
		IsMoving: boolean, -- 'IsMoving' is directly indicative of the pet moving in any way. 'State' is more action
		State: "None" | "Freefall" | "Jumping" | "Running",
		AnimationState: "Idle" | "Running",
		
		__waypointTarget: Vector3 | BasePart | Attachment,
		__currentPivotAttachment: Attachment,
		__faceTarget: BasePart | Vector3, -- Where the head is currently looking at
		__bodyTarget: BasePart | Vector3, -- Used for pet alignment
		__simulationTime: number, -- Time between waypoint simulation
		__isSimulating: boolean?,
		__isChangingAttachments: boolean?,
	},
	Stitchkin
	)
)

---- Constants ----
local Player: Player = game.Players.LocalPlayer
local LERP_ALPHA = 0.1

---- States ----
local Character: Model
local CharacterHumanoid: Humanoid?
local CharacterRootPart: BasePart?
local targetCFrame : CFrame = CFrame.new()

local rootPartPivots: {
	["Pet"]: {
		BackPivot: Attachment?,
		FrontPivot: Attachment?,
		RightPivot: Attachment?,
		LeftPivot: Attachment?,
	},
	["Lerp"]: {
		BackRight: Attachment?,
		BackLeft: Attachment?,
		FrontRight: Attachment?,
		FrontLeft: Attachment?,
	},
} = {
	Pet = {},
	Lerp = {},
}

local activePets: { PetController } = {}

---// Functions

-- Sets the 'newPivot' as the Target and begins a new Waypoint connection
local function setPivotTarget(self: PetController, newPivot: Attachment)
	if self.__isChangingAttachments then
		return
	end

	self.__isChangingAttachments = true

	--self.__currentPivotAttachment = newPivot
	self:SetWaypointTarget(newPivot)
end

---------------------------------------------------------------
--                       [CONSTRUCTOR]                       --
---------------------------------------------------------------

-- Constructs a new 'PetController'
function StitchkinController.new(petModel: PetHelper.GenericStitchkinModel): PetController
	local rig = petModel:FindFirstChild("Rig")
	assert(rig, `Stitchkin "{petModel.Name}" is missing a 'Rig' instance.`)

	local petRootPart = rig:FindFirstChild("HumanoidRootPart")
	assert(
		petRootPart,
		`Stitchkin "{petModel.Name}" is missing a 'HumanoidRootPart' Instance inside of its rig.`
	)

	local animationController = rig:FindFirstChildOfClass("AnimationController")
	local animator = animationController and animationController:FindFirstChildOfClass("Animator")
	assert(animator, `Stitchkin "{petModel.Name}" does not have an 'Animator' Instance.`)

	-- # Create 'PetController' Object
	local self: PetController = setmetatable({}, Stitchkin)

	self.Instance = petModel
	self.RootPart = petRootPart
	self.Animator = animator
	self.Neck = petModel.Rig.Torso.Head
	
	self.UUID = petModel.PetId.Value
	self.Cleaner = Janitor.new()
	
	self.__animationTracks = {}
	self.__baseNeckPos = self.Neck.C0.Position

	for _, animation: Animation in animator:GetChildren() do
		if animation:IsA("Animation") then
			self.__animationTracks[animation.Name] = animator:LoadAnimation(animation)
		end
	end

	if not next(self.__animationTracks) then
		warn(
			`[StitchkinController] Failed to register any 'Animation's under "{self.Instance:GetFullName()}". Are the animations missing?`
		)
	else
		self:setAnimation("Idle")
	end

	self.__simulationTime = 0

	-- # Custom Events
	self.WaypointReached = LemonSignal.new()
	self.Cleaner:Add(self.WaypointReached, "Destroy")
	
	return self
end

-- Fetches an existing controller for 'petModel' (if existing)
function StitchkinController:GetModelController(petModel: PetHelper.GenericStitchkinModel): PetController?
	assert(
		typeof(petModel) == "Instance",
		`Expected pet model to retrieve controller, received: "{typeof(petModel)}"`
	)
	
	for _, controller: PetController in activePets do
		if controller.Instance == petModel then
			return controller
		end
	end
end

-- Fetches an existing controller for the specified 'petModel' (if existing)
function StitchkinController:GetControllerById(uuid: string): PetController?
	assert(type(uuid) == "string", `Expected 'string' uuid, received: "{type(uuid)}"`)
	
	for _, controller: PetController in activePets do
		if controller.UUID == uuid then
			return controller
		end
	end
end

---------------------------------------------------------------
--                      [CLASS METHODS]                      --
---------------------------------------------------------------

-- Enable the controller and allow it to run during PreSimulation
function Stitchkin.Enable(self: PetController)
	if table.find(activePets, self) then -- Already active
		return
	end
	
	self.__currentPivotAttachment = rootPartPivots.Pet.RightPivot
	self.__bodyTarget = CharacterRootPart
	table.insert(activePets, self)

	self.WaypointReached:Connect(function()
		if self.__isSimulating then
			self.__isSimulating = false
			self.__simulationTime = 0
			self.__waypointTarget = nil
		end

		self.__isChangingAttachments = false
		self:SetWaypointTarget(CharacterRootPart)
	end)
end

-- Stops the pet from running
function Stitchkin.Disable(self: PetController)
	local index: number? = table.find(activePets, self)
	if not index then
		return
	end

	for _, track: AnimationTrack in self.Animator:GetPlayingAnimationTracks() do
		track:Stop()
	end

	table.remove(activePets, index)
	self.WaypointReached:DisconnectAll()
	self.__simulationTime = 0
	self.__waypointTarget = nil
	self.__isSimulating = false
end

-- Sets the waypoint target of our pet controller
function Stitchkin.SetWaypointTarget(self: PetController, target: Vector3 | BasePart | Attachment)
	self.__waypointTarget = CharacterRootPart
	self.__isSimulating = true
end

-- Destroys the controller and associated instances/attributes
function Stitchkin.Destroy(self: PetController)
	self:Disable()
	self.Cleaner:Destroy()
end

----------------------------------------------------------------
--                        [BEHAVIORS]                         --
----------------------------------------------------------------

-- Creates a text bubble for our stitchkin
function Stitchkin.Chat(self: PetController, message: string)
	TextChatService:DisplayBubble(self.Instance.Rig.Head, message)
end

----------------------------------------------------------------
--                    [SIMULATION METHODS]                    --
----------------------------------------------------------------

function Stitchkin.teleportToPlayer(self: PetController): nil
	-- might need to mess with neck stuff ugh
	self.Instance:PivotTo(self.__currentPivotAttachment.WorldCFrame)
	self.WaypointReached:Fire()
	self.__simulationTime = 0

	return
end

function Stitchkin.changeAttachment(self: PetController): nil
	local start: Attachment = self.__currentPivotAttachment
	local finish: Attachment = self.__waypointTarget
	local anchor: Attachment? = nil

	if start == rootPartPivots.Pet.LeftPivot then
		if finish == rootPartPivots.Pet.RightPivot then
			anchor = rootPartPivots.Pet.BackPivot
		elseif finish == rootPartPivots.Pet.BackPivot then
			anchor = rootPartPivots.Lerp.BackLeft
		end
	elseif start == rootPartPivots.Pet.RightPivot then
		if finish == rootPartPivots.Pet.LeftPivot then
			anchor = rootPartPivots.Pet.BackPivot
		elseif finish == rootPartPivots.Pet.BackPivot then
			anchor = rootPartPivots.Lerp.BackRight
		end
	end

	local startToAnchor = start.WorldCFrame.Position:Lerp(anchor.WorldCFrame.Position, LERP_ALPHA) :: Vector3
	local anchorToFinish = anchor.WorldCFrame.Position:Lerp(finish.WorldCFrame.Position, LERP_ALPHA) :: Vector3
	local bezier = startToAnchor:Lerp(anchorToFinish, LERP_ALPHA) :: Vector3
	self.__bodyTarget = bezier -- WHY IS THIS BEEING SET AGAIN AFTER DISCONNEECT
	self.__waypointTarget = self.__waypointTarget.Rotation + bezier
end

function Stitchkin.checkAhead(self: PetController): nil
	if not self.IsMoving then
		return
	end

	local raycastParams = RaycastParams.new()
	raycastParams.FilterDescendantsInstances = { Character, self.Instance, workspace.Terrain }
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude

	local rayDistance = 5
	local pivotCasts = {
		RightPivot = workspace:Raycast(
			rootPartPivots.Pet.RightPivot.WorldCFrame.Position,
			CharacterRootPart.CFrame.LookVector * rayDistance,
			raycastParams
		),
		LeftPivot = workspace:Raycast(
			rootPartPivots.Pet.LeftPivot.WorldCFrame.Position,
			CharacterRootPart.CFrame.LookVector * rayDistance,
			raycastParams
		),
	}

	if self.__currentPivotAttachment == rootPartPivots.Pet.BackPivot then
		if pivotCasts.RightPivot == nil then
			self:SetWaypointTarget(rootPartPivots.Pet.RightPivot)
			return
		elseif pivotCasts.LeftPivot == nil then
			self:SetWaypointTarget(rootPartPivots.Pet.LeftPivot)
			return
		end
	end

	if pivotCasts[self.__currentPivotAttachment.Name] then
		if self.__currentPivotAttachment == rootPartPivots.Pet.RightPivot then
			if pivotCasts.LeftPivot == nil then
				self:SetWaypointTarget(rootPartPivots.Pet.LeftPivot)
			else
				self:SetWaypointTarget(rootPartPivots.Pet.BackPivot)
			end
		elseif self.__currentPivotAttachment == rootPartPivots.Pet.LeftPivot then
			if pivotCasts.RightPivot == nil then
				self:SetWaypointTarget(rootPartPivots.Pet.RightPivot)
			else
				self:SetWaypointTarget(rootPartPivots.Pet.BackPivot)
			end
		end
	end

	return
end

function Stitchkin.lerpToFace(self: PetController): nil
	--this is because if we teleport it will break the c0 position, so we need to reset it
	if self.Neck.C0.Position == Vector3.new(0, 0, 0) then
		local x, y, z = self.Neck.C0:ToOrientation()
		self.Neck.C0 = CFrame.new(self.__baseNeckPos) * CFrame.fromOrientation(x, y, z)
	end

	local facePos = self.__faceTarget

	if typeof(self.__faceTarget) == "Instance" and self.__faceTarget:IsA("BasePart") then
		facePos = self.__faceTarget.Position
	elseif not self.__faceTarget then
		facePos = CharacterRootPart.Position
	end

	local Dist, Dir = (facePos - self.RootPart.Position).Magnitude, (facePos - self.RootPart.Position).Unit
	local VectorA, VectorB =
		Vector2.new(Dir.X, Dir.Z), Vector2.new(self.RootPart.CFrame.LookVector.X, self.RootPart.CFrame.LookVector.Z)
	local DotProd, CrossProd = VectorA:Dot(VectorB), VectorA:Cross(VectorB)
	local Angle, Height = math.atan2(CrossProd, DotProd), facePos.Y - self.RootPart.Position.Y
	local UpDwnAngle = math.atan(Height / Dist)

	local NeckTarget = CFrame.new(self.Neck.C0.Position)
		* CFrame.Angles(0, Angle, 0)
		* CFrame.Angles(UpDwnAngle, 0, 0) :: CFrame

	self.Neck.C0 = self.Neck.C0:Lerp(NeckTarget, LERP_ALPHA)
	return
end

function Stitchkin.lerpToCFrame(self: PetController): nil
	local currentPos, currentCFrame = self.RootPart.Position, self.RootPart.CFrame
	local targetPos = self.__currentPivotAttachment.WorldCFrame.Position--targetCFrame.Position

	if not self.IsMoving then
		-- basically we want to only update the y position of the pet
		local targetY = Vector3.yAxis * targetPos.Y + Vector3.new(1, 0, 1) * currentPos
		if (targetY - currentPos).Magnitude > 0.1 then
			self.Instance:PivotTo(CFrame.new(currentPos:Lerp(targetY, LERP_ALPHA)) * currentCFrame.Rotation)
		end
		return
	end

	if (targetPos - currentPos).Magnitude > 0.1 and (targetCFrame.LookVector - currentCFrame.LookVector).Magnitude > 0.1
	then
		--move to full cframe
		self.Instance:PivotTo(currentCFrame:Lerp(targetCFrame, LERP_ALPHA))
	elseif (targetPos - currentPos).Magnitude > 0.1 then
		--just move position
		self.Instance:PivotTo(CFrame.new(currentPos:Lerp(targetPos, LERP_ALPHA)) * currentCFrame.Rotation)
	elseif (targetCFrame.LookVector - currentCFrame.LookVector).Magnitude > 0.1 then
		-- just rotate
		self.Instance:PivotTo(currentCFrame:Lerp((targetCFrame.Rotation + currentPos), LERP_ALPHA).Rotation + currentPos)
	end
	return
end

function Stitchkin.updateAlignment(self: PetController): nil -- should probably change this to update all attachments y level, for better beziers
	local targetType = "None"
	if self.__bodyTarget then
		if typeof(self.__bodyTarget) == "Instance" and self.__bodyTarget:IsA("BasePart") then
			targetType = "BasePart"
		else
			targetType = "Position"
		end
	end

	local raycastParams = RaycastParams.new()
	raycastParams.FilterDescendantsInstances = { Character, workspace.Terrain }
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude

	local downcast = workspace:Raycast(
		self.RootPart.Position,
		Vector3.new(0, -10, 0),
		raycastParams
	)

	local up = self.RootPart.CFrame.UpVector -- might want to modify this for more natural jumping
	local newPosition = self.RootPart.Position

	if downcast then -- adjust attachmentpos to the ground
		-- print(downcast.Instance) TODO DEBUG OFF
		local hitFramePos = downcast.Position
		newPosition =
			self.__currentPivotAttachment.WorldCFrame.Position * Vector3.new(1, 0, 1)
			+ hitFramePos * Vector3.new(0, 1, 0)
			+ Vector3.new(0, 1.124, 0)
		up = downcast.Normal
	end
	
	
	local attDowncast = workspace:Raycast(
		self.__currentPivotAttachment.WorldCFrame.Position * Vector3.new(1,0,1) + Vector3.yAxis * CharacterRootPart.Position,
		Vector3.new(0, -14.4, 0),
		raycastParams
	)
	
	if attDowncast then -- adjust attachmentpos to the ground
		local hitFramePos = attDowncast.Position
		self.__currentPivotAttachment.WorldCFrame =
			self.__currentPivotAttachment.WorldCFrame.Rotation + hitFramePos + Vector3.new(0, 1.124, 0)
	end

	local lookVector: Vector3?
	local newCFrame = self.__currentPivotAttachment.WorldCFrame.Rotation + newPosition :: CFrame

	if targetType == "BasePart" then
		lookVector = self.__bodyTarget.CFrame.LookVector --copying the lookvector of the player
		local right = up:Cross(-lookVector).Unit
		local forward = -up:Cross(right).Unit
		newCFrame = CFrame.fromMatrix(newPosition, right, up, forward)
	elseif targetType == "Position" then
		newCFrame = CFrame.lookAt(self.RootPart.Position, self.__bodyTarget, up).Rotation + newPosition
	end
	targetCFrame = newCFrame
end

-- Changes the current animation of our stitchkin
function Stitchkin.setAnimation(self: PetController, name: string | "None")
	if self.AnimationState == name then
		return -- Already playing!
	end

	assert(
		self.__animationTracks[name],
		`"{name}" is not a valid animation for "{self.Instance:GetFullName()}".`
	)

	if self.AnimationState then
		self.__animationTracks[self.AnimationState]:Stop() -- Stop old animation
	end

	self.__animationTracks[name]:Play()
	self.AnimationState = name
end

function Stitchkin.toggleMovement(self: PetController)
	--basically if the player stops moving we want to make sure the pet gets close to the player, and anchor it and play the idle
	--if the player starts moving unanchor the pet, play the movement animation, set network ownership to the player
	if CharacterHumanoid.MoveDirection == Vector3.zero then
		if (self.RootPart.Position - CharacterRootPart.Position).Magnitude <= 5 and self.IsMoving then
			self:SetWaypointTarget(nil)
			self.IsMoving = false
			self:setAnimation("Idle")
		end
	else
		if not self.IsMoving then
			if (self.RootPart.Position - CharacterRootPart.Position).Magnitude >= 6 then
				self.IsMoving = true
				self:SetWaypointTarget(CharacterRootPart)

				if self.State ~= "Freefall" and self.State ~= "Jumping" then --I'd rather not overwrite these
					self.State = "Running"
				end

				self:setAnimation("Run")
			end
		end
	end
end

-- This is the stepping process of our pet controller
function Stitchkin.__step(self: PetController, deltaTime: number)
	if self.__isSimulating then
		self.__simulationTime += deltaTime
		
		if (self.RootPart.Position - self.__currentPivotAttachment.WorldCFrame.Position).Magnitude <= 5 then
			self.WaypointReached:Fire()
			self.__simulationTime = 0
		elseif self.__simulationTime >= 1 then
			self:teleportToPlayer()
		end

		if self.__isChangingAttachments then
			self:lerpToTarget()
		end
	end

	self:toggleMovement()
	self:updateAlignment()
	--self:checkAhead()

	local isFarFromPlayer: boolean =
		(self.RootPart.Position - CharacterRootPart.Position).Magnitude >= 50

	if isFarFromPlayer then
		self:teleportToPlayer()
	end

	self:lerpToFace()
	self:lerpToCFrame()
end

-----------------------------------------------------------------
--                    [CHARACTER MANAGEMENT]                   --
-----------------------------------------------------------------

local function onCharacterAdded(newCharacter: Model)
	Character = newCharacter
	CharacterHumanoid = newCharacter:WaitForChild("Humanoid") :: Humanoid
	CharacterRootPart = newCharacter:WaitForChild("HumanoidRootPart") :: BasePart

	if not CharacterHumanoid or not CharacterRootPart then
		assert(
			`[StitchkinController] Failed to find Humanoid or HumanoidRootPart for "{Character:GetFullName()}". Stitchkin will not function properly.`
		)
		return
	end

	local Pivots = CharacterRootPart:WaitForChild("PetPivots") :: Folder
	rootPartPivots.Pet.BackPivot = Pivots:WaitForChild("BackPivot")
	rootPartPivots.Pet.FrontPivot = Pivots:WaitForChild("FrontPivot")
	rootPartPivots.Pet.RightPivot = Pivots:WaitForChild("RightPivot")
	rootPartPivots.Pet.LeftPivot = Pivots:WaitForChild("LeftPivot")

	local LerpPivots = CharacterRootPart:WaitForChild("LerpPivots") :: Folder
	rootPartPivots.Lerp.BackLeft = LerpPivots:WaitForChild("LerpBL")
	rootPartPivots.Lerp.BackRight = LerpPivots:WaitForChild("LerpBR")
	rootPartPivots.Lerp.FrontLeft = LerpPivots:WaitForChild("LerpFR")
	rootPartPivots.Lerp.FrontRight = LerpPivots:WaitForChild("LerpFL")

	require(script.Parent.StitchkinSpawning).Init()
end

onCharacterAdded(Player.Character or Player.CharacterAdded:Wait())
Player.CharacterAdded:Connect(onCharacterAdded)

-----------------------------------------------------------------
--                   [PRE-RENDER SIMULATION]                   --
-----------------------------------------------------------------
RunService.PreRender:Connect(function(deltaTime: number)
	if not Character or not CharacterRootPart or not CharacterHumanoid or not next(rootPartPivots) then
		return
	end

	for _, petController: PetController in activePets do
		petController:__step(deltaTime)
	end
end)

return StitchkinController