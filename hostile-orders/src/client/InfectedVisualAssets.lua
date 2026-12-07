local ContentProvider = game:GetService("ContentProvider")

local Assets = {}
local requests = {}

local function assetKey(id)
	return id:match("^rbxassetid://(%d+)$") or id:match("[?&]id=(%d+)") or id
end

local function fetch(targets, ids)
	local statuses = {}
	ContentProvider:PreloadAsync(targets, function(id, status)
		statuses[assetKey(id)] = status
	end)
	for _, id in ipairs(ids) do
		if statuses[assetKey(id)] ~= Enum.AssetFetchStatus.Success and ContentProvider:GetAssetFetchStatus(id) ~= Enum.AssetFetchStatus.Success then
			return false
		end
	end
	return true
end

function Assets.prepare(parts)
	local unique = {}
	local function add(id)
		if type(id) == "string" and id ~= "" then
			unique[id] = true
		end
	end
	for _, part in ipairs(parts) do
		if not part:IsA("MeshPart") or type(part.MeshId) ~= "string" or part.MeshId == "" then
			return nil
		end
		add(part.MeshId)
		add(part.TextureID)
		for _, detail in ipairs(part:GetChildren()) do
			if detail:IsA("SurfaceAppearance") then
				add(detail.ColorMap)
				add(detail.NormalMap)
				add(detail.MetalnessMap)
				add(detail.RoughnessMap)
			elseif detail:IsA("Decal") then
				add(detail.Texture)
			end
		end
	end
	local ids = {}
	for id in pairs(unique) do
		table.insert(ids, id)
	end
	if #ids == 0 then
		return nil
	end
	table.sort(ids)
	local key = table.concat(ids, "\n")
	local existing = requests[key]
	if existing then
		return existing
	end
	-- Preload requires typed instances for meshes. Detached copies survive the source rig streaming out.
	local targets = {}
	for _, part in ipairs(parts) do
		local copy = part:Clone()
		if not copy then
			for _, target in ipairs(targets) do
				target:Destroy()
			end
			return nil
		end
		table.insert(targets, copy)
	end
	local request = { ready = false }
	requests[key] = request
	task.spawn(function()
		for attempt = 1, 2 do
			local ok, ready = pcall(fetch, targets, ids)
			if ok and ready then
				request.ready = true
				break
			end
			if attempt == 1 then
				task.wait(2)
			end
		end
		for _, target in ipairs(targets) do
			target:Destroy()
		end
	end)
	return request
end

return table.freeze(Assets)
