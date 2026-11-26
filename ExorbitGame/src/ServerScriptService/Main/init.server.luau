local serverStorage = game:GetService("ServerStorage")
local planetGenerator = require(script.PlanetGenerator)

planetGenerator.GenerateLineOfPlanets(Vector3.new(0,0,0), 5, {
	MinMass = 120,
	MaxMass = 150,
	MinSurface = 40,
	MaxSurface = 50,
	Colors = {
		Color3.new(0.294118, 0.294118, 0.294118),
		Color3.new(0.384314, 0.133333, 0.0313725),
		Color3.new(0.556863, 0.843137, 1),
		Color3.new(0.505882, 0.25098, 0.603922),
		Color3.new(0.462745, 0.462745, 0.462745),
	},
	MaxRadius = 70,
	PlanetOffset = 30,
})
