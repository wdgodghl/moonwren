# Compatibility roadmap

MoonWren targets the official Wren 0.4.0 language and embedding semantics while
keeping the implementation idiomatic to MoonBit. The fixed completion criteria,
reference commit, edge cases, and exclusions are defined in
[`wren-0.4-conformance.md`](wren-0.4-conformance.md). This table reports current
progress and does not redefine that endpoint.

The normative level and evidence mapping is also recorded in the
machine-checked [`compatibility-contract.json`](compatibility-contract.json).
The prose below explains behavior; the JSON contract prevents a claimed area
from losing all test or validation evidence silently.

The broader supported API, optional tooling, security boundary, and non-goals
are defined in [`project-boundary.md`](project-boundary.md). A row marked
implemented here does not make a separate protocol, ABI, or performance claim.

| Area | Status | Notes |
| --- | --- | --- |
| Source spans and diagnostics | Implemented | File, line, column, and cross-module call frames |
| Lexical analysis | Implemented | Punctuation, literals, nested interpolation, comments, and keywords |
| Primitive expressions | Implemented | Precedence, arithmetic, comparison, logic, ranges |
| Variables and blocks | Implemented | Declaration, assignment, lexical environments |
| Branching and loops | Implemented | `if`, `while`, protocol-based `for`, `break`, `continue` |
| Method and getter calls | Implemented | Chaining, signatures by arity, getters, setters, operators, multi-index subscripts, trailing block arguments |
| Core class model | Implemented | Wren 0.4.0 core globals, metaclasses, `type`, `name`, `supertype`, and `is` |
| Core `System` class | Implemented | Captured `print`, `write`, `printAll`, `writeAll`; no-op `gc`; monotonic `clock` |
| Core `Range` class | Implemented | Bounds, endpoint mode, text conversion, exact numeric iteration |
| Core `String` class | Implemented | UTF-8 byte semantics, invalid bytes, raw/multiline strings, byte/code-point views, search, slicing and iteration |
| Core `List` class | Implemented | Construction, indexing, slices, mutation/search, sorting, concatenation, repetition and iteration |
| Core `Map` class | Implemented | Immutable keys, mutation, sparse iterators, entry iteration and key/value sequence views |
| Core `Num` class | Implemented | Parsing, constants, predicates, arithmetic, 32-bit operators, rounding, trigonometry, logs and powers |
| Core `Sequence` class | Implemented | Aggregation, predicates, joining, reduction, lazy transforms and materialization |
| Functions and closures | Implemented | Expression/block bodies, arity, `return`, recursion and captured cells |
| Classes | Implemented | Members, inheritance, declaring-class fields, attributes, overriding, `this` and `super` |
| Fibers | Implemented | Full coroutine semantics across calls, callbacks, constructors and module imports |
| Modules | Implemented | Imports, aliases, isolated scopes, caching and loader API. A missing export during a cycle identifies both modules. Valid cycles reuse partial initialization. |
| Foreign methods | Implemented | Instance/static methods and getters, canonical module binding, values and structured host failures |
| Foreign classes | Implemented | Host allocation handles, handle-aware methods, mixed Wren methods and deterministic shutdown finalization |

Unsupported syntax must produce a structured diagnostic. The parser and
runtime should never report success after discarding an unsupported construct.

Function execution currently supports implicit last-expression results for
compact closures as well as explicit value and bare `return` statements.
Returns propagate through nested blocks, conditionals, and loops. A top-level
`return` is rejected with a source-located runtime diagnostic.

Class declarations create runtime class values with lexically captured method
environments. Constructors allocate independent instances, instance fields are
created on first assignment and default to `null` when unread, and dispatch
selects methods by name and arity. Closures returned from methods retain both
the receiving `this` value and access to its fields. Duplicate signatures are
rejected.

Subclass declarations resolve their superclass when executed. Instance method
and getter lookup walks the superclass chain, constructors call a matching
parent constructor explicitly through `super(...)`, and overridden members can
use `super.member`. The `is` operator recognizes both instance and class
inheritance relationships. Constructors are intentionally not inherited.

Static methods and getters dispatch on class values but, matching Wren 0.4.0,
are not inherited. They support dynamic `this` and lexical `super`. Static
`__fields` are owned by the method's declaring class and initialized on first
assignment. Instance and static signatures may coexist.

`break` and `continue` propagate through nested blocks and conditionals until
the nearest loop consumes them. Function and method calls form hard control-flow
boundaries, preventing a callee from changing its caller's loop state.

List and Map values use runtime identity, so two separately allocated
collections are not equal even when their contents match. Map lookup is
deterministic and returns `null` for a missing key. Keys must be immutable core
values or class values, and a repeated literal key replaces the earlier value.
Map iteration yields key/value entry objects. Wren leaves Map order undefined;
MoonWren currently uses insertion order. The `keys` and `values` getters retain
the source Map and reflect later additions, replacements, removals, and clearing.
List iteration reads the live list through its iteration protocol.
Collection text conversion has a depth bound so recursive structures remain
printable.

`for` uses the same `iterate(iterator)` and `iteratorValue(iterator)` protocol
for built-in and user-defined objects. Range, List, String, Map, and lazy
Sequence values implement this protocol. Sequence transformations keep their
source and callback until iteration, and each traversal receives independent
iterator state. Predicates and membership checks short-circuit. String scalar
indexes and `indexOf` use Wren's UTF-8 byte offsets. A scalar subscript at a
valid boundary returns the code point, while a subscript inside a multibyte
sequence preserves the selected byte. `bytes` and `codePoints` support direct
byte-offset subscripting, including `-1` for a continuation or invalid byte,
and `String.fromByte` preserves every value through 255. Iteration still emits
complete code points. Byte-based range slicing includes valid code points whose
leading byte lies in the range. Orphan continuation bytes are skipped during
iteration and range slicing. Where the upstream range implementation observes
unwritten heap bytes, MoonWren retains unmatched non-continuation bytes safely;
see the allocator-probe accounting in
[`compatibility-audit.md`](compatibility-audit.md). Normal
and byte-assembled strings compare and combine using the stored bytes.

Fiber bodies keep a persistent captured environment and resume values through
statement continuations. Suspension preserves lexical scopes and execution
positions inside blocks, conditionals, `while`, and `for`, including repeated
loop yields without replaying earlier side effects. A directly called function
may suspend when the call is an expression statement, variable initializer, or
return value. Sequence callback continuations preserve both callback state and
the outer iterator across repeated yields. This applies to `each`, `all`, `any`,
predicate `count`, seeded and unseeded `reduce`, and lazy `map`/`where` when
consumed by `toList`, `for`, `each`, a reduction, or composed `skip`/`take`
views. Resumption retains reduce accumulators and values passed back into
`Fiber.yield`, and does not replay a completed portion of the same callback
invocation. A downstream lazy view can still request an accepted upstream value
again through Wren's iterator protocol; in that case an effectful `map`
transformation is invoked again, matching official Wren. User-defined
constructors (including `super`), instance/static methods, getters, operators,
subscript methods, sequence callbacks, and imported modules share the general
continuation path. Transfers between workers form a non-local
scheduling chain: each source
stores its continuation, the target receives the transferred value, and a later
transfer back resumes the saved expression. Transfers to the main Fiber return
control to the embedding call site, while an unreturned transfer completes the
active top-level execution according to Wren semantics.

Foreign methods are resolved using the canonical module name, class name,
static flag, and Wren signature. Callbacks receive the receiver separately from
the ordered arguments and may return any `Value` or a structured failure.
Bindings are immutable for one run and callbacks execute while the interpreter
is suspended. A foreign class
binding allocates an opaque integer handle from constructor arguments. Its
foreign instance methods receive that handle, while methods written in Wren
continue to dispatch normally on the same object. Finalizers run exactly once
when the interpreter run shuts down; exact garbage-collector timing is outside
the source-language compatibility contract.

Imports support `import "module"`, explicit names using `for`, and local aliases
using `as`. Every canonical module owns an isolated top-level environment and
executes at most once. Loader callbacks decide how an importer/specifier pair
maps to canonical source, while the in-memory helper matches names exactly.
Missing modules, missing imported names, duplicate local bindings, and imported
compile errors retain source locations. Cyclic imports reuse the partially
initialized canonical module, matching Wren. Import, function, and method
frames are included when a runtime error crosses module boundaries.

The current automated result is 779 passed, 0 failed, and 22 upstream-skipped
or non-test files from the official Wren 0.4.0 `language` and `core` trees.
