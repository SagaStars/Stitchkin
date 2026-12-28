--[[
	
	Name: Evelyn (@cosmental)
	Date: 7/21/2025

	Description: Shares common variables across TypewriterService instances

]]

-- # INSTANCES
export type GraphemeTemplate =
	typeof(game.ReplicatedStorage.Assets.Interface.ClientLibrary.Module.TypewriterService.GraphemeTemplate)

-- # TEXT OBJECTS
export type TextAnimation = (
	DeltaTime: number,
	Runtime: number,
	GraphemeFrame: GraphemeTemplate,
	Parameters: { any }
) -> ()

export type TextFunction = (GraphemeFrame: GraphemeTemplate, Parameters: { any }) -> TextAnimation?

-- # FRAMEWORK FUNCTIONS
export type RunFunction = (GraphemeIteration: number) -> ()

type ActionParameters<T> = any
export type ActionTable = { [number]: { Action: string, Parameters: ActionParameters<any> } }

return {}
