-- Client: builds the whole game as a 2D GUI, handles drag-and-drop for mouse
-- and touch, and animates placements and line clears.
-- Game rules live in ReplicatedStorage.Shared.GridLogic.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GridLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GridLogic"))
local SubmitScore = ReplicatedStorage:WaitForChild("SubmitScore") :: RemoteEvent
local GetBestScore = ReplicatedStorage:WaitForChild("GetBestScore") :: RemoteFunction

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

------------------------------------------------------------------------------
-- Look
------------------------------------------------------------------------------

local COLORS = {
	background = Color3.fromRGB(24, 28, 38),
	board = Color3.fromRGB(36, 42, 58),
	empty = Color3.fromRGB(50, 58, 78),
	text = Color3.fromRGB(240, 242, 248),
	subtext = Color3.fromRGB(150, 160, 185),
	accent = Color3.fromRGB(255, 196, 70),
}
local PALETTE = {
	Color3.fromRGB(239, 83, 80), -- red
	Color3.fromRGB(255, 167, 38), -- orange
	Color3.fromRGB(253, 216, 53), -- yellow
	Color3.fromRGB(102, 187, 106), -- green
	Color3.fromRGB(38, 198, 218), -- cyan
	Color3.fromRGB(92, 107, 192), -- indigo
	Color3.fromRGB(171, 71, 188), -- purple
}
local FONT = Enum.Font.GothamBold

local SIZE = GridLogic.SIZE
local TRAY_SCALE = 0.55 -- tray pieces are drawn smaller than board cells

------------------------------------------------------------------------------
-- State
------------------------------------------------------------------------------

local state = GridLogic.newGame()
local bestScore = 0
local lastSubmit = 0


------------------------------------------------------------------------------
-- GUI objects (rebuilt when the screen size changes)
------------------------------------------------------------------------------

local backdropGui = Instance.new("ScreenGui")
backdropGui.Name = "GridPuzzleBackdrop"
backdropGui.IgnoreGuiInset = true
backdropGui.ResetOnSpawn = false
backdropGui.DisplayOrder = 0
backdropGui.Parent = playerGui

local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = COLORS.background
backdrop.BorderSizePixel = 0
backdrop.Parent = backdropGui

local gui = Instance.new("ScreenGui")
gui.Name = "GridPuzzle"
gui.IgnoreGuiInset = false
gui.ResetOnSpawn = false
gui.DisplayOrder = 1
gui.Parent = playerGui

local root: Frame
local boardFrame: Frame
local boardCells: { { Frame } } = {}
local slotButtons: { TextButton } = {}
local scoreLabel: TextLabel
local bestLabel: TextLabel
local overlay: Frame?

local cell = 40 -- board cell pitch in pixels
local gap = 3
local boardPad = 6

------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function makeBlock(parent: Instance, px: number, py: number, size: number, color: Color3): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.Position = UDim2.fromOffset(px, py)
	f.Size = UDim2.fromOffset(size, size)
	f.BackgroundColor3 = color
	corner(f, math.max(2, math.floor(size * 0.18)))
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200))
	g.Parent = f
	f.Parent = parent
	return f
end

local function label(parent: Instance, text: string, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.Parent = parent
	return l
end

local function cellPos(x: number, y: number): (number, number)
	return boardPad + (x - 1) * cell + gap / 2, boardPad + (y - 1) * cell + gap / 2
end

-- Draws a shape's blocks inside `container`, sized blockPitch per cell.
local function drawShape(container: Instance, shape, color: Color3, blockPitch: number, blockGap: number)
	for _, c in shape.cells do
		makeBlock(container, c.x * blockPitch + blockGap / 2, c.y * blockPitch + blockGap / 2, blockPitch - blockGap, color)
	end
end

------------------------------------------------------------------------------
-- Rendering
------------------------------------------------------------------------------

local function updateScore()
	if state.score > bestScore then
		bestScore = state.score
	end
	scoreLabel.Text = tostring(state.score)
	bestLabel.Text = "Kỷ lục: " .. tostring(bestScore)
end

-- preview: { shape, gx, gy, color } shown as a ghost, with the lines it would
-- clear highlighted.
local function renderBoard(preview)
	local ghost: { [number]: boolean } = {}
	local hotRows: { [number]: boolean } = {}
	local hotCols: { [number]: boolean } = {}
	if preview then
		for _, c in preview.shape.cells do
			ghost[(preview.gy + c.y) * 100 + preview.gx + c.x] = true
		end
		local rows, cols = GridLogic.previewClears(state.board, preview.shape, preview.gx, preview.gy)
		for _, r in rows do
			hotRows[r] = true
		end
		for _, c in cols do
			hotCols[c] = true
		end
	end

	for y = 1, SIZE do
		for x = 1, SIZE do
			local f = boardCells[y][x]
			local v = state.board[y][x]
			local hot = hotRows[y] or hotCols[x]
			if ghost[y * 100 + x] then
				f.BackgroundColor3 = PALETTE[preview.color]
				f.BackgroundTransparency = if hot then 0 else 0.45
			elseif v ~= 0 then
				f.BackgroundColor3 = if hot then PALETTE[preview.color] else PALETTE[v]
				f.BackgroundTransparency = 0
			else
				f.BackgroundColor3 = COLORS.empty
				f.BackgroundTransparency = 0
			end
		end
	end
end

local function renderTray()
	local tcell = cell * TRAY_SCALE
	for i, slot in slotButtons do
		slot:ClearAllChildren()
		local piece = state.pieces[i]
		if piece then
			local holder = Instance.new("Frame")
			holder.Name = "Piece"
			holder.BackgroundTransparency = 1
			holder.AnchorPoint = Vector2.new(0.5, 0.5)
			holder.Position = UDim2.fromScale(0.5, 0.5)
			holder.Size = UDim2.fromOffset(piece.shape.w * tcell, piece.shape.h * tcell)
			holder.Parent = slot
			drawShape(holder, piece.shape, PALETTE[piece.color], tcell, math.max(2, gap * TRAY_SCALE))
			if not GridLogic.canPlaceAnywhere(state.board, piece.shape) then
				for _, b in holder:GetChildren() do
					if b:IsA("Frame") then
						b.BackgroundTransparency = 0.7
					end
				end
			end
		end
	end
end

local function floatText(text: string, color: Color3, yOffset: number)
	local l = label(root, text, math.floor(cell * 0.75), color)
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = UDim2.fromOffset(cell * 8, cell)
	l.Position = UDim2.fromOffset(
		boardFrame.AbsolutePosition.X - root.AbsolutePosition.X + boardFrame.AbsoluteSize.X / 2,
		boardFrame.AbsolutePosition.Y - root.AbsolutePosition.Y + boardFrame.AbsoluteSize.Y / 2 + yOffset
	)
	l.ZIndex = 20
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.4
	stroke.Parent = l
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(l, info, {
		Position = l.Position - UDim2.fromOffset(0, cell * 1.5),
		TextTransparency = 1,
	}):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	task.delay(1, function()
		l:Destroy()
	end)
end

-- Cleared blocks shrink away one after another from the placed piece outward.
local function animateClear(cleared: { { x: number, y: number, color: number } }, ox: number, oy: number)
	for _, c in cleared do
		local px, py = cellPos(c.x, c.y)
		local size = cell - gap
		local f = makeBlock(boardFrame, px + size / 2, py + size / 2, size, PALETTE[c.color])
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.ZIndex = 5
		local delay = 0.03 * (math.abs(c.x - ox) + math.abs(c.y - oy))
		TweenService:Create(
			f,
			TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In, 0, false, delay),
			{ Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 0.6 }
		):Play()
		task.delay(0.3 + delay, function()
			f:Destroy()
		end)
	end
end

local function popCells(cells: { { x: number, y: number } })
	for _, c in cells do
		local f = boardCells[c.y][c.x]
		local px, py = cellPos(c.x, c.y)
		local size = cell - gap
		f.Size = UDim2.fromOffset(size * 0.8, size * 0.8)
		f.Position = UDim2.fromOffset(px + size * 0.1, py + size * 0.1)
		TweenService:Create(f, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(size, size),
			Position = UDim2.fromOffset(px, py),
		}):Play()
	end
end

------------------------------------------------------------------------------
-- Game over / restart
------------------------------------------------------------------------------

local function submitScore(force: boolean)
	if force or os.clock() - lastSubmit > 5 then
		lastSubmit = os.clock()
		SubmitScore:FireServer(state.score)
	end
end

local showGameOver -- forward declaration

local function restart()
	if overlay then
		overlay:Destroy()
		overlay = nil
	end
	state = GridLogic.newGame()
	renderBoard(nil)
	renderTray()
	updateScore()
end

function showGameOver()
	if overlay then
		return
	end
	submitScore(true)
	local o = Instance.new("Frame")
	o.Size = UDim2.fromScale(1, 1)
	o.BackgroundColor3 = Color3.new(0, 0, 0)
	o.BackgroundTransparency = 1
	o.ZIndex = 30
	o.Parent = root
	overlay = o
	TweenService:Create(o, TweenInfo.new(0.4), { BackgroundTransparency = 0.35 }):Play()

	local title = label(o, "Hết chỗ đặt!", math.floor(cell * 0.9), COLORS.text)
	title.Size = UDim2.new(1, 0, 0, cell * 1.2)
	title.Position = UDim2.new(0, 0, 0.32, 0)
	title.ZIndex = 31

	local scoreText = label(o, "Điểm: " .. state.score, math.floor(cell * 0.6), COLORS.accent)
	scoreText.Size = UDim2.new(1, 0, 0, cell)
	scoreText.Position = UDim2.new(0, 0, 0.32, cell * 1.3)
	scoreText.ZIndex = 31

	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(0.5, 0)
	btn.Size = UDim2.fromOffset(cell * 4, cell * 1.2)
	btn.Position = UDim2.new(0.5, 0, 0.32, cell * 2.8)
	btn.BackgroundColor3 = PALETTE[4]
	btn.Font = FONT
	btn.Text = "Chơi lại"
	btn.TextSize = math.floor(cell * 0.55)
	btn.TextColor3 = COLORS.text
	btn.AutoButtonColor = true
	btn.ZIndex = 31
	corner(btn, math.floor(cell * 0.3))
	btn.Parent = o
	btn.Activated:Connect(restart)
end

------------------------------------------------------------------------------
-- Dragging
------------------------------------------------------------------------------

local drag: {
	index: number,
	input: InputObject,
	frame: Frame,
	lift: number,
	gx: number?,
	gy: number?,
}? = nil

local function boardTarget(pointer: Vector2, piece): (number?, number?)
	-- Top-left corner of the dragged piece in absolute coordinates.
	local w, h = piece.shape.w * cell, piece.shape.h * cell
	local topLeft = pointer - Vector2.new(w / 2, h / 2 + drag.lift)
	local origin = boardFrame.AbsolutePosition + Vector2.new(boardPad, boardPad)
	local gx = math.floor((topLeft.X - origin.X) / cell + 0.5) + 1
	local gy = math.floor((topLeft.Y - origin.Y) / cell + 0.5) + 1
	if GridLogic.canPlace(state.board, piece.shape, gx, gy) then
		return gx, gy
	end
	return nil, nil
end

local function moveDrag(pointer: Vector2)
	local d = drag
	if not d then
		return
	end
	local piece = state.pieces[d.index]
	local w, h = piece.shape.w * cell, piece.shape.h * cell
	local rel = pointer - root.AbsolutePosition
	d.frame.Position = UDim2.fromOffset(rel.X - w / 2, rel.Y - h / 2 - d.lift)

	local gx, gy = boardTarget(pointer, piece)
	if gx ~= d.gx or gy ~= d.gy then
		d.gx, d.gy = gx, gy
		if gx then
			renderBoard({ shape = piece.shape, gx = gx, gy = gy, color = piece.color })
		else
			renderBoard(nil)
		end
	end
end

local function startDrag(index: number, input: InputObject)
	if drag or overlay or not state.pieces[index] then
		return
	end
	local piece = state.pieces[index]
	local f = Instance.new("Frame")
	f.Name = "Dragging"
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(piece.shape.w * cell, piece.shape.h * cell)
	f.ZIndex = 10
	f.Parent = root
	drawShape(f, piece.shape, PALETTE[piece.color], cell, gap)
	for _, b in f:GetChildren() do
		if b:IsA("Frame") then
			b.ZIndex = 10
		end
	end

	local piecePreview = slotButtons[index]:FindFirstChild("Piece")
	if piecePreview then
		(piecePreview :: Frame).Visible = false
	end

	-- On touch, lift the piece above the finger so it stays visible.
	local isTouch = input.UserInputType == Enum.UserInputType.Touch
	drag = {
		index = index,
		input = input,
		frame = f,
		lift = if isTouch then cell * 2 else 0,
		gx = nil,
		gy = nil,
	}
	moveDrag(Vector2.new(input.Position.X, input.Position.Y))
end

local function endDrag()
	local d = drag
	if not d then
		return
	end
	drag = nil
	d.frame:Destroy()

	local index, gx, gy = d.index, d.gx, d.gy
	local piece = state.pieces[index]
	if not (gx and gy and piece) then
		renderBoard(nil)
		renderTray()
		return
	end

	-- Remember colours before the board changes, for the clear animation.
	local before = {}
	for y = 1, SIZE do
		before[y] = table.clone(state.board[y])
	end

	local result = GridLogic.play(state, index, gx, gy)
	if not result then
		renderBoard(nil)
		renderTray()
		return
	end

	renderBoard(nil)
	renderTray()
	updateScore()

	local placed = {}
	for _, c in piece.shape.cells do
		table.insert(placed, { x = gx + c.x, y = gy + c.y })
	end
	if #result.clearedCells > 0 then
		local cleared = {}
		for _, c in result.clearedCells do
			local col = before[c.y][c.x]
			table.insert(cleared, { x = c.x, y = c.y, color = if col ~= 0 then col else piece.color })
		end
		animateClear(cleared, gx + piece.shape.w / 2, gy + piece.shape.h / 2)
		floatText("+" .. result.points, COLORS.accent, -cell * 0.5)
		if result.combo >= 2 then
			floatText("Combo x" .. result.combo, PALETTE[piece.color], cell * 0.6)
		end
		if result.boardCleared then
			floatText("Sạch bàn! +300", PALETTE[5], cell * 1.7)
		end
		-- Keep cells that stay filled popping in; cleared ones are already empty.
		local keep = {}
		for _, c in placed do
			if state.board[c.y][c.x] ~= 0 then
				table.insert(keep, c)
			end
		end
		popCells(keep)
		submitScore(false)
	else
		popCells(placed)
	end

	if result.over then
		task.delay(0.6, showGameOver)
	end
end

UserInputService.InputChanged:Connect(function(input)
	local d = drag
	if not d then
		return
	end
	if d.input.UserInputType == Enum.UserInputType.Touch then
		if input ~= d.input then
			return
		end
	elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
		return
	end
	moveDrag(Vector2.new(input.Position.X, input.Position.Y))
end)

UserInputService.InputEnded:Connect(function(input)
	local d = drag
	if not d then
		return
	end
	if input == d.input or input.UserInputType == Enum.UserInputType.MouseButton1 then
		endDrag()
	end
end)

------------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------------

local function build()
	if drag then
		drag.frame:Destroy()
		drag = nil
	end
	local wasOver = overlay ~= nil
	gui:ClearAllChildren()
	overlay = nil
	table.clear(boardCells)
	table.clear(slotButtons)

	local vp = gui.AbsoluteSize
	if vp.X < 10 or vp.Y < 10 then
		local cam = Workspace.CurrentCamera
		vp = if cam then cam.ViewportSize else Vector2.new(800, 600)
	end
	-- Height budget in cells: header 1.8 + board 8 + gap 0.5 + tray ~3.4
	cell = math.floor(math.min(vp.X * 0.94 / 8, vp.Y * 0.96 / 13.7))
	cell = math.clamp(cell, 20, 72)
	gap = math.max(2, math.floor(cell * 0.08))
	boardPad = math.max(4, math.floor(cell * 0.15))

	local boardW = SIZE * cell + boardPad * 2
	local headerH = math.floor(cell * 1.8)
	local trayH = math.floor(cell * 3.4)
	local totalH = headerH + boardW + cell * 0.5 + trayH

	root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui

	local column = Instance.new("Frame")
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(0.5, 0.5)
	column.Position = UDim2.fromScale(0.5, 0.5)
	column.Size = UDim2.fromOffset(boardW, totalH)
	column.Parent = root

	scoreLabel = label(column, "0", math.floor(cell * 0.95), COLORS.text)
	scoreLabel.Size = UDim2.new(1, 0, 0, cell)
	scoreLabel.Position = UDim2.fromOffset(0, 0)

	bestLabel = label(column, "", math.floor(cell * 0.38), COLORS.subtext)
	bestLabel.Size = UDim2.new(1, 0, 0, cell * 0.6)
	bestLabel.Position = UDim2.fromOffset(0, cell * 1.05)

	boardFrame = Instance.new("Frame")
	boardFrame.Name = "Board"
	boardFrame.BackgroundColor3 = COLORS.board
	boardFrame.BorderSizePixel = 0
	boardFrame.Position = UDim2.fromOffset(0, headerH)
	boardFrame.Size = UDim2.fromOffset(boardW, boardW)
	boardFrame.ClipsDescendants = false
	corner(boardFrame, math.floor(cell * 0.25))
	boardFrame.Parent = column

	for y = 1, SIZE do
		boardCells[y] = {}
		for x = 1, SIZE do
			local px, py = cellPos(x, y)
			boardCells[y][x] = makeBlock(boardFrame, px, py, cell - gap, COLORS.empty)
		end
	end

	local trayY = headerH + boardW + cell * 0.5
	for i = 1, GridLogic.PIECES_PER_ROUND do
		local slot = Instance.new("TextButton")
		slot.Name = "Slot" .. i
		slot.Text = ""
		slot.AutoButtonColor = false
		slot.BackgroundTransparency = 1
		slot.Size = UDim2.fromOffset(boardW / 3, trayH)
		slot.Position = UDim2.fromOffset((i - 1) * boardW / 3, trayY)
		slot.Parent = column
		slot.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				startDrag(i, input)
			end
		end)
		slotButtons[i] = slot
	end

	renderBoard(nil)
	renderTray()
	updateScore()
	if wasOver or state.over then
		showGameOver()
	end
end

local rebuildQueued = false
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if rebuildQueued then
		return
	end
	rebuildQueued = true
	task.delay(0.1, function()
		rebuildQueued = false
		build()
	end)
end)

build()

-- Load the saved best score from the server.
task.spawn(function()
	local ok, best = pcall(function()
		return GetBestScore:InvokeServer()
	end)
	if ok and typeof(best) == "number" then
		bestScore = math.max(bestScore, best)
		if bestLabel then
			updateScore()
		end
	end
end)
