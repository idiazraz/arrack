# Comparing GPU freezes

**Not run yet. It can freeze the graphics card and restart the Mac.** Save your work, close everything else, and stay at the computer.

NotProton-Intel found that two changes stopped its MoltenVK freezes on an RX 6950 XT: asking Metal for the status of every
pass, and running compute work one piece at a time. DXMT uses Metal differently, so this is a lead and not a known cause.
Both changes are switches here, and both are off:

| Run | `DXMT_ENCODER_STATUS` | `DXMT_SERIAL_COMPUTE` |
|---|---|---|
| `plain` | off | off |
| `status` | on | off |
| `both` | on | on |

`DXMT_LABEL_PASSES=1` and `ARRACK_GPU_LOG=1` also turn the pass status on, so the test removes them. World of Tanks on the test Mac
had `DXMT_LABEL_PASSES=1` in its settings while the graphics card was still resetting, so status alone is unlikely to be enough.

## Run it

Use an engine built with `bin/build-dx12`, a scene that repeats itself such as a replay or a benchmark, and the same
settings throughout:

    export ARRACK_PREFIX="/path/to/compatdata/APPID/pfx"
    tests/freeze-ab.sh --engine /path/to/engine --appid APPID --out ~/freeze-test GAME.exe [args...]

This prints the plan and starts nothing. Add `--run` to start: nine runs of up to ten minutes, so about an hour and a half.
Change that with `--rounds` and `--seconds`. It closes the game itself after each run, without saving.

It stops at the first freeze and won't start again until you restart the Mac and remove the `STOP` file. The same command then goes on with
the next run. A run cut off by a crash of the whole Mac is noted too.

## Read it

`results.tsv` has a line for each run. Compare how many `plain`, `status` and `both` runs froze, and how many seconds they lasted.
Leave out `invalid` runs, where a switch wasn't seen working.

- If `plain` never freezes, the test says nothing. Use a longer or heavier scene.
- One freeze more or less is chance. As a guide, three out of three against none out of three still happens by luck 1 time in 20.
- Compare the frame logs too: serial compute can cost speed.
