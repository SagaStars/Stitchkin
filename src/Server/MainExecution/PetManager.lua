--!nonstrict
--[[

	Name: Evelyn & Sammy (@cosmental & @Mmm_Wafflez)
	Date: 04/15/2026

	Description: The PetManager should help with managing individual stitchkin in relation to their data, replication, and server
	states. The logic behind pet behavior is not handled here.
	
]]

---- Module ----
local PetManager = {}
local Class = {}
Class.__index = Class

---- Imports ----
local DataManager = require(game.ServerScriptService._Server.MainExecution.DataManager)

local PetHelper = require(game.ReplicatedStorage._Shared.PetHelper)
local PetCommon = require(game.ReplicatedStorage:WaitForChild("Common"):WaitForChild("PetCommon"))
local Janitor = require(game.ReplicatedStorage.Packages.Janitor).new()

local DataTypes = require(game.ReplicatedStorage._Shared.Types.DataTypes)

---- Types ----
export type Pet = typeof(setmetatable(
	{} :: {
		Owner: Player,
		RigModel: Model,
		
		Instance: (PetHelper.GenericStitchkinModel & Instance)?, -- Varies as nil depending on spawn states
		Cleaner: Janitor.Janitor,
		
		data: DataTypes.Stitchkin,
	},
	Class
))

---- Constants ----
local PetAccessories = game.ReplicatedStorage.Assets.Cosmetics.Accessories
local PetPatterns = game.ReplicatedStorage.Assets.Cosmetics.Patterns
local PetBases = game.ReplicatedStorage.Assets.Bases

local stitchkinContainer
do
	stitchkinContainer = Instance.new("Folder")
	stitchkinContainer.Name = "PlayerStitchkin"
	stitchkinContainer.Parent = workspace.Terrain
end

---- States ----
local playerPets: {[Player]: {Pet}} = {}

---// Methods

-- Constructs a new 'Pet' object based on the provided 'PetData'
function PetManager.new(
	owner: Player,
	petData: DataTypes.Stitchkin
): Pet
	assert(owner:IsA("Player"), `Passed 'owner' was not an Player Instance.`)
	
	if not playerPets[owner] then
		playerPets[owner] = {}
	end
	
	-- # Create Pet Class
	local self: Pet = setmetatable({
		Owner = owner,
		RigModel = PetBases[petData.class][petData.rig],
		
		Cleaner = Janitor.new(),
		data = petData
	}, Class)
	
	table.insert(playerPets[owner], self)
	return self
end

--[=[
	PET GETTER METHODS
	Methods to retrieve the pet class object related to the passed identifier
]=]

-- Attempts to retrieve the existing pet object related to the provided instance
function PetManager:GetPetFromModel(petModel: PetHelper.GenericStitchkinModel): Pet?
	local owner: ObjectValue? = petModel:FindFirstChild("Owner")
	if not owner then
		return
	end
	
	for _, pet: Pet in playerPets[owner.Value] do
		if pet.Instance == petModel then
			return pet
		end
	end
	
	return
end

-- Retrieves the owner's requested pet by searching for its uuid
function PetManager:GetPetFromId(owner: Player, uuid: string): Pet?
	for _, pet in playerPets[owner] do
		if pet.data.metadata.uuid == uuid then
			return pet
		end
	end
end

--[=[
	DATA MUTATORS
	Methods that let us manipulate pet data on the server-side.
	
	Note that creation/deletion are handled internally through DataManager.
]=]

-- Adds the requested accessory to our pet
-- Note that this will apply the passed accessory into our pet data if not already present
function Class.AddAccessory(self: Pet, accessory: Model)
	local category: DataTypes.AccessoryType = accessory.Parent.Name
	if self.data.appearance.Accessories[category][accessory.Name] then
		return -- This accessory is already applied!
	end
	
	self.data.appearance.Accessories[category][accessory.Name] = {}
	if self.Instance then
		PetHelper:addAccessory(self.Instance, accessory)
	end
	warn(`TODO: Client replication of accessory addition`)
end

-- Removes the requested accessory from our pet
-- Category is required primarily for profile data purposes
function Class.RemoveAccessory(self: Pet, name: string, category: DataTypes.AccessoryType)
	assert(type(name) == "string", `Expected name to be 'string', got: "{type(name)}"`)
	assert(type(category) == "string", `Expected category to be 'string', got: "{type(category)}"`)
	
	self.data.appearance.Accessories[category][name] = nil
	
	if self.Instance then
		local cosmetic = self.Instance.Accessories:FindFirstChild(name)
		
		if cosmetic then
			cosmetic:Destroy()
		end
	end
	warn(`TODO: Client replication of accessory removal`)
end

-- Sets the metadata of the specified accessory
function Class.SetMetadata(self: Pet, accessoryName: string, category: DataTypes.AccessoryType, key: string, metadata: DataTypes.AccessoryMetadata)
	assert(type(accessoryName) == "string", `Expected accessoryName to be 'string', got: "{type(accessoryName)}"`)
	assert(type(category) == "string", `Expected category to be 'string', got: "{type(category)}"`)
	assert(type(metadata) == "table", `Expected metadata to be 'table', got: "{type(metadata)}"`)
	assert(next(metadata), `Metadata dictionary must contain at least one key.`)
	
	local categoryData = self.data.appearance.Accessories[category]
	assert(categoryData[accessoryName], `Accessory "{accessoryName}" is not currently equipped! (failed to set metadata)`)
	
	-- # Sanity Check our metadata
	if metadata.color then
		assert(
			type(metadata.color) == "string" or
			typeof(metadata.color) == "Color3",
			`Expected 'color' metadata to be of type 'string | Color3', got: "{typeof(metadata.color)}"`
		)
		
		if typeof(metadata.color) == "Color3" then
			metadata.color = (metadata.color)
		end
	end
	
	if metadata.pattern then
		assert(type(metadata.pattern) == "string", `Provided pattern metadata was not of type 'string'.`)
		assert(PetPatterns:FindFirstChild(metadata.pattern, true), `Pattern "{metadata.pattern}" does not exist`)
	end
	
	-- # Apply Appearance
	categoryData[accessoryName][key] = metadata
	if self.Instance then
		PetHelper:applyAppearance(self.Instance, self.data.appearance)
	end
	
	warn(`TODO: Metadata needs to be replicated`)
end

-- Sets the 'equipped' state to true and spawns our pet
function Class.Equip(self: Pet)
	if self.data.equipped then
		return -- No need to re-equip our pet!
	end
	
	local session = DataManager.tryGetSession(self.Owner)
	session.SetValue({"stitchkin", self.data.metadata.uuid, "equipped"}, true)
	self:Spawn()
end

-- Sets the 'equipped' state to false and despawns our pet
function Class.Unequip(self: Pet)
	if not self.data.equipped then
		return -- No need to unequip our pet if it already isnt
	end
	
	local session = DataManager.tryGetSession(self.Owner)
	session.SetValue({"stitchkin", self.data.metadata.uuid, "equipped"}, false)
	self:Despawn()
end

--[=[
	PET INSTANCE METHODS
	Manipulation methods that let us control our workspace pet model
]=]

-- Spawns the current stitchkin model (removes former if existing)
function Class.Spawn(self: Pet, atLocation: CFrame?): Model
	if self.Instance then
		self:Despawn()
	end

	-- # Set up our rig
	local petModel = PetHelper:createModel(self.RigModel, self.data.appearance)
	petModel.Name = `[{self.Owner.Name}] - {self.Name}`

	-- # Create autonomous instances
	local ownerValue = Instance.new("ObjectValue")
	ownerValue.Name = "Owner"
	ownerValue.Value = self.Owner
	ownerValue.Parent = petModel

	local petId = Instance.new("StringValue")
	petId.Name = "PetId"
	petId.Value = self.data.metadata.uuid
	petId.Parent = petModel

	-- # Place new petModel into Workspace
	if atLocation then
		petModel:PivotTo(atLocation)
	elseif self.Owner.Character then
		local rootPart: BasePart = self.Owner.Character:FindFirstChild("HumanoidRootPart")
		
		if rootPart then
			-- Character pet pivots are constructed by 'WorldStitchkinManager'
			petModel:PivotTo(rootPart.PetPivots.RightPivot.WorldCFrame)
		end
	end

	petModel:AddTag(PetCommon.STITCHKIN_TAG)
	petModel.Parent = stitchkinContainer
	
	warn("TODO: Appearance syncing (SERVER AND CLIENT)")
	self.Cleaner:Add(petModel, nil, "PetModel")
	self.Instance = petModel
	return petModel
end

-- Removes the existing pet instance (if one is active)
function Class.Despawn(self: Pet)
	if not self.Instance then
		return
	end
	
	self.Cleaner:Remove("PetModel")
	self.Instance = nil
end

--[=[
	GENERIC CLASS METHODS
]=]

-- Cleans up existing connections (if any)
function Class.Destroy(self: Pet)
	self:Despawn()
	self.Cleaner:Destroy()
	self = nil
end

return PetManager
