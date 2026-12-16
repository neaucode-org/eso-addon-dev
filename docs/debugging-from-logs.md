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
| `CPU time budget of 1000 ms for add-ons reached this frame` | add-ons used the frame's allowance. Group the `[Errors]` lines by frame: the first site is where the time ran out and its stack names the work; later sites that frame are bystanders, and handlers due after it never ran | [console/console-facts.md](console/console-facts.md), Events; [performance.md](performance.md) |
| a game screen (the Inventory) comes up empty with no button working, at its first opening after an add-on was added or removed; the trace carries `callbackInfoIndex` | a listener threw inside the scene's change of state, which ended half way: the listeners are one shared list, and a priority reorders all of it | [console/console-facts.md](console/console-facts.md), Events |
| "only my add-on lost its data" after a restart | the same rollback as below: every add-on went back to the restored save, and yours was installed after it | [console/console-facts.md](console/console-facts.md), Saved variables |
| a counter that starts again at 1 after a restart, `UI loaded` markers that stop hours short | the console rolled back to an earlier save (the corrupt-save prompt, or a crash) | [console/console-facts.md](console/console-facts.md), Saved variables |
| an export that comes back `empty` | nothing is buffered under the selected Scope, most often because it is set to another add-on (LibConsoleLogger's failure reason `"empty"`) | [logs-from-console.md](logs-from-console.md) |

## Suspects
A suspect named by a log stays a suspect until it is switched off, the UI reloaded and the fault gone.
