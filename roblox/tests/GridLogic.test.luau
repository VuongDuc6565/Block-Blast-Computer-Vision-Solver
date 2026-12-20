-- Run outside Studio with the Luau CLI, from the roblox/ folder:
--   luau tests/GridLogic.test.luau
-- Roblox's Random class doesn't exist in the plain CLI, so a small stand-in is
-- handed to the module through GridLogic.RandomClass.

if not (_G :: any).Random and not Random then
	local R = {}
	R.__index = R
	function R.new(seed: number?)
		local self = setmetatable({ s = (seed or os.time()) % 2147483647 }, R)
		if self.s <= 0 then
			self.s += 2147483646
		end
		return self
	end
	function R:NextNumber()
		self.s = (self.s * 16807) % 2147483647
		return (self.s - 1) / 2147483646
	end
	function R:NextInteger(a: number, b: number)
		return a + math.floor(self:NextNumber() * (b - a + 1))
	end
	getfenv(0).Random = R
end

local GridLogic = require("../src/shared/GridLogic")
GridLogic.RandomClass = Random

local passed, failed = 0, 0
local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAIL " .. name .. ": " .. tostring(err))
	end
end
local function eq(a: any, b: any, msg: string?)
	if a ~= b then
		error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2)
	end
end

local function shapeOf(w: number, h: number)
	for _, s in GridLogic.SHAPES do
		if s.w == w and s.h == h and #s.cells == w * h then
			return s
		end
	end
	error("no shape " .. w .. "x" .. h)
end

test("new board is empty", function()
	local b = GridLogic.newBoard()
	eq(GridLogic.isEmpty(b), true)
	eq(#b, 8)
	eq(#b[1], 8)
end)

test("canPlace respects edges and occupied cells", function()
	local b = GridLogic.newBoard()
	local sq = shapeOf(2, 2)
	eq(GridLogic.canPlace(b, sq, 1, 1), true)
	eq(GridLogic.canPlace(b, sq, 7, 7), true)
	eq(GridLogic.canPlace(b, sq, 8, 1), false, "right edge")
	eq(GridLogic.canPlace(b, sq, 1, 8), false, "bottom edge")
	eq(GridLogic.canPlace(b, sq, 0, 1), false, "left edge")
	b[2][2] = 1
	eq(GridLogic.canPlace(b, sq, 1, 1), false, "occupied")
end)

test("completing a row clears it and scores", function()
	local b = GridLogic.newBoard()
	for x = 1, 6 do
		b[8][x] = 1
	end
	local r = GridLogic.place(b, shapeOf(2, 1), 7, 8, 2, 1)
	eq(#r.clearedRows, 1)
	eq(#r.clearedCols, 0)
	eq(#r.clearedCells, 8)
	eq(r.points, 2 + 10)
	eq(GridLogic.isEmpty(b), true)
end)

test("row and column cleared together share the crossing cell", function()
	local b = GridLogic.newBoard()
	for i = 1, 7 do
		b[1][i + 1] = 1 -- row 1, columns 2..8
		b[i + 1][1] = 1 -- column 1, rows 2..8
	end
	local r = GridLogic.place(b, shapeOf(1, 1), 1, 1, 3, 1)
	eq(#r.clearedRows, 1)
	eq(#r.clearedCols, 1)
	eq(#r.clearedCells, 15)
	eq(r.points, 1 + 10 * 4)
	eq(GridLogic.isEmpty(b), true)
end)

test("partially filled lines are not cleared", function()
	local b = GridLogic.newBoard()
	for x = 1, 5 do
		b[4][x] = 1
	end
	local r = GridLogic.place(b, shapeOf(2, 1), 6, 4, 1, 0)
	eq(#r.clearedCells, 0)
	eq(r.points, 2)
	eq(b[4][7], 1)
	eq(b[4][8], 0)
end)

test("canPlaceAnywhere detects a full board", function()
	local b = GridLogic.newBoard()
	for y = 1, 8 do
		for x = 1, 8 do
			b[y][x] = 1
		end
	end
	b[3][3] = 0
	eq(GridLogic.canPlaceAnywhere(b, shapeOf(1, 1)), true)
	eq(GridLogic.canPlaceAnywhere(b, shapeOf(2, 1)), false)
end)

test("dealt pieces always include one that fits", function()
	local rng = Random.new(42)
	local b = GridLogic.newBoard()
	for y = 1, 8 do
		for x = 1, 8 do
			b[y][x] = 1
		end
	end
	b[5][5] = 0 -- only a 1x1 fits
	local pieces = GridLogic.dealPieces(b, rng)
	eq(#pieces, 3)
	eq(GridLogic.isGameOver(b, pieces), false)
end)

test("play: combo grows on consecutive clears and resets after grace", function()
	local g = GridLogic.newGame(7)
	local one = shapeOf(1, 1)
	g.pieces = { { shape = one, color = 1 }, { shape = one, color = 1 }, { shape = one, color = 1 } }
	for x = 1, 7 do
		g.board[1][x] = 1
		g.board[2][x] = 1
	end
	g.board[8][8] = 1 -- keeps the board from being fully cleared
	local r1 = GridLogic.play(g, 1, 8, 1) :: any
	eq(r1.combo, 1)
	local r2 = GridLogic.play(g, 2, 8, 2) :: any
	eq(r2.combo, 2)
	eq(r2.points, 1 + 10 * 2)
	eq(GridLogic.play(g, 2, 1, 1), nil, "used slot")
	local r3 = GridLogic.play(g, 3, 4, 4) :: any
	eq(r3.combo, 2, "one miss keeps combo")
	eq(r3.dealt, true, "new hand after all three used")
end)

test("play: clearing the whole board gives a bonus", function()
	local g = GridLogic.newGame(3)
	g.pieces[1] = { shape = shapeOf(1, 1), color = 1 }
	for x = 1, 7 do
		g.board[1][x] = 1
	end
	local r = GridLogic.play(g, 1, 8, 1) :: any
	eq(r.boardCleared, true)
	eq(r.points, 1 + 10 + 300)
end)

test("play: rejects illegal moves", function()
	local g = GridLogic.newGame(1)
	g.board[1][1] = 5
	g.pieces[1] = { shape = shapeOf(1, 1), color = 1 }
	eq(GridLogic.play(g, 1, 1, 1), nil)
	eq(GridLogic.play(g, 1, 9, 1), nil)
	eq(g.score, 0)
end)

test("random games run to game over without errors", function()
	for seed = 1, 30 do
		local g = GridLogic.newGame(seed)
		local moves = 0
		while not g.over and moves < 2000 do
			local played = false
			for i = 1, 3 do
				local p = g.pieces[i]
				if p then
					for gy = 1, 8 do
						for gx = 1, 8 do
							if not played and GridLogic.canPlace(g.board, p.shape, gx, gy) then
								assert(GridLogic.play(g, i, gx, gy))
								played = true
							end
						end
					end
				end
				if played then
					break
				end
			end
			assert(played or g.over, "stuck but not over")
			moves += 1
		end
		assert(g.score > 0)
	end
end)

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("tests failed")
end
