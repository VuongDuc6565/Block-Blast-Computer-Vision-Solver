// Game rules for the 8x8 block puzzle, ported from roblox/src/shared/GridLogic.luau.
// Coordinates here are 0-based: board[y][x], 0 = empty, >0 = colour index.
(function (g) {
  const SIZE = 8, PIECES = 3, COMBO_GRACE = 3, COLORS = 7, CLEAR_BONUS = 300;

  const DEFS = [
    [["#"], 2], [["##"], 3], [["#", "#"], 3], [["###"], 3], [["#", "#", "#"], 3],
    [["####"], 2], [["#", "#", "#", "#"], 2], [["#####"], 1], [["#", "#", "#", "#", "#"], 1],
    [["##", "##"], 3], [["###", "###", "###"], 1],
    [["##", "#."], 2], [["##", ".#"], 2], [["#.", "##"], 2], [[".#", "##"], 2],
    [["#..", "###"], 2], [["..#", "###"], 2], [["###", "#.."], 2], [["###", "..#"], 2],
    [["###", ".#."], 2], [[".#.", "###"], 2], [["##.", ".##"], 1], [[".##", "##."], 1],
    [["#.", "#.", "##"], 1], [[".#", ".#", "##"], 1],
  ];
  const SHAPES = DEFS.map(([rows], id) => {
    const cells = [];
    rows.forEach((r, y) => [...r].forEach((ch, x) => ch === "#" && cells.push([x, y])));
    return { id, cells, w: Math.max(...rows.map((r) => r.lastIndexOf("#") + 1)), h: rows.length };
  });
  const WEIGHTS = DEFS.map((d) => d[1]);
  const TOTAL = WEIGHTS.reduce((a, b) => a + b, 0);

  const newBoard = () => Array.from({ length: SIZE }, () => Array(SIZE).fill(0));

  function canPlace(board, shape, gx, gy) {
    return shape.cells.every(([cx, cy]) => {
      const x = gx + cx, y = gy + cy;
      return x >= 0 && y >= 0 && x < SIZE && y < SIZE && board[y][x] === 0;
    });
  }

  function canPlaceAnywhere(board, shape) {
    for (let y = 0; y <= SIZE - shape.h; y++)
      for (let x = 0; x <= SIZE - shape.w; x++) if (canPlace(board, shape, x, y)) return true;
    return false;
  }

  // Rows and columns that would be full after placing, without changing the board.
  function previewClears(board, shape, gx, gy) {
    const extra = new Set(shape.cells.map(([cx, cy]) => (gy + cy) * SIZE + gx + cx));
    const full = (x, y) => board[y][x] !== 0 || extra.has(y * SIZE + x);
    const rows = [], cols = [];
    for (let i = 0; i < SIZE; i++) {
      let r = true, c = true;
      for (let j = 0; j < SIZE; j++) { if (!full(j, i)) r = false; if (!full(i, j)) c = false; }
      if (r) rows.push(i);
      if (c) cols.push(i);
    }
    return { rows, cols };
  }

  const scoreFor = (placed, lines, combo) =>
    lines === 0 ? placed : placed + 10 * lines * lines * Math.max(combo, 1);

  function place(board, shape, gx, gy, color, combo) {
    for (const [cx, cy] of shape.cells) board[gy + cy][gx + cx] = color;
    const { rows, cols } = previewClears(board, shape, gx, gy);
    const seen = new Set(), cleared = [];
    const add = (x, y) => { const k = y * SIZE + x; if (!seen.has(k)) { seen.add(k); cleared.push({ x, y, color: board[y][x] }); } };
    for (const y of rows) for (let x = 0; x < SIZE; x++) add(x, y);
    for (const x of cols) for (let y = 0; y < SIZE; y++) add(x, y);
    for (const c of cleared) board[c.y][c.x] = 0;
    return { placed: shape.cells.length, rows, cols, cleared, points: scoreFor(shape.cells.length, rows.length + cols.length, combo) };
  }

  const isEmpty = (board) => board.every((r) => r.every((v) => v === 0));

  function randomShape(rand) {
    let roll = rand() * TOTAL;
    for (let i = 0; i < WEIGHTS.length; i++) if ((roll -= WEIGHTS[i]) <= 0) return SHAPES[i];
    return SHAPES[SHAPES.length - 1];
  }

  // Deals a new hand; tries hard to make at least one piece fit.
  function dealPieces(board, rand) {
    let pieces;
    for (let attempt = 0; attempt < 20; attempt++) {
      pieces = Array.from({ length: PIECES }, () => ({ shape: randomShape(rand).id, color: 1 + Math.floor(rand() * COLORS) }));
      if (pieces.some((p) => canPlaceAnywhere(board, SHAPES[p.shape]))) break;
    }
    return pieces;
  }

  const isGameOver = (board, pieces) => !pieces.some((p) => p && canPlaceAnywhere(board, SHAPES[p.shape]));

  // A game is plain JSON (pieces refer to shapes by id) so it can be saved and restored.
  function newGame(rand = Math.random) {
    const board = newBoard();
    return { board, pieces: dealPieces(board, rand), score: 0, combo: 0, movesSinceClear: 0, over: false };
  }

  // Plays the piece in slot `index` at (gx, gy). Returns null if the move is illegal.
  function play(game, index, gx, gy, rand = Math.random) {
    const piece = game.pieces[index];
    if (game.over || !piece) return null;
    const shape = SHAPES[piece.shape];
    if (!canPlace(game.board, shape, gx, gy)) return null;

    const pre = previewClears(game.board, shape, gx, gy);
    if (pre.rows.length + pre.cols.length > 0) { game.combo++; game.movesSinceClear = 0; }
    else if (++game.movesSinceClear >= COMBO_GRACE) game.combo = 0;

    const r = place(game.board, shape, gx, gy, piece.color, game.combo);
    r.boardCleared = r.cleared.length > 0 && isEmpty(game.board);
    if (r.boardCleared) r.points += CLEAR_BONUS;
    game.score += r.points;
    game.pieces[index] = null;

    r.dealt = game.pieces.every((p) => !p);
    if (r.dealt) game.pieces = dealPieces(game.board, rand);
    game.over = isGameOver(game.board, game.pieces);
    r.combo = game.combo;
    r.over = game.over;
    return r;
  }

  // ---------- AI hints ----------
  // Port of BlockBlastSolver in 12346/block_blast_copilot.py: a move scores
  // cells placed + 10 * lines^2 - holes, where a hole is an empty cell closed
  // on all four sides (board edge counts) right after placing, before clearing.
  function countHoles(b) {
    let holes = 0;
    for (let y = 0; y < SIZE; y++)
      for (let x = 0; x < SIZE; x++)
        if (b[y][x] === 0 &&
            (y === 0 || b[y - 1][x]) && (y === SIZE - 1 || b[y + 1][x]) &&
            (x === 0 || b[y][x - 1]) && (x === SIZE - 1 || b[y][x + 1])) holes++;
    return holes;
  }

  function moveScore(board, shape, gx, gy) {
    const b = board.map((r) => r.slice());
    for (const [cx, cy] of shape.cells) b[gy + cy][gx + cx] = 1;
    const { rows, cols } = previewClears(board, shape, gx, gy);
    const lines = rows.length + cols.length;
    return shape.cells.length + 10 * lines * lines - countHoles(b);
  }

  function bestMove(board, shape) {
    let best = null;
    for (let gy = 0; gy <= SIZE - shape.h; gy++)
      for (let gx = 0; gx <= SIZE - shape.w; gx++)
        if (canPlace(board, shape, gx, gy)) {
          const score = moveScore(board, shape, gx, gy);
          if (!best || score > best.score) best = { gx, gy, score };
        }
    return best;
  }

  const permutations = (a) => a.length <= 1 ? [a] : a.flatMap((x, i) => permutations([...a.slice(0, i), ...a.slice(i + 1)]).map((p) => [x, ...p]));

  // Best order and positions for the pieces still in hand, as in
  // find_best_sequence: every order is tried, each piece takes its best spot
  // on the board left by the ones before. Orders that place more pieces win,
  // then the higher total score.
  function suggest(board, pieces) {
    const idx = pieces.map((p, i) => (p ? i : -1)).filter((i) => i >= 0);
    let best = [], bestTotal = -Infinity;
    for (const order of permutations(idx)) {
      let b = board.map((r) => r.slice()), seq = [], total = 0;
      for (const i of order) {
        const shape = SHAPES[pieces[i].shape], m = bestMove(b, shape);
        if (!m) continue;
        place(b, shape, m.gx, m.gy, pieces[i].color, 1);
        seq.push({ index: i, gx: m.gx, gy: m.gy, score: m.score });
        total += m.score;
      }
      if (seq.length > best.length || (seq.length === best.length && total > bestTotal)) {
        best = seq;
        bestTotal = total;
      }
    }
    return best;
  }

  g.GridLogic = { SIZE, PIECES, COLORS, CLEAR_BONUS, SHAPES, newBoard, canPlace, canPlaceAnywhere, previewClears, scoreFor, place, isEmpty, dealPieces, isGameOver, newGame, play, countHoles, moveScore, suggest };
})(globalThis);
