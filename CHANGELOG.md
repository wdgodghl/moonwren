# Changelog

## Unreleased

## 0.10.6 - 2026-12-27

- preserve Wren's range length and packed character positions for malformed
  text, initializing unwritten trailing bytes to zero

- require MoonBit 1.0.0-rc3 and pin compiler and core across workflows
- refresh the generated API snapshot for the new header comment only
- distribute updated MoonBit core notices with the compiled SDK and website
- separate runtime state, dispatch, collection, Fiber and GC code while retaining core coverage accounting
- compare Wren fixture output line by line with ordinal equality, including trailing blank lines

## 0.10.5 - 2026-12-11

- read a mapped sequence's underlying iteratorValue anew for every requested
  value, preserving side effects, changing values and repeated-read failures;
- retain each in-flight source read and mapper call across Fiber suspension,
  including nested maps, filters, skip/take views and explicit repeated reads;
- compare the complete call and yield trace against Wren 0.4.0 on all four
  backends and gate the native CLI, browser, SDK archive and installed package.

## 0.10.4 - 2026-12-11

- preserve the original last falsey callback result in Sequence.any, including
  null, in direct execution and both Fiber continuation paths;
- keep empty sequences returning false and short-circuit at the first truthy
  callback result without converting the returned value to a Boolean;
- compare frozen Wren 0.4.0 results across all four backends, exercise every
  false/null input up to length five, and verify suspension in callbacks,
  lazy mappings and iterator protocols;
- gate the same behavior in the native CLI, browser, SDK and installed package.

## 0.10.3 - 2026-12-05

- match Unicode code points in all three String trim overloads, preserving
  valid UTF-8 and byte-identical Map keys when characters do not match;
- align String and code-point iteration with Wren's continuation-byte rules,
  retain structural decoding, and accept surrogate values in fromCodePoint;
- use Wren's byte-offset slicing rules in split, replace, and trim;
- retain live Map key/value views, helper class identity, and their source
  Maps through explicit collection;
- expose concrete sequence helper classes and constructors, defer callback
  validation until invocation, and resume callable-object callbacks;
- match capturable String errors and validate inline blocks strictly; multiline
  methods return null unless they return explicitly;
- use legal Wren block syntax in embedding examples and built-in host modules;
- add concrete lazy-sequence, ClassAttributes and System variants to CoreClass;
- support inheritance from all script-defined core helper classes and Object,
  preserve distinct user metaclasses, and retain their definitions during GC;
- add UserMetaClassValue to the public Value enum;
- parse hexadecimal floating-point text, infinities, NaN and ASCII whitespace,
  preserve signed zero, and diagnose numeric range failures before suffixes;
- match signed 64-bit hexadecimal source literals and reject numeric separators;
- format numbers from their exact binary64 values, including subnormals,
  decimal ties to even, and two-digit scientific exponents;
- implement ClassAttributes construction, metadata identity and inheritance,
  System subclassing, core internal methods, and suspended sorting helpers;
- validate foreign superclasses and inherited field limits, allow unallocated
  foreign declarations, and resolve static super against Class;
- match capturable core argument and dispatch errors, preserve raw bytes in
  collection formatting and join, and defer separators until they are used;
- retain Wren's NaN and signed-zero choices in min/max and accept reversed
  clamp bounds using the original conditional order;
- compare systematic Unicode and arbitrary-byte cases against the pinned VM,
  report allocator-dependent upstream results separately, and gate native,
  browser, SDK archive, and installed-package regressions.

## 0.10.2 - 2026-11-30

- retain complete Wren MIT and MoonBit core license notices in the deployed
  page, compiled JavaScript, static distribution, and JavaScript SDK archive;
- share web assembly between local builds and Pages instead of maintaining
  an independent deployment file list;
- verify actual distribution files, SDK tarballs, and deployed HTTP responses,
  and reject missing or truncated upstream notices before deployment.

## 0.10.1 - 2026-11-30

- match Wren 0.4.0 `Num.round` behavior at half integers on both sides of zero;
- compare fractional magnitudes without an intermediate addition of 0.5,
  preserving adjacent floating-point values, negative zero, and extreme values;
- parse decimal literals and `Num.fromString` values with correctly rounded
  binary64 conversion so inputs retain their position around rounding boundaries;
- add cross-backend bit-level tests and an independently recorded Wren
  comparison for rounding boundaries, infinities, and NaN.

## 0.10.0 - 2026-11-28

- require MoonBit 1.0.0-rc1 and verify all CI targets with
  `1.0.0-rc1+3c0520448`;
- stop script execution when a nested Fiber suspends the VM and retain its
  continuation for a subsequent host operation;
- retain distinct root Fibers and resume suspended caller chains through
  host transfers, including errors caught by an earlier `try`;
- end execution when a transferred Fiber without a caller completes;
- preserve implicit getter/setter continuations and Wren method scope boundaries;
- execute long loops and sequence callbacks without growing the host stack,
  retain separate loop-variable cells, and validate callback arity;
- migrate derived traits and numeric conversions to the rc1 toolchain.

## 0.9.9 - 2026-11-15

- transfer control and the original error value through `Fiber.transferError`,
  retaining the sender's continuation and allowing a protected target to
  catch the value;
- handle `transferError(null)` as a normal transfer and reject transfers to
  finished or aborted Fibers.

## 0.9.8 - 2026-11-15

- preserve the original value passed to `Fiber.abort` in `Fiber.try()` and
  `Fiber.error`;
- preserve caller frames when an imported function or a resumed sequence
  callback fails, including errors raised by a foreign method;
- expose the original host abort message to Wren while retaining structured
  diagnostics for failures that reach the embedding API.

## 0.9.7 - 2026-11-15

- resume Fibers through user-defined iterators, sequence consumers, sort
  comparisons, and nested collection formatting;
- preserve Wren iterator timing, comparator order, and streaming output;
- identify missing exports in circular imports and preserve import frames
  when a suspended module fails after resuming.

## 0.9.6 - 2026-11-07

- preserve Fiber yields, resumed values, and iterator position when lazy
  sequences are consumed by `join`, `contains`, or the `count` getter;
- compare these operations with Wren 0.4.0, including empty sequences,
  short-circuiting, and callback side effects before and after a yield.

## 0.9.5 - 2026-11-07

- preserve Fiber suspension and resumed values through seeded and unseeded
  `Sequence.reduce`, lazy `map`/`where` pipelines, `skip`/`take`, `toList`,
  `each`, and `for` iteration without replaying completed callback effects;
- add official Wren 0.4.0 output fixtures for reducing and materializing lazy
  callbacks, and reproduce every fixture with a pinned official CLI in CI;
- redistribute Wren's complete MIT copyright and permission notice alongside
  the upstream tests and adapted optional-module reference behavior;
- make differential fuzzing build the Wren 0.4.0 reference on current Linux,
  separate the latest harness from the tagged candidate checkout, and retain
  preflight failure summaries;
- restrict generated class and Map programs to official Wren semantics and
  compare failed executions by exit category and source line instead of
  implementation-specific diagnostic prose;

## 0.9.4 - 2026-10-31

- add a machine-checked 22-area compatibility contract with explicit
  supported, optional, experimental, and excluded levels;
- add persistent-VM combination tests for resource failure recovery, Fiber
  suspension, garbage collection, hot-reload generation changes, foreign
  callback failures, and invalid host handles;
- add a daily 10,000-operation VM soak with bounded reachability and exact
  foreign-finalizer accounting;
- raise the coverage gates to 70% repository-wide and 74% for the core
  lexer/parser/resolver/evaluator/interpreter/embedding execution paths;
- expand daily official-Wren differential fuzzing with three deterministic
  seeds, closures, classes, sequences, byte strings, time budgets, retained
  summaries, mismatch metadata, and 90-day minimized reproducers;
- add the independent `moonwren-json-pipeline` Mooncakes consumer application
  with JSONL input, persistent rules, host audit callbacks, resource limits,
  five cross-target tests, and exact CLI output acceptance.

## 0.9.3 - 2026-10-31

- add repository-external Mooncakes library and CLI acceptance;
- add Chromium, Firefox, and WebKit UI and Worker end-to-end tests plus a
  post-deployment Pages smoke test;
- test the MoonBit 0.10.16 floor and native CLI behavior on Windows and macOS;
- guard the public API, coverage baseline, repository hygiene, and release
  evidence in automated quality gates;
- run deterministic official-Wren differential fuzzing on a scheduled workflow;
- add validation, security, contribution, support, release, API stability, and
  Chinese quick-start documentation.

## 0.9.2 - 2026-10-30

- define a single Wren 0.4.0 embedding boundary with explicit supported,
  optional, experimental, security, and non-goal sections;
- add reproducible getting-started and testing guides, local documentation and
  release-metadata gates, and six native CLI acceptance cases;
- strengthen CI with all-target tests, CLI acceptance, documentation checks,
  consistent release metadata, and an uploaded official conformance report.

## 0.9.1 - 2026-10-30

- raise the minimum supported MoonBit compiler to 0.10.16 and verify the
  project and CI with MoonBit 0.10.18+6c83a7f62.

## 0.9.0 - 2026-10-29

- add context-aware foreign bindings that safely materialize nested List, Map,
  Range, byte String, and existing values inside the receiving VM;
- extend the capability-limited filesystem module with directory listing;
- make the hybrid bytecode backend accept classes, closures, modules, Fibers,
  and structured loop control through explicit, profiled semantic instructions;
- add named-module bytecode compilation plus loader/foreign-binding execution;
- add deterministic `MWDS1` deployment bundles with UTF-8 SHA-256, capability
  manifests, compiler-cache metadata, external signing hooks, and tamper checks;
- add a transport-neutral language service for diagnostics, symbols,
  completion, hover, definition, references, and validated rename edits;
- add a live-VM debug adapter session for breakpoints, step commands, visible
  variables, stop history, and termination;
- add a browser/Node ES module SDK with structured results, TypeScript types,
  execution limits, a Worker entrypoint, a runnable Node example, and CI smoke tests;
- add portable JSON, Base64, URL-component, SHA-256 name UUID, and
  scheduler-mediated HTTP modules with structured host request snapshots;
- add a bounded multi-tenant VM pool with opaque leases, tenant concurrency
  limits, isolated reset, use-count rotation, invalidation, and statistics;
- add deterministic scheduler record/replay with portable `MWR1` logs,
  workload binding, host-owned responses, and first-divergence diagnostics;
- add atomic multi-module hot reload with dependency ordering, cyclic state
  migration, host archive transforms, and full failure rollback;
- add bounded VM telemetry with subscribers, evaluator/resource/foreign/GC
  metrics, Prometheus exposition, and Chrome/Perfetto trace export;

## 0.8.0 - 2026-10-28

- add built-in Wren 0.4-compatible `random` and `meta` optional modules with
  isolated generator state, runtime compilation, evaluation, and module
  variable discovery;
- add a deterministic cooperative `VmScheduler` plus built-in `timer`, `task`,
  and `scheduler` modules for sleeps, child tasks, joins, races, cancellation,
  and host-delivered requests;
- add opt-in `moon/io` and `moon/env` host modules with per-VM capabilities,
  root-confined relative paths, independent read/write grants, UTF-8 byte
  limits, and explicit environment allowlists;

## 0.7.0 - 2026-10-27

- add generation-safe asynchronous host tasks that retain suspended Fibers and
  yielded request values across later VM calls and garbage collection;
- add a live interpreter debugger with source breakpoints, visible locals,
  call depth, step-into/over/out commands, and controlled termination;
- add integrity-checked `MWS1` state archives for selected module globals,
  preserving raw strings, shared List/Map identity, and cyclic graphs;
- document the production embedding patterns and add a runnable runtime-tools
  example plus focused regression tests.

## 0.6.0 - 2026-10-25

- add cached method handles, typed retained List/Map access, result-delivery
  callbacks, host probes, and safe-boundary automatic garbage collection;
- extend the bytecode backend with collections, subscripts, properties, core
  method calls, and a replay debugger with stepping and line breakpoints;
- add deterministic module archive encoding/validation and a portable polling
  file-module watcher;
- improve the browser playground with examples, keyboard execution, timing,
  share links, responsive styling, and an optional GitHub Pages workflow;
- expand differential fuzzing with semantic families, external corpora, failure
  preservation and shrinking, and run six-metric performance gates in CI.

## 0.5.0 - 2026-10-25

- expand explicit collection from foreign instances to the complete runtime
  heap and report aggregate reachable/reclaimed object statistics;
- add an optional procedural stack-bytecode compiler and VM with step limits,
  disassembly, dynamic profiling, and instruction traces;
- add checked host-value conversion, generation-safe host object tables, and a
  transactional incremental REPL API;
- add verified in-memory module bundles, change snapshots, and a root-confined
  filesystem module loader;
- add deterministic differential fuzzing, performance regression tooling, and
  a JavaScript browser playground build.

## 0.4.1 - 2026-10-25

- make the official Wren suite runner discover MoonBit native executables on
  both Windows and Linux CI hosts.

## 0.4.0 - 2026-10-25

- add a persistent VM that retains modules and script state across host calls;
- add bidirectional function, method, getter, and module-value access through
  generation-checked strong handles;
- add transactional module hot reload with primitive state migration and
  dependent-root rebuilding;
- add limits for output, modules, runtime objects, and source size alongside
  host cancellation, step budgets, and call-depth protection;
- add explicit reachability collection with deterministic finalization of
  unreachable host-backed instances.

## 0.3.0 - 2026-10-24

- complete the declared Wren 0.4.0 language and core-library compatibility
  endpoint;
- add resolver validation, runtime attributes, raw strings, cyclic imports,
  and cross-module Fiber suspension;
- align string byte behavior, numeric bitwise operations, diagnostics, and
  stress limits with the official Wren implementation;
- verify all 779 applicable official Wren 0.4.0 cases in CI, alongside the
  project test suite.

## 0.2.0 - 2026-10-23

- preserve valid and invalid UTF-8 bytes across String operations and ranges;
- resume Fibers through functions, constructors, methods, getters, operators,
  subscripts, and eager Sequence callbacks;
- parse Wren operator signatures, setters, trailing blocks, and interpolation;
- expose `System.clock`, `MapEntry`, `StringByteSequence`, and
  `StringCodePointSequence` core behavior;
- expand the differential suite with unmodified Wren 0.4.0 tests.

## 0.1.0 - 2026-10-22

- initial Mooncakes release of the MoonBit Wren interpreter and embedding API.
