-- Types belonging to the Quest system
-- Evelyn (@cosmental)

export type QuestConfiguration = {
	name: string,
	description: string,
	timeToComplete: number?,

	serverModuleId: string,
	clientModuleId: string?,
	clientGetQuestIcon: () -> ImageLabel | ViewportFrame, -- This is a required client function for UI construction
}

export type QuestState = "success" | "fail" | "canceled"
export type GenericQuestIcon = {
	iconType: "viewport" | "image",
	iconViewmodel: Instance?,
	viewmodelPivot: CFrame?, -- If you provide an 'iconViewmodel', you may optionally choose to pivot it
	iconImageId: string?,

	-- # Autonomous
	-- These will appear based on whether you have a 'rewardIcon' or 'taskIcon'
	title: string?,
	rewardAmount: number?,
}

return {}