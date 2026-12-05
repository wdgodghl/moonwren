# Official comparison manifest

- Reference implementation: `wren-lang/wren`
- Release: `0.4.0`
- Commit: `4a18fc489f9ea3d253b20dd40f4cdad0d6bb40eb`
- Compared channel: standard output, one line per `System.print`

| Input | Official Wren 0.4.0 output | MoonWren expectation |
| --- | --- | --- |
| `string-byte-offsets.wren` | `string-byte-offsets.out` | exact match |
| `string-unicode-trim.wren` | `string-unicode-trim.out` | exact match; multibyte trim boundaries, original Map keys, structural code-point decoding, and byte-offset splitting |
| `collection-live-views.wren` | `collection-live-views.out` | exact match; live Map views, helper class identity, and List iteration |
| `core-sequence-helpers.wren` | `core-sequence-helpers.out` | exact match; concrete types, constructors, callable objects, deferred callback errors, and suspension through custom count operators |
| `method-body-semantics.wren` | `method-body-semantics.out` | exact match; inline returns, multiline fallthrough, getters, operators, static methods, and suspension |
| `string-errors.wren` | `string-errors.out` | exact match; captured error payloads and deferred constructor validation |
| `number-rounding.wren` | `number-rounding.out` | exact match; signed half ties, adjacent binary64 values, signed zero, finite extremes, infinity and NaN |
| `fiber-callback-suspension.wren` | `fiber-callback-suspension.out` | exact match |
| `fiber-abort-value.wren` | `fiber-abort-value.out` | exact match; abort payload identity across nested calls |
| `fiber-transfer-error.wren` | `fiber-transfer-error.out` | exact match; error transfer, protected target, sender resumption and null payload |
| `fiber-suspend.wren` | `fiber-suspend.out` | exact match; VM-wide suspension from a nested call |
| `fiber-root-transfer.wren` | `fiber-root-transfer.out` | exact match; transfer through active callers and completion without a caller |
| `implicit-method-scope.wren` | `implicit-method-scope.out` | exact match; implicit getter/setter suspension and lexical method boundaries |
| `fiber-reduce-suspension.wren` | `fiber-reduce-suspension.out` | exact match; accumulator and resumed values |
| `fiber-lazy-map-suspension.wren` | `fiber-lazy-map-suspension.out` | exact match; lazy materialization and resumed output |
| `fiber-lazy-pipeline-suspension.wren` | `fiber-lazy-pipeline-suspension.out` | exact match; nested map/where/skip/take and side effects |
| `fiber-lazy-consumers.wren` | `fiber-lazy-consumers.out` | exact match; join accumulation, contains short-circuit, and count across yields |
| `fiber-iterator-protocol.wren` | `fiber-iterator-protocol.out` | exact match; user-defined iteration, inherited consumers, and streaming output |
| `official-interpolation.wren` | `official-interpolation.out` | exact match; upstream `test/language/interpolation/interpolation.wren` |
| `official-sequence-all.wren` | `official-sequence-all.out` | exact match; upstream `test/core/sequence/all.wren` |
| `official-setter-instance.wren` | `official-setter-instance.out` | exact match; upstream `test/language/setter/instance.wren` |
| `official-setter-result.wren` | `official-setter-result.out` | exact match; upstream `test/language/setter/result.wren` |
| `official-string-bytes.wren` | `official-string-bytes.out` | exact match; upstream `test/core/string/bytes.wren` |

Files prefixed `official-` are unmodified upstream Wren 0.4.0 tests, renamed so
the flat fixture directory retains their category. The `.out` files record the
official 0.4.0 results, not values generated from MoonWren.
`tools/verify-official-wren.ps1` checks them against a supplied official 0.4.0
CLI. CI runs MoonWren against the same inputs and fails on any output difference.
