local collectionService = game:GetService("CollectionService")

export type PlanetProperties = {
	Instance: BasePart,
	Center: Vector3,
	MaxRadius: number,
	SurfaceRadius: number,
	Mass: number,
	FalloffType: string,
	IsEnabled: boolean
}

export type gravityResult = {
	Direction: Vector3,
	Magnitude: number,
}

local gravityPhysics = {}

gravityPhysics.PLANET_CORE_TAG = "PlanetCore"

gravityPhysics.DEFAULT_MASS = 100
gravityPhysics.DEFAULT_MAX_RADIUS = 80
gravityPhysics.DEFAULT_SURFACE_RADIUS = 40
gravityPhysics.DEFAULT_FALLOFF = "Inverse"
gravityPhysics.SOFTENING = 64
gravityPhysics.GRAVITATIONAL_CONSTANT = 20

function gravityPhysics.GetPlanetProperties(planet: BasePart): PlanetProperties?
	if not planet or not planet:IsA("BasePart") then
		return nil
	end
	
	local isEnabled = planet:GetAttribute("GravityEnabled")
	if isEnabled == nil then isEnabled = true end
	if not isEnabled then return nil end
	
	local mass = planet:GetAttribute("Mass")
	local falloffType = planet:GetAttribute("FalloffType")
	local maxRadius = planet:GetAttribute("MaxRadius")
	local surfaceRadius = planet:GetAttribute("SurfaceRadius")
	
	local center = planet.Position
	
	return {
		Instance = planet,
		Center = center,
		MaxRadius = maxRadius or gravityPhysics.DEFAULT_MAX_RADIUS,
		SurfaceRadius = surfaceRadius or gravityPhysics.DEFAULT_SURFACE_RADIUS,
		Mass = mass or gravityPhysics.DEFAULT_MASS,
		FalloffType = falloffType or gravityPhysics.DEFAULT_FALLOFF,
		IsEnabled = isEnabled
	}
end

function gravityPhysics.GetAllPlanetCores(): {BasePart}
	local cores: {BasePart} = {}
	for _, planet in collectionService:GetTagged(gravityPhysics.PLANET_CORE_TAG) do
		if planet:IsA("BasePart") and planet:IsDescendantOf(workspace) then
			table.insert(cores, planet)
		end
	end
	return cores
end

function gravityPhysics.CalculateGravity(position: Vector3): (Vector3, number)
	local planetCores = gravityPhysics.GetAllPlanetCores()
	
	local totalForce = Vector3.zero
	
	for _, core in planetCores do
		local properties = gravityPhysics.GetPlanetProperties(core)
		if not properties or not properties.IsEnabled then continue end

		local difVector:Vector3 = (properties.Center - position)
		
		local direction:Vector3 = difVector.Unit
		
		local distanceSquared:number = difVector.X*difVector.X + difVector.Y*difVector.Y + difVector.Z*difVector.Z
		
		if distanceSquared > properties.MaxRadius*properties.MaxRadius then continue end
		
		if properties.FalloffType == "InverseSquare" then
			totalForce += direction * (gravityPhysics.GRAVITATIONAL_CONSTANT * properties.Mass) / math.max(distanceSquared, gravityPhysics.SOFTENING)
		elseif properties.FalloffType == "Inverse" then
			totalForce += direction * (gravityPhysics.GRAVITATIONAL_CONSTANT * properties.Mass) / math.sqrt(math.max(distanceSquared, gravityPhysics.SOFTENING))
		end
	end
	
	return totalForce.Unit, totalForce.Magnitude
end

function gravityPhysics.CalculateGroundGravity(position: Vector3): (Vector3, number)
	local planetCores = gravityPhysics.GetAllPlanetCores()

	local totalForce = Vector3.zero
	
	local closestDistance = math.huge
	local closestProperties = nil

	for _, core in planetCores do
		local properties = gravityPhysics.GetPlanetProperties(core)
		if not properties or not properties.IsEnabled then continue end

		local difVector:Vector3 = (properties.Center - position)
		local distanceSquared:number = difVector.X*difVector.X + difVector.Y*difVector.Y + difVector.Z*difVector.Z

		if distanceSquared > properties.MaxRadius*properties.MaxRadius then continue end
		
		if distanceSquared < closestDistance then
			closestDistance = distanceSquared
			closestProperties = properties
		end
	end
	
	if not closestProperties then return Vector3.zero.Unit, Vector3.zero.Magnitude end
	local difVector:Vector3 = (closestProperties.Center - position)

	local direction:Vector3 = difVector.Unit

	local distanceSquared:number = closestDistance

	if closestProperties.FalloffType == "InverseSquare" then
		totalForce += direction * (gravityPhysics.GRAVITATIONAL_CONSTANT * closestProperties.Mass) / math.max(distanceSquared, gravityPhysics.SOFTENING)
	elseif closestProperties.FalloffType == "Inverse" then
		totalForce += direction * (gravityPhysics.GRAVITATIONAL_CONSTANT * closestProperties.Mass) / math.sqrt(math.max(distanceSquared, gravityPhysics.SOFTENING))
	end

	return totalForce.Unit, totalForce.Magnitude
end

function gravityPhysics.GetGravityResult(position:Vector3):gravityResult
	local direction, magnitude = gravityPhysics.CalculateGravity(position)
	return {
		Direction = direction,
		Magnitude = magnitude
	}
end

function gravityPhysics.GetGravityAcceleration(position: Vector3): number
	local _, magnitude = gravityPhysics.CalculateGravity(position)
	return magnitude
end

function gravityPhysics.GetSurfaceNormal(position:Vector3):Vector3
	local direction = gravityPhysics.CalculateGravity(position)
	return -direction
end

function gravityPhysics.GetGravityAtPosition(position:Vector3):Vector3
	local direction, magnitude = gravityPhysics.CalculateGravity(position)
	return direction * magnitude
end

return gravityPhysics
