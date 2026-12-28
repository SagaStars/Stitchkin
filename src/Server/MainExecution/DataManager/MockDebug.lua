local SerializationService = game:GetService("SerializationService")

---- Imports ----
local CosmeticsCommon = require(game.ReplicatedStorage.Common.CosmeticsCommon)
local DataTypes = require(game.ReplicatedStorage._Shared.Types.DataTypes)

return function(profile, player, DataManager)
	for colorName, _ in CosmeticsCommon.COLORS :: {[string]: Color3} do
		profile.Data.inventory.Colors[colorName] = 1
		
		-- task.delay(5, function()
		-- 	DataManager.Actions.Data.inventory.vine:Update(player, "Colors", {
		-- 		[colorName] = 2
		-- 	})
		-- end)
	end
	
	-- # Pet Data
	profile.Data.quests["ExampleQuest"] = {
		name = "test",
		startedAt = workspace:GetServerTimeNow(),
		expiresAt = workspace:GetServerTimeNow() + 9000,
		questId = "ExampleQuest",
		guid = "haiii :3",
		
		tasks = {
			["Jump around!"] = {
				count = 0,
				goalCount = 5,
				description = "lalalalalala"
			},
			
			["Chat task"] = {
				count = 0,
				goalCount = 1,
				description = "Say something!"
			}
		}
	}
	
	local BLACK_HEX: string = SerializationService:SerializeValue(BrickColor.Black().Color)
	profile.Data.stitchkin["uuid"] = {
		rig = "Stitchkin",
		class = "Quadruped",
		
		name = "Loveeee",
		description = "So much love and joy!",
		equipped = true,
		
		appearance = {
			Accessories = {
				Body = {
					["CuteWings"] = {},
				},
				Ears = {},
				Head = {
					["StarHalo"] = {},
					["SharkHat"] = {
						Eyes = { color = BLACK_HEX, pattern = "Stars Twotone" },
						Teeth = { color = BLACK_HEX },
						Top = { color = BLACK_HEX },
						Under = { color = BLACK_HEX },
					}, 
				},
				Legs = {
					["StarBracelet"] = {},
				},
				Tail = {
					["PlugTail"] = {},
				},
				Paws = {}
			},
			
			PrimaryColor = "White",--#fc9fd6",
			SecondaryColor = "Tr. Yellow",--#91c6cf",
			Pattern = "Hearts",
			Particles = "",
		} :: DataTypes.PetAppearance,
		
		metadata = {
			createdAt = os.time(),
			creatorId = player.UserId,
			uuid = "uuid",
		},
		
		stats = {
			likes = 67,
			hunger = 100,
			energy = 100,
			hygine = 100,
			mood = 100,
		},
	}
	
	warn(`Created mock profile data for "{player.Name}". This may cause studio bugs if the mock profile is not up to date with the latest data format.`)	
end