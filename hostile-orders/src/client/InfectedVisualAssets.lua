local ContentProvider = game:GetService("ContentProvider")

local Assets = {}
local requests = {}

local function fetch(ids)
	local statuses = {}
	ContentProvider:PreloadAsync(ids, function(id, status)
		statuses[id] = status
	end)
	for _, id in ipairs(ids) do
		if statuses[id] ~= Enum.AssetFetchStatus.Success and ContentProvider:GetAssetFetchStatus(id) ~= Enum.AssetFetchStatus.Success then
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
	local request = { ready = false }
	requests[key] = request
	task.spawn(function()
		for attempt = 1, 2 do
			local ok, ready = pcall(fetch, ids)
			if ok and ready then
				request.ready = true
				return
			end
			if attempt == 1 then
				task.wait(2)
			end
		end
	end)
	return request
end

return table.freeze(Assets)
