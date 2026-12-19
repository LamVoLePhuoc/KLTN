# Lời giải dành cho người ra đề

Chạy lệnh PowerShell sau từ thư mục chứa `Risc_V.xpr` với Vivado 2022.2.
Có thể truyền `-VivadoDir` nếu Vivado nằm ở đường dẫn khác.

```powershell
& .\RTL_inject_bug\verification\run_compare.ps1
```

Script chạy cùng testbench trên hai bộ RTL và lưu log ở
`build/cache_accounting/<tên bản>/xsim.log`. Nó kiểm tra bản gốc phải qua
và bản bài tập phải báo đúng lỗi `SNOOP_COUNT_MISMATCH`.

## Tại sao phải có bốn hart và một lần thay thế ở L2?

1. Hart 0 ghi `0xF` vào CSR `0x7C0`. Cả bốn hart đọc cùng địa chỉ
   `0x8000`. Các lượt đọc phát lần lượt 0, 1, 2, 3 snoop vì bên yêu cầu
   được loại khỏi nhóm nhận. Cả hai bản đều đếm đúng 6.
2. Khi cả bốn hart đã đọc ra `0x1234ABCD`, thanh ghi MMIO cho hart 0
   đi tiếp. Hart 0 nhảy qua `0x28000`, `0x48000`, `0x68000` và `0x88000`.
   Bước nhảy `0x20000` giữ nguyên index L2 `[16:5]`. Dùng lệnh fetch
   giúp cả bốn D-cache tiếp tục giữ dòng dữ liệu chung.
3. Lần cấp phát cuối thay thế dòng chung trong L2 bốn way. L2 phát bốn
   yêu cầu invalidate cùng chu kỳ. Monitor cộng từng tín hiệu
   `dsnoop_valid` ở đầu vào của các L1 và quan sát tổng cộng 10 snoop.
   Bản gốc báo 10, bản bài tập báo 6.

## Nguyên nhân và cách sửa

Trong `mmu/cache_controller_mmu.v`, tín hiệu trung gian `snoop_count`
chỉ có 2 bit. Khi `snoop_todo = 4'b1111`, tổng 4 bị cắt thành 0 trước
khi cộng vào bộ đếm 32 bit `perf_snoop_requests`. Tăng độ rộng
`snoop_count` thành `[2:0]` để biểu diễn đủ các giá trị 0 đến 4.
Sau khi sửa, testbench phải in `CACHE_ACCOUNTING_PASS` trên cả hai bản.
Script đối chiếu ban đầu sẽ báo thiếu sai lệch dự kiến khi lỗi đã được sửa.
