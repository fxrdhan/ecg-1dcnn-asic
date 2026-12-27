# Core signoff at 50 MHz

The revised Sky130a and IHP SG13G2 layouts pass setup, hold and electrical checks across all 12 post-route analysis corners. Both layouts pass routing DRC, Magic DRC, KLayout DRC, LVS, antenna checks and the Magic–KLayout XOR comparison.

## Performance and cost

| Core metric | Sky130a original | Sky130a revised | IHP original | IHP revised |
|---|---:|---:|---:|---:|
| Corners meeting setup and hold | 6/9 | 9/9 | 3/3 | 3/3 |
| Worst setup slack (ns) | −1.9607 | +1.2955 | +2.8351 | +3.6265 |
| Worst hold slack (ns) | +0.1041 | +0.1036 | +0.1124 | +0.1368 |
| Most slew violations in one corner | 2,149 | 0 | 0 | 0 |
| Fanout violations per corner | 400 | 0 | 521 | 0 |
| Antenna cells in the layout | 4,105 | 7 | 5,247 | 1 |
| Die area (µm²) | 158,742 | 158,742 | 238,125 | 238,125 |
| Typical clock power (mW) | 0.873721 | 1.189003 | 0.619737 | 1.119558 |
| Typical total power (mW) | 4.536236 | 5.335744 | 6.708287 | 7.053290 |
| Estimated energy per beat (nJ) | 56.98 | 67.02 | 84.26 | 88.59 |

The timing comparison uses the same six RTL files, synthesis strategy, 20 ns period, I/O delays, uncertainty, derating and reset exception. The slowest setup views are `max_ss_100C_1v60` on Sky130a and `nom_slow_1p08V_125C` on IHP. The lowest hold margins occur at `min_ff_n40C_1v95` and `nom_fast_1p32V_m40C`. At a fixed set of constraints, dividing 1,000 by the period in ns minus the worst setup slack gives approximate frequency limits of 53.46 and 61.07 MHz.

Typical power increased by 17.6% on Sky130a and 5.1% on IHP. The estimates come from the **Total** row of each typical-corner power report, at 25 °C and 1.80 V or 1.20 V respectively. Multiplying mW by 12.56 µs gives nJ per uninterrupted 628-cycle inference. These estimates exclude the FPGA wrapper, idle periods and system power. Neither chip has been measured in silicon.

## What changed

The original Sky130a and IHP flows still had overloaded clock branches after clock tree synthesis. The broad diode insertion pass added thousands of extra loads. Smaller clock sink groups, intermediate clock buffers, post-routing design repair and targeted antenna repair brought final fanout violations to zero. The design fanout constraint stays at 10. The IHP library can impose a tighter limit of 8.

On Sky130a, the first revised placement still underestimated capacitive loading on long paths. The final profile uses more conservative wire RC estimates for the slow view during optimization, extra setup margins and a restricted set of delay cells. The resizer can strengthen drivers and insert buffers before detailed routing. The wire estimates are optimization settings, separate from the extracted SPEF used at signoff. All nine Sky130a and all three IHP corners are still present.

Several settings changed together. The comparison measures their combined effect. The cell counts alone cannot explain the change in power.

## Evidence

| Run | Post-route STA | Slow-corner checks | Typical power | Physical checks | All final metrics |
|---|---|---|---|---|---|
| `sky_50mhz_v3` | [9 corners](sky130A/sta_postpnr_summary.rpt) | [max_ss](sky130A/checks_slow.rpt) | [nom_tt](sky130A/power_typical.rpt) | [Summary](sky130A/manufacturability.rpt) | [JSON](sky130A/metrics.json) |
| `ihp_50mhz_v2` | [3 corners](ihp-sg13g2/sta_postpnr_summary.rpt) | [nom_slow](ihp-sg13g2/checks_slow.rpt) | [nom_typ](ihp-sg13g2/power_typical.rpt) | [Summary](ihp-sg13g2/manufacturability.rpt) | [JSON](ihp-sg13g2/metrics.json) |

The [verification record](verification.txt) lists each corner, including fanout, and the functional test results. The asynchronous reset `rst_n` remains outside the synchronous input-delay constraint. The raw reports list drivers without parasitic annotations. LibreLane's filtered count is zero in each corner. The resizer can report a missed optimization margin before routing. The signoff results above use the final, extracted paths.

To reproduce the runs, follow the [LibreLane instructions](../README.md) with LibreLane 3.0.17, SkyWater PDK revision `8afc8346a57fe1ab7934ba5a6056ea8b43078e71` and IHP revision `c4b8b4e5e7a05f375cca3815d51b3a37721fbf5c`. The [original Sky130a](../signoff_sky130a/) and [original IHP](../signoff_ihp_sg13g2/) directories retain the submission evidence.
