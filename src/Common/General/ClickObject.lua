--[[

	Name: Evelyn (@cosmental)
	Date: 11/26/2025

	Description: 'ClickObject' allows the centralized management of clickable objects that can be setup and destroyed when no longer needed

]]
--

---- Module ----
local ClickObjectManager = {}
local ClickObject = {}
ClickObject.__index = ClickObject

---- Services ----
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Common = ReplicatedStorage.Common

---- Imports ----
local LemonSignal = require(Packages.lemonsignal)
local Janitor = require(Packages.Janitor).new()

---- Types ----
export type ClickObject = typeof(setmetatable(
	{} :: {
		Instance: Model | BasePart,

		RequiresLineOfSight: boolean,
		LineOfSightBlacklist: {}?,
		MaxClickDistance: number,
		BoundType: "Precise" | "Box",
		CursorIcon: string?,
		TrackDescendants: boolean?,

		Clicked: LemonSignal.Signal<number>,
		MouseEnter: LemonSignal.Signal<number>,
		MouseLeave: LemonSignal.Signal<>,

		__cleaner: Janitor.Janitor,
		__instanceGroup: { BasePart },
		__boundingBox: BasePart?,
	},
	ClickObject
))

export type ClickParameters = {
	MaxClickDistance: number?,
	RequiresLineOfSight: boolean?,
	LineOfSightBlacklist: {}?,
	BoundType: ("Precise" | "Box")?,
	CursorIcon: string?,
	TrackDescendants: boolean?,
}

---- Constants ----
local player: Player = game.Players.LocalPlayer
local mouse: Mouse = player:GetMouse()

local garbage
do
	garbage = Instance.new("Folder")
	garbage.Name = `ClickObjectGarbage`
	garbage.Parent = workspace.Terrain
end

---- States ----
local objects: { ClickObject } = {}
local currentHoverPart: BasePart?, currentHoverObject: ClickObject?, lastHoverDistance: number?

---// Functions

-- Returns the first 'BasePart' child found within the given Model
local function findModelBasePart(model: Model): BasePart?
	if model.PrimaryPart then
		return model.PrimaryPart
	end

	for _, child: Instance in model:GetChildren() do
		if child:IsA("BasePart") then
			return child
		end
	end

	return
end

-- Creates a new bounding box part for the provided Model
local function createBoundingBox(model: Model): BasePart
	local coordinates: CFrame, size: Vector3 = model:GetBoundingBox()
	local boundingBox: Part
	do
		boundingBox = Instance.new("Part")
		boundingBox.Name = `{model.Name}_clickableBoundingBox`
		boundingBox.CanCollide = false
		boundingBox.CanTouch = false
		boundingBox.Massless = true
		boundingBox.Anchored = false
		boundingBox.Size = size
		boundingBox.CFrame = coordinates
		boundingBox.Transparency = 1

		local weld = Instance.new("WeldConstraint")
		weld.Name = `BoundingBoxWeld`
		weld.Part0 = model.PrimaryPart or findModelBasePart(model)
		weld.Part1 = boundingBox
		weld.Parent = boundingBox

		boundingBox.Parent = garbage
	end

	return boundingBox
end

---// Methods

-- Creates a new 'ClickObject' to track clicks
function ClickObjectManager.new(fromObject: BasePart | Model, params: ClickParameters?): ClickObject
	assert(fromObject, `Failed to create 'ClickObject' because no instance was passed.`)
	assert(fromObject:IsDescendantOf(workspace), `"{fromObject.Name}" is not a descendant of workspace.`)
	assert(
		fromObject:IsA("BasePart") or fromObject:IsA("Model"),
		`Failed to create 'ClickObject' because passed Instance was not a 'BasePart' or 'Model'. (received: "{fromObject.ClassName}")`
	)
	assert(
		not fromObject:IsA("Model") or findModelBasePart(fromObject) ~= nil,
		`"{fromObject.Name}" does not have at least one 'BasePart' child. This is required for clicking function`
	)

	local self = setmetatable({}, ClickObject)
	self.__cleaner = Janitor.new()

	-- # Properties
	self.Instance = fromObject

	self.MaxClickDistance = (params and params.MaxClickDistance) or 32
	self.RequiresLineOfSight = (params and params.RequiresLineOfSight) or true
	self.TrackDescendants = (params and params.TrackDescendants) or false
	self.BoundType = (params and params.BoundType) or "Box"
	self.CursorIcon = params and params.CursorIcon
	self.LineOfSightBlacklist = params and params.LineOfSightBlacklist

	-- # Object group setup
	self.__instanceGroup = {}

	if fromObject:IsA("Model") then
		local function syncBounds()
			if self.__boundingBox then
				self.__boundingBox:Destroy()
			end

			if self.BoundType == "Box" then
				self.__boundingBox = createBoundingBox(fromObject)
				self.__cleaner:Add(self.__boundingBox)
				table.insert(self.__instanceGroup, self.__boundingBox)
			elseif self.BoundType == "Precise" then
				for _, descendant: Instance in fromObject:GetDescendants() do
					if
						descendant:IsA("BasePart")
						and not table.find(self.__instanceGroup, descendant)
						and (descendant.CanCollide or descendant.CanQuery)
					then
						table.insert(self.__instanceGroup, descendant)
					end
				end
			end
		end

		syncBounds()

		-- Tracking the removal/addition of descendants seems excessive, but may serve some use-cases if needed
		-- We *could* track size changes, but that may be overkill for a custom clickable object. Will consider if demanded
		if self.TrackDescendants then
			self.__cleaner:Add(fromObject.DescendantAdded:Connect(syncBounds))
			self.__cleaner:Add(fromObject.DescendantRemoving:Connect(syncBounds))
		end
	else
		self.BoundType = "Box" -- BaseParts only support the 'Box' BoundType
		table.insert(self.__instanceGroup, fromObject)
	end

	table.insert(objects, self)

	-- # Events
	self.Clicked = LemonSignal.new()
	self.MouseEnter = LemonSignal.new()
	self.MouseLeave = LemonSignal.new()

	self.__cleaner:Add(self.Clicked, `Destroy`)
	self.__cleaner:Add(self.MouseEnter, `Destroy`)
	self.__cleaner:Add(self.MouseLeave, `Destroy`)

	return self
end

---// Class Methods

function ClickObject.Destroy(self: ClickObject)
	if currentHoverObject and currentHoverObject == self then
		currentHoverObject = nil

		if self.CursorIcon then
			UserInputService.MouseIcon = ""
		end
	end

	if currentHoverPart and table.find(self.__instanceGroup, currentHoverPart) then
		currentHoverPart = nil
		lastHoverDistance = nil
	end

	table.remove(objects, table.find(objects, self))
	self.__cleaner:Destroy()
	self = nil
end

---// Mouse Tracking
mouse.Button1Down:Connect(function()
	if currentHoverObject then
		currentHoverObject.Clicked:Fire(lastHoverDistance)
	end
end)

RunService.RenderStepped:Connect(function()
	if not next(objects) then
		return
	end

	local castWhitelist: { BasePart } = {}

	for _, clickObject in objects do
		-- Since we cant track the destruction of Instances accurately via Roblox API, we verify that the 'Instance' remains a descendant of the workspace instead
		if not clickObject.Instance:IsDescendantOf(workspace) then
			clickObject:Destroy()
			continue
		end

		for _, groupPart: BasePart in clickObject.__instanceGroup do
			if not table.find(castWhitelist, groupPart) then
				table.insert(castWhitelist, groupPart)
			end
		end
	end

	-- # Raycasting
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = castWhitelist
	params.FilterType = Enum.RaycastFilterType.Include
	params.RespectCanCollide = false
	params.IgnoreWater = true

	local cameraCFrame: CFrame = workspace.CurrentCamera.CFrame
	local result: RaycastResult? =
		workspace:Raycast(cameraCFrame.Position, (mouse.Hit.Position - cameraCFrame.Position).Unit * 950, params)

	-- # Find related 'ClickObject'
	local clickObject: ClickObject?

	if result then
		for _, object in objects do
			if table.find(object.__instanceGroup, result.Instance) then
				if result.Distance > object.MaxClickDistance then
					continue
				end

				if object.RequiresLineOfSight then
					local blockedParams: RaycastParams = RaycastParams.new()
					local char = player.Character :: Instance?
					blockedParams.FilterDescendantsInstances = { result.Instance, char }
					blockedParams.FilterType = Enum.RaycastFilterType.Exclude
					blockedParams.RespectCanCollide = params.RespectCanCollide
					blockedParams.IgnoreWater = params.IgnoreWater

					if object.LineOfSightBlacklist then
						blockedParams:AddToFilter(object.LineOfSightBlacklist)
					end

					local isBlocked: RaycastResult? = workspace:Raycast(
						cameraCFrame.Position,
						(result.Position - cameraCFrame.Position),
						blockedParams
					)

					if isBlocked then -- Not allowed to return 'clickObject' because line of sight is blocked
						continue
					end
				end

				clickObject = object
				break
			end
		end
	end

	-- # Manage states and Signals
	if result and clickObject then
		-- # Fire Signals
		local didHoverObjectChange: boolean = not currentHoverObject
			or not table.find(currentHoverObject.__instanceGroup, result.Instance)

		if currentHoverObject and didHoverObjectChange then
			currentHoverObject.MouseLeave:Fire()

			if currentHoverObject.CursorIcon then
				UserInputService.MouseIcon = ""
			end
		end

		currentHoverPart, currentHoverObject, lastHoverDistance = result.Instance, clickObject, result.Distance

		if didHoverObjectChange then
			clickObject.MouseEnter:Fire(result.Distance)

			if clickObject.CursorIcon then
				UserInputService.MouseIcon = clickObject.CursorIcon
			end
		end
	elseif currentHoverObject then
		currentHoverObject.MouseLeave:Fire()

		if currentHoverObject.CursorIcon then
			UserInputService.MouseIcon = ""
		end

		currentHoverPart, currentHoverObject, lastHoverDistance = nil, nil, nil
	end
end)

return ClickObjectManager
