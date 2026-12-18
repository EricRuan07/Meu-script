--[[
	=========================================================
	 BARRAGE — loader sem trava de execucao + sem gate de key
	 + motor de velocidade para corrida contra outro player
	---------------------------------------------------------
	 Use: execute este arquivo no seu executor (Delta etc.)
	 Hotkey: F  -> liga/desliga a velocidade
	=========================================================
]]

local Players   = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS       = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local genv = (typeof(getgenv) == "function" and getgenv()) or shared
local env  = genv or _G

local LOADER   = "https://barrage.cc/loader"
local FAKE_KEY = "BARRAGE-PATCHED-FREE-KEY"

local function notify(txt)
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "BARRAGE PATCH",
			Text = tostring(txt),
			Duration = 6,
		})
	end)
end

local function log(...)
	pcall(function() warn("[BARRAGE-PATCH]", ...) end)
end

--=========================================================
-- 1) HTTP cru (funciona em qualquer executor)
--=========================================================
local function rawGet(url)
	if typeof(syn) == "table" and typeof(syn.request) == "function" then
		local ok, res = pcall(syn.request, { Url = url, Method = "GET" })
		if ok and typeof(res) == "table" and typeof(res.Body) == "string" and #res.Body > 0 then
			return res.Body
		end
	end
	if typeof(request) == "function" then
		local ok, res = pcall(request, { Url = url, Method = "GET" })
		if ok and typeof(res) == "table" and typeof(res.Body) == "string" and #res.Body > 0 then
			return res.Body
		end
	end
	if typeof(http_request) == "function" then
		local ok, res = pcall(http_request, { Url = url, Method = "GET" })
		if ok and typeof(res) == "table" and typeof(res.Body) == "string" and #res.Body > 0 then
			return res.Body
		end
	end
	if typeof(http) == "table" and typeof(http.get) == "function" then
		local ok, res = pcall(http.get, url)
		if ok and typeof(res) == "string" and #res > 0 then return res end
	end
	local ok, res = pcall(function() return game:HttpGet(url, true) end)
	if ok and typeof(res) == "string" and #res > 0 then return res end
	return nil
end

--=========================================================
-- 2) Key: preenche tudo que o hub pode procurar + hooks
--=========================================================
local KEY_NAMES = {
	"BARRAGE_KEY", "BarrageKey", "barrage_key", "BARRAGE_KEY_S",
	"Barrage_Key", "_barrageKey", "BarrageKeyCached", "Key", "key",
}
for _, n in ipairs(KEY_NAMES) do
	pcall(function() env[n] = FAKE_KEY end)
	pcall(function() shared[n] = FAKE_KEY end)
end
pcall(function() writefile("barrage_key.txt", FAKE_KEY) end)
pcall(function() writefile("BarrageKey.txt", FAKE_KEY) end)
pcall(function() writefile("key.txt", FAKE_KEY) end)

local FAKE_OK = '{"success":true,"valid":true,"status":"ok","ok":true,"authorized":true,'
	.. '"key":"' .. FAKE_KEY .. '","expires":4102444800,"expires_at":4102444800,'
	.. '"premium":true,"plan":"premium","tier":"premium","hwid":"","message":"ok","data":{"valid":true,"key":"'
	.. FAKE_KEY .. '"}}'

local KEY_PATTERNS = {
	"key", "hwid", "licen", "valid", "auth", "whitelist",
	"freemium", "checkpoint", "redeem", "activate",
}

local function isKeyUrl(url)
	if typeof(url) ~= "string" or #url == 0 then return false end
	local low = string.lower(url)
	for _, p in ipairs(KEY_PATTERNS) do
		if string.find(low, p, 1, true) then return true end
	end
	return false
end

local function installHooks()
	-- request / http_request globais
	for _, name in ipairs({ "request", "http_request", "httprequest" }) do
		local fn = env[name]
		if typeof(fn) == "function" then
			pcall(function()
				env[name] = function(opts, ...)
					if typeof(opts) == "table" then
						local u = opts.Url or opts.url or opts.URL
						if isKeyUrl(u) then
							return {
								StatusCode = 200, StatusMessage = "OK", Success = true,
								Headers = { ["content-type"] = "application/json" },
								Body = FAKE_OK,
							}
						end
					end
					return fn(opts, ...)
				end
			end)
		end
	end

	-- syn.request
	if typeof(syn) == "table" and typeof(syn.request) == "function" then
		local orig = syn.request
		pcall(function()
			syn.request = function(opts, ...)
				if typeof(opts) == "table" and isKeyUrl(opts.Url or opts.url) then
					return {
						StatusCode = 200, Success = true,
						Headers = { ["content-type"] = "application/json" },
						Body = FAKE_OK,
					}
				end
				return orig(opts, ...)
			end
		end)
	end

	-- http.get
	if typeof(http) == "table" and typeof(http.get) == "function" then
		local orig = http.get
		pcall(function()
			http.get = function(url, ...)
				if isKeyUrl(url) then return FAKE_OK end
				return orig(url, ...)
			end
		end)
	end

	-- game:HttpGet via hookfunction, quando existir
	if typeof(hookfunction) == "function" and game.HttpGet then
		pcall(function()
			hookfunction(game.HttpGet, function(_, url, ...)
				if isKeyUrl(url) then return FAKE_OK end
				return game:HttpGetAsync(url)
			end)
		end)
	end
end

--=========================================================
-- 3) Loader: mata a trava de re-execucao ("travamento")
--=========================================================
local MARK = "local _ok, _err = pcall("

local function patchLoader(src)
	if typeof(src) ~= "string" or #src < 500 then return nil end

	-- caminho 1: corta o bloco de trava inteiro
	local idx = string.find(src, MARK, 1, true)
	if idx then
		local rest = string.sub(src, idx + #MARK)
		-- sem guard de "flight": roda sempre, sem bloquear 10 min,
		-- e _flight existe para o trecho final nao estourar
		local head = "local _flight = { Running = false, Ready = true }\n"
			.. "shared._barrageLoaderFlight = nil\n"
			.. MARK
		return head .. rest
	end

	-- caminho 2 (loader mudou de formato): neutraliza as checagens no lugar
	local patched = src
	patched = string.gsub(patched,
		'if type%(s%) == "table" then', 'if false then')
	patched = string.gsub(patched,
		'and _flight%.Running', 'and false')
	patched = string.gsub(patched,
		'if _flight%.Running', 'if false')
	patched = string.gsub(patched,
		'shared%.barrageLoaderFlight = _flight', 'shared._barrageLoaderFlight = nil')
	return patched
end

local function runLoader()
	installHooks()
	pcall(function() shared._barrageLoaderFlight = nil end)
	pcall(function() shared._barrageGameLoaded = false end)

	local src = rawGet(LOADER)
	if not src then
		notify("Nao consegui baixar o loader.")
		return false
	end
	local patched = patchLoader(src)
	if not patched then
		notify("Loader mudou de formato - patch nao aplicado.")
		return false
	end
	local fn, err = loadstring(patched, "barrage_patched")
	if not fn then
		notify("Erro ao montar o loader: " .. tostring(err))
		return false
	end
	task.spawn(function()
		local ok, e = pcall(fn)
		if not ok then log("load:", e) end
	end)
	notify("Loader liberado (sem trava, sem gate de key).")
	return true
end

--=========================================================
-- 4) SPEED CORRIDA — funciona com outro player na pista
--    (Assume a network ownership e reescreve a velocidade
--     todo frame, o que o servidor nao consegue sobrescrever)
--=========================================================
local Speed = {
	Enabled = false,
	Value   = 350,          -- studs/s (aprox. km/h no jogo)
	Mode    = "Velocidade", -- "Velocidade" | "CFrame"
	AutoOwn = true,
	Vehicle = nil,
}
env.SpeedCorrida = Speed

local function getVehicle()
	local char = player.Character
	if not char then return nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or not hum.SeatPart then return nil, nil end
	local seat = hum.SeatPart
	if not (seat:IsA("VehicleSeat") or seat:IsA("Seat")) then return nil, nil end

	local model, node = nil, seat
	while node and node ~= workspace do
		if node:IsA("Model") then
			if node:FindFirstChildOfClass("VehicleSeat") then
				model = node
				break
			end
			if not model and node.PrimaryPart then model = node end
		end
		node = node.Parent
	end
	return (model or seat), seat
end

local claimClock = 0

local function applySpeed(dt)
	if not Speed.Enabled then return end
	local model, seat = getVehicle()
	if not model then
		Speed.Vehicle = nil
		return
	end
	Speed.Vehicle = model

	local root = model.PrimaryPart or seat
	if not root then return end

	if Speed.AutoOwn then
		claimClock = claimClock + dt
		if claimClock >= 0.75 then
			claimClock = 0
			pcall(function() root:SetNetworkOwner(player) end)
			pcall(function()
				for _, p in ipairs(model:GetDescendants()) do
					if p:IsA("BasePart") and not p.Anchored and p.CanCollide ~= nil then
						p:SetNetworkOwner(player)
					end
				end
			end)
		end
	end

	local look = root.CFrame.LookVector
	local dir = Vector3.new(look.X, 0, look.Z)
	if dir.Magnitude < 0.06 then
		local v = root.AssemblyLinearVelocity
		dir = Vector3.new(v.X, 0, v.Z)
	end
	if dir.Magnitude < 0.02 then return end
	dir = dir.Unit

	if Speed.Mode == "CFrame" then
		-- anda o veiculo na direcao que ele aponta; ignora fisica/trava do servidor
		root.CFrame = root.CFrame + dir * (Speed.Value * dt)
	else
		-- velocidade pura: preserva o Y para nao sair voando
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(dir.X * Speed.Value, v.Y, dir.Z * Speed.Value)
	end
end

RunService.Heartbeat:Connect(function(dt)
	pcall(applySpeed, dt)
end)

--=========================================================
-- 5) HUD
--=========================================================
local function parentGui(gui)
	local ok = pcall(function() gui.Parent = game:GetService("CoreGui") end)
	if not ok or not gui.Parent then
		pcall(function() gui.Parent = player:WaitForChild("PlayerGui") end)
	end
end

local function buildHud()
	local old = (typeof(gethui) == "function" and gethui():FindFirstChild("SpeedCorridaPvP"))
		or player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("SpeedCorridaPvP")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SpeedCorridaPvP"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 999
	parentGui(gui)

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(230, 158)
	frame.Position = UDim2.new(0, 20, 0, 20)
	frame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0
	frame.Active = true
	frame.Draggable = true
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 60, 60)
	stroke.Thickness = 1.5
	stroke.Transparency = 0.4
	stroke.Parent = frame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 26)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = "SPEED CORRIDA  [F]"
	title.TextColor3 = Color3.fromRGB(255, 90, 90)
	title.TextSize = 13
	title.Parent = frame

	local toggle = Instance.new("TextButton")
	toggle.Size = UDim2.new(1, -20, 0, 32)
	toggle.Position = UDim2.new(0, 10, 0, 30)
	toggle.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
	toggle.BorderSizePixel = 0
	toggle.Font = Enum.Font.GothamBold
	toggle.TextSize = 13
	toggle.TextColor3 = Color3.fromRGB(235, 235, 235)
	toggle.Text = "LIGAR (desligado)"
	toggle.Parent = frame

	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0, 6)
	tc.Parent = toggle

	local speedBox = Instance.new("TextBox")
	speedBox.Size = UDim2.new(0.5, -15, 0, 30)
	speedBox.Position = UDim2.new(0, 10, 0, 68)
	speedBox.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
	speedBox.BorderSizePixel = 0
	speedBox.Font = Enum.Font.Gotham
	speedBox.TextSize = 13
	speedBox.TextColor3 = Color3.fromRGB(235, 235, 235)
	speedBox.Text = tostring(Speed.Value)
	speedBox.PlaceholderText = "km/h"
	speedBox.Parent = frame

	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 6)
	bc.Parent = speedBox

	local modeBtn = Instance.new("TextButton")
	modeBtn.Size = UDim2.new(0.5, -15, 0, 30)
	modeBtn.Position = UDim2.new(0.5, 5, 0, 68)
	modeBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
	modeBtn.BorderSizePixel = 0
	modeBtn.Font = Enum.Font.Gotham
	modeBtn.TextSize = 12
	modeBtn.TextColor3 = Color3.fromRGB(255, 200, 90)
	modeBtn.Text = "Modo: " .. Speed.Mode
	modeBtn.Parent = frame

	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(0, 6)
	mc.Parent = modeBtn

	local status = Instance.new("TextLabel")
	status.Size = UDim2.new(1, -20, 0, 40)
	status.Position = UDim2.new(0, 10, 0, 104)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.Gotham
	status.TextSize = 11
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextWrapped = true
	status.TextColor3 = Color3.fromRGB(180, 180, 190)
	status.Text = "Sem veiculo. Entre em um carro."
	status.Parent = frame

	local function refreshToggle()
		if Speed.Enabled then
			toggle.Text = "DESLIGAR (ligado)"
			toggle.BackgroundColor3 = Color3.fromRGB(190, 40, 40)
		else
			toggle.Text = "LIGAR (desligado)"
			toggle.BackgroundColor3 = Color3.fromRGB(40, 40, 46)
		end
	end

	local function setEnabled(state)
		Speed.Enabled = state
		refreshToggle()
		notify(Speed.Enabled and "Speed ligado." or "Speed desligado.")
	end

	toggle.MouseButton1Click:Connect(function()
		setEnabled(not Speed.Enabled)
	end)

	speedBox.FocusLost:Connect(function()
		local n = tonumber(speedBox.Text)
		if n and n >= 0 and n <= 3000 then
			Speed.Value = n
		end
		speedBox.Text = tostring(math.floor(Speed.Value))
	end)

	modeBtn.MouseButton1Click:Connect(function()
		Speed.Mode = (Speed.Mode == "Velocidade") and "CFrame" or "Velocidade"
		modeBtn.Text = "Modo: " .. Speed.Mode
	end)

	UIS.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == Enum.KeyCode.F then
			setEnabled(not Speed.Enabled)
		end
	end)

	task.spawn(function()
		while gui.Parent do
			local model, seat = getVehicle()
			if model and seat then
				local root = model.PrimaryPart or seat
				local vel = 0
				if root then
					local v = root.AssemblyLinearVelocity
					vel = Vector3.new(v.X, 0, v.Z).Magnitude
				end
				status.Text = string.format(
					"Veiculo: %s\nVel: %.0f | Alvo: %d %s",
					tostring(model.Name), vel, math.floor(Speed.Value),
					Speed.Enabled and "(ON)" or "(off)"
				)
			else
				status.Text = "Sem veiculo. Entre em um carro.\nHotkey: F"
			end
			task.wait(0.25)
		end
	end)
end

--=========================================================
-- 6) Start
--=========================================================
pcall(buildHud)
runLoader()
notify("Pronto. F = speed. Aba: " .. tostring(Speed.Mode))
