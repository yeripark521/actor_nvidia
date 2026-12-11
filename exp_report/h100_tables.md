## Run status

- 256 actors: PASS 324
- 64 actors: 

## IV-A Overview (256 actors, large inputs)

| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |
|---|---|---|---|---|---|
| hs | - | - | - | - | (0 designs finished, baseline missing) |
| ps | - | - | - | - | (0 designs finished, baseline missing) |
| tm | - | - | - | - | (0 designs finished, baseline missing) |
| ig | - | - | - | - | (0 designs finished, baseline missing) |
| pl | - | - | - | - | (0 designs finished, baseline missing) |
| pm | - | - | - | - | (0 designs finished, baseline missing) |
| rp | - | - | - | - | (0 designs finished, baseline missing) |
| ts | - | - | - | - | (0 designs finished, baseline missing) |
| bf | 37.2x | 22.1x | `o2s0e1` | 1.41 | `o0s0e0` |
| geomean | 37.2x | 22.1x | | 1.41 | |

All 3 (app, size) cells: baseline is the slowest in 3; `o1s0e1` is within 3.7% of the fastest in 0; its worst ratio is 1.41.

