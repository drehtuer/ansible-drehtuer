# Confirm the Valheim map redraws after an update

## Why

WebMap's rendered tiles, and its `map_data/` beside the DLL, live under the install path in `data_dir` (`/srv/valheim/data`), not under `/config`. When the image installs a new BepInEx or server build it stages a fresh tree and renames the old one aside, which discards the tiles. They are not backed up. The mod is expected to redraw them from the world save - a minute or two for the zoomed-out map plus the model and texture export - but that has not been observed after a real update on `carcosa`.

## What Changes

- After the first BepInEx or Valheim server update the container applies on `carcosa`, check that the map comes back complete without intervention, and whether explored fog and pins survive.
- If it does not redraw, the write endpoints that would force it (`/api/rerender`, `/api/reexport`) are deliberately disabled (no `announce.token`), so a fix is a decision: a restart, a one-off token, or moving `map_data/` somewhere that survives.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None (watch item; the valheim spec already states that tiles are redrawn after an update).

## Impact

- Observation only, unless the map does not recover.
