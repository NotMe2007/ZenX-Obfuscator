# Step: Vmify

Constructor key: `Vmify`.

`Vmify` compiles the AST into per-function register instructions, constants, and prototype data, then emits Lua code with an interpreter that executes that data. This is the table-backed register VM step. It compiles the AST directly; it does not first apply `Cff`.

Each emitted chunk uses a generated instruction layout. Opcode IDs are
permuted, and the operand fields use a permuted selection of slots 2 through 5;
slot 1 always stores the opcode. The same layout applies to the root function
and its child prototypes. For the same input, configuration, and Lua runtime,
a fixed pipeline seed reproduces the layout.

Prototype fields use per-emission numeric keys; Vmify introduces no fixed
string keys for its internal tables. Every function's data (instructions,
constants) is its own chunk: a string of digits with a shuffled alphabet plus
the function's own strings, and the format (digit base, hash constants, which
number means which kind of value) and the order of the runtime code change per
build. Only the main function is unpacked at start. Every other function is
unpacked, and its strings decrypted, the first time it is called, so a memory
dump only finds the functions that already ran and big scripts start much
faster. Strings that two or more functions use are kept in one shared list.

The VM's strings (the script's own strings and names) are stored encrypted
with the key of their chunk, and shared strings with the main chunk's key, so
they can only be read after the chunk's digits are parsed, hashed and its seal
followed down the chain. The cipher's constants and form change per build.
EncryptStrings and SplitStrings leave these strings alone (they are already
locked), so a static decoder for EncryptStrings only finds the VM's own
runtime strings, never the script's.

Each chunk only unpacks correctly when it was not edited (the tamper lock).
The key of a function's chunk is locked inside the chunk of the function that
creates it, so the lock is a chain from the main function down. A damaged
chunk empties every table the VM unpacked so far, so the whole script stops
even if the call was inside a `pcall`. In Medium, Cff flattens the code around
the VM but keeps the decoder native. Source-program strings and keys retain
their normal semantics.

## Settings

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `Aliases` | number | `3` | up to this many opcode numbers per instruction type (`1..4`), each reading its operands in a different order; `1` turns it off. With aliases or decoys on, the numbers are picked at random from `1..4095` every build |
| `Decoys` | number | `12` | handlers that look real but are never used (`0..64`) |
| `MaskOpcodes` | boolean | `true` | mix each opcode with its position and a key of its own function, so the same instruction is stored as a different number each time, and a number means something different in every function |
| `Mutate` | boolean | `true` | a new VM every build: each handler is written one of several equal ways, the dispatch tree is split at random points, every function numbers its registers in its own random order, and a random set of instruction pairs that often follow each other become one instruction with one handler (fewer dispatches, so usually a little faster) |
| `ShuffleBlocks` | boolean | `true` | light control flow flattening inside the VM: each function's code blocks are put in a random order (the first stays first), every block ends in a jump or a two-way branch, and jumps go through a per-function table of states in random order, so the code no longer reads top to bottom. Costs about 5% speed and 4% size |

## Example

```lua
{ Name = "Vmify", Settings = { Aliases = 2, Decoys = 8, MaskOpcodes = true, Mutate = true, ShuffleBlocks = true } }
```

## Evaluation order

Like Lua and Luau, a local of the running function is read when the
instruction that uses it runs: in `x + f()`, `x[f()]`, `t[k] = f()`,
`{[k] = f()}` and `x += f()` a change `f` makes to `x` is seen. Fields,
globals, upvalues and `..` operands are read before the call.

`Vmify` is a different step from `Cff`, which performs control flow flattening. If an older config used `Vmify` to select the former control flow flattening behavior, change that step to `Cff`. The `Vmify` name now selects the register VM.
