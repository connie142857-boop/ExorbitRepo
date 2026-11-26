local players = game:GetService("Players")
local serverStorage = game:GetService("ServerStorage")
local collectionService = game:GetService("CollectionService")

local planetGenerator = {}

planetGenerator.DEFAULT_MASS = 100
planetGenerator.DEFAULT_MAX_RADIUS = 80
planetGenerator.DEFAULT_SURFACE_RADIUS = 40
planetGenerator.DEFAULT_FALLOFF = "Inverse"

function planetGenerator.GenerateSinglePlanet(position:Vector3, properties) : Instance
	local planet = serverStorage.Models.PlanetModel:Clone()
	planet.Parent = workspace.CurrentMap
	planet:PivotTo(CFrame.new(position))
	planet.Name = properties.Name
	
	planet.Center:SetAttribute("Mass", properties.Mass or planetGenerator.DEFAULT_MASS)
	planet.Center:SetAttribute("GravityEnabled", properties.Enabled or true)
	planet.Center:SetAttribute("FalloffType", properties.FalloffType or planetGenerator.DEFAULT_FALLOFF)
	planet.Center:SetAttribute("MaxRadius", properties.MaxRadius or planetGenerator.DEFAULT_MAX_RADIUS)
	planet.Center:SetAttribute("SurfaceRadius", properties.SurfaceRadius or planetGenerator.DEFAULT_SURFACE_RADIUS)
	
	planet.Surface.Size = Vector3.new(properties.SurfaceRadius*2, properties.SurfaceRadius*2, properties.SurfaceRadius*2)
	planet.Surface.Color = properties.Color or Color3.new(math.random(), math.random(), math.random())

	planet.GravityArea.Size = Vector3.new(properties.MaxRadius*2, properties.MaxRadius*2, properties.MaxRadius*2)
	
	return planet
end

local connections = {}

function planetGenerator.GenerateLineOfPlanets(startingPosition, numberOfPlanets, properties)
	for _, planet in collectionService:GetTagged("PlanetTag") do
		if planet and planet:IsDescendantOf(workspace) then
			planet:Destroy()
		end
	end
	
	for _, conn in connections do
		if conn then
			conn:Disconnect()
			table.remove(table.find(connections, conn))
		end
	end
	
	local offsetValue = properties.MaxSurface * 2 + properties.PlanetOffset
	
	local MAX_ATTEPTS = 60
	
	local firstRadius = math.random(properties.MinSurface, properties.MaxSurface)
	
	local previousGenerations = {}
	local previousPosition = startingPosition
	
	for i = 0, numberOfPlanets - 1 do
		local radius = math.random(properties.MinSurface, properties.MaxSurface)
		if i == 0 then
			radius = firstRadius
		end
		local generated = planetGenerator.GenerateSinglePlanet(previousPosition, {
			Name = "Planet" .. i,
			Enabled = true,
			Mass = math.random(properties.MinMass, properties.MaxMass),
			SurfaceRadius = radius,
			MaxRadius = properties.MaxRadius,
			FalloffType = properties.FalloffType,
			Color = properties.Colors[math.random(1, #properties.Colors)]
		})
		
		table.insert(previousGenerations, generated)
		
		local currentAttempt = 0
		
		while currentAttempt < MAX_ATTEPTS do
			currentAttempt += 1
			local setPosition = previousGenerations[math.random(1, #previousGenerations)].Center.Position
			local newPosition = setPosition + Vector3.new(
				math.random(-offsetValue, offsetValue), 
				math.random(-offsetValue, offsetValue), 
				math.random(-offsetValue, offsetValue)
			)
			
			local isValid = true
			
			for i, planet in previousGenerations do
				local distance = (newPosition - planet.Center.Position).Magnitude
				if distance <= planet.Center:GetAttribute("SurfaceRadius") + properties.MaxSurface + properties.PlanetOffset then
					isValid = false
				end
			end
			
			if isValid then
				previousPosition = newPosition
				break
			end
		end
		
		if currentAttempt == MAX_ATTEPTS then
			warn("Failed to generate planets")
			break
		end
	end
	
	
	for i, player in players:GetChildren() do
		if player.Character then
			player.Character:PivotTo(CFrame.new(startingPosition + Vector3.new(0, firstRadius + 2, 0)))
		else
			local conn = player.CharacterAdded:Connect(function(char)
				char:PivotTo(CFrame.new(startingPosition + Vector3.new(0, firstRadius + 2, 0)))
			end)
			table.insert(connections, conn)
		end
	end
	
	local conn = players.PlayerAdded:Connect(function(player)
		if player.Character then
			player.Character:PivotTo(CFrame.new(startingPosition + Vector3.new(0, firstRadius + 2, 0)))
		else
			local conn = player.CharacterAdded:Connect(function(char)
				char:PivotTo(CFrame.new(startingPosition + Vector3.new(0, firstRadius + 2, 0)))
			end)
			table.insert(connections, conn)
		end
	end)
	table.insert(connections, conn)
end

return planetGenerator
