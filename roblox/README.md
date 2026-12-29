# Grid Puzzle 8x8 cho Roblox

Game xếp khối trên lưới 8x8, viết bằng Luau cho Roblox Studio:

- Mỗi lượt có 3 khối. Kéo thả từng khối vào bàn. Đặt hết 3 khối thì được phát 3 khối mới.
- Lấp đầy một hàng hoặc một cột thì hàng/cột đó được xóa. Xóa được nhiều hàng một lúc thì điểm thưởng nhân lên.
- Xóa liên tiếp sẽ tăng **combo**. Combo về 0 nếu đặt 3 khối liền mà không xóa được hàng nào.
- Dọn sạch bàn được thưởng +300.
- Thua khi không còn khối nào đặt vừa.
- Kỷ lục được lưu bằng DataStore và hiện trên bảng người chơi.
- Chơi được bằng chuột và cảm ứng. Trên điện thoại, khối được nâng lên phía trên ngón tay để không bị che.

## Mở trong Roblox Studio

### Cách 1: mở file place (nhanh nhất)

1. Mở `GridPuzzle.rbxlx` bằng Roblox Studio (File → Open from File).
2. Bấm **Play**.

Muốn lưu kỷ lục khi test trong Studio: File → Game Settings → Security → bật **Enable Studio Access to API Services**. Game phải được publish lên Roblox trước. Nếu không bật, game vẫn chạy bình thường, chỉ là không lưu kỷ lục.

### Cách 2: đồng bộ bằng Rojo (khi muốn sửa code bằng editor)

1. Cài [Rojo](https://rojo.space) và plugin Rojo cho Studio.
2. Trong thư mục `roblox/`, chạy:
   ```bash
   rojo serve
   ```
3. Trong Studio, mở plugin Rojo và bấm **Connect**.

### Cách 3: chép tay

Tạo các script sau trong Studio, rồi dán nội dung file tương ứng vào:

| Trong Studio | Loại | File |
|---|---|---|
| ReplicatedStorage → Folder `Shared` → `GridLogic` | ModuleScript | `src/shared/GridLogic.luau` |
| ServerScriptService → `ScoreService` | Script | `src/server/ScoreService.server.luau` |
| StarterPlayer → StarterPlayerScripts → `GameClient` | LocalScript | `src/client/GameClient.client.luau` |

## Cấu trúc

- `src/shared/GridLogic.luau`: toàn bộ luật chơi (bàn, khối, xóa hàng, tính điểm, combo, phát khối). Không dùng API Roblox nên test được ngoài Studio.
- `src/client/GameClient.client.luau`: giao diện 2D, kéo thả, hiệu ứng.
- `src/server/ScoreService.server.luau`: lưu kỷ lục. Game không cần nhân vật nên script này tắt `CharacterAutoLoads`.
- `tests/GridLogic.test.luau`: test luật chơi.
- `tools/build_place.py`: tạo lại `GridPuzzle.rbxlx` từ `src/`.

## Phát triển

Chạy test bằng [Luau CLI](https://github.com/luau-lang/luau/releases):

```bash
luau tests/GridLogic.test.luau
```

Sau khi sửa code, tạo lại file place:

```bash
python3 tools/build_place.py
```

Ván chơi chạy hoàn toàn ở client, nên điểm do client gửi lên. Server chỉ kiểm tra sơ bộ (số hợp lệ, giới hạn tần suất gửi). Muốn chống gian lận bảng xếp hạng thì phải chuyển luật chơi sang chạy ở server.

Muốn đổi hình khối hoặc tần suất xuất hiện: sửa `SHAPE_DEFS` trong `GridLogic.luau`. Muốn đổi màu: sửa `COLORS` và `PALETTE` trong `GameClient.client.luau`.
