---- Module ----
local TableUtil = {}

---- Constants ----
local DEBUG_ENABLED: boolean = game:GetService("RunService"):IsStudio() and false

---// Functions

local function deepCopy<T>(base: T): T
	local self: any = table.clone(base :: any)

	for i, value in self do
		self[i] = if type(value) ~= "table" then value else deepCopy(value)
	end

	return self
end

local function readonly<T>(base: T): T
	local self: any = table.freeze(base :: any)

	for i, value in self do
		self[i] = if type(value) ~= "table" then value else readonly(value)
	end

	return self
end

local function applyPartial<T, P>(fullState: {}, partial: any, REMOVE_KEY: any?, __isRecursive: boolean?): {}
	if DEBUG_ENABLED then
		if not __isRecursive then
			warn(`[DEBUG.TableUtil] Full state of original table being partially mutated:`, fullState)
		else
			print(`[DEBUG.TableUtil] Partial table recursion occuring (depth step):`, fullState)
		end
	end
	
	for key: any, value: any in partial do
		if type(value) == "table" and next(value) then
			if not fullState[key] then
				fullState[key] = value
			else
				applyPartial(fullState[key], value, REMOVE_KEY, true) -- Recursively apply mutations for table types
			end
		elseif REMOVE_KEY and value == REMOVE_KEY then
			fullState[key] = nil
		else
			fullState[key] = value
		end
	end

	return fullState
end

TableUtil.deepCopy = deepCopy
TableUtil.readonly = readonly
TableUtil.applyPartial = applyPartial

return TableUtil
