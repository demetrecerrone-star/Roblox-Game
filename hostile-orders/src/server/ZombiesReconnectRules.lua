local Rules = {
	Protocol = "hostile-orders-zombies-reconnect-v1",
	HeartbeatSeconds = 12,
	ClaimSeconds = 26,
}

function Rules.sameSeat(first, second)
	return type(first) == "table" and type(second) == "table"
		and first.nonce == second.nonce and first.reservedId == second.reservedId and first.jobId == second.jobId
		and first.sessionId == second.sessionId and first.expiresAt == second.expiresAt
end

function Rules.active(seat, now)
	return type(seat) == "table" and not seat.closed and type(seat.expiresAt) == "number" and seat.expiresAt > now
		and type(seat.nonce) == "string" and type(seat.reservedId) == "string" and type(seat.jobId) == "string"
		and type(seat.sessionId) == "string" and type(seat.mapId) == "string"
end

function Rules.live(seat, heartbeat, now)
	return Rules.active(seat, now) and type(heartbeat) == "table" and type(heartbeat.expiresAt) == "number"
		and heartbeat.expiresAt > now and heartbeat.reservedId == seat.reservedId and heartbeat.jobId == seat.jobId
end

function Rules.matchesLocal(seat, localSeat)
	return type(localSeat) == "table" and seat.sessionId == localSeat.sessionId
		and seat.expiresAt == localSeat.expiresAt and seat.mapId == localSeat.mapId
end

function Rules.advertise(current, candidate, now)
	if Rules.sameSeat(current, candidate) then
		return current
	end
	if Rules.active(current, now) and current.expiresAt >= candidate.expiresAt then
		return nil
	end
	return candidate
end

function Rules.claim(current, expected, token, origin, now)
	if not Rules.active(current, now) or not Rules.sameSeat(current, expected) then
		return nil
	end
	local existing = current.claim
	if existing and existing.expiresAt > now then
		return nil
	end
	local nextSeat = table.clone(current)
	nextSeat.claim = { token = token, origin = origin, expiresAt = math.min(current.expiresAt, now + Rules.ClaimSeconds) }
	return nextSeat
end

function Rules.hasClaim(seat, token, now, armed)
	return Rules.active(seat, now) and type(seat.claim) == "table" and seat.claim.token == token
		and seat.claim.expiresAt > now and (not armed or seat.claim.armed == true)
end

function Rules.arm(current, expected, token, origin, now)
	if not Rules.sameSeat(current, expected) or not Rules.hasClaim(current, token, now) or current.claim.origin ~= origin or current.claim.admittingJob then
		return nil
	end
	local nextSeat = table.clone(current)
	nextSeat.claim = {
		token = token, origin = origin, armed = true, expiresAt = math.min(current.expiresAt, now + Rules.ClaimSeconds),
	}
	return nextSeat
end

function Rules.admit(current, expected, token, jobId, now)
	if not Rules.sameSeat(current, expected) or not Rules.hasClaim(current, token, now, true)
		or current.jobId ~= jobId or (current.claim.admittingJob and current.claim.admittingJob ~= jobId) then
		return nil
	end
	local nextSeat = table.clone(current)
	nextSeat.claim = table.clone(current.claim)
	nextSeat.claim.admittingJob = jobId
	nextSeat.claim.expiresAt = current.expiresAt
	return nextSeat
end

function Rules.release(current, expected, token, origin)
	if not Rules.sameSeat(current, expected) or not current.claim
		or current.claim.token ~= token or current.claim.origin ~= origin or current.claim.admittingJob then
		return nil
	end
	local nextSeat = table.clone(current)
	nextSeat.claim = nil
	return nextSeat
end

function Rules.releaseAdmission(current, expected, token, jobId)
	if not Rules.sameSeat(current, expected) or not current.claim
		or current.claim.token ~= token or current.claim.admittingJob ~= jobId then
		return nil
	end
	local nextSeat = table.clone(current)
	nextSeat.claim = nil
	return nextSeat
end

function Rules.close(current, expected)
	if not Rules.sameSeat(current, expected) then
		return nil
	end
	return { closed = true, expiresAt = current.expiresAt }
end

return table.freeze(Rules)
