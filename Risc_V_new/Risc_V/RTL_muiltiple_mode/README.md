# Boot-selected 1/2/3/4-core RTL variant

This directory is a standalone copy of `rtl/`. The active Vivado project still
uses `rtl/`; add this directory's `files.f` sources to a separate project or
replace the source set deliberately when evaluating this variant. Do not add
both copies at once because they define the same Verilog module names.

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
- If bit 0 is clear, hart 0's pipeline is parked after the CSR write; its
  L1 cache and snoop logic remain live so previously held cache lines can
  still respond to coherence probes. Cache maintenance still includes hart 0
  in this case. This is a logical core-count mode, not power gating.
- Only hart 0 implements this CSR. Access from another hart traps as an
  unknown CSR. Mode writes must be the last step of boot setup, after shared
  code/data for newly released harts are ready. A CSR needs a running hart;
  this design therefore runs hart 0 as the boot controller.
- For example, hart 0 can run `li t0, 14` then `csrw 0x7C0, t0` to run
  cores 1-3 and park itself. The other harts start at their existing
  `RESET_ADDR` values.
- Mode changes while harts are running are intentionally unsupported. A
  system reset returns to single-core mode; software configures the next
  mode during boot. There is no clock gating, so the FPGA area remains that
  of four cores and power savings are unmeasured.

## Changed RTL

- `core/csr_trap_unit.v` stores the write-once mode CSR on hart 0.
- `core/RV32IMA.v`, `core/physical_core_wrapper.v`, and
  `cache/core_l1_wrapper.v` route the mode mask to the SoC.
- `soc/quad_core_soc_ahb.v` holds inactive harts 1-3 and their L1s in reset,
  masks their AHB request-valid signals, and parks hart 0's pipeline when
  bit 0 is clear. Hart 0's L1 remains available for snoops and writebacks.
- `cache/cache_maintenance_tracker.v` waits for active harts and always
  includes hart 0's live cache. The
  direct-wire `soc/quad_core_soc.v` ties its tracker mask to four active
  harts; that variant is not the mode-enabled top.

Before hardware use, run a boot test for each mode, cache/DMA flush tests in
each mode, synthesis, and implementation. No power or timing improvement is
claimed by this RTL copy.
