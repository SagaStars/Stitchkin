local Cmdr = game:GetService("ReplicatedStorage"):WaitForChild("cmdr")
assert(Cmdr, "No DevConsoleFound module found!")
Cmdr = require(Cmdr)

Cmdr:RegisterCommandsIn(script.Commands)
Cmdr:RegisterHooksIn(script.Hooks)
Cmdr:RegisterTypesIn(script.Types)
