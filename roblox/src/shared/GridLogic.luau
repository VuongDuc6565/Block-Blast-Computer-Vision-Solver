--!strict
-- Pure game logic for the 8x8 block puzzle. No Roblox APIs here, so the
-- module can run (and be tested) outside Studio with the plain Luau CLI.

local GridLogic = {}

GridLogic.SIZE = 8
GridLogic.PIECES_PER_ROUND = 3
-- Placements in a row without a clear before the combo resets.
GridLogic.COMBO_GRACE = 3

export type Cell = { x: number, y: number }
export type Shape = { cells: { Cell }, w: number, h: number }
export type Board = { { number } } -- board[y][x], 0 = empty, >0 = colour index
export type Piece = { shape: Shape, color: number }
export type PlaceResult = {
	placed: number,
	clearedRows: { number },
	clearedCols: { number },
	clearedCells: { Cell },
	points: number,
}

local function makeShape(rows: { string }): Shape
	local cells = {}
	local w = 0
	for y, row in rows do
		for x = 1, #row do
			if string.sub(row, x, x) == "#" then
				table.insert(cells, { x = x - 1, y = y - 1 })
				w = math.max(w, x)
			end
		end
	end
	return { cells = cells, w = w, h = #rows }
end

-- Weight = how often the shape is drawn relative to the others.
local SHAPE_DEFS: { { rows: { string }, weight: number } } = {
	{ rows = { "#" }, weight = 2 },
	{ rows = { "##" }, weight = 3 },
	{ rows = { "#", "#" }, weight = 3 },
	{ rows = { "###" }, weight = 3 },
	{ rows = { "#", "#", "#" }, weight = 3 },
	{ rows = { "####" }, weight = 2 },
	{ rows = { "#", "#", "#", "#" }, weight = 2 },
	{ rows = { "#####" }, weight = 1 },
	{ rows = { "#", "#", "#", "#", "#" }, weight = 1 },
	{ rows = { "##", "##" }, weight = 3 },
	{ rows = { "###", "###", "###" }, weight = 1 },
	{ rows = { "##", "#." }, weight = 2 },
	{ rows = { "##", ".#" }, weight = 2 },
	{ rows = { "#.", "##" }, weight = 2 },
	{ rows = { ".#", "##" }, weight = 2 },
	{ rows = { "#..", "###" }, weight = 2 },
	{ rows = { "..#", "###" }, weight = 2 },
	{ rows = { "###", "#.." }, weight = 2 },
	{ rows = { "###", "..#" }, weight = 2 },
	{ rows = { "###", ".#." }, weight = 2 },
	{ rows = { ".#.", "###" }, weight = 2 },
	{ rows = { "##.", ".##" }, weight = 1 },
	{ rows = { ".##", "##." }, weight = 1 },
	{ rows = { "#.", "#.", "##" }, weight = 1 },
	{ rows = { ".#", ".#", "##" }, weight = 1 },
}

GridLogic.SHAPES = {} :: { Shape }
local weights: { number } = {}
local totalWeight = 0
for _, def in SHAPE_DEFS do
	table.insert(GridLogic.SHAPES, makeShape(def.rows))
	table.insert(weights, def.weight)
	totalWeight += def.weight
end

GridLogic.COLOR_COUNT = 7

-- Roblox's Random class; tests outside Studio swap in a stand-in.
GridLogic.RandomClass = Random :: any

function GridLogic.newBoard(): Board
	local board = {}
	for y = 1, GridLogic.SIZE do
		local row = {}
		for x = 1, GridLogic.SIZE do
			row[x] = 0
		end
		board[y] = row
	end
	return board
end

-- gx, gy: 1-based board coordinates of the shape's top-left corner.
function GridLogic.canPlace(board: Board, shape: Shape, gx: number, gy: number): boolean
	for _, c in shape.cells do
		local x, y = gx + c.x, gy + c.y
		if x < 1 or y < 1 or x > GridLogic.SIZE or y > GridLogic.SIZE then
			return false
		end
		if board[y][x] ~= 0 then
			return false
		end
	end
	return true
end

function GridLogic.canPlaceAnywhere(board: Board, shape: Shape): boolean
	for gy = 1, GridLogic.SIZE - shape.h + 1 do
		for gx = 1, GridLogic.SIZE - shape.w + 1 do
			if GridLogic.canPlace(board, shape, gx, gy) then
				return true
			end
		end
	end
	return false
end

-- Rows and columns that would be full after placing (without changing the board).
function GridLogic.previewClears(board: Board, shape: Shape, gx: number, gy: number): ({ number }, { number })
	local filled: { [number]: { [number]: boolean } } = {}
	for _, c in shape.cells do
		local y = gy + c.y
		filled[y] = filled[y] or {}
		filled[y][gx + c.x] = true
	end
	local function isFull(x: number, y: number): boolean
		return board[y][x] ~= 0 or (filled[y] ~= nil and filled[y][x] == true)
	end

	local rows, cols = {}, {}
	for y = 1, GridLogic.SIZE do
		local full = true
		for x = 1, GridLogic.SIZE do
			if not isFull(x, y) then
				full = false
				break
			end
		end
		if full then
			table.insert(rows, y)
		end
	end
	for x = 1, GridLogic.SIZE do
		local full = true
		for y = 1, GridLogic.SIZE do
			if not isFull(x, y) then
				full = false
				break
			end
		end
		if full then
			table.insert(cols, x)
		end
	end
	return rows, cols
end

-- Points for a placement: 1 per cell, plus a line bonus that grows with the
-- number of lines cleared at once and with the current combo.
function GridLogic.scoreFor(placed: number, lines: number, combo: number): number
	if lines == 0 then
		return placed
	end
	return placed + 10 * lines * lines * math.max(combo, 1)
end

-- Places the shape, clears every full row and column at once, and returns
-- what happened. `combo` is the combo level that applies to this move.
-- Caller must have checked canPlace.
function GridLogic.place(board: Board, shape: Shape, gx: number, gy: number, color: number, combo: number): PlaceResult
	for _, c in shape.cells do
		board[gy + c.y][gx + c.x] = color
	end
	local rows, cols = GridLogic.previewClears(board, shape, gx, gy)

	local seen: { [number]: boolean } = {}
	local clearedCells: { Cell } = {}
	local function clear(x: number, y: number)
		local key = y * 100 + x
		if not seen[key] then
			seen[key] = true
			table.insert(clearedCells, { x = x, y = y })
		end
	end
	for _, y in rows do
		for x = 1, GridLogic.SIZE do
			clear(x, y)
		end
	end
	for _, x in cols do
		for y = 1, GridLogic.SIZE do
			clear(x, y)
		end
	end
	for _, c in clearedCells do
		board[c.y][c.x] = 0
	end

	local lines = #rows + #cols
	return {
		placed = #shape.cells,
		clearedRows = rows,
		clearedCols = cols,
		clearedCells = clearedCells,
		points = GridLogic.scoreFor(#shape.cells, lines, combo),
	}
end

function GridLogic.isEmpty(board: Board): boolean
	for y = 1, GridLogic.SIZE do
		for x = 1, GridLogic.SIZE do
			if board[y][x] ~= 0 then
				return false
			end
		end
	end
	return true
end

local function randomShape(rng: Random): Shape
	local roll = rng:NextNumber() * totalWeight
	for i, w in weights do
		roll -= w
		if roll <= 0 then
			return GridLogic.SHAPES[i]
		end
	end
	return GridLogic.SHAPES[#GridLogic.SHAPES]
end

-- Deals a new set of pieces. Tries to make sure at least one of them fits,
-- so a fresh round is never lost before the player moves.
function GridLogic.dealPieces(board: Board, rng: Random): { Piece? }
	local pieces: { Piece? } = {}
	for attempt = 1, 20 do
		table.clear(pieces)
		local anyFits = false
		for i = 1, GridLogic.PIECES_PER_ROUND do
			local shape = randomShape(rng)
			pieces[i] = { shape = shape, color = rng:NextInteger(1, GridLogic.COLOR_COUNT) }
			if GridLogic.canPlaceAnywhere(board, shape) then
				anyFits = true
			end
		end
		if anyFits then
			break
		end
	end
	return pieces
end

-- True when none of the remaining pieces (nil = already used) fits anywhere.
function GridLogic.isGameOver(board: Board, pieces: { Piece? }): boolean
	for i = 1, GridLogic.PIECES_PER_ROUND do
		local p = pieces[i]
		if p and GridLogic.canPlaceAnywhere(board, p.shape) then
			return false
		end
	end
	return true
end

-- Whole-game state: board, pieces in hand, score and combo.
export type Game = {
	board: Board,
	pieces: { Piece? },
	score: number,
	combo: number,
	movesSinceClear: number,
	over: boolean,
	rng: Random,
}

function GridLogic.newGame(seed: number?): Game
	local rng = if seed then GridLogic.RandomClass.new(seed) else GridLogic.RandomClass.new()
	local board = GridLogic.newBoard()
	return {
		board = board,
		pieces = GridLogic.dealPieces(board, rng),
		score = 0,
		combo = 0,
		movesSinceClear = 0,
		over = false,
		rng = rng,
	}
end

export type PlayResult = PlaceResult & { combo: number, dealt: boolean, over: boolean, boardCleared: boolean }

-- Plays the piece in slot `index` at (gx, gy). Returns nil if the move is illegal.
function GridLogic.play(game: Game, index: number, gx: number, gy: number): PlayResult?
	local piece = game.pieces[index]
	if game.over or not piece or not GridLogic.canPlace(game.board, piece.shape, gx, gy) then
		return nil
	end

	local rows, cols = GridLogic.previewClears(game.board, piece.shape, gx, gy)
	if #rows + #cols > 0 then
		game.combo += 1
		game.movesSinceClear = 0
	else
		game.movesSinceClear += 1
		if game.movesSinceClear >= GridLogic.COMBO_GRACE then
			game.combo = 0
		end
	end

	local result = GridLogic.place(game.board, piece.shape, gx, gy, piece.color, game.combo)
	local boardCleared = #result.clearedCells > 0 and GridLogic.isEmpty(game.board)
	if boardCleared then
		result.points += 300
	end
	game.score += result.points
	game.pieces[index] = nil

	local dealt = false
	if next(game.pieces) == nil then
		game.pieces = GridLogic.dealPieces(game.board, game.rng)
		dealt = true
	end
	game.over = GridLogic.isGameOver(game.board, game.pieces)

	local out = result :: any
	out.combo = game.combo
	out.dealt = dealt
	out.over = game.over
	out.boardCleared = boardCleared
	return out
end

return GridLogic
