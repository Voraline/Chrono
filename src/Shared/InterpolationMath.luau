--!native

const Types = require(script.Parent.Types)
const Config = require(script.Parent.Config)

const function Hermite(p0: Vector3, p1: Vector3, v0: Vector3, v1: Vector3, t: number, dt: number): Vector3
	v0 = v0 or Vector3.zero
	v1 = v1 or Vector3.zero
	const d: Vector3 = p1 - p0
	if not dt or dt == 0 then
		return p0 + d * t
	end

	-- Cap tangent at 3x the segment length to reduce overshoot.
	-- https://en.wikipedia.org/wiki/Monotone_cubic_interpolation

	const maxSq: number = vector.dot(d :: any, d :: any) * 9
	const dtSq: number = dt * dt
	const s0: number = vector.dot(v0 :: any, v0 :: any) * dtSq
	if s0 > maxSq then
		v0 *= math.sqrt(maxSq / s0)
	end
	const s1: number = vector.dot(v1 :: any, v1 :: any) * dtSq
	if s1 > maxSq then
		v1 *= math.sqrt(maxSq / s1)
	end

	const t2: number = t * t
	const t3: number = t2 * t
	const h10: number = (t3 - 2 * t2 + t) * dt
	const h01: number = 3 * t2 - 2 * t3
	const h11: number = (t3 - t2) * dt

	return p0 + d * h01 + v0 * h10 + v1 * h11
end

const function YawCFrame(x0: Vector3, x1: Vector3, position: Vector3, t: number): CFrame
	const cos0, sin0 = x0.X, -x0.Z
	const cos1, sin1 = x1.X, -x1.Z
	const angle = math.atan2(cos0 * sin1 - sin0 * cos1, cos0 * cos1 + sin0 * sin1) * t
	const cosA, sinA = math.cos(angle), math.sin(angle)
	const cos, sin = cos0 * cosA - sin0 * sinA, sin0 * cosA + cos0 * sinA
	return CFrame.new(position.X, position.Y, position.Z, cos, 0, sin, 0, 1, 0, -sin, 0, cos)
end

const function HermiteCFrame(c0: CFrame, c1: CFrame, v0: Vector3, v1: Vector3, t: number, dt: number): CFrame
	const position = Hermite(c0.Position, c1.Position, v0, v1, t, dt)
	const x0, x1 = c0.XVector, c1.XVector
	const y0, y1 = c0.YVector, c1.YVector
	if x0 == x1 and y0 == y1 then
		-- a slight micro op using vector ops insted of cf
		return c0 + (position - c0.Position)
	end
	if y0 == Vector3.yAxis and y1 == Vector3.yAxis then
		return YawCFrame(x0, x1, position, t) -- For when only the yaw changes
	end
	const rotated = c0:Lerp(c1, t)
	return rotated + (position - rotated.Position)
end

const function CalculateVelocity(lP: Vector3, lT: number, cP: Vector3, cT: number, tickrate: number?): Vector3
	local rate: number = tickrate or 1 / 20
	local dt: number = cT - lT
	if dt <= 1e-6 then
		return Vector3.zero
	elseif dt > rate * 3 and Config.FLAGS.SNAPSHOT_INTERPOLATION_FIX then
		dt = rate
	end
	if Config.FLAGS.VELOCITY_CALC_FIX then
		dt = math.max(dt, rate) -- ensures that velocity is not calculated with a dt that is too small
	end
	return (cP - lP) / dt
end

const function CheckIdle(
	latest: Types.SnapshotData<CFrame, Vector3>,
	t: number,
	position: Vector3,
	tickrate: number,
	peakSpeed: number?
): boolean
	const gap: number = t - latest.t
	if gap <= tickrate * 3 or not Config.FLAGS.SNAPSHOT_INTERPOLATION_FIX then
		return false
	end
	const velocity: Vector3 = latest.velocity
	const latestSpeed: number = if velocity then vector.magnitude(velocity :: any) else 0
	const moved: Vector3 = position - latest.value.Position
	const speed: number = math.max(latestSpeed, peakSpeed or 0)

	const predictedTravel: number = latestSpeed * gap
	if
		predictedTravel > speed * tickrate * 1.5
		and vector.magnitude((moved - velocity * gap) :: any) < predictedTravel * 0.15
	then
		return false
	end
	if speed < 1e-3 then
		return true
	end

	return vector.magnitude(moved :: any) < speed * (gap + tickrate) * 0.5
end

const function VelocityAt(
	latest: Types.SnapshotData<CFrame, Vector3>?,
	t: number,
	cframe: CFrame,
	tickrate: number?,
	peakSpeed: number?
): Vector3
	if not latest then
		return Vector3.zero
	end
	const rate: number = tickrate or 1 / 20
	const position: Vector3 = cframe.Position
	if t - latest.t > rate * 3 and not CheckIdle(latest, t, position, rate, peakSpeed) then
		return (position - latest.value.Position) / (t - latest.t)
	end
	return CalculateVelocity(latest.value.Position, latest.t, position, t, rate)
end

return {
	Hermite = Hermite,
	HermiteCFrame = HermiteCFrame,
	VelocityAt = VelocityAt,
	CheckIdle = CheckIdle,
	CalculateVelocity = CalculateVelocity,
}
