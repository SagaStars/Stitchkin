--!strict
--[[
	Author: John (@hollowmariofan)
	Description: Manages player attributes. Some player stats are easier to manage this way for state management.
]]

---- Module ----
local PlayerAttributeManager = {}

---- Types ----
type AttributeSetter<T> = (value: T) -> ()
type AttributeSetterMap = {
	experience: AttributeSetter<number>,
	dye: AttributeSetter<number>,
	needles: AttributeSetter<number>,
	threads: AttributeSetter<number>,
	dungeon: AttributeSetter<string>
}

---- States ----
local setters: { [Player]: AttributeSetterMap? } = {}

---// Functions

local function createPlayerAttribute<T>(player: Player, attribute: string)
	return function(value: T)
		player:SetAttribute(attribute, value)
	end
end

---// Methods

-- if using outside of DataManager, be wary of gc:
function PlayerAttributeManager.use(player: Player)
	local playerSetters = setters[player]

	if playerSetters == nil then
		playerSetters = {
			-- # Data
			experience = createPlayerAttribute(player, "Experience"),
			dye = createPlayerAttribute(player, "Dye"),
			needles = createPlayerAttribute(player, "Needles"),
			threads = createPlayerAttribute(player, "Threads"),
			
			-- # Cache
			dungeon = createPlayerAttribute(player, "Dungeon"),
		}
		setters[player] = playerSetters
	end

	return playerSetters :: AttributeSetterMap
end

function PlayerAttributeManager.remove(player: Player)
	setters[player] = nil
end

return PlayerAttributeManager
