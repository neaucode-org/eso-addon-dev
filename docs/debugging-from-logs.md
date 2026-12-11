# Debugging from logs

Evidence is the exported log. Chat output, screenshots and diffs against other add-ons are not: on a console an error is swallowed, a throwing hook silently aborts the game's call chain, and "nothing happened" usually means "I could not see it".

## The loop
1. **Read the `[Errors]` lines first.** A post-hook that throws inside a scene change leaves the scene stuck "hiding" with no visible error (field: a nil index in an `OnTargetChanged` post-hook aborted the bank's hide sequence; the export carried the stack trace).
2. **Instrument the boundary, not the theory.** Log the entry of every engine callback with `tostring(arg)` and `type(arg)`, the first few values of anything decoded, and every early `return` with its reason. Example of what that finds: engine control handles are `userdata`, so a `type(c) == "table"` guard rejected every compass pin, with no error.
3. **Release, reproduce, export, read.** Fix what the log shows, then let the next export show it fixed.
4. **Strip** the instrumentation to lines behind a debug setting; keep the export command.

## Reading the common failures
| The log shows | It means | Read |
|---|---|---|
| `Attempt to access a private function '<Name>' from insecure code` | add-on code called or read a private function, or a closure born on an add-on's stack reached one | [console/console-facts.md](console/console-facts.md), Calls and Trust |
| `... callstack became untrusted N stack frame(s) from the top` | count N frames down from the function that raised (frame 0): that frame is the untrusted closure; where it was created names the fault | same |
| `Low Add-On memory: 70 MB/100 MB` | the shared add-on memory pool reached the warning; at 90 the game switches add-ons off and reloads the UI | [memory.md](memory.md) |
| `CPU time budget of 1000 ms for add-ons reached this frame` | add-ons used the frame's allowance (text reported by add-on authors; not yet seen in logs here) | [performance.md](performance.md) |
| a counter that starts again at 1 after a restart, `UI loaded` markers that stop hours short | the console rolled back to an earlier save (the corrupt-save prompt, or a crash) | [console/console-facts.md](console/console-facts.md), Saved variables |
| an export that comes back `empty` | nothing is buffered under the selected Scope, most often because it is set to another add-on (LibConsoleLogger's failure reason `"empty"`) | [logs-from-console.md](logs-from-console.md) |

## Error Catcher
`projects/error-catcher` is a debugging add-on that writes into the same log: every untrusted button and dialog with the add-ons on the stack when it was built, who hooks which game function and when, the load order, the memory pool over time and at each crash, long frames, and the record of the last session when the game crashed. Its README has the table of its lines. A crash writes nothing, so its figures are those of the last save before it.

A suspect named by a log stays a suspect until it is switched off, the UI reloaded and the fault gone.
