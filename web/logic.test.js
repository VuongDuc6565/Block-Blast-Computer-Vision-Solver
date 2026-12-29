// node web/logic.test.js
require("./logic.js");
const L = globalThis.GridLogic;
const assert = require("assert");

function seeded(s) {
  return () => ((s = (s * 16807) % 2147483647) - 1) / 2147483646;
}
const shapeId = (w, h) => L.SHAPES.find((s) => s.w === w && s.h === h && s.cells.length === w * h).id;
const sh = (w, h) => L.SHAPES[shapeId(w, h)];
let n = 0;
const test = (name, fn) => { fn(); n++; };

test("edges and occupied cells", () => {
  const b = L.newBoard();
  assert(L.canPlace(b, sh(2, 2), 6, 6));
  assert(!L.canPlace(b, sh(2, 2), 7, 0));
  assert(!L.canPlace(b, sh(2, 2), -1, 0));
  b[1][1] = 1;
  assert(!L.canPlace(b, sh(2, 2), 0, 0));
});

test("row clear", () => {
  const b = L.newBoard();
  for (let x = 0; x < 6; x++) b[7][x] = 1;
  const r = L.place(b, sh(2, 1), 6, 7, 2, 1);
  assert.strictEqual(r.cleared.length, 8);
  assert.strictEqual(r.points, 12);
  assert(L.isEmpty(b));
});

test("row + column share the crossing cell", () => {
  const b = L.newBoard();
  for (let i = 1; i < 8; i++) { b[0][i] = 1; b[i][0] = 1; }
  const r = L.place(b, sh(1, 1), 0, 0, 3, 1);
  assert.strictEqual(r.cleared.length, 15);
  assert.strictEqual(r.points, 41);
});

test("combo and board-clear bonus", () => {
  const g = L.newGame(seeded(7));
  const one = shapeId(1, 1);
  g.pieces = [{ shape: one, color: 1 }, { shape: one, color: 1 }, { shape: one, color: 1 }];
  for (let x = 0; x < 7; x++) { g.board[0][x] = 1; g.board[1][x] = 1; }
  g.board[7][7] = 1;
  assert.strictEqual(L.play(g, 0, 7, 0).combo, 1);
  const r2 = L.play(g, 1, 7, 1);
  assert.strictEqual(r2.combo, 2);
  assert.strictEqual(r2.points, 21);
  assert.strictEqual(L.play(g, 1, 0, 0), null);
  const r3 = L.play(g, 2, 3, 3);
  assert.strictEqual(r3.combo, 2);
  assert(r3.dealt);

  const g2 = L.newGame(seeded(3));
  g2.pieces[0] = { shape: one, color: 1 };
  for (let x = 0; x < 7; x++) g2.board[0][x] = 1;
  const r = L.play(g2, 0, 7, 0);
  assert(r.boardCleared);
  assert.strictEqual(r.points, 311);
});

test("random games end cleanly and survive JSON round-trip", () => {
  for (let seed = 1; seed <= 30; seed++) {
    const rand = seeded(seed);
    let g = L.newGame(rand), moves = 0;
    while (!g.over && moves++ < 2000) {
      g = JSON.parse(JSON.stringify(g));
      let played = false;
      for (let i = 0; i < 3 && !played; i++) {
        const p = g.pieces[i];
        if (!p) continue;
        for (let y = 0; y < 8 && !played; y++)
          for (let x = 0; x < 8 && !played; x++)
            if (L.canPlace(g.board, L.SHAPES[p.shape], x, y)) { assert(L.play(g, i, x, y, rand)); played = true; }
      }
      assert(played, "stuck but not over");
    }
    assert(g.over && g.score > 0);
  }
});

test("hole counting matches the Python solver", () => {
  const b = L.newBoard();
  b[0][1] = 1; b[1][0] = 1; // corner (0,0) closed by two blocks and two edges
  assert.strictEqual(L.countHoles(b), 1);
  b[4][3] = b[4][5] = b[3][4] = b[5][4] = 1;
  assert.strictEqual(L.countHoles(b), 2);
});

test("hint prefers a line clear", () => {
  const b = L.newBoard();
  for (let x = 0; x < 6; x++) b[7][x] = 1;
  const seq = L.suggest(b, [{ shape: shapeId(2, 1), color: 1 }, null, null]);
  assert.deepStrictEqual(seq.map((m) => [m.index, m.gx, m.gy]), [[0, 6, 7]]);
});

test("hints are legal and playable in order", () => {
  for (let seed = 1; seed <= 20; seed++) {
    const rand = seeded(seed);
    const g = L.newGame(rand);
    let turns = 0;
    while (!g.over && turns++ < 300) {
      const seq = L.suggest(g.board, g.pieces);
      assert(seq.length > 0);
      for (const m of seq) {
        if (g.over) break;
        const dealtBefore = g.pieces;
        assert(L.play(g, m.index, m.gx, m.gy, rand), `seed ${seed}: hint not playable`);
        if (g.pieces !== dealtBefore) break; // new hand dealt
      }
    }
  }
});

console.log(`${n} passed`);
