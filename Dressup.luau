--[[

	Name: Evelyn (@cosmental)
	Date: 1/25/2026

	Description: Manage your pet's appearance with Dressup!

	-->
	
	Name: Saga (@sagastars)
	Date: 12/18/2026

	Let's see what we have here...
	
]]

---- Module ----
local Dressup: View = {}

---- Services ----
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local SERVER = RunService:IsServer()

---- Imports ----
local GrapevineClient = require(game.ReplicatedStorage.Assets.Interface.ClientLibrary.Module.GrapevineClient)
local DataController = require(game.ReplicatedStorage.Assets.Interface.ClientLibrary.Module.DataController)


local Janitor = require(game.ReplicatedStorage.Library.Modules.Janitor).new()
local Network = require(game.ReplicatedStorage.Library.Modules.Network)
local PetHelper = require(game.ReplicatedStorage.Library.Modules.PetHelper)
local ScreenEffects = require(game.ReplicatedStorage.Assets.Interface.ClientLibrary.Module.ScreenEffects)
local TableUtil = require(game.ReplicatedStorage.Library.Utility.TableUtil)

local ViewportUtil = require(game.ReplicatedStorage.Assets.Interface.ClientLibrary.Utility.ViewportUtil)

local CosmeticsCommon = require(game.ReplicatedStorage.Library.Common.CosmeticsCommon)
local DataTypes = require(game.ReplicatedStorage.Library.Types.DataTypes)
local UITypes = require(game.ReplicatedStorage.Assets.Interface.Types)

---- Types ----
type View = UITypes.View

type CosmeticCategories = "Accessories" | "Patterns" | "PetColors"
type CosmeticItem = {
	cosmetic: Model,
	button: ImageButton
}

---- Constants ----
local Player: Player = game.Players.LocalPlayer
local GameCosmetics = game.ReplicatedStorage.Assets.Cosmetics

local DressupMain = Player.PlayerGui.GameUIMock.Panels.Dressup
local Inventory = DressupMain.Inventory

local DressupStage do
	DressupStage = script:WaitForChild("Stage")
	DressupStage:PivotTo(CFrame.new(10e3, 10e3, -10e3))
	DressupStage.Parent = workspace.Terrain.Local
end

local Prefabs = Player.PlayerGui.GameUIMock.Prefabs.DressUp

local DEFAULT_VIEWMODEL_ROTATION: CFrame = CFrame.Angles(0, math.rad(180), 0)

---- States ----
local cosmeticMap: {
	[string]: {
		Cosmetics: {
			All: { CosmeticItem? },
			[string]: { CosmeticItem? }
		},

		FilterButtons: {ImageButton?}
	}
} = {}

local activePetController, activePetData: DataTypes.Stitchkin?
local tempActivePetData: typeof(activePetData)
local petControllerSignals: { RBXScriptConnection? } = {}
local focusTween: TweenBase?

local stopAppearanceSync: (() -> ())?, stagePetModel: PetHelper.GenericStitchkinModel?
local currentCategory: string?, currentFilter: string?, selectedPaw: ("Primary" | "Secondary")?

local transparencyCache: { [BasePart]: number }, selectedColorablePart: MeshPart? = {}, nil
local selectedCosmeticParts: { [number]: BasePart }, selectedColoringSlot = {}, nil
local selectedCosmetic

local rotatingViewports: {
	[number]: {
		viewport: ViewportFrame,
		viewmodel: Model | BasePart,
		camera: Camera
	}
} = {}

---// Functions

--[[
	HELPER FUNCTIONS
]]

-- Highlights the active pet color in the 'PetColors' frame
local function syncSelectedPetColor()
	if not selectedPaw then
		return
	end
	
	local appearance = activePetData.appearance
	local colorName: string = appearance[`{selectedPaw}Color`]

	for _, colorButton: ImageButton in Inventory.PetColors.Inner:GetChildren() do
		if not colorButton:IsA("ImageButton") then
			continue
		end
		
		colorButton.UIStroke.Enabled = (colorName == colorButton.Name)
	end
end

--[[
	INVENTORY MAP FUNCTIONS
]]

-- Updates the current category filter
local function updateFilter()
	if currentCategory == "PetColors" then
		for _, button in Inventory.PetColors:GetChildren() do
			if button:IsA("ImageButton") then
				button.Label.TextColor3 = (button.Name == selectedPaw and Color3.new(1, 1, 1)) or Color3.new(0, 0, 0)
			end
		end

		syncSelectedPetColor()
		return -- This category does not utilize tab button filters
	end

	-- # Update button appearance
	for _, button: ImageButton in cosmeticMap[currentCategory].FilterButtons do
		local isActive = button.Name:find(currentFilter)

		button.Size = (isActive and UDim2.fromScale(0.125, 1.59))
			or UDim2.fromScale(0.1, 1.3)

		button.ImageColor3 = (isActive and Color3.fromRGB(148, 174, 236)) or Color3.fromRGB(25, 27, 33)
		button.Inner.TextColor3 = (isActive and Color3.new(0.1, 0.1, 0.1)) or Color3.new(0.67, 0.67, 0.67)
		button.Inner.Size = (isActive and UDim2.fromScale(.719, .522)) or UDim2.fromScale(.6, .48)
		button.Inner.Position = (isActive and UDim2.fromScale(.5, .68)) or UDim2.fromScale(.5, .62)
	end

	-- # Update displayed items
	for _, item in Inventory.Items:GetChildren() do
		if item:IsA("ImageButton") then
			item.Visible = (currentFilter == "All" or item.Name:find(`{currentFilter}`))
				and item:GetAttribute("Category") == currentCategory
		end
	end
end

-- Sets the active slot
local function setCategory(category: CosmeticCategories)
	currentCategory = category
	selectedPaw = "Primary"
	currentFilter = "All"
	updateFilter()

	-- # Adjust category button sizes
	for _, button: ImageButton in DressupMain.ButtonNav.Holder:GetChildren() do
		if not button:IsA("ImageButton") then
			continue
		end

		button.Size = (button.Name == category and UDim2.fromScale(2, 2)) or UDim2.fromScale(1.6, 1.6)
	end

	-- # Manage UI states based on Category
	DressupMain.ColorPanel.Visible = category == "Accessories"
	DressupMain.AccessoriesUsed.Visible = category == "Accessories"

	Inventory.Items.Visible = (category ~= "PetColors")
	Inventory.Items.UIListLayout.Wraps = (category ~= "Accessories")
	Inventory.Items.UIListLayout.FillDirection = (category ~= "Accessories" and Enum.FillDirection.Vertical) or Enum.FillDirection.Horizontal

	Inventory.PetColors.Visible = (category == "PetColors")

	-- # Filter cosmetic Viewports
	for category: string, map in cosmeticMap do
		for _, button: ImageButton in map.FilterButtons do
			button.Visible = category == currentCategory
		end
	end
end

--[[
	COSMETIC FUNCTIONS
]]

-- Displays the specified 'object' in the given 'container'
local function createCosmeticButton(
	object: BasePart | Model | SurfaceAppearance | ParticleEmitter | Sparkles,
	category: CosmeticCategories,
	param: any?
): ImageButton
	if category == "Accessories" then
		local preset: ImageButton, camera: Camera = Prefabs.ViewportItem:Clone(), Instance.new("Camera")
		camera.Parent = preset.Item
		preset.Item.BackgroundColor3 = Color3.new(0, 0, 0)
		preset.Item.Ambient = Color3.fromRGB(240, 240, 240)
		preset.Item.CurrentCamera = camera
		preset.Tags.Colorable.Visible = not object:GetAttribute(CosmeticsCommon.ATTRIBUTE_NON_COLORABLE)

		local accessoryViewmodel = object:Clone()
		accessoryViewmodel:SetAttribute("CosmeticName", param)
		accessoryViewmodel.Name = "objectViewmodel"
		accessoryViewmodel.Parent = preset.Item
		ViewportUtil.fitObjectIntoFocus(accessoryViewmodel, preset.Item.CurrentCamera, DEFAULT_VIEWMODEL_ROTATION, 0.1)

		return preset
	else
		local preset: ImageButton = Prefabs.ImageItem:Clone()
		local imageView: ImageLabel = Instance.new("ImageLabel")
		imageView.Size = UDim2.fromScale(0.76, 0.76)
		imageView.Active = false
		imageView.Interactable = false
		imageView.AnchorPoint = Vector2.new(0.5, 0.5)
		imageView.Position = UDim2.fromScale(0.5, 0.5)
		imageView.BackgroundTransparency = 1
		imageView.ImageRectSize = Vector2.new(256, 256)
		imageView.ScaleType = Enum.ScaleType.Crop

		if category == "Patterns" then
			imageView.Image = object.ColorMapId.Value
			imageView.ImageColor3 = object.Color
		elseif category == "Particles" then
			imageView.Image = (object:IsA("ParticleEmitter") and object.Texture) or (object:IsA("Sparkles") and "rbxasset://textures/particles/sparkles_main.dds")
			imageView.ImageColor3 = (object:IsA("ParticleEmitter") and object.Color.Keypoints[1].Value) or (object:IsA("Sparkles") and object.SparkleColor)
		end

		imageView.Parent = preset
		return preset
	end
end

-- Sends a request to the server to toggle the requested cosmetic
local function toggleCosmetic(cosmeticName: string, category: string, subCategory: string?)
	local cosmeticInstance = subCategory and game.ReplicatedStorage.Assets.Cosmetics[category][subCategory]:FindFirstChild(cosmeticName)
		or game.ReplicatedStorage.Assets.Cosmetics[category]:FindFirstChild(cosmeticName)
	
	local isEquipped = if subCategory then activePetData.appearance[category][subCategory][cosmeticName] ~= nil 
		else activePetData.appearance[category] == cosmeticName
	
	local cosmeticPartial = GrapevineClient.newCosmetic(category, cosmeticInstance)
	
	if category == "Accessories" then
		Network.Pets.EditPetCosmetic:FireServer(
			activePetData.metadata.uuid,
			{
				category = category,
				subCategory = subCategory,
				name = cosmeticName,
				mutation = if isEquipped then GrapevineClient.REMOVE_KEY else cosmeticPartial
			}
		)
		
		activePetData = tempActivePetData
	elseif category == "Patterns" then
		Network.Pets.EditPet:FireServer(
			category,
			activePetData.metadata.uuid,
			if isEquipped then "Base" else cosmeticPartial
		)
		
		activePetData = tempActivePetData
	elseif category == "Particles" then
		Network.Pets.EditPet:FireServer(
			category,
			activePetData.metadata.uuid,
			if isEquipped then "" else cosmeticPartial
		)
		
		activePetData = tempActivePetData
	end
	
	syncEquippedItems(activePetData.appearance.Accessories)
end

--[[
	PET COLORING FUNCTIONS
]]--

-- Locally highlights the selected cosmetic model relative to the 'selectedCosmetic'
local function highlightPetColorable(colorable: MeshPart?)
	-- Reset state of affected parts (if existing)
	if selectedColorablePart then
		local highlight: Highlight? = selectedColorablePart:FindFirstChildOfClass("Highlight")
		if highlight then
			highlight:Destroy()
		end
		
		selectedColorablePart = nil
	end
	
	for part, transparency in transparencyCache do
		if part and part.Parent then
			part.Transparency = transparency -- Restore transparency of former parts
		end
	end

	table.clear(transparencyCache)
	if not stagePetModel or not colorable or not selectedCosmetic then
		return
	end

	-- Hide all of our Parts
	for _, descendant in stagePetModel:GetDescendants() do
		if
			not descendant:IsA("BasePart") or
			descendant:IsDescendantOf(stagePetModel.Rig) -- Dont adjust Rig parts, these should always be hidden
		then
			continue
		end

		transparencyCache[descendant] = descendant.Transparency
		descendant.Transparency = 0.85
	end

	-- Although we pass our colorable MeshPart, we need to find its exact match in our stage pet model
	local stageCosmeticModel = stagePetModel.Accessories:FindFirstChild(selectedCosmetic:GetAttribute("CosmeticName"))
	if not stageCosmeticModel then
		return
	end
	
	local targetPart: BasePart? = stageCosmeticModel:FindFirstChild(colorable.Name, true)
	if not targetPart then
		return
	end

	-- Highlight our stage cosmetic part
	local highlight = Instance.new("Highlight")
	highlight.Adornee = targetPart
	highlight.FillTransparency = 1
	highlight.OutlineColor = Color3.new(1,1,1)
	highlight.Parent = targetPart
	
	targetPart.Transparency = 0
	selectedColorablePart = targetPart
end

-- Selects the slot 'n' relative to the active 'selectedCosmetic'
local function selectAccessoryColorableSlot(slot: number?)
	-- Disable the former slot (if existing)
	if selectedColoringSlot then
		local oldSlot = DressupMain.ColorPanel.Colorables:GetChildren()[selectedColoringSlot]
		oldSlot.UIStroke.Color = Color3.fromRGB(76, 76, 76)
		oldSlot.UIStroke.Thickness = 0.05
		oldSlot.UIStroke.Transparency = 0.56
		oldSlot.BackgroundColor3 = Color3.fromRGB(113, 157, 193)
		oldSlot.Index.TextColor3 = Color3.fromRGB(197, 197, 197)
		highlightPetColorable()
	end
	
	if selectedColoringSlot == slot then -- Selecting the same slot twice will deselect it
		selectedColoringSlot = nil
	else
		selectedColoringSlot = slot
	end
	
	if not selectedColoringSlot or not next(selectedCosmeticParts) then
		DressupMain.ColorPanel.Inner.GroupColor3 = Color3.new(0.6, 0.6, 0.6)
		return
	end
	
	-- Activate the selected slot
	local colorable: ImageButton = DressupMain.ColorPanel.Colorables:GetChildren()[slot]
	DressupMain.ColorPanel.Inner.GroupColor3 = Color3.new(1, 1, 1)
	highlightPetColorable(selectedCosmeticParts[slot])
	
	colorable.UIStroke.Thickness = 0.08
	colorable.UIStroke.Transparency = 0
	colorable.UIStroke.Color = Color3.fromRGB(255, 255, 255)
	colorable.BackgroundColor3 = Color3.fromRGB(142, 198, 243)
	colorable.Index.TextColor3 = Color3.fromRGB(255, 255, 255)
end

-- Visually selects the passed cosmetic 'button'
-- This will also toggle any cosmetic-dependent frames
local function setSelectedCosmetic(button: typeof(Prefabs.ViewportItem)?)
	highlightPetColorable()
	if not activePetController then
		return
	end
	
	-- Change 'selectedCosmetic'
	local lastSelected: typeof(Prefabs.ViewportItem)? = selectedCosmetic
	if selectedCosmetic == button then -- If you select the passed button twice, this will deselect it
		selectedCosmetic = nil
	else
		selectedCosmetic = button
	end
	warn(selectedCosmetic)
	
	-- Remove former state changes
	if lastSelected then
		lastSelected.UIStroke.Enabled = false
		lastSelected.StateToggle.Visible = false
	end
	
	selectAccessoryColorableSlot()
	table.clear(selectedCosmeticParts)
	for _, colorable: ImageButton in DressupMain.ColorPanel.Colorables:GetChildren() do
		if colorable:IsA("ImageButton") then
			colorable.Visible = false
		end
	end
	
	if not button then
		return
	end
	
	-- Handle our new selection state
	local name: string, cosmeticCategory: CosmeticCategories, subCategory: string? =
		button:GetAttribute("CosmeticName"), button:GetAttribute("Category"), button:GetAttribute("SubCategory")
	
	local equippedAppearance = activePetData.appearance
	local tempEquippedAppearance = tempActivePetData.appearance

	local isEquipped: boolean = if subCategory then
		equippedAppearance[cosmeticCategory][subCategory][name] ~= nil else equippedAppearance[cosmeticCategory][name] ~= nil
	
	local modelEquipped: boolean = if subCategory then
		tempEquippedAppearance[cosmeticCategory][subCategory][name] ~= nil else tempEquippedAppearance[cosmeticCategory][name] ~= nil
	
	local cosmeticInstance = subCategory and game.ReplicatedStorage.Assets.Cosmetics[cosmeticCategory][subCategory]:FindFirstChild(name)
		or game.ReplicatedStorage.Assets.Cosmetics[cosmeticCategory]:FindFirstChild(name)

	local cosmeticPartial = GrapevineClient.newCosmetic(cosmeticCategory, cosmeticInstance)
	
	--this doesnt appear to run on startup for already equipped items
	button.UIStroke.Color = (isEquipped and Color3.fromRGB(255, 55, 58))
		or Color3.fromRGB(112, 255, 90)
	button.UIStroke.Enabled = button == selectedCosmetic
	button.StateToggle.Text = (isEquipped and "X") or "✓"
	button.StateToggle.Visible = button.UIStroke.Enabled
	button.StateToggle.BackgroundColor3 = button.UIStroke.Color
	
	if subCategory then
		tempActivePetData = DataController.Actions.pets.vine:Predict(activePetData.metadata.uuid, {
			appearance = {
				[cosmeticCategory] = {
					[subCategory] = {
						[name] = if modelEquipped then GrapevineClient.REMOVE_KEY else cosmeticPartial
					}
				}
			}
		})
	elseif cosmeticCategory == "Patterns" then
		tempActivePetData = DataController.Actions.pets.vine:Predict(activePetData.metadata.uuid, {
			appearance = {
				[cosmeticCategory] = {
					[name] = if modelEquipped then "Base" else cosmeticPartial
				}
			}
		})
	else -- particles
		tempActivePetData = DataController.Actions.pets.vine:Predict(activePetData.metadata.uuid, {
			appearance = {
				[cosmeticCategory] = {
					[name] = if modelEquipped then "" else cosmeticPartial
				}
			}
		})
	end

	--PetHelper:applyAppearance(stagePetModel, tempActivePetData.appearance) -- SAGA TODO
	warn(tempActivePetData.appearance)
	
	-- Enable coloring (if equipped)
	if isEquipped and subCategory then
		local cosmetic = game.ReplicatedStorage.Assets.Cosmetics.Accessories[subCategory]:FindFirstChild(button:GetAttribute("CosmeticName"))
		if not cosmetic or cosmetic:GetAttribute(CosmeticsCommon.ATTRIBUTE_NON_COLORABLE) then
			return
		end
		
		if cosmetic:FindFirstChild("Parts") and next(cosmetic.Parts:GetChildren()) then
			local parts = cosmetic.Parts:GetChildren()

			table.sort(parts, function(a: Instance, b: Instance)
				return a.Name > b.Name -- We need to sort our parts array for consistent ordering since 'GetChildren' can vary
			end)

			for i = 1, #parts do
				local colorable: ImageButton = DressupMain.ColorPanel.Colorables:GetChildren()[i]
				selectedCosmeticParts[i] = parts[i]
				pcall(function()
					colorable.Visible = true
				end)
			end
		else -- Some accessories may resort to using the Handle IF there are no 'Parts' MeshParts
			selectedCosmeticParts[1] = cosmetic.Handle
		end
	end
	
end

---// Framework Methods

--[[
	This is an optional stage that will always run before ':Init()' in a non-deterministic order.
	You should run independent non-yielding logic here such as creating instances or setting up variables.

	'src' is also available, however, 'Views' should be expected to run in a pre-setup state.
	@synchronous
]]
function Dressup.Setup(src: UITypes.FrameworkSource)
	DressupMain.Exit.MouseButton1Click:Connect(function()
		ScreenEffects.circleMask(function()
			Dressup:CloseView()

			if not activePetController then return end
			src.openTab("Inspector", false, activePetController.Instance, true)
		end, 0.3, 0.6, 0.5)
	end)

	for _, button: ImageButton in DressupMain.ButtonNav.Holder:GetChildren() do
		if not button:IsA("ImageButton") then
			continue
		end

		button.MouseButton1Click:Connect(function()
			setCategory(button.Name)
		end);
	end

	-- # Sync Colors with player data
	for colorName: string, color: Color3 in CosmeticsCommon.COLORS do
		local accessoryColorButton: ImageButton = Prefabs.ColorChoice:Clone()
		accessoryColorButton.Name = colorName
		accessoryColorButton.BackgroundColor3 = color
		accessoryColorButton.Parent = DressupMain.ColorPanel.Inner.Content

		accessoryColorButton.MouseButton1Click:Connect(function()
			if not selectedColorablePart or not selectedCosmetic or not activePetController then
				return
			end
			
			local cosmeticName: string? = selectedCosmetic:GetAttribute("CosmeticName")
			assert(cosmeticName, `Selected cosmetic button '{selectedCosmetic:GetFullName()}' is missing attribute: "CosmeticName"`)
			
			local accessoryCategory: string? = selectedCosmetic:GetAttribute("SubCategory")
			assert(accessoryCategory, `Selected cosmetic button '{selectedCosmetic:GetFullName()}' is missing attribute: "SubCategory"`)
			
			Network.Pets.EditPetCosmetic:FireServer(
				activePetData.metadata.uuid,
				{
					category = "Accessory",
					subCategory = accessoryCategory,
					name = cosmeticName,
					mutation = {
						[selectedColorablePart.Name] = {
							color = colorName
						}
					}
				}
			)
		end)

		local petColorButton = accessoryColorButton:Clone()
		petColorButton.Size = UDim2.fromScale(0.4, 0.4)
		petColorButton.Visible = true
		petColorButton.Parent = Inventory.PetColors.Inner

		local stroke: UIStroke do
			stroke = Instance.new("UIStroke")
			stroke.Color = Color3.new(0, 0, 0)
			stroke.Thickness = 3.8
			stroke.Enabled = false
			stroke.Parent = petColorButton
		end

		petColorButton.MouseButton1Click:Connect(function()
			if not activePetController then
				return
			end
			
			Network.Pets.EditPet:FireServer(`{selectedPaw}Color`, activePetController.UUID, color)
		end)
	end

	local function syncColors()
		for _, colorButton in DressupMain.ColorPanel.Inner.Content:GetChildren() do
			if colorButton:IsA("ImageButton") then
				colorButton.Visible = DataController.awaitData().Profile.inventory.Colors[colorButton.Name] ~= nil
			end
		end
	end

	syncColors()
	DataController.Actions.inventory.vine.OnUpdated:Connect(function(key: string, partial: { [string]: number })
		if key ~= "colors" then
			return
		end
		
		syncColors()
	end)

	for _, button in Inventory.PetColors:GetChildren() do
		if button:IsA("ImageButton") then
			button.MouseButton1Click:Connect(function()
				selectedPaw = button.Name
				updateFilter()
			end)
		end
	end
	
	-- # Setup Colorable metadata buttons for per-part accessory coloring
	for _, colorable: ImageButton in DressupMain.ColorPanel.Colorables:GetChildren() do
		if colorable:IsA("ImageButton") then
			local slotNumber: number = tonumber(colorable.Name) -- It should be safe to assume that each button is accordingly named with its index
			colorable.MouseButton1Click:Connect(function()
				selectAccessoryColorableSlot(slotNumber)
			end)
		end
	end
	
	-- # Compile and track owned Cosmetics
	local inventoryListeners: {
		[string]: {
			branch: string?,
			-- Each item in our inventory follows the structure: ["MY_ACCESSORY"] = 0
			-- Where our number represents the amount of "MY_ACCESSORY" we currently have
			[number]: (key: string, amount: number) -> ()
		}
	} = {}
	
	local function createCosmeticItem(cosmeticName: string, category: CosmeticCategories, subCategory: string?): CosmeticItem
		local cosmetic: (Model | BasePart | SurfaceAppearance)? = GameCosmetics[category]:FindFirstChild(cosmeticName, true)
		if not cosmetic then
			warn(`Failed to find cosmetic named "{cosmeticName}" [{category}]`)
			return
		end

		if cosmetic:GetAttribute("IgnoreViewmodel") then
			return
		end

		--[[
			Display the cosmetic item on an ImageButton.
			Based on the category type, 'cosmeticButton's will either use the "ImageItem" or "ViewportItem" preset.
			
			See the 'createCosmeticButton' function for more details
		]]

		local cosmeticButton: ImageButton

		if category == "Accessories" then
			cosmeticButton = createCosmeticButton(cosmetic, category, cosmeticName) :: typeof(Prefabs.ViewportItem)

			table.insert(rotatingViewports, {
				viewport = cosmeticButton.Item,
				viewmodel = cosmeticButton.Item["objectViewmodel"],
				camera = cosmeticButton.Item.CurrentCamera
			})
			
			cosmeticButton.Backpack.Count.Text = `x{DataController.awaitData().Profile.inventory.Accessories[subCategory][cosmeticName]}`
			cosmeticButton.MouseButton1Click:Connect(function()
				setSelectedCosmetic(cosmeticButton)
			end)

			cosmeticButton.StateToggle.MouseButton1Click:Connect(function()
				toggleCosmetic(cosmeticName, category, subCategory)
				setSelectedCosmetic(nil)
			end)
		else
			cosmeticButton = createCosmeticButton(cosmetic, category) :: typeof(Prefabs.ImageItem)
			cosmeticButton.MouseButton1Click:Connect(function()
				toggleCosmetic(cosmeticName, category, subCategory)
			end)
		end

		cosmeticButton.Name = `{cosmeticName} [{cosmetic.Parent.Name}]`
		cosmeticButton.Parent = Inventory.Items

		return {
			cosmetic = cosmetic,
			button = cosmeticButton,
		}
	end

	local function trackCosmetics(category: string, subCategory: string?)
		local data = DataController.awaitData().Profile.inventory[category]
		if subCategory then
			data = data[subCategory]
		end
		
		local listenerKey: string = subCategory or category
		
		-- Create the UI button for the passed cosmetic
		local function addCosmetic(cosmeticName: string)
			local newCosmeticItem: CosmeticItem? = createCosmeticItem(cosmeticName, category, subCategory)
			if not newCosmeticItem then
				return
			end

			table.insert(cosmeticMap[category].Cosmetics.All, newCosmeticItem)
			newCosmeticItem.button:SetAttribute("CosmeticName", cosmeticName)
			newCosmeticItem.button:SetAttribute("Category", category)

			if subCategory then
				table.insert(cosmeticMap[category].Cosmetics[subCategory], newCosmeticItem)
				newCosmeticItem.button:SetAttribute("SubCategory", subCategory)
			end
		end
		
		-- Initialize from our current cosmetics list
		for key: string, _ in data do
			addCosmetic(key)
		end
		
		-- Create listener callback to reconsile UI states
		if not inventoryListeners[listenerKey] then
			inventoryListeners[listenerKey] = {}
		end
		
		table.insert(inventoryListeners[listenerKey], function(key: string, amount: number, isNew: boolean)
			local categoryMap = (
				subCategory and cosmeticMap[category].Cosmetics[subCategory]
					or cosmeticMap[category].Cosmetics.All
			)
			
			if isNew then -- Create new cosmetic UI
				addCosmetic(key)
			else -- Update from existing cosmetic UI
				for i: number, cosmeticItem: CosmeticItem in categoryMap do
					if cosmeticItem.cosmetic.Name ~= key then
						continue -- Not our button, skip this item
					end
					
					if amount <= 0 then
						if subCategory then -- If this is a subcategory, we need to remove this item from our 'All' list
							for j: number, item: CosmeticItem in cosmeticMap[category].Cosmetics.All do
								if item.cosmetic == cosmeticItem.cosmetic then
									table.remove(cosmeticMap[category].Cosmetics.All, j)
									break
								end
							end
						end

						cosmeticItem.button:Destroy()
						table.remove(categoryMap, i)
					elseif category == "Accessories" and amount > 0 then -- Update our count (only for accessories)
						cosmeticItem.button.Backpack.Count.Text = `x{PetHelper:getAccessoryCount(Player, cosmeticItem.cosmetic.Name, true)}`
					end
				end
			end

			-- # Update the 'count' text for each cosmetic item
			--for _, item: CosmeticItem in categoryMap do
			--	item.button.Backpack.Count.Text = `x{PetHelper:getAccessoryCount(Player, item.cosmetic.Name, true)}`
			--end
		end)
	end

	-- # Initialize & Track cosmetic categories
	for category: string, data in DataController.awaitData().Profile.inventory do
		if category == "particles" or category == "colors" then -- We don't typically allow the player to choose particles from the Dressup menu
			continue
		end

		local allItemsButton: ImageButton = Prefabs.CategoryTab:Clone()
		allItemsButton.Name = `Category[All]`
		allItemsButton.Inner.Text = "All"
		allItemsButton.Parent = DressupMain.Categories
		allItemsButton.MouseButton1Click:Connect(function()
			currentFilter = "All"
			updateFilter()
		end)

		cosmeticMap[category] = {
			["FilterButtons"] = {
				All = allItemsButton
			},
			["Cosmetics"] = {
				All = {}
			}
		}
		
		if category ~= "Accessories" then
			if category ~= "Colors" then
				trackCosmetics(category)
			end
			
			continue
		end
		
		-- The accessories category includes an additional nested depth for accessory-categories
		-- Thus, we may register each subcategory as its own section
		for accessoryType: DataTypes.AccessoryType, _ in data do
			local categoryButton: ImageButton = Prefabs.CategoryTab:Clone()
			categoryButton.Name = `Category[{accessoryType}]`
			categoryButton.Inner.Text = accessoryType
			categoryButton.Parent = DressupMain.Categories
			categoryButton.MouseButton1Click:Connect(function()
				currentFilter = accessoryType
				updateFilter()
			end)

			cosmeticMap[category].FilterButtons[accessoryType] = categoryButton
			cosmeticMap[category].Cosmetics[accessoryType] = {}
			trackCosmetics(category, accessoryType)
		end
	end
end

--[[
	'Init' is called asynchronously in a non-deterministic order.
	You can yield in this stage.

	'src' will provide all 'Views' at this stage after being 'Setup'.
	@asynchronous @yields
]]
function Dressup.Init(src: UITypes.FrameworkSource)
	local t: number = 0

	Janitor:Add(RunService.RenderStepped:Connect(function(deltaTime: number)
		local angle: CFrame = CFrame.Angles(0, math.rad(t), 0)

		for _, data in rotatingViewports do
			local camera: Camera = data.viewport:FindFirstChildOfClass("Camera")
			ViewportUtil.fitObjectIntoFocus(data.viewmodel, camera, angle, 0.2)
		end

		t += deltaTime * 75
	end))
end

--[[
	You should be destroying all memory-garbage in this callback.
	
	The UI Framework can destroy and rebuild views for other reasons such as when A/B testing is utilized.
]]
function Dressup.Destroy()
	Janitor:Cleanup()
end

---// 'View' Methods

-- This is expected to open from 'Inspector' as it latches on from that tab, and is not a standalone 'View'
function Dressup:OpenView(petController)
	DressupMain.Visible = true
	activePetController = petController
	activePetData = DataController.Actions.pets.getById(petController.UUID)
	tempActivePetData = TableUtil.deepCopy(activePetData)
	setSelectedCosmetic()
	highlightPetColorable()

	-- # Setup Stage
	local petModel: PetHelper.GenericStitchkinModel = PetHelper:createModel(activePetData.rig, activePetData.appearance)
	local _, petSize: Vector3 = petModel:GetBoundingBox()

	petModel.Rig.HumanoidRootPart.Anchored = true
	petModel:PivotTo(
		DressupStage.Positions.Stitchkin.CFrame + Vector3.new(0, petSize.Y / 2 - 0.15, 0)
	)

	petModel.Parent = DressupStage

	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	workspace.CurrentCamera.CFrame = DressupStage.Positions.Camera.CFrame
	workspace.CurrentCamera.FieldOfView = 25

	-- # Track Equipped Items
	local petAccessories = activePetData.appearance.Accessories

	function syncEquippedItems(petAccessories)
		local accessoryCount = 0
		for category, cosmetics in petAccessories do
			for itemName, item: CosmeticItem in cosmeticMap.Accessories.Cosmetics.All do
				local isEquipped: boolean = (cosmetics[itemName] ~= nil)
				if isEquipped then accessoryCount += 1 end
				item.button.ImageColor3 = isEquipped and Color3.new(0.25, 0.25, 0.25) or Color3.new(1, 1, 1)
				item.button.LayoutOrder = isEquipped and -1 or 1
			end
			
			--item.button.Backpack.Count.Text = `x{PetHelper:getAccessoryCount(Player, item.cosmetic.Name, true)}`
		end	
		DressupMain.AccessoriesUsed.TextLabel.Text = `{accessoryCount} / {CosmeticsCommon.MAX_PET_ACCESSORIES}`
	end
	
	warn(petAccessories)
	syncEquippedItems(petAccessories)
	
	if SERVER then
		local DataManager = require(game.ServerScriptService.Library.DataManager)
		DataManager.Actions.Data.stitchkin.vine.OnUpdate:Connect(function(uuid: string, petData: DataTypes.Stitchkin)
			warn("UPDATE PET RECV:", uuid, petData)
			syncEquippedItems(petData.appearance.Accessories)
			--tempActivePetData.appearance = petData.appearance need a remote to client for this
			PetHelper:applyAppearance(activePetController.Instance, petData.appearance)
		end)
	end
	
	local function syncPetColorsTab()
		Inventory.PetColors.Primary.ImageColor3 = CosmeticsCommon.COLORS[activePetData.appearance.PrimaryColor]
		Inventory.PetColors.Secondary.ImageColor3 = CosmeticsCommon.COLORS[activePetData.appearance.SecondaryColor]
		syncSelectedPetColor()
	end

	syncPetColorsTab()
	--table.insert(petControllerSignals, activePetController.PetData.Appearance.PrimaryColor:GetPropertyChangedSignal("Value"):Connect(syncPetColorsTab))
	--table.insert(petControllerSignals, activePetController.PetData.Appearance.SecondaryColor:GetPropertyChangedSignal("Value"):Connect(syncPetColorsTab))

	-- # Setup Stitchkin
	local neck: Motor6D, baseNeckC0: CFrame = petModel.Rig.Torso.Head, petModel.Rig.Torso.Head.C0

	-- TODO: Setup IK to centralize all Stitchkin movements (this is temp code)
	local facePos = DressupStage.Positions.Camera.CFrame.Position
	local Dist, Dir = (facePos - petModel.Rig.HumanoidRootPart.Position).Magnitude, (facePos - petModel.Rig.HumanoidRootPart.Position).Unit
	local VectorA, VectorB =
		Vector2.new(Dir.X, Dir.Z), Vector2.new(petModel.Rig.HumanoidRootPart.CFrame.LookVector.X, petModel.Rig.HumanoidRootPart.CFrame.LookVector.Z)
	local DotProd, CrossProd = VectorA:Dot(VectorB), VectorA:Cross(VectorB)
	local Angle, Height = math.atan2(CrossProd, DotProd), facePos.Y - petModel.Rig.HumanoidRootPart.Position.Y
	local UpDwnAngle = math.atan(Height / Dist)

	local NeckTarget = CFrame.new(neck.C0.Position)
		* CFrame.Angles(0, Angle, 0)
		* CFrame.Angles(UpDwnAngle, 0, 0) :: CFrame

	local track: AnimationTrack = petModel.Rig.AnimationController.Animator:LoadAnimation(
		petModel.Rig.AnimationController.Animator.Idle -- This implies that expect ALL stitchkin to have an animation named 'Idle'
	);

	track:Play();

	-- TODO: Attachments do not move with animations, this causes displacement (BUG)
	--[[
		Note for sammy:
		HIII SAMMY!! I hope you're feeling better now friend :'(
		
		If you want to get rid of the delay here, you can remove the last param (the function) entirely. The final parameter
		that provies 'applyAccessory' is just a gate function to give us control over the appearance sync process but its
		done automatically if not provided.
		
		The math stuff is all in 'PetHelper'! :3 :3 :3
		
		- Evelyn
	]]--
	--stopAppearanceSync = PetHelper:syncAppearanceToData(petModel, petController.PetData, function(applyAccessory: () -> ())
	--	local trackTime: number = track.TimePosition
	--	track:Stop()
	--	neck.C0 = baseNeckC0

	--	task.delay(0.1, function()
	--		applyAccessory()

	--		neck.C0 = NeckTarget
	--		track.TimePosition = trackTime
	--		track:Play()
	--	end)
	--end)

	stagePetModel = petModel
	neck.C0 = NeckTarget
	setCategory("Accessories")
end

function Dressup:CloseView()
	if focusTween then
		focusTween:Cancel()
		focusTween = nil
	end

	for _, signal: RBXScriptConnection in petControllerSignals do
		signal:Disconnect()
	end

	table.clear(petControllerSignals)
	setSelectedCosmetic()
	highlightPetColorable()

	if stopAppearanceSync then
		stopAppearanceSync()
		stopAppearanceSync = nil
	end

	if stagePetModel then
		stagePetModel:Destroy()
		stagePetModel = nil
	end

	DressupMain.Visible = false
end

return Dressup