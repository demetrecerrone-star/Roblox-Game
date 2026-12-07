local Assets = require(script.Parent.RobloxModelAssets)

local Placement = {}

function Placement.place(parent, key, frame, scale)
	local model = Assets.clone(key)
	if not model then
		return nil
	end
	scale = scale or 1
	-- Imported models are centered at their floor. Original mesh rotations are preserved.
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local rest = part.CFrame
			part.Size *= scale
			part.CFrame = frame * CFrame.new(rest.Position * scale) * rest.Rotation
		end
	end
	model.Parent = parent
	return model
end

return table.freeze(Placement)
