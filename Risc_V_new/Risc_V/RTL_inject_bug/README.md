# RTL_inject_bug — bài tập kiểm chứng SoC bốn core

Bản thực hành này chứa một lỗi có chủ đích trong RTL. Khi chạy workload
đa core, cả bốn hart đọc đúng dữ liệu nhưng một thống kê về lưu lượng cache
đôi khi lệch so với giao dịch quan sát được. Hãy tạo test tái hiện, xác định
chu kỳ sai đầu tiên và đề xuất bản sửa kèm cách kiểm tra.

Dùng `files.f` trong thư mục này với thư viện UNISIM của Vivado. Mỗi lần
mô phỏng chỉ nạp một bộ RTL vì các bản dùng cùng tên module. Khi giao bài
debug, giữ riêng thư mục `verification/` chứa test tái hiện và lời giải.

## Mode contract

- The active AHB design top is `soc/quad_core_axi_wrapper_ahb.v` (or its
  bootable wrapper). `soc/quad_core_soc_ahb.v` implements the mode wiring.
- On system reset, only hart 0 runs. Harts 1-3 and their private L1 caches
  remain in reset. Hart 0 writes custom machine CSR `0x7C0` exactly once.
  Each bit selects one core: bit 0 = core 0, bit 1 = core 1, bit 2 = core 2,
  bit 3 = core 3. Any mask from `0x1` through `0xF` is accepted, so any
  nonempty subset of 1, 2, 3, or 4 cores can be selected. For example,
  `0xE` runs cores 1-3; `0xB` runs cores 0, 1, and 3. Zero or values with
  upper bits set are ignored and do not lock the register. The first valid
  write locks it until the next system reset. Reads return the selected mask.
- If bit 0 is clear, hart 0's pipeline clock stops after the CSR write. Its
  L1 cache and snoop logic remain on the common clock so previously held
  cache lines can still respond to coherence probes. Cache maintenance still
  includes hart 0 in this case.
- Only hart 0 implements this CSR. Access from another hart traps as an
  unknown CSR. Mode writes must be the last step of boot setup, after shared
  code/data for newly released harts are ready. A CSR needs a running hart;
  this design therefore runs hart 0 as the boot controller.
- For example, hart 0 can run `li t0, 14` then `csrw 0x7C0, t0` to run
  cores 1-3 and park itself. The other harts start at their existing
  `RESET_ADDR` values.
- Mode changes while harts are running are intentionally unsupported. A
  system reset returns to single-core mode; software configures the next
  mode during boot.

## Clock gating

- The AHB SoC uses four UltraScale+ `BUFGCE` clock buffers with synchronous
  clock enables. The enable for hart N is `rst | core_mode_mask[N]`. Clock
  edges are present during reset so synchronous state is initialized.
- For harts 1-3, each gated clock drives the CPU pipeline and both private L1
  caches. Their AHB adapters and the shared MMU/L2 stay on the common clock.
  The existing mode logic keeps inactive bus request-valid signals low.
- For hart 0, only the CPU pipeline uses the gated clock. Its L1 caches and
  cache-maintenance state stay on the common clock, including when hart 0
  parks after selecting a mask without bit 0.
- `soc/quad_core_soc.v` is the separate direct-wire variant and ties
  `Core_Clk` to `clk`; clock gating is implemented in
  `soc/quad_core_soc_ahb.v`, reached through `quad_core_axi_wrapper_ahb.v`.
- The other harts start from reset when their mode bits are selected. Like the
  base variant, mode selection is one valid CSR write per system reset.
- This is clock gating, not power gating. All four cores still occupy FPGA
  resources. Power savings require mode-specific activity data and a new
  implementation/power report; the earlier 3.111 W report is not a result for
  this variant.

## Changed RTL

- `core/csr_trap_unit.v` stores the write-once mode CSR on hart 0.
- `core/RV32IMA.v`, `core/physical_core_wrapper.v`, and
  `cache/core_l1_wrapper.v` route the mode mask to the SoC.
- `cache/core_l1_wrapper.v` has a separate `Core_Clk` input so hart 0's CPU
  clock can stop without stopping its L1 caches.
- `soc/quad_core_soc_ahb.v` holds inactive harts 1-3 and their L1s in reset,
  masks their AHB request-valid signals, and gates the selected clocks with
  `BUFGCE`. Hart 0's L1 remains available for snoops and writebacks.
- `cache/cache_maintenance_tracker.v` waits for active harts and always
  includes hart 0's live cache. The
  direct-wire `soc/quad_core_soc.v` ties its tracker mask to four active
  harts and ties the new CPU clock input to the common clock.

Before hardware use, run a boot test for each mode, cache/DMA flush tests in
each mode, synthesis, and implementation. No power or timing improvement is
claimed without measured results for this variant.
