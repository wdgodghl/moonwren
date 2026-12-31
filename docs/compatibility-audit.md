# Wren 0.4.0 implementation audit

The reference remains commit `4a18fc489f9ea3d253b20dd40f4cdad0d6bb40eb`.
This inventory maps the fixed language and embedding target to implementation
and executable evidence. An implementation entry does not establish equivalence
for every possible input. The target is unchanged by the coverage of a test.

| Target area | Implementation | Executable evidence |
| --- | --- | --- |
| Scanning, literals, comments, interpolation, source positions | `lexer.mbt`, `source.mbt` | `lexer_test.mbt`, `source_test.mbt`, official language suite |
| Recursive-descent parser and AST | `parser.mbt`, `ast.mbt` | `parser_test.mbt`, `program_parser_test.mbt`, official language suite |
| Lexical scope, expressions, branches, loops, closures | `resolver.mbt`, `evaluator.mbt` | `evaluator_test.mbt`, `interpreter_test.mbt`, official language suite |
| Classes, inheritance, static members, this, super, operators | `evaluator.mbt` | `interpreter_test.mbt`, `fiber_test.mbt`, official language suite |
| List, Map, Range, Sequence, Num, String, System | `evaluator.mbt`, `value.mbt` | `core_library_test.mbt`, `value_test.mbt`, official core suite |
| UTF-8 bytes, invalid bytes, byte offsets, code-point views | String kernel in `evaluator.mbt` | `string-unicode-trim`, `string-byte-offsets`, systematic String differential |
| Module loading, caching, cyclic-load diagnostics | `interpreter.mbt`, module evaluator | `interpreter_test.mbt`, module differential fixtures |
| Fiber values, call, yield, transfer, suspend, error propagation | Fiber continuations in `evaluator.mbt` | `fiber_test.mbt`, `fiber-*` differential fixtures, independent reference embedding host |
| Suspension through functions, methods, getters, operators, constructors, iteration and callbacks | Expression and statement continuations | `fiber_test.mbt`, `fiber-iterator-protocol`, lazy-consumer and reduction fixtures |
| Foreign methods/classes, handles, finalization | `foreign.mbt`, `embedding_api.mbt`, persistent VM | `foreign_test.mbt`, `embedding_api_test.mbt`, `vm_test.mbt`, `vm_resilience_test.mbt` |
| Output capture, diagnostic categories and cross-module frames | Runtime context, `diagnostic.mbt`, `source.mbt` | `interpreter_test.mbt`, `foreign_test.mbt`, CLI acceptance |
| Step/depth limits and persistent host state | `interpreter.mbt`, persistent VM | `vm_test.mbt`, `vm_resilience_test.mbt`, VM soak |
| CLI, embedding API, examples and reproducible installation | `cmd/main`, public module API, `examples` | CLI acceptance, public API gate, external installed-package acceptance |
| Optional random/meta modules | `optional_modules.mbt` | `optional_modules_test.mbt`, `standard_modules_test.mbt`, SDK archive execution |
| Build, check, tests, browsers and package distribution | `.github/workflows` | full quality gate, CI, Pages, published-package acceptance |

## Unicode regression and allocator probes

The earlier trim kernel compared encoding bytes independently. Different code
points sharing a leading or trailing byte could corrupt a valid string. The
corrected kernel compares code points and retains complete byte sequences.
Related checks cover live Map views and their source Map's reachability.

Additional regressions cover the concrete lazy-sequence types, public helper
constructors, callable objects used as callbacks, and suspension while a custom
skip count executes an operator. Protocol adapters execute small Wren function
bodies through the same continuation engine. String error payloads captured by
`Fiber.try()` are compared directly rather than normalized away. Inline blocks
are expressions; multiline methods fall through to null. Embedding examples
and host-module sources use those same Wren grammar rules.

The `core-sequence-helpers`, `method-body-semantics`, `string-errors`,
`core-helper-inheritance`, `class-metaclass-identity`, `super-core-dispatch`,
`core-internal-methods`, `class-layout-validation`, `number-text-parsing`,
`number-format`, `core-errors`, and `sequence-join-semantics`
fixtures are also embedded as cross-backend MoonBit tests. The fixture-data
gate compares their inputs and outputs while ignoring MoonBit formatting.

Core helper inheritance preserves each lexical field owner. ClassAttributes
metadata uses the same ordinary instance representation as explicit construction.
Foreign class declarations can exist without an allocator; allocation remains a
host-bound operation. Class creation rejects inheritance from foreign classes,
foreign subclasses of classes with fields, and more than 255 inherited slots.
Static super starts at Class, rather than at a parent's static methods.

The core-error fixture compares 123 observations directly, including argument
labels, missing signatures, numeric special values and join validation order.
Join and collection formatting retain arbitrary bytes in both the program and
expression APIs. A separator is evaluated as a String operand only when the
second element is reached, before that element's toString callback executes.
Formatting and comparator continuations also retain their positions across
suspension.

The systematic gate executes identical Wren programs in MoonWren and an
independent host compiled against the pinned official VM. Results use numeric
byte lists rather than terminal text, preventing NUL or replacement characters
from hiding differences. Every input is also run against the reference with
new allocation bytes filled with `0xa5` and `0x5a`.

Some malformed-string range operations in the reference calculate an allocation
length from leading-byte widths but write only decoded code points. The
unwritten bytes then appear in the returned string. For example, slicing a
one-byte truncated `0xc0` string returns two allocator-dependent bytes. The
test host changes no Wren VM code: only the documented allocation callback is
changed. Different bytes in these runs demonstrate that no portable byte-for-
byte expected value exists for that observation.

Such observations are retained in `.tmp/string-semantics/report.json` under
`allocationDependentObservations` and example outputs, separately from
`comparedObservations` and `mismatchCount`. They are neither counted as passing
nor used to exclude an entire language feature. Allocator-dependent output for
valid UTF-8, or outside the known allocating String operations, fails the gate.
For ranges MoonWren preserves the allocated length and packs decoded characters
at the front. Unwritten trailing bytes are initialized to zero. The gate checks
all allocation-dependent operations separately against a zero-filled official allocator and reports
them as `zeroFilledObservations`. Raw storage, byte lookup and equality are unchanged.

## Search and replacement with 0xff

This concerns the single raw byte `String.fromByte(255)`, not the valid UTF-8
encoding of the character `ÿ`. In the pinned Wren 0.4.0 VM,
[`wrenStringFind`](https://github.com/wren-lang/wren/blob/4a18fc489f9ea3d253b20dd40f4cdad0d6bb40eb/src/vm/wren_value.c#L902-L960)
allocates 255 shift entries (indices 0 through 254). A non-final pattern byte
or the last byte of a mismatched search window can index that table at 255.
[`String.replace`](https://github.com/wren-lang/wren/blob/4a18fc489f9ea3d253b20dd40f4cdad0d6bb40eb/src/vm/wren_core.wren)
calls `indexOf` repeatedly and can reach the same path. Affected builds can
produce different results or fail to terminate. A particular build's output
or timeout is not a portable expectation. Many searches containing this byte
finish without accessing the invalid entry.

MoonWren compares bounded byte spans. `indexOf` returns the first matching
byte offset or -1, and `contains` reports whether a match exists. `replace`
consumes non-overlapping matches from left to right, appends replacement bytes
verbatim and uses the range rules above for intervening text. For example,
replacing both raw 255 bytes in `[65, 255, 255, 66]` with `"X"` yields
`[65, 88, 88, 66]`. Even a missing pattern causes the remaining text to be
sliced. Replacing `"Z"` in `[65, 255, 66]` therefore yields `[65, 66, 0]`
under the initialized range policy. The original string retains its bytes.
No equivalence is claimed for undefined reference behavior.

The string differential records potentially affected inputs under
`unsafeReferenceSearchCases`. It skips only the affected search-dependent
operations in the reference and checks MoonWren's `indexOf` and `contains`
against independent byte searches. [Four-backend tests](../core_library_test.mbt)
also check replacement bytes, repeated matches and missing patterns. These
checks are separate from official reference passes.

## Sequence.any callback values

Sequence.any returns the first truthy callback value, or the last falsey
callback value when none is truthy. Only an empty source defaults to false.
The direct evaluator and both Fiber callback continuation paths retain those
values, including null and object identity, without Boolean coercion.

The sequence-any-results fixture records the pinned official VM's output and
is embedded in the four-backend regression tests. Expression and program API
tests also exercise every false/null input of lengths one through five.
Further checks cover short-circuit effects, repeated callback suspension,
yielding lazy mappings and yielding iterate/iteratorValue methods. Native CLI,
browser and actual SDK archives run matching release regressions.

## Independent lazy source reads

MapSequence.iteratorValue delegates to its source on every invocation and then
calls the mapper. WhereSequence reads while filtering and delegates again when
the consumer requests an accepted value. These are independent protocol calls:
caching the first source value can suppress counters, exceptions, Fiber yields
and changes in the returned data even when an example's final list is unchanged.

The Fiber evaluator follows that delegation through the existing suspended
source-read and mapper continuations. Resuming an in-flight call does not start
another read; requesting another value does. Position-only operations still
advance without invoking iteratorValue or the mapper unnecessarily.

The lazy-source-read-effects fixture captures the pinned Wren VM's complete
output for plain and nested views, changing source values, repeated source and
mapper yields, resumed input, repeated explicit reads and a repeated-read error.
It also checks rejected values, position-only operations, count, join and reduce.
Four-backend tests and the expression API cover the same value semantics. CLI,
SDK archives and installed-package gates execute the frozen fixture; browser
acceptance checks the repeated source calls and yields through the playground.

## Numeric reference configuration

Numeric conversion is checked bit for bit, including signed zero, against a
Linux host built from the pinned VM. The host uses the upstream supported
`WREN_NAN_TAGGING=0` configuration. This avoids a platform-specific NaN bit
pattern being mistaken for a boxed non-number; it changes the representation,
not the Wren library source. Binary64 values are normalized to an exponent
and two exact integer chunks before comparison, so decimal display precision
cannot hide a rounding error. The same gate separately compares the displayed
number, including subnormals, decimal ties and scientific exponent spelling.

Windows C libraries can disagree with Linux `strtod` about subnormal rounding
and ERANGE. The full numeric reference gate therefore runs in Linux CI and
must pass separately from the Windows quality run. Windows reference results
are not silently counted as successful Linux comparisons. The scalar parser
is shared by all four MoonWren backends.

## Interpreting the evidence

The official suite, differential fixtures, generated probes, embedding tests,
and actual distributed artifacts cover different failure modes. None alone
proves universal source-language equivalence. New counterexamples remain bugs
against the fixed target, rather than grounds to narrow that target.

The C ABI, bytecode format, collector timing, performance and the separate
`wren_cli` operating-system extensions remain the original explicit exclusions.
