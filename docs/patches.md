# The patches

| Patch | For | What it does |
|---|---|---|
| `dxmt-0.81-split-tessellation.patch` | DXMT v0.81 | see below |
| `dxmt-0.81-dx12.patch` | DXMT v0.81, after the one above | [DirectX 12](dx12.md) on AMD cards, experimental |
| `wine-11.23-darwin-msync.patch` | Wine 11.23 | Windows sync objects in shared memory (from Blacksmith) |
| `wine-11.23-display-lock.patch` | Wine 11.23 | fixes a deadlock when a game changes displays |

The DXMT patch has grown past its name:

- splits large tessellated draws, which AMD cards otherwise draw with pieces missing
- images uploaded when a batch is full are no longer lost
- an image leaves its slot when it becomes the target, even if the slot held a read-only image before
- tessellated and geometry shader draws follow a switch between 16-bit, 32-bit and no indices
- `ClearView` stays inside the target; plain `SetConstantBuffers` resets an earlier offset
- unbound UAV slots are passed on, and runaway shader loops are limited and logged
- debugging aids: a frame recorder (`DXMT_TRACE_PATH`) and names for render passes (`DXMT_LABEL_PASSES=1`)

The slot and index fixes were found through Madeira, which has its own versions. `tests/rebind.c` checks both.

`bin/build-dx12` builds DXMT with both of its patches. There is no script for the others yet. Built files go in `build/patched/`, laid out like `engine/run/`
(for example `build/patched/lib/wine/x86_64-windows/d3d11.dll`), and `bin/build-engine` copies them in.
DXMT's Windows files also need `winebuild --builtin FILE`, or Wine won't use them.
