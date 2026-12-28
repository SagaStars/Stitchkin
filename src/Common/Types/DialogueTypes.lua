export type Agent = {
	Name: string, -- The name of this Agent
	Style: DialogueStyle?, -- The 'DialogueStyle' for this Agent
}

export type ChoiceStyle = { -- 'ChoiceStyle' will affect how player choices look when 'DialogueService' prompts a question
	ChoiceFont: Font?, -- What font should player choices use?
	SelectionColor: Color3?, -- What should the color be when a choice is highlighted by the player?
	ChoiceTextColor: Color3?, -- What text color should player choices use?
	BackgroundColor: Color3?, -- What should the background color of our prompt be?
	BackgroundTransparency: number?, -- How transparent should our player choices be?
}

export type SoundStyle = { -- Sounds can variate when talking. This array will play each sound based on their weight through RNG
	OnPrompted: Sound?,
	OnClosed: Sound?,
	OnChoiceMouseEnter: Sound?,
	OnChoiceMouseExit: Sound?,
	TypewriterSounds: {
		[number]: {
			Weight: number, -- How likely this sound is to play
			Instance: Sound, -- The sound to play when selected
		},
	}?,
}

export type DialogueStyle = {
	NameColor: Color3?, -- What text color should this speaker's name be?
	PillColor: Color3?, -- What color should this speaker's name pill be?
	BackgroundColor: Color3?, -- What color should the dialogue box use?
	BackgroundTransparency: number?, -- How transparent should out dialogue box be?
	BackgroundStrokeColor: Color3?, -- What color should the dialogue box stroke be?
	BackgroundStrokeThickness: number?, -- What stroke transparency should the background use?
	DialogueColor: Color3?, -- What color should the speaker's plain-dialogue be?
	DialogueFont: Font?, -- What 'Font' should the speaker use?
	ChoiceStyle: ChoiceStyle?,
	Sounds: SoundStyle?,
}

--[[
	TODO Features:
	- 'TextAction' yielding speech
	- '<Speed>' tag to change typewriter speed during talking
	- '<Pause:Duration>' option
	- '.AutoSkip' TreeBranch var?
	- '.OnEnded' dialogue signal?
]]
export type TreeBranch = {
	Speaker: string, -- The 'Agent' speaking this message. You must refer to an existing agent within the 'Speakers' array when choosing a Speaker
	Message: string, -- The message to be displayed in this dialogue prompt
	Type: "Prompt" | "Dialogue", -- What kind of prompt is this? ('Prompt' will provide choices, 'Dialogue' will only allow text navigation)
	NextQuery: (number | "TREE_DEFAULT")?, -- A 'pointer' to the next 'TreeBranch' to read from. (i.e: Dialogue[7] -> 'NextQuery = 10' -> Dialogue[10])
	-- NOTE: Not providing a 'NextQuery' value in a dialogue will close the dialogue prompt after completion

	BeforeInteraction: ( -- Before reading this dialogue tree, what should happen?
		(Path: { [number]: TreeBranch }) -> nil
	)?,

	AfterInteraction: ( -- After closing this branch before the next branch is read, this function runs in between!
		(SkippedDialogue: boolean, Path: { [number]: TreeBranch }) -> number? -- Returning a 'number' will function as a bypassed 'NextQuery' request. (this will bypass 'Choices')
	)?,

	Choices: { -- An array of dialogue choices that can be chosen by the player IF the 'type' of dialogue is 'Prompt'
		[number]: { -- NOTE: The number order of your choices will reflect on the users UI (1 = top, #n = bottom)
			ChoiceText: string, -- What text should display for this choice (i.e: 'Purchase for $20?')
			NextQuery: (number | "TREE_DEFAULT")?,
			ShouldDisplayChoice: (() -> boolean)?, -- An optional function that determines whether or not this choice should be displayed or not
		},
	}?,
}

export type DialogueTree = { [number | "TREE_DEFAULT"]: { [number]: TreeBranch } }
return nil