local Cmdr = game:GetService("ReplicatedStorage"):WaitForChild("CmdrClient")
assert(Cmdr, "No DevConsoleFound module found!")
require(Cmdr):SetActivationKeys({ Enum.KeyCode.F2 })
