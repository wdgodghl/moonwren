# Wren 0.4.0 conformance target

MoonWren targets the language and embedding semantics of the official Wren
0.4.0 release. The reference baseline is `wren-lang/wren` tag `0.4.0`, commit
`4a18fc489f9ea3d253b20dd40f4cdad0d6bb40eb`.

## Definition of done

The compatibility milestone is complete only when all of the following are
true:

1. Wren 0.4.0 lexical grammar, expressions, statements, functions, classes,
   modules, core classes, and error categories used by the official language
   test suite are implemented or listed in the exclusions below.
2. String values preserve arbitrary bytes. Indexes and search results are
   UTF-8 byte offsets, `.bytes` exposes every stored byte, `.codePoints`
   reports `-1` for an invalid UTF-8 byte, and slicing can preserve invalid
   byte sequences.
3. A fiber may suspend from any depth in its active Wren call stack, including
   a function, instance/static method, getter, operator method, and a callback
   invoked by a sequence operation. Calling or transferring back resumes the
   same stack without replaying completed side effects.
4. Modules and foreign method/class bindings reproduce the documented Wren
   VM behavior at the source-language boundary.
5. Every adopted official case passes MoonWren's automated conformance suite.
   Differential fixtures compare standard output, final value where exposed,
   and normalized compile/runtime error category against the official CLI.

This is a fixed compatibility endpoint, not an open-ended promise to add
features gradually. The feature matrix in `compatibility.md` records current
progress separately from this endpoint.

The upstream source-language suite currently reports:
779 runnable `language` and `core` cases pass, with 0 failures; 22 upstream
files are marked `skip` or `nontest` and are reported separately. These finite
results are compatibility evidence, not proof of equivalence for every possible
source program. The fixed endpoint above remains the target.

## Included edge cases

### Numeric rounding

`Num.round` rounds to the nearest integer with half ties away from zero, as
in the pinned Wren 0.4.0 implementation. This differs from MoonBit's native
rounding policy. The `number-rounding` fixture compares both signs, adjacent
binary64 values around half integers, signed zero, subnormal and large finite
values, infinities, and NaN. Host API tests construct adjacent inputs from
their exact IEEE-754 bits and check the returned bits on all four backends.
Separate parsing tests verify those bits for decimal literals and
`Num.fromString`, before testing the rounding operation itself.

### UTF-8 byte semantics

`trim(chars)`, `trimStart(chars)`, and `trimEnd(chars)` match code points, not
individual UTF-8 bytes. `string-unicode-trim` checks distinct characters that
share encoding bytes, all three operations, and lookup through the original
Map key. The systematic string gate also covers byte-assembled strings,
continuation-byte iteration, structural code-point decoding, slicing, split,
replacement, and original-byte Map lookup.

The conformance suite includes multibyte code points and invalid bytes:

```wren
var text = "Aé𐍈"
System.print(text.count)          // 3
System.print(text.bytes.count)    // 7
System.print(text.indexOf("𐍈"))  // 3
System.print(text[1])             // é
System.print(text.codePoints[2])  // -1 (continuation byte)

var invalid = String.fromByte(255)
System.print(invalid.bytes[0])     // 255
System.print(invalid.codePoints[0])// -1
```

### Suspension across calls

The conformance suite includes suspension inside callbacks and methods:

```wren
var worker = Fiber.new {
  (1..3).each { |number| Fiber.yield(number * 2) }
  return "done"
}
System.print(worker.call()) // 2
System.print(worker.call()) // 4
System.print(worker.call()) // 6
System.print(worker.call()) // done
```

The final suite also covers a yield reached through an instance method and a
getter, and verifies that locals and side effects before the yield are not
recreated on resume.

The callback boundary is also checked at the sequence operations that retain
additional state: seeded and unseeded `reduce` retain the accumulator and the
value returned from `Fiber.yield`; lazy `map` and `where` retain their source
iterator when materialized or traversed through composed `skip`/`take` views.
The `fiber-lazy-consumers` fixture also covers lazy `join`, `contains`, and
the `count` getter. It checks that `contains` stops on the first match and that
the separator and partial result of `join` survive multiple suspensions.
The `fiber-iterator-protocol` fixture compares yields from user-defined
`iterate` and `iteratorValue` methods, inherited sequence operations, a
`List.sort` comparator, and callbacks reached through output formatting. It
also checks that obtaining iterator tokens, skipping elements, and testing
emptiness defer lazy transformations until a value is read. It covers a
filter whose predicate must read the mapped value, and runs the skip case
both inside a Fiber and at module scope.
The checked-in `fiber-reduce-suspension`, `fiber-lazy-map-suspension`, and
`fiber-lazy-pipeline-suspension` fixtures record exact official Wren output.
CI builds the pinned Wren 0.4.0 CLI and independently reproduces every `.out`
file before accepting MoonWren's matching result.

## Explicit exclusions

The compatibility claim includes Wren 0.4's optional `random` and `meta`
modules. It does not include the separate `wren_cli` application's
filesystem/process/terminal modules, the C API's binary ABI, the official VM's
garbage collector timing, bytecode format, object layout, performance, or
memory usage. MoonWren provides a MoonBit embedding API in place of the C ABI.
These exclusions do not remove any Wren 0.4.0 language or core-library
semantics from the target.

## Differential fixtures

The `fiber-abort-value` fixture checks that a nested abort preserves object
identity through `Fiber.try()` and `Fiber.error`, including objects with a
custom `toString`. The foreign-binding tests exercise a resumed sequence
callback that calls an imported foreign class method, verifying the host
argument, source location, caller frame, and finalization.

The `fiber-transfer-error` fixture checks error delivery to a protected Fiber,
object identity, resumption of the sender, and the behavior of a null payload.

The `fiber-suspend` fixture checks that suspension reached through a nested
function stops the current VM execution before its callers continue. A
persistent-host test resumes the suspended Fiber and verifies that effects
before suspension occur once.
Module entry points retain distinct root Fibers. Host transfers may resume a
root directly or resume a suspended child and return through its existing
caller chain. Tests also retain `try` protection across the host boundary and
reject `call` on a root or a child that still has a caller.
The reference-only host in `conformance/embedding` independently checks these
resumption paths against the pinned official VM. Reproduce its outputs with
`./tools/check-fiber-host-reference.ps1 -WrenRoot /path/to/wren-0.4.0`.

Cases under `conformance/wren-0.4.0` contain a Wren input and the output
captured from the official 0.4.0 CLI. `tools/check-conformance.ps1` runs the
same inputs through MoonWren and compares their output byte-for-byte. When an
official `wren` executable is supplied, the reference can be independently
reproduced and version-checked with:

```text
./tools/verify-official-wren.ps1 -WrenExecutable /path/to/wren
```

The complete upstream suite can be run from an official Wren 0.4.0 checkout:

```text
./tools/check-official-suite.ps1 -WrenRoot /path/to/wren-0.4.0
```

That audit compares expected output and compile/runtime diagnostic locations
encoded by the upstream tests. CI checks out tag `0.4.0` and runs this command
after the normal MoonBit check, build, and unit-test stages.

Normative references:

- [Wren 0.4.0 release](https://github.com/wren-lang/wren/releases/tag/0.4.0)
- [String byte and code-point semantics](https://wren.io/modules/core/string.html)
- [Fiber full-coroutine semantics](https://wren.io/concurrency.html#full-coroutines)

