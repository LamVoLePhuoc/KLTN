# KLTN Vivado handoff memory

Updated 2026-12-19. This is a short handoff for collaborators and AI assistants. Read the cited reports before making new PPA claims. Do not mix device generations or treat estimated power as board measurement.

## Active project

- Project: `Risc_V.xpr`; Block Design: `Risc_V.srcs/sources_1/bd/soc_4core_trial/soc_4core_trial.bd`; intended top: `soc_4core_trial_wrapper`.
- Current project part: `xcvu29p-fsga2577-2L-e` (VCU129), Vivado 2022.2. The BD uses `quad_core_axi_wrapper_ahb` as module reference `cpu0`, plus AXI interconnect, AXI CDMA, AXI BRAM controller, block memory, clock wizard, reset, and System ILA.
- RTL source inventory: `rtl/files.f`; legacy Sv32 inventory: `rtl/files_sv32_legacy.f`. Generated wrapper and runs are created by Vivado. The 113,318,505-byte VCU129 `.bit` in `reports/board-vcu129-quad-cache-100mhz-20261218/` is local/untracked because it exceeds GitHub's normal file limit. `.ltx` and `.mmi` in that directory are tracked.

## Latest VCU129 implementation evidence

Sources: `Risc_V.runs/impl_1/soc_4core_trial_wrapper_utilization_placed.rpt`, `soc_4core_trial_wrapper_power_routed.rpt`, and `soc_4core_trial_wrapper_timing_summary_routed.rpt` (2026-12-18). These generated run files may not be present after a fresh clone.

- Routed hierarchy report supplied 2026-12-19: `report_utilization -hierarchical -hierarchical_depth 6 -file resource_by_ip_vcu129.rpt` on `soc_4core_trial_wrapper` for `xcvu29p-fsga2577-2L-e`. The report was pasted into the handoff conversation; regenerate it from `open_run impl_1` if a local copy is needed. Whole design: 51,748 total LUTs, 51,489 FFs, 268 RAMB36 + 22 RAMB18 = 279 block RAM tiles, 16 DSPs. The standard placed report agrees on these totals.
- Top-level resource ranking below uses sibling IP rows. Parent `cpu0` includes its children; do not add its children again to the whole-design total. Vivado may combine LUTs across hierarchy, so sibling LUT counts need not sum exactly to the top. `dbg_hub` is outside the BD. Clock wizard has 0 LUT/FF/BRAM/DSP in this table but still consumes clocking resources and power.

| BD instance / auxiliary | Total LUTs | FFs | RAMB36 | RAMB18 | DSP |
| --- | ---: | ---: | ---: | ---: | ---: |
| `cpu0` | 43,432 | 39,370 | 232 | 21 | 16 |
| `system_ila_0` | 6,421 | 9,611 | 20 | 1 | 0 |
| `dma0` | 679 | 1,010 | 0 | 0 | 0 |
| `axi_interconnect_0` | 576 | 521 | 0 | 0 | 0 |
| `dbg_hub` (outside BD) | 431 | 741 | 0 | 0 | 0 |
| `mem_ctrl` | 191 | 194 | 0 | 0 | 0 |
| `proc_sys_reset_0` | 16 | 37 | 0 | 0 | 0 |
| `mem_bram` | 4 | 5 | 16 | 0 | 0 |
| `clk_wiz_0` | 0 | 0 | 0 | 0 | 0 |

Within `cpu0`, the four `core0..3` wrappers use 9,303 / 9,342 / 9,335 / 9,312 LUTs respectively, each with 24 RAMB36 + 4 RAMB18 and 4 DSPs. Shared L2 `u_shared_l2` uses 1,102 LUTs, 1,511 FFs, and **136 RAMB36 + 5 RAMB18**; it is the largest single CPU sub-block by BRAM, not by LUT. `u_cache_controller_mmu` uses 1,208 LUTs and 3,432 FFs. `system_ila_0` is debug instrumentation and the second-largest top-level block by LUT/FF.
- Routed estimated power: 3.111 W total = 0.549 W dynamic + 2.562 W device static. Overall confidence: Medium; internal activity was specified for under 25% of internal nodes. This is an estimate, not measured board power.
- Dynamic power by BD hierarchy (W): `cpu0` 0.368; `clk_wiz_0` 0.101; `system_ila_0` 0.063; `mem_bram` 0.008; `axi_interconnect_0` 0.003; `dma0` 0.003; `mem_ctrl` 0.001. `dbg_hub` outside the BD is 0.002. The report does not break `cpu0` into core/L1/L2 power. Values are rounded; hierarchy dynamic excludes device static.
- Routed timing summary: WNS 2.718 ns and WHS 0.009 ns at 10 ns clock constraints; report states all user-specified timing constraints met. This is timing evidence, not hardware workload validation.

To refresh VCU129 IP resources, open the routed design in Vivado and run `report_utilization -hierarchical -hierarchical_depth 6 -file <output-path>`. For deeper CPU power attribution, run a more detailed hierarchy/activity analysis; do not infer per-block power from LUT or BRAM counts.

## Historical xc7z030 baseline (not VCU129 PPA)

Source: `reports/vivado-mdu-pipeline-20261028-114757/` (`utilization_hierarchical_route.rpt`, `power_route.rpt`, `summary.txt`). Device `xc7z030fbv676-1`, 9.800 ns target, route complete, WNS 0.029 ns. This older BD has no System ILA or VCU129 clock wizard, so these figures are not a direct comparison to the current VCU129 build.

| Hierarchy | LUTs | FFs | RAMB36 | RAMB18 | DSP | Estimated dynamic W |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Whole design | 53,415 | 38,507 | 224 | 20 | 16 | 1.147 |
| `cpu0` | 51,903 | 36,721 | 208 | 20 | 16 | 1.131 |
| `axi_interconnect_0` | 583 | 536 | 0 | 0 | 0 | 0.003 |
| `dma0` | 719 | 1,010 | 0 | 0 | 0 | 0.004 |
| `mem_bram` | 4 | 5 | 16 | 0 | 0 | 0.007 |
| `mem_ctrl` | 189 | 198 | 0 | 0 | 0 | 0.002 |
| `proc_sys_reset_0` | 18 | 37 | 0 | 0 | 0 | not itemized |

Inside `cpu0` in that historical resource report: `u_shared_l2` = 11,872 LUTs (8,192 LUTRAM), 1,509 FFs, 112 RAMB36 + 4 RAMB18; each `core0..3` wrapper = about 8,568–8,583 LUTs, 5,341–5,343 FFs, 24 RAMB36 + 4 RAMB18 and 4 DSPs; `u_cache_controller_mmu` = 1,949 LUTs and 3,394 FFs. Thus the shared L2 is the largest *individual CPU sub-block by LUT and BRAM* in this baseline; `cpu0` is the largest top-level IP by resources and estimated power. The historical power report does not split `cpu0` further.

## Collaboration and Vivado troubleshooting history

1. A collaborator opened the project on another machine. Vivado warned that `rtl/legacy_2core/RV32_IP_Wrapper.v` and `sim/tb_top.v` were missing. Both are stale project references; neither file exists in this repository. Their absence is separate from the bitstream.
2. `Save Project As` produced a `Risc_V_clean` copy and the BD failed to open. We initially guessed the System ILA XCI was missing. Later Tcl output showed both System ILA and CPU XCI were visible in the original project, so that guess was not established as the current root cause. Avoid making further claims about the clean copy without checking its actual file paths.
3. The collaborator's Vivado used manual compile order; `update_module_reference` failed to resolve `quad_core_axi_wrapper_ahb`. Set `SOURCE_MGMT_MODE All`, verify `rtl/soc/quad_core_axi_wrapper_ahb.v` is registered, update compile order, then validate the BD. The BD itself references `cpu0` as `xilinx.com:module_ref:quad_core_axi_wrapper_ahb:1.0`.
4. Vivado automatically chose `quad_core_axi_wrapper_ahb_bootable` as top when the generated BD wrapper was temporarily invalid. A later check showed `soc_4core_trial_wrapper.v` existed under `.gen`; set `top` back to `soc_4core_trial_wrapper` and verify before synthesis. If Vivado warns it will auto-select a replacement top, cancel the run and diagnose first.
5. Once BD validation and top are correct, synthesize, implement, and generate the bitstream. Do not use `scripts/build_soc_4core_trial.tcl` as a repair command on an existing BD: it removes the existing BD before recreating it. `scripts/run_board_bitstream.tcl` still checks `sys_clk`, whereas the current VCU129 wrapper has `CLK_IN1_D_0_clk_p/n`; inspect and reconcile that script before relying on its release gate.

Never treat a friend's screenshot or an earlier run as proof of their local successful build. Record their Vivado version, part, project path, first ERROR, top module, and current run status when debugging.
