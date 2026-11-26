local players = game:GetService("Players")
local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")
local replicatedStorage = game:GetService("ReplicatedStorage")

local GameCore = replicatedStorage:WaitForChild("GameCore")
local gravityPhysics = require(GameCore:WaitForChild("Modules"):WaitForChild("GravityPhysics"))

local player = players.LocalPlayer
local camera = workspace.CurrentCamera

local character: Model? = nil
local humanoid: Humanoid? = nil
local rootPart: BasePart? = nil
local animator: Animator? = nil

local gravityAttachment: Attachment? = nil
local gravityForce: VectorForce? = nil
local alignOrientation: AlignOrientation? = nil
local walkVelocity: LinearVelocity? = nil

local currentUp = Vector3.new(0, 1, 0)
local lastUp = Vector3.new(0, 1, 0)

local camForward = Vector3.new(0, 0, -1)
local camPitch = math.rad(15)
local camDistance = 18
local smoothedFocus: Vector3? = nil

local isFreeCursorMode = false
local isRightClickDown = false
local dragDeltaX = 0
local dragDeltaY = 0
local MOUSE_SENSITIVITY = 0.0035

local WALK_SPEED = 22
local SPRINT_SPEED = 34
local JUMP_POWER = 55
local HOVER_HEIGHT = 2.85

local isGrounded = true
local jumpCooldown = false
local isDead = false

local runTrack: AnimationTrack? = nil
local idleTrack: AnimationTrack? = nil
local jumpTrack: AnimationTrack? = nil
local fallingTrack: AnimationTrack? = nil
local currentAnim = "None"

local reticleGui: ScreenGui? = nil
local reticleFrame: Frame? = nil

local function setupReticle()
	local playerGui = player:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("NullscapeReticle")
	if existing then existing:Destroy() end

	reticleGui = Instance.new("ScreenGui")
	reticleGui.Name = "NullscapeReticle"
	reticleGui.ResetOnSpawn = false
	reticleGui.IgnoreGuiInset = true
	reticleGui.DisplayOrder = 100
	
	reticleFrame = Instance.new("Frame")
	reticleFrame.Name = "ReticleDot"
	reticleFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	reticleFrame.Position = UDim2.fromScale(0.5, 0.5)
	reticleFrame.Size = UDim2.fromOffset(6, 6)
	reticleFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	reticleFrame.BackgroundTransparency = 0.4
	reticleFrame.BorderSizePixel = 0

	local outerCorner = Instance.new("UICorner")
	outerCorner.CornerRadius = UDim.new(1, 0)
	outerCorner.Parent = reticleFrame
	
	local innerDot = Instance.new("Frame")
	innerDot.Name = "Inner"
	innerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	innerDot.Position = UDim2.fromScale(0.5, 0.5)
	innerDot.Size = UDim2.fromOffset(4, 4)
	innerDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	innerDot.BackgroundTransparency = 0.05
	innerDot.BorderSizePixel = 0

	local innerCorner = Instance.new("UICorner")
	innerCorner.CornerRadius = UDim.new(1, 0)
	innerCorner.Parent = innerDot
	innerDot.Parent = reticleFrame

	reticleFrame.Parent = reticleGui
	reticleGui.Parent = playerGui
end

local function applyMouseMode()
	if isFreeCursorMode then
		userInputService.MouseBehavior = isRightClickDown and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default
		userInputService.MouseIconEnabled = true
		if reticleFrame then reticleFrame.Visible = false end
	else
		userInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		userInputService.MouseIconEnabled = false
		if reticleFrame then reticleFrame.Visible = true end
	end
end

local function playAnim(animName: string)
	if currentAnim == animName then return end
	currentAnim = animName

	if animName == "Run" then
		if fallingTrack and fallingTrack.IsPlaying then fallingTrack:Stop(0.15) end
		if idleTrack and idleTrack.IsPlaying then idleTrack:Stop(0.15) end
		if runTrack and not runTrack.IsPlaying then runTrack:Play(0.15) end
	elseif animName == "Idle" then
		if runTrack and runTrack.IsPlaying then runTrack:Stop(0.15) end
		if fallingTrack and fallingTrack.IsPlaying then fallingTrack:Stop(0.15) end
		if idleTrack and not idleTrack.IsPlaying then idleTrack:Play(0.15) end
		if fallingTrack and fallingTrack.IsPlaying then fallingTrack:Stop(0.15) end
	elseif animName == "Falling" then
		if runTrack and runTrack.IsPlaying then runTrack:Stop(0.15) end
		if fallingTrack and not fallingTrack.IsPlaying then fallingTrack:Play(0.15) end
	elseif animName == "Jump" then
		if runTrack and runTrack.IsPlaying then runTrack:Stop(0.1) end
		if idleTrack and idleTrack.IsPlaying then idleTrack:Stop(0.1) end
		if jumpTrack then jumpTrack:Play(0.1) end
	end
end

local function loadAnimations(char: Model)
	local animScript = char:WaitForChild("Animate", 5)
	if not animator then return end

	local function getTrack(valName: string, fallbackId: string): AnimationTrack?
		if animScript then
			local val = animScript:FindFirstChild(valName)
			if val then
				local animObj = val:FindFirstChildOfClass("Animation")
				if animObj then
					return animator:LoadAnimation(animObj)
				end
			end
		end
		local fallbackAnim = Instance.new("Animation")
		fallbackAnim.AnimationId = fallbackId
		return animator:LoadAnimation(fallbackAnim)
	end

	runTrack = getTrack("run", "rbxassetid://913376220")
	if runTrack then runTrack.Priority = Enum.AnimationPriority.Action end

	idleTrack = getTrack("idle", "rbxassetid://507766388")
	if idleTrack then idleTrack.Priority = Enum.AnimationPriority.Action end

	jumpTrack = getTrack("jump", "rbxassetid://507765000")
	if jumpTrack then jumpTrack.Priority = Enum.AnimationPriority.Action4 end

	fallingTrack = getTrack("fall", "rbxassetid://507765000")
	if fallingTrack then fallingTrack.Priority = Enum.AnimationPriority.Action3 end
end

local function configurePartCollisions(char: Model)
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if part.Name ~= "HumanoidRootPart" then
				part.CanCollide = false
			end
			part.CustomPhysicalProperties = PhysicalProperties.new(0.7, 1.0, 0, 100, 100)
		end
	end
end

local function setupCharacter(char: Model)
	character = char
	rootPart = char:WaitForChild("HumanoidRootPart") :: BasePart
	humanoid = char:WaitForChild("Humanoid") :: Humanoid
	animator = humanoid:WaitForChild("Animator") :: Animator
	
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false
	humanoid.PlatformStand = false
	
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Freefall, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	humanoid.EvaluateStateMachine = false
	
	humanoid.HealthChanged:Connect(function(health: number)
		if health <= 0 and not isDead and humanoid then
			isDead = true
			humanoid.EvaluateStateMachine = true
			humanoid:ChangeState(Enum.HumanoidStateType.Dead)
		end
	end)
	
	configurePartCollisions(char)
	char.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			desc.CanCollide = false
			desc.CustomPhysicalProperties = PhysicalProperties.new(0.7, 1.0, 0, 100, 100)
		end
	end)
	
	gravityAttachment = rootPart:FindFirstChild("GravityAttachment") :: Attachment?
	if not gravityAttachment then
		gravityAttachment = Instance.new("Attachment")
		gravityAttachment.Name = "GravityAttachment"
		gravityAttachment.CFrame = CFrame.identity
		gravityAttachment.Parent = rootPart
	else
		gravityAttachment.CFrame = CFrame.identity
	end
	
	gravityForce = rootPart:FindFirstChild("GravityForce") :: VectorForce?
	if not gravityForce then
		gravityForce = Instance.new("VectorForce")
		gravityForce.Name = "GravityForce"
		gravityForce.Attachment0 = gravityAttachment
		gravityForce.RelativeTo = Enum.ActuatorRelativeTo.World
		gravityForce.ApplyAtCenterOfMass = true
		gravityForce.Force = Vector3.zero
		gravityForce.Parent = rootPart
	end
	
	alignOrientation = rootPart:FindFirstChild("GravityAlign") :: AlignOrientation?
	if not alignOrientation then
		alignOrientation = Instance.new("AlignOrientation")
		alignOrientation.Name = "GravityAlign"
		alignOrientation.Attachment0 = gravityAttachment
		alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
		alignOrientation.AlignType = Enum.AlignType.AllAxes
		alignOrientation.MaxTorque = 400000
		alignOrientation.Responsiveness = 30
		alignOrientation.Parent = rootPart
	else
		alignOrientation.AlignType = Enum.AlignType.AllAxes
		alignOrientation.MaxTorque = 400000
		alignOrientation.Responsiveness = 30
	end
	
	walkVelocity = rootPart:FindFirstChild("WalkVelocity") :: LinearVelocity?
	if not walkVelocity then
		walkVelocity = Instance.new("LinearVelocity")
		walkVelocity.Name = "WalkVelocity"
		walkVelocity.Attachment0 = gravityAttachment
		walkVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
		walkVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		walkVelocity.PrimaryTangentAxis = Vector3.new(1, 0, 0)
		walkVelocity.SecondaryTangentAxis = Vector3.new(0, 0, 1)
		walkVelocity.MaxPlanarAxesForce = Vector2.new(30000, 30000)
		walkVelocity.PlaneVelocity = Vector2.zero
		walkVelocity.Parent = rootPart
	end
	
	currentUp = rootPart.CFrame.UpVector
	lastUp = currentUp
	
	local initialForward = rootPart.CFrame.LookVector - (currentUp * rootPart.CFrame.LookVector:Dot(currentUp))
	if initialForward.Magnitude > 0.01 then
		camForward = initialForward.Unit
	else
		camForward = Vector3.new(0, 0, -1)
	end

	camera.CameraType = Enum.CameraType.Scriptable
	smoothedFocus = rootPart.Position + (currentUp * 2.5)

	applyMouseMode()

	task.spawn(loadAnimations, char)
end

local function onCharacterRemoving()
	character = nil
	rootPart = nil
	humanoid = nil
	animator = nil
	isDead = false
	gravityAttachment = nil
	gravityForce = nil
	alignOrientation = nil
	walkVelocity = nil
	runTrack = nil
	idleTrack = nil
	jumpTrack = nil
	fallingTrack = nil
	currentAnim = "None"
	smoothedFocus = nil
end

player.CharacterAdded:Connect(setupCharacter)
player.CharacterRemoving:Connect(onCharacterRemoving)
if player.Character then
	setupCharacter(player.Character)
end

setupReticle()

userInputService.InputBegan:Connect(function(input, _processed)
	
	if input.KeyCode == Enum.KeyCode.N then
		isFreeCursorMode = not isFreeCursorMode
		isRightClickDown = false
		applyMouseMode()
		return
	end

	if isFreeCursorMode then
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			isRightClickDown = true
			applyMouseMode()
		end
	else
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
			if userInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
				applyMouseMode()
			end
		end
	end
end)

userInputService.InputEnded:Connect(function(input, _processed)
	if isFreeCursorMode then
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			isRightClickDown = false
			applyMouseMode()
		end
	end
end)

userInputService.InputChanged:Connect(function(input, _processed)
	
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		if isFreeCursorMode then
			if isRightClickDown then
				dragDeltaX += input.Delta.X
				dragDeltaY += input.Delta.Y
			end
		end
	elseif input.UserInputType == Enum.UserInputType.MouseWheel then
		camDistance = math.clamp(camDistance - (input.Position.Z * 2.5), 5, 45)
	end
end)

userInputService.JumpRequest:Connect(function()
	if rootPart and isGrounded and not jumpCooldown then
		jumpCooldown = true
		playAnim("Jump")

		local jumpMult = (player:GetAttribute("JumpMultiplier") :: number?) or 1.0
		local effectiveJump = JUMP_POWER * jumpMult

		local currentVel = rootPart.AssemblyLinearVelocity
		local normalSpeed = currentVel:Dot(currentUp)
		if normalSpeed < 0 then
			rootPart.AssemblyLinearVelocity = currentVel + (currentUp * normalSpeed) + (currentUp * effectiveJump)
		else
			rootPart.AssemblyLinearVelocity = currentVel + (currentUp * effectiveJump)
		end
		
		task.delay(0.25, function()
			jumpCooldown = false
		end)
	end
end)

local damageTick = 0

runService.PreSimulation:Connect(function(dt: number)
	if not character or not rootPart or not humanoid or not gravityForce or not alignOrientation or not walkVelocity then
		return
	end
	
	if isDead then
		gravityForce.Force = Vector3.zero
		alignOrientation.Enabled = false
		walkVelocity.PlaneVelocity = Vector2.zero
		walkVelocity.MaxPlanarAxesForce = Vector2.zero
		return
	end
	
	if humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
	if humanoid.EvaluateStateMachine then
		humanoid.EvaluateStateMachine = false
	end
	
	local isInIntermission = GameCore:GetAttribute("IntermissionActive") == true
	local direction, magnitude
	if isInIntermission then
		direction = Vector3.new(0, -1, 0)
		magnitude = 78.5
	elseif isGrounded then
		direction, magnitude = gravityPhysics.CalculateGroundGravity(rootPart.Position)
	else
		direction, magnitude = gravityPhysics.CalculateGravity(rootPart.Position)
	end
	if magnitude > 0.05 then
		damageTick = 0
		gravityForce.Force = magnitude * rootPart.AssemblyMass * direction
		currentUp = currentUp:Lerp(-direction, math.clamp(dt * 15, 0, 1)).Unit
		alignOrientation.Enabled = true
	else
		damageTick += dt
		if damageTick > 1 then
			humanoid:TakeDamage(damageTick * dt)
		end
		gravityForce.Force = Vector3.zero
		alignOrientation.Enabled = false
	end
	
	local rayParams = RaycastParams.new()
	rayParams.FilterDescendantsInstances = {character}
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local rayDist = 6.0
	local hit = workspace:Raycast(rootPart.Position, direction * HOVER_HEIGHT * 2.5, rayParams)
	local hitDist = hit and hit.Distance or 999
	local currentlyGrounded = (hit ~= nil and hitDist <= HOVER_HEIGHT + 0.4)
	
	local currentVel = rootPart.AssemblyLinearVelocity
	local vNormal = currentVel:Dot(currentUp)

	if hit then
		if currentlyGrounded then
			isGrounded = true
			
			if not jumpCooldown and math.abs(vNormal) > 0.01 then
				rootPart.AssemblyLinearVelocity = currentVel - (currentUp * vNormal)
			end
		
			local heightErr = HOVER_HEIGHT - hitDist
			if not jumpCooldown and math.abs(heightErr) > 0.02 then
				local correction = math.clamp(heightErr * math.clamp(dt * 15, 0, 0.4), -0.3, 0.3)
				rootPart.CFrame = rootPart.CFrame + (currentUp * correction)
			end
		else
			if vNormal < -15 and hitDist <= HOVER_HEIGHT + 1.5 then
				rootPart.AssemblyLinearVelocity = currentVel - (currentUp * (vNormal * 0.75))
			end
			isGrounded = false
		end
	else
		isGrounded = false
	end
	
	local dot = math.clamp(lastUp:Dot(currentUp), -1, 1)
	if dot < 0.999999 and dot > -0.999999 then
		local axis = lastUp:Cross(currentUp)
		local mag = axis.Magnitude
		if mag > 1e-6 then
			local angle = math.atan2(mag, dot)
			local transportRot = CFrame.fromAxisAngle(axis.Unit, angle)
			camForward = (transportRot * camForward).Unit
		end
	end
	lastUp = currentUp

	-- Keep camForward strictly orthogonal to currentUp
	camForward = (camForward - (currentUp * camForward:Dot(currentUp))).Unit
	local camRight = camForward:Cross(currentUp).Unit

	-- 5. WASD Movement Input (paused during ForceFreeCursor / Intermission)
	local moveInput = Vector3.zero
	if userInputService:IsKeyDown(Enum.KeyCode.W) or userInputService:IsKeyDown(Enum.KeyCode.Up) then
		moveInput += Vector3.new(0, 0, -1)
	end
	if userInputService:IsKeyDown(Enum.KeyCode.S) or userInputService:IsKeyDown(Enum.KeyCode.Down) then
		moveInput += Vector3.new(0, 0, 1)
	end
	if userInputService:IsKeyDown(Enum.KeyCode.A) or userInputService:IsKeyDown(Enum.KeyCode.Left) then
		moveInput += Vector3.new(-1, 0, 0)
	end
	if userInputService:IsKeyDown(Enum.KeyCode.D) or userInputService:IsKeyDown(Enum.KeyCode.Right) then
		moveInput += Vector3.new(1, 0, 0)
	end
	
	moveInput = moveInput.Unit

	local isSprinting = userInputService:IsKeyDown(Enum.KeyCode.LeftShift)
	local speedMult = (player:GetAttribute("SpeedMultiplier") :: number?) or 1.0
	local speed = (isSprinting and SPRINT_SPEED or WALK_SPEED) * speedMult

	-- LinearVelocity Tangent Axes
	walkVelocity.PrimaryTangentAxis = camForward
	walkVelocity.SecondaryTangentAxis = camRight

	local targetFacing = camForward

	if isGrounded then
		walkVelocity.MaxPlanarAxesForce = Vector2.new(30000, 30000)
		if moveInput.Magnitude > 0.05 then
			walkVelocity.PlaneVelocity = Vector2.new(-moveInput.Z * speed, moveInput.X * speed)
			playAnim("Run")

			local moveDir = (camForward * (-moveInput.Z)) + (camRight * moveInput.X)
			if moveDir.Magnitude > 0.01 then
				targetFacing = moveDir.Unit
			end
		else
			walkVelocity.PlaneVelocity = Vector2.zero
			if not jumpCooldown then
				playAnim("Idle")
			end
			targetFacing = camForward
		end
	else
		playAnim("Falling")
		if moveInput.Magnitude > 0.05 then
			walkVelocity.MaxPlanarAxesForce = Vector2.new(8000, 8000)
			walkVelocity.PlaneVelocity = Vector2.new(-moveInput.Z * speed, moveInput.X * speed)
			local moveDir = (camForward * (-moveInput.Z)) + (camRight * moveInput.X)
			if moveDir.Magnitude > 0.01 then
				targetFacing = moveDir.Unit
			end
		else
			walkVelocity.MaxPlanarAxesForce = Vector2.zero
			targetFacing = camForward
		end
	end
	
	local targetCF = CFrame.lookAt(Vector3.zero, targetFacing, currentUp)
	alignOrientation.CFrame = targetCF
end)

local smoothUp = currentUp :: Vector3
local smoothPos = nil

runService.RenderStepped:Connect(function(dt: number)
	if not character or not rootPart or not camera then return end

	camera.CameraType = Enum.CameraType.Scriptable
	
	local totalDeltaX = 0
	local totalDeltaY = 0

	if not isFreeCursorMode then
		local mouseDelta = userInputService:GetMouseDelta()
		totalDeltaX = mouseDelta.X
		totalDeltaY = mouseDelta.Y
	else
		if isRightClickDown then
			local mouseDelta = userInputService:GetMouseDelta()
			totalDeltaX = mouseDelta.X + dragDeltaX
			totalDeltaY = mouseDelta.Y + dragDeltaY
		end
		dragDeltaX = 0
		dragDeltaY = 0
	end

	if not smoothUp then
		smoothUp = currentUp
	elseif isGrounded then
		smoothUp = smoothUp:Lerp(currentUp, 0.15)
	else
		smoothUp = smoothUp:Lerp(currentUp, 0.05)
	end

	if totalDeltaX ~= 0 or totalDeltaY ~= 0 then
		local dX = totalDeltaX * MOUSE_SENSITIVITY
		local dY = totalDeltaY * MOUSE_SENSITIVITY

		local yawRot = CFrame.fromAxisAngle(smoothUp, -dX)
		camForward = (yawRot * camForward).Unit

		camPitch = math.clamp(camPitch - dY, math.rad(-85), math.rad(85))
	end

	local rawFocus = rootPart.Position + (smoothUp * 2.5)
	if not smoothedFocus then
		smoothedFocus = rawFocus
	elseif isGrounded then
		smoothedFocus = smoothedFocus:Lerp(rawFocus, 0.4)
	else
		smoothedFocus = smoothedFocus:Lerp(rawFocus, 0.2)
	end

	local camFocus = smoothedFocus :: Vector3
	local camRight = camForward:Cross(smoothUp).Unit
	
	local pitchRot = CFrame.fromAxisAngle(camRight, camPitch)
	local viewVector = (pitchRot * camForward).Unit

	local camPos = camFocus - (viewVector * camDistance)

	if not smoothPos then
		smoothPos = camPos :: Vector3
	elseif isGrounded then
		smoothPos = smoothPos:Lerp(camPos, 0.14)
	else
		smoothPos = smoothPos:Lerp(camPos, 0.08)
	end

	camera.CFrame = CFrame.lookAt(smoothPos, camFocus, smoothUp)
end)