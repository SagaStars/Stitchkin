--[[

	Name: Evelyn (@cosmental) & Sammy (@Mmm_Wafflez)
	Date: 04/15/2026

	Description: Helps with common pet functions used by both the server and client. None of these methods are data-sensitive, you should be verifying
	that each player owns the requested cosmetic before running these methods.
	
		>> NOTE: This module was repurposed and no longer interacts with any pet data!

]]

---- Module ----
local PetHelper = {}

local SerializationService = game:GetService("SerializationService")

---- Imports ----
local Common = game.ReplicatedStorage:WaitForChild("Common")
local CosmeticsCommon = require(Common:WaitForChild("CosmeticsCommon"))
local PetCommon = require(Common:WaitForChild("PetCommon"))
local RigTranslator = require(game.ReplicatedStorage._Shared.RigTranslator)
local DataTypes = require(game.ReplicatedStorage._Shared.Types.DataTypes)
---- Types ----

-- All stitchkin models should share this exact structure
-- NOTE: This also comes with the autonomous attribute: 'RigType'
export type GenericStitchkinModel = Model & {
	Meshes: Model,
	Rig: {
		HumanoidRootPart: MeshPart,
		Torso: {
			Head: Motor6D
		} & Part,
		AnimationController: {
			Animator: Animator
		} & AnimationController
	} & Model,

	-- # Autonomous Instances
	Accessories: Model?,
	AnimationState: StringValue?,
	PetId: StringValue?,
	Owner: ObjectValue?,
}

---- Constants ----
local PetRigs = game.ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Bases")
local Cosmetics = game.ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Cosmetics")

local SERVER: boolean = game:GetService("RunService"):IsServer()

---// Functions

local mapping = {
	Root = "Tail",
	Tip = "Tail",
	Left = "Ears",
	Right = "Ears",
	BackLeft = "Paws",
	BackRight = "Paws",
	FrontLeft = "Paws",
	FrontRight = "Paws",
	LeftLower = "Legs",
	RightLower = "Legs",
	LeftUpper = "Legs",
	RightUpper = "Legs",
	FrontLeftLeg = "Legs",
	FrontRightLeg = "Legs",
	Back = "Head",
	Front = "Head",
	LeftEyebrow = "Head",
	RightEyebrow = "Head",
	Mouth = "Head",
	Neck = "Head",
	Top = "Head",
	Chest = "Body",
	Saddle = "Body",
	UpperChest = "Body"
}

local function buildAttachmentDictionary(rig: Model): {[string]: {[string]: Attachment}}
	--since we arent using the config anymore, build a dictionary of the attachments from the rig
	local attachmentDict = {
		Tail = {},
		Ears = {},
		Paws = {},
		Legs = {},
		Head = {},
		Body = {}
	} :: {[string]: {[string]: Attachment}}
	
	for _, attachment in rig:QueryDescendants("Attachment") do
		local map = mapping[attachment.Name]
		if map then
			attachmentDict[map][attachment.Name] = attachment
		end
	end
	
	return attachmentDict
end

-- Returns an attachment pair for the provided 'accessory' model. This pair should be used for alignment
local function getAttachmentPair(accessory: Model, attachmentDict: {[string]: {[string]: Attachment}}): (Attachment?, Attachment?)
	local accessoryHandle: Instance? = accessory:FindFirstChild("Handle")
	local accessoryAttachment: Attachment? = accessoryHandle and accessoryHandle:FindFirstChildOfClass("Attachment")
	assert(
		accessoryAttachment,
		`[getAttachmentPair] Failed to find an accessory attachment for "{accessory:GetFullName()}".`
	)

	local attachmentQuery = accessoryAttachment.Name:split("/")
	if attachmentQuery[2] == "Replace" then
		attachmentQuery[2] = "Root"
	end

	local success,rigAttachment = pcall(function()
		return attachmentDict[attachmentQuery[1]][attachmentQuery[2]]
	end)
	
	assert(success,`[getAttachmentPair] Failed to find map attachment for "{accessory:GetFullName()}".`)
	
	return accessoryAttachment, rigAttachment
end

-- Welds two parts together and returns the created 'WeldConstraint' for convenience
local function weld(part0: BasePart, part1: BasePart): WeldConstraint
	local Weld = Instance.new("WeldConstraint")
	Weld.Part0 = part0
	Weld.Part1 = part1
	Weld.Name = `{part1.Name} -> {part0.Name}`
	Weld.Parent = part1
	return Weld
end

-- Applies the given appearance to our target BasePart
local function applySurfaceAppearance(target: BasePart, appearance: SurfaceAppearance)
	local old: SurfaceAppearance? = target:FindFirstChildOfClass("SurfaceAppearance")
	if old == nil then return end

	if old.Name == appearance.Name then
		return -- No need to replace an existing pattern!
	end

	if old then
		old:Destroy()
	end

	appearance:Clone().Parent = target
end

--[[

	STITCHKIN MODEL METHODS

]]

-- Creates a model using the provided parameters
function PetHelper:createModel(
	rigType: string | Model,
	appearance: DataTypes.PetAppearance
): Model
	local Rig
	do
		if type(rigType) == "string" then
			Rig = PetRigs:FindFirstChild(rigType, true)
			assert(Rig, `[PetHelper:createModel] "{rigType}" is not an existing rig.`)
		elseif typeof(rigType) == "Instance" and rigType:IsA("Model") then
			Rig = rigType
		else
			error(`[PetHelper:createModel] Received unknown type '{typeof(rigType)}'. :createModel() expects a Model.`)
		end
	end

	Rig = Rig:Clone() :: GenericStitchkinModel
	if typeof(rigType) == "Instance" then
		rigType = rigType.Name
	end
	
	Rig:SetAttribute("RigType", rigType)

	-- # Create Autonomous instances
	local accessoriesModel: Model = Instance.new("Model")
	accessoriesModel.Name = "Accessories"
	accessoriesModel.Parent = Rig

	-- # Collision Group setup
	for _, petPart in Rig:GetDescendants() do
		if petPart:IsA("BasePart") then
			petPart.CollisionGroup = PetCommon.PET_COLLISION_GROUP
		end
	end

	-- # Apply appearance (opt.)
	if appearance then
		PetHelper:applyAppearance(Rig, appearance)
	end

	Rig:AddTag(PetCommon.STITCHKIN_TAG)
	return Rig
end

-- Applies the passed appearance to the provided Rig
function PetHelper:applyAppearance(Rig: GenericStitchkinModel, appearance: DataTypes.PetAppearance)
	PetHelper:setColor(Rig, "face", Color3.new(0, 0, 0))
	PetHelper:setColor(Rig, "primary", CosmeticsCommon.COLORS[appearance.PrimaryColor])
	PetHelper:setColor(Rig, "secondary", CosmeticsCommon.COLORS[appearance.SecondaryColor])

	if appearance.Pattern then
		PetHelper:setPattern(Rig, "primary",  appearance.Pattern)
	end

	if appearance.Particles then
		PetHelper:setParticles(Rig, appearance.Particles)
	end

	if appearance.Accessories and next(appearance.Accessories) then
		PetHelper:removeAccessories(Rig)
		PetHelper:addAccessories(Rig, appearance.Accessories)
	end
end

-- Adds a single accessory to the requested 'petModel'F
function PetHelper:addAccessory(petModel: GenericStitchkinModel, attachmentDict: {[string]: {[string]: Attachment}},  
	accessory: Model, metadata: { [string]: DataTypes.AccessoryMetadata }?): Model
	
	local accessoryAttachment: Attachment?, rigAttachment: Attachment? =
		getAttachmentPair(accessory, attachmentDict)

	assert(
		accessoryAttachment and rigAttachment,
		`[addAccessory] Unable to find attachment pair for accessory: "{accessory:GetFullName()}"`
	)
	 
	local check = accessoryAttachment.Name:split("/")
	
	if check[2] == "Replace" then
		if check[1] == "Tail" then
			petModel.Meshes:FindFirstChild("Tail").Transparency = 1
		end
	end
	
	local attachmentPart: BasePart? =
		RigTranslator[petModel:GetAttribute("RigType")].findAttachmentPart(accessoryAttachment, petModel)
	assert(
		attachmentPart,
		`[addAccessory] Unable to find attachment part for "{accessoryAttachment.Name}". ({petModel:GetAttribute(
			"RigType"
		)})`
	)
	
	-- # Setup Accessory to avoid Physics issues
	for _, accessoryPart: Instance in accessory:GetDescendants() do
		if accessoryPart:IsA("BasePart") then
			accessoryPart.CanCollide = false
			accessoryPart.Massless = true
		end
	end
	
	-- # Apply accessory
	accessory = accessory:Clone()
	--print(petModel)
	accessory:PivotTo(rigAttachment.WorldCFrame)
	weld(attachmentPart, accessory.Handle)
	
	-- # Apply Metadata (if any)
	if metadata then
		for key: string, data in metadata do
			local subPart: BasePart? = accessory:FindFirstChild(key, true)
			if not subPart then
				continue
			end
			
			if data.color then
				subPart.Color = SerializationService:DeserializeValue(data.color)
			end
			
			if data.pattern then
				local pattern: SurfaceAppearance? = Cosmetics.Patterns:FindFirstChild(data.pattern)
				
				if pattern then
					applySurfaceAppearance(subPart, pattern)
				end
			end
		end
	end
	
	accessory.Parent = petModel.Accessories :: Model
	return accessory -- For convenience
end

function PetHelper:removeAccessory(petModel: GenericStitchkinModel, accessoryName: string)
	local existingAccessory = petModel.Accessories:FindFirstChild(accessoryName)
	if existingAccessory then
		existingAccessory:Destroy()
	end
end

function PetHelper:removeAccessories(petModel: GenericStitchkinModel)
	petModel.Accessories:ClearAllChildren()
end

-- Clones and CFrames the requested accessory list into the provided 'petModel'
-- NOTE: This method is specifically designed to accept dictionary accessory maps from player data
function PetHelper:addAccessories(petModel: GenericStitchkinModel, accessoryDictionary)
	local attachmentDict = buildAttachmentDictionary(petModel.Rig)
	
	for accessoryType: DataTypes.AccessoryType, map in accessoryDictionary do
		for accessoryKey: string, metadata in map do
			local accessory = game.ReplicatedStorage.Assets.Cosmetics.Accessories[accessoryType]:FindFirstChild(accessoryKey)
			if not accessory then
				continue
			end

			PetHelper:addAccessory(petModel, attachmentDict, accessory, metadata)
		end
	end
end

-- Sets the 'category' color of the provided 'petModel' to 'newColor'
function PetHelper:setColor(
	petModel: GenericStitchkinModel,
	category: "primary" | "secondary" | "face",
	newColor: Color3
)
	if petModel:GetAttribute("RigType") and RigTranslator[petModel:GetAttribute("RigType")] then
		for _, bodyPart in RigTranslator[petModel:GetAttribute("RigType")].PART_CATEGORIES[category] do
			local meshPart = petModel.Meshes:FindFirstChild(bodyPart, true)
			meshPart.Color = newColor
		end
	end
end

-- Sets the provided petModel's pattern to the requested pattern
function PetHelper:setPattern(petModel: GenericStitchkinModel, category: "primary" | "secondary" | "face", pattern: string)
	local patternAppearance: SurfaceAppearance? =
		(not pattern or pattern == "") and game.ReplicatedStorage.Assets.Cosmetics.Patterns[PetCommon.APPEARANCE_DEFAULTS.DEFAULT_PATTERN]
		or Cosmetics.Patterns:FindFirstChild(pattern)
	assert(patternAppearance, `Pet pattern "{pattern}" does not exist.`)
	for _, bodyPart in RigTranslator[petModel:GetAttribute("RigType")].PART_CATEGORIES[category] do
		local meshPart = petModel.Meshes:FindFirstChild(bodyPart, true)
		applySurfaceAppearance(meshPart, patternAppearance)
	end
end

function PetHelper:setPatternColor(petModel: GenericStitchkinModel, category: "primary" | "secondary" | "face", newColor: Color3)
	for _, bodyPart in RigTranslator[petModel:GetAttribute("RigType")].PART_CATEGORIES[category] do
		local meshPart = petModel.Meshes:FindFirstChild(bodyPart, true)
		local appearance: SurfaceAppearance? = meshPart:FindFirstChildOfClass("SurfaceAppearance")

		if appearance then
			appearance.Color = newColor
		end
	end
end

-- Sets the petModel's particles
function PetHelper:setParticles(petModel: GenericStitchkinModel, particles: string?)
	local particles: (ParticleEmitter | Attachment | Sparkles)? = Cosmetics.Particles:FindFirstChild(particles)
	local rootPart = petModel.Rig.HumanoidRootPart
	
	-- Remove old particles (if any)
	local oldParticles = rootPart:FindFirstChild("PetParticles")
	if oldParticles then
		oldParticles:Destroy()
	end
	
	-- Add new particles (if any)
	if particles then
		particles = particles:Clone()
		particles.Name = "PetParticles"
		particles.Parent = rootPart
	end
end

-- Syncs the passed petModel to its correlating pet UUID in data
-- Returns a cleanup callback
function PetHelper:syncAppearance(petModel: GenericStitchkinModel): () -> ()
	local player: Player? = petModel:FindFirstChild("Owner") and petModel.Owner.Value
	assert(player, `Failed to find player owner for pet model.`)
	
	local uuid: string? = petModel:FindFirstChild("PetId") and petModel.PetId.Value
	assert(uuid and #uuid > 0, `Passed pet model is missing 'PetId' value.`)
	
	if SERVER then
		local DataManager = require(game.ServerScriptService.ServerLibrary.Modules.DataManager)
		local petData = DataManager.Actions.Data.stitchkin.get(player, uuid)
		assert(petData, `Failed to fetch pet data for player [{player.UserId}] pet '{uuid}'.`)
		
		warn(`TODO: Implement server vine for Stitchkin mutations`)
	else
		local DataController = require(game.ReplicatedStorage.Assets.Interface.ClientLibrary.Module.DataController)
		local petData = DataController.Actions.pets.getById(uuid)
		assert(petData, `Failed to fetch pet data for player [{player.UserId}] pet '{uuid}'.`)
		
		warn(`TODO: Implement client vine for Stitchkin mutations`)
	end
end

return PetHelper
