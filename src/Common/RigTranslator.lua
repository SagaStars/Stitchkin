--[[
	
	Name: Evelyn (@cosmental)
	Date: 11/23/2025

	Description: 'RigTranslator' helps to translate different behaviors between different stitchkin rigs such as identifying groupings,
	finding accessories, etc.

]]
--

local petRigs = game.ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Bases")

return {
	["Stitchkin"] = {
		PART_CATEGORIES = {
			primary = {
				"Ear_L1",
				"Ear_R1",
				"Foot_L1",
				"Foot_L2",
				"Foot_R1",
				"Foot_R2",
				"Head1",
				"Torso1",
				"Tail",
				"BackUpperLeg_L",
				"BackUpperLeg_R",
				"Paw_L1",
				"Paw_R1",
				"UpperLeg_R1",
				"UpperLeg_L1",
			},

			secondary = {
				"BackLowerLeg_L",
				"BackLowerLeg_R",
				"Paw_L2",
				"Paw_R2",
				"Ear_L2",
				"Ear_R2",
				"Foot_L2",
				"Foot_R2",
				"Torso2",
				"Head2",
				"UpperLeg_R2",
				"UpperLeg_L2",
			},

			face = {
				"Brow_L",
				"Brow_R",
				"Eye_L",
				"Eye_R",
				"Nose",
				"Lid_L",
				"Lid_R",
			},
		},

		findAttachmentPart = function(accessoryAttachment, petModel): BasePart?
			local category: string, accessoryLocation: string = table.unpack(accessoryAttachment.Name:split("/"))
			local stitchkinRig = petModel.Rig
			
			-- Find attachment part
			if category == "Body" then
				return stitchkinRig.Torso
			elseif category == "Tail" then
				return stitchkinRig.Tail
			elseif category == "Ears" then
				return stitchkinRig[`Ear_{accessoryLocation:sub(1, 1)}`] -- 'Ear_L/R'
			elseif category == "Head" then
				if accessoryLocation:find("Eyebrow") then
					return stitchkinRig[`Brow_{accessoryLocation:sub(1, 1)}`] -- 'Brow_L/R'
				elseif accessoryLocation == "Neck" then
					return stitchkinRig.Neck
				end

				return stitchkinRig.Head
			elseif category == "Legs" then
				if accessoryLocation:find("Back") then
					return stitchkinRig[`{accessoryLocation:sub(1, 9)}Leg_{accessoryLocation:sub(10, 10)}`]
				elseif accessoryLocation:find("Front") then
					return stitchkinRig[`UpperLeg_{accessoryLocation:sub(6, 6)}`]
				end
			elseif category == "Paws" then
				if accessoryLocation:find("Back") then
					return stitchkinRig[`Foot_{accessoryLocation:sub(5, 5)}`]
				elseif accessoryLocation:find("Front") then
					return stitchkinRig[`Paw_{accessoryLocation:sub(6, 6)}`]
				end
			end

			return
		end,
	},
} :: {
	[string]: {
		PART_CATEGORIES: { primary: { string }, secondary: { string }, face: { string } },
		findAttachmentPart: (accessoryAttachment: Attachment, petModel: Model) -> (BasePart, CFrame)?
	},
}
