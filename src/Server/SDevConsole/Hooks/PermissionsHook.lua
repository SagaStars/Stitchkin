return function (registry)
	--[[
		I'd like to avoid using 'GetRankInGroup' to reduce API calls as this calls on both the server/client per-execution.
		Eventually we should have an admin list? How can we ensure the list is only seen by the server, but info is passed to the client
		since this script replicates to both environments.
	]]--
	registry:RegisterHook("BeforeRun", function(context)
		local rank: number = context.Executor:GetRankInGroup(5399587)

		if rank ~= 243 and rank ~= 253 then
			return "You don't have permission to run this command"
		end
	end)
end
