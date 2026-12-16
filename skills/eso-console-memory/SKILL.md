---
name: eso-console-memory
description: "Use when ESO add-on code saves, derives or holds much data."
version: 1.0.0
license: see LICENSING.md
metadata:
  kind: reference
---

# ESO console memory

Holds how the console's shared add-on memory pool behaves, why it grows with no leak, how to tell whose growth it is, and how to write code that keeps it low.

## When to use
- Writing code that saves data, reads it back, or works over many items
- A report that memory climbs, sits high, or met `Low Add-On memory: 70 MB/100 MB`, before calling it a leak

## Rules
1. One 100 MB pool for all add-ons; warning at 70, every add-on switched off at 90, and the last figure an add-on reads before it can be near 70: a menu's closing adds about 10 MB for a moment. Read `GetTotalUserAddOnMemoryPoolUsageMB()` beside `collectgarbage("count")`.
2. Growth without a leak is holes: freed memory the console hands back only in part, worst for many small tables and many mid-size strings. A leak is a heap that stands higher after each collection, in step with something counted.
3. Make less garbage: no tables or strings made per item inside a loop, no re-deriving everything on a refresh, no text grown by `..`.
4. Many items as a few arrays by position; compare by number; reuse scratch tables.
5. Save little: saved data stands at about twice its disk size in memory and is written whole at every menu close.
6. Step the collector (`collectgarbage("step", 1000)` for 1-2 ms a frame) while a job runs; a full collection is a 40-95 ms frame and returns little.
7. Measure at the doors: pool and heap read at every entry from the game, summed by label.

Figures and evidence: [docs/memory.md](../../docs/memory.md).
