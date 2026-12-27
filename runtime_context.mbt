///|
pub(all) enum EvaluationResult {
  EvaluationSucceeded(Value)
  EvaluationFailed(Diagnostic)
}

///|
/// Summary returned by a persistent VM garbage-collection pass.
pub(all) struct VmGcStats {
  before_objects : Int32
  reachable_objects : Int32
  reclaimed_objects : Int32
  before_instances : Int32
  reachable_instances : Int32
  reclaimed_instances : Int32
  finalized_foreign_instances : Int32
}

///|
priv struct Closure {
  parameters : Array[String]
  body : Array[Stmt]
  environment : Environment
  source_name : String
  callable : String
  alive : Bool
}

///|
priv struct ClassDefinition {
  name : String
  builtin_core : CoreClass?
  field_count : Int32
  superclass : Int32?
  inherits_sequence : Bool
  methods : Array[MethodDecl]
  is_foreign : Bool
  foreign_binding : Int32?
  environment : Environment
  static_fields : Array[InstanceField]
  attributes : Value
  source_name : String
  alive : Bool
}

///|
priv struct ResolvedMethod {
  declaration : MethodDecl
  owner_identifier : Int32
}

///|
priv struct InstanceField {
  owner_identifier : Int32
  name : String
  mut value : Value
}

///|
priv struct Instance {
  class_identifier : Int32
  fields : Array[InstanceField]
  foreign_handle : Int32?
  mut finalized : Bool
  mut alive : Bool
}

///|
priv struct RuntimeList {
  items : Array[Value]
  mut alive : Bool
}

///|
priv struct RuntimeMapEntry {
  key : Value
  mut value : Value
}

///|
priv struct RuntimeMap {
  entries : Array[RuntimeMapEntry]
  mut alive : Bool
}

///|
priv struct RuntimeMapEntryValue {
  key : Value
  value : Value
  alive : Bool
}

///|
priv enum RuntimeSequenceKind {
  SequenceSnapshot(Array[Value])
  SequenceMapView(Int32, String)
  SequenceStringBytes(Array[Value])
  SequenceStringCodePoints(Array[Value], Array[Value], Array[Int32])
  SequenceCoreProtocol(CoreClass, Int32, Int32, Int32?)
  SequenceMap(Value, Int32)
  SequenceWhere(Value, Int32)
  SequenceSkip(Value, Int32)
  SequenceTake(Value, Int32)
}

///|
priv enum IteratorAdvanceResult {
  IteratorAdvanced(Value, Value)
  IteratorComplete
  IteratorAdvanceFailed(Diagnostic)
}

///|
priv enum FiberIteratorStep {
  FiberIteratorAdvanced(Value, Value)
  FiberIteratorComplete
  FiberIteratorYielded(Value, (Value) -> FiberIteratorStep)
  FiberIteratorFailed(Diagnostic)
}

///|
priv enum CollectedValuesResult {
  ValuesCollected(Array[Value])
  ValueCollectionFailed(Diagnostic)
}

///|
priv struct RuntimeSequence {
  kind : RuntimeSequenceKind
  alive : Bool
}

///|
priv struct RuntimeIterator {
  sequence_identifier : Int32
  mut source_iterator : Value
  mut current : Value
  mut yielded : Int32
  mut skipped : Int32
  mut started : Bool
  mut completed : Bool
  alive : Bool
}

///|
priv struct RuntimeFiber {
  function_identifier : Int32
  arguments : Array[Value]
  identity : Int32
  is_call_frame : Bool
  mut root_module : Int32
  mut caller : Int32
  mut catches_error : Bool
  mut environment : Environment
  mut initialized : Bool
  mut state : Int32
  mut next_statement : Int32
  mut pending : ((Value) -> FiberStatementStep)?
  mut last : Value
  mut error : Value
  alive : Bool
}

///|
priv struct RuntimeModule {
  name : String
  environment : Environment
  mut state : Int32
}

///|
/// Runtime state owned by `Vm`. Its fields and constructors remain internal;
/// embedders interact with it through the persistent VM API.
priv struct RuntimeContext {
  start_clock : @bench.Timestamp
  output : Array[String]
  mut output_line_open : Bool
  closures : Array[Closure]
  classes : Array[ClassDefinition]
  instances : Array[Instance]
  lists : Array[RuntimeList]
  maps : Array[RuntimeMap]
  map_entries : Array[RuntimeMapEntryValue]
  sequences : Array[RuntimeSequence]
  iterators : Array[RuntimeIterator]
  fibers : Array[RuntimeFiber]
  free_instances : Array[Int32]
  free_lists : Array[Int32]
  free_maps : Array[Int32]
  free_map_entries : Array[Int32]
  free_sequences : Array[Int32]
  free_fibers : Array[Int32]
  modules : Array[RuntimeModule]
  foreign_methods : Array[ForeignMethodBinding]
  foreign_classes : Array[ForeignClassBinding]
  loader : (String, String) -> ModuleLoadResult
  mut current_source : String
  mut steps : Int32
  max_steps : Int32
  mut call_depth : Int32
  max_call_depth : Int32
  mut peak_call_depth : Int32
  mut foreign_calls : Int32
  mut output_characters : Int32
  max_output_characters : Int32
  max_modules : Int32
  max_objects : Int32
  max_source_characters : Int32
  should_cancel : () -> Bool
  mut current_fiber : Int32
  mut transfer_target : Int32
  mut transfer_error_span : SourceSpan?
  mut transferred_to_main : Bool
  mut script_abort : Value?
  mut terminate_main : Bool
  mut vm_suspended : Bool
  mut gc_requested : Bool
  mut debugger : RuntimeDebugger?
  builtin_random_states : Array[BuiltinRandomState]
  expression_resumes : Array[((Value) -> FiberExpressionStep)?]
  free_expression_resumes : Array[Int32]
}

///|
fn RuntimeContext::new_with_loader(
  max_steps : Int32,
  source_name : String,
  loader : (String, String) -> ModuleLoadResult,
  foreign_methods : Array[ForeignMethodBinding],
  foreign_classes : Array[ForeignClassBinding],
) -> RuntimeContext {
  RuntimeContext::new_with_limits(
    max_steps,
    64,
    2147483647,
    2147483647,
    2147483647,
    2147483647,
    source_name,
    loader,
    foreign_methods,
    foreign_classes,
    fn() { false },
  )
}

///|
fn RuntimeContext::new_with_limits(
  max_steps : Int32,
  max_call_depth : Int32,
  max_output_characters : Int32,
  max_modules : Int32,
  max_objects : Int32,
  max_source_characters : Int32,
  source_name : String,
  loader : (String, String) -> ModuleLoadResult,
  foreign_methods : Array[ForeignMethodBinding],
  foreign_classes : Array[ForeignClassBinding],
  should_cancel : () -> Bool,
) -> RuntimeContext {
  let runtime_foreign_methods : Array[ForeignMethodBinding] = []
  for binding in foreign_methods {
    runtime_foreign_methods.push(binding)
  }
  let runtime_foreign_classes : Array[ForeignClassBinding] = []
  for binding in foreign_classes {
    runtime_foreign_classes.push(binding)
  }
  let builtin_random_states : Array[BuiltinRandomState] = []
  append_optional_bindings(
    runtime_foreign_methods, runtime_foreign_classes, builtin_random_states,
  )
  {
    start_clock: @bench.monotonic_clock_start(),
    output: [],
    output_line_open: false,
    closures: [],
    classes: [],
    instances: [],
    lists: [],
    maps: [],
    map_entries: [],
    sequences: [],
    iterators: [],
    fibers: [
      {
        function_identifier: -1,
        arguments: [],
        identity: 0,
        is_call_frame: false,
        root_module: -1,
        caller: -1,
        catches_error: false,
        environment: Environment::new(),
        initialized: true,
        state: 1,
        next_statement: 0,
        pending: None,
        last: Value::null(),
        error: Value::null(),
        alive: true,
      },
    ],
    free_instances: [],
    free_lists: [],
    free_maps: [],
    free_map_entries: [],
    free_sequences: [],
    free_fibers: [],
    modules: [],
    foreign_methods: runtime_foreign_methods,
    foreign_classes: runtime_foreign_classes,
    loader,
    current_source: source_name,
    steps: 0,
    max_steps,
    call_depth: 0,
    max_call_depth,
    peak_call_depth: 0,
    foreign_calls: 0,
    output_characters: 0,
    max_output_characters,
    max_modules,
    max_objects,
    max_source_characters,
    should_cancel,
    current_fiber: 0,
    transfer_target: -1,
    transfer_error_span: None,
    transferred_to_main: false,
    script_abort: None,
    terminate_main: false,
    vm_suspended: false,
    gc_requested: false,
    debugger: None,
    builtin_random_states,
    expression_resumes: [],
    free_expression_resumes: [],
  }
}

///|
fn RuntimeContext::new(max_steps : Int32) -> RuntimeContext {
  RuntimeContext::new_with_loader(
    max_steps,
    "<source>",
    fn(_, name) { ModuleLoadFailed("module '\{name}' is not available") },
    [],
    [],
  )
}

///|
fn RuntimeContext::begin_operation(self : RuntimeContext) -> Unit {
  self.steps = 0
  self.call_depth = 0
  self.peak_call_depth = 0
  self.foreign_calls = 0
  self.output.clear()
  self.output_line_open = false
  self.output_characters = 0
  self.transferred_to_main = false
  self.transfer_error_span = None
  self.script_abort = None
  self.terminate_main = false
  self.vm_suspended = false
}

///|
fn RuntimeContext::push_call(self : RuntimeContext) -> Unit {
  self.call_depth = self.call_depth + 1
  if self.call_depth > self.peak_call_depth {
    self.peak_call_depth = self.call_depth
  }
}

///|
fn RuntimeContext::pop_call(self : RuntimeContext) -> Unit {
  self.call_depth = self.call_depth - 1
}

///|
fn RuntimeContext::allocated_objects(self : RuntimeContext) -> Int32 {
  let mut live = self.instances.length() -
    self.free_instances.length() +
    self.lists.length() -
    self.free_lists.length() +
    self.maps.length() -
    self.free_maps.length() +
    self.map_entries.length() -
    self.free_map_entries.length() +
    self.sequences.length() -
    self.free_sequences.length() +
    self.fibers.length() -
    self.free_fibers.length()
  for closure in self.closures {
    if closure.alive {
      live = live + 1
    }
  }
  for class_definition in self.classes {
    if class_definition.alive && class_definition.builtin_core is None {
      live = live + 1
    }
  }
  for iterator in self.iterators {
    if iterator.alive {
      live = live + 1
    }
  }
  live
}

///|
fn RuntimeContext::new_instance(
  self : RuntimeContext,
  class_identifier : Int32,
  foreign_handle : Int32?,
) -> Int32 {
  match self.free_instances.pop() {
    Some(identifier) => {
      self.instances[identifier] = {
        class_identifier,
        fields: [],
        foreign_handle,
        finalized: false,
        alive: true,
      }
      return identifier
    }
    None => ()
  }
  let identifier = self.instances.length()
  self.instances.push({
    class_identifier,
    fields: [],
    foreign_handle,
    finalized: false,
    alive: true,
  })
  identifier
}

///|
fn RuntimeContext::new_list(
  self : RuntimeContext,
  items : Array[Value],
) -> Value {
  match self.free_lists.pop() {
    Some(identifier) => {
      self.lists[identifier] = { items, alive: true, }
      return Value::list(identifier)
    }
    None => ()
  }
  let identifier = self.lists.length()
  self.lists.push({ items, alive: true, })
  Value::list(identifier)
}

///|
fn RuntimeContext::new_map(self : RuntimeContext) -> Value {
  match self.free_maps.pop() {
    Some(identifier) => {
      self.maps[identifier] = { entries: [], alive: true, }
      return Value::map(identifier)
    }
    None => ()
  }
  let identifier = self.maps.length()
  self.maps.push({ entries: [], alive: true, })
  Value::map(identifier)
}

///|
fn RuntimeContext::new_fiber(
  self : RuntimeContext,
  function_identifier : Int32,
) -> Value {
  match self.free_fibers.pop() {
    Some(identifier) => {
      self.fibers[identifier] = {
        function_identifier,
        arguments: [],
        identity: identifier,
        is_call_frame: false,
        root_module: -1,
        caller: -1,
        catches_error: false,
        environment: Environment::new(),
        initialized: false,
        state: 0,
        next_statement: 0,
        pending: None,
        last: Value::null(),
        error: Value::null(),
        alive: true,
      }
      return Value::fiber(identifier)
    }
    None => ()
  }
  let identifier = self.fibers.length()
  self.fibers.push({
    function_identifier,
    arguments: [],
    identity: identifier,
    is_call_frame: false,
    root_module: -1,
    caller: -1,
    catches_error: false,
    environment: Environment::new(),
    initialized: false,
    state: 0,
    next_statement: 0,
    pending: None,
    last: Value::null(),
    error: Value::null(),
    alive: true,
  })
  Value::fiber(identifier)
}

///|
fn RuntimeContext::new_function_fiber(
  self : RuntimeContext,
  function_identifier : Int32,
  arguments : Array[Value],
  identity : Int32,
) -> Int32 {
  match self.free_fibers.pop() {
    Some(identifier) => {
      self.fibers[identifier] = {
        function_identifier,
        arguments,
        identity,
        is_call_frame: true,
        root_module: -1,
        caller: -1,
        catches_error: false,
        environment: Environment::new(),
        initialized: false,
        state: 0,
        next_statement: 0,
        pending: None,
        last: Value::null(),
        error: Value::null(),
        alive: true,
      }
      return identifier
    }
    None => ()
  }
  let identifier = self.fibers.length()
  self.fibers.push({
    function_identifier,
    arguments,
    identity,
    is_call_frame: true,
    root_module: -1,
    caller: -1,
    catches_error: false,
    environment: Environment::new(),
    initialized: false,
    state: 0,
    next_statement: 0,
    pending: None,
    last: Value::null(),
    error: Value::null(),
    alive: true,
  })
  identifier
}

///|
fn RuntimeContext::new_sequence(
  self : RuntimeContext,
  items : Array[Value],
) -> Value {
  self.new_sequence_kind(SequenceSnapshot(items))
}

///|
fn RuntimeContext::new_sequence_kind(
  self : RuntimeContext,
  kind : RuntimeSequenceKind,
) -> Value {
  match self.free_sequences.pop() {
    Some(identifier) => {
      self.sequences[identifier] = { kind, alive: true, }
      return Value::sequence(identifier)
    }
    None => ()
  }
  let identifier = self.sequences.length()
  self.sequences.push({ kind, alive: true, })
  Value::sequence(identifier)
}

///|
fn RuntimeContext::new_map_entry(
  self : RuntimeContext,
  key : Value,
  value : Value,
) -> Value {
  match self.free_map_entries.pop() {
    Some(identifier) => {
      self.map_entries[identifier] = { key, value, alive: true, }
      return Value::map_entry(identifier)
    }
    None => ()
  }
  let identifier = self.map_entries.length()
  self.map_entries.push({ key, value, alive: true, })
  Value::map_entry(identifier)
}

///|
fn bind_core_globals(environment : Environment) -> Unit {
  ignore(environment.bind("System", Value::system()))
  ignore(environment.bind("Object", Value::core_class(ObjectClass)))
  ignore(environment.bind("Bool", Value::core_class(BoolClass)))
  ignore(environment.bind("Class", Value::core_class(ClassClass)))
  ignore(
    environment.bind("ClassAttributes", Value::core_class(ClassAttributesClass)),
  )
  ignore(environment.bind("Fiber", Value::core_class(FiberClass)))
  ignore(environment.bind("Fn", Value::core_class(FnClass)))
  ignore(environment.bind("List", Value::core_class(ListClass)))
  ignore(environment.bind("Map", Value::core_class(MapClass)))
  ignore(environment.bind("MapEntry", Value::core_class(MapEntryClass)))
  ignore(
    environment.bind("MapKeySequence", Value::core_class(MapKeySequenceClass)),
  )
  ignore(
    environment.bind(
      "MapValueSequence",
      Value::core_class(MapValueSequenceClass),
    ),
  )
  ignore(environment.bind("Null", Value::core_class(NullClass)))
  ignore(environment.bind("Num", Value::core_class(NumClass)))
  ignore(environment.bind("Range", Value::core_class(RangeClass)))
  ignore(environment.bind("Sequence", Value::core_class(SequenceClass)))
  ignore(environment.bind("MapSequence", Value::core_class(MapSequenceClass)))
  ignore(
    environment.bind("WhereSequence", Value::core_class(WhereSequenceClass)),
  )
  ignore(environment.bind("SkipSequence", Value::core_class(SkipSequenceClass)))
  ignore(environment.bind("TakeSequence", Value::core_class(TakeSequenceClass)))
  ignore(environment.bind("String", Value::core_class(StringClass)))
  ignore(
    environment.bind(
      "StringByteSequence",
      Value::core_class(StringByteSequenceClass),
    ),
  )
  ignore(
    environment.bind(
      "StringCodePointSequence",
      Value::core_class(StringCodePointSequenceClass),
    ),
  )
}

///|
fn ensure_core_helper_class(
  class_value : CoreClass,
  context : RuntimeContext,
) -> Int32? {
  for identifier = 0
      identifier < context.classes.length()
      identifier = identifier + 1 {
    if context.classes[identifier].builtin_core == Some(class_value) {
      return Some(identifier)
    }
  }
  let source = match core_helper_class_source(class_value) {
    Some(source) => source
    None => return None
  }
  let (name, methods) = match parse_program(source) {
    ProgramParsed([ClassStatement(name, _, methods, _, false, _)]) =>
      (name, methods)
    _ => abort("invalid core helper class definition")
  }
  let environment = Environment::new()
  bind_core_globals(environment)
  let identifier = context.classes.length()
  context.classes.push({
    name,
    builtin_core: Some(class_value),
    field_count: class_own_field_count(methods),
    superclass: None,
    inherits_sequence: class_value != MapEntryClass &&
    class_value != ClassAttributesClass &&
    class_value != SystemClass,
    methods,
    is_foreign: false,
    foreign_binding: None,
    environment,
    static_fields: [],
    attributes: Value::null(),
    source_name: "<core:\{class_value.name()}>",
    alive: true,
  })
  Some(identifier)
}

///|
fn find_map_key(entries : Array[RuntimeMapEntry], key : Value) -> Int32? {
  for index = 0; index < entries.length(); index = index + 1 {
    if runtime_values_equal(entries[index].key, key) {
      return Some(index)
    }
  }
  None
}

///|
fn integer_arrays_equal(left : Array[Int32], right : Array[Int32]) -> Bool {
  if left.length() != right.length() {
    return false
  }
  for index = 0; index < left.length(); index = index + 1 {
    if left[index] != right[index] {
      return false
    }
  }
  true
}

///|
fn runtime_values_equal(left : Value, right : Value) -> Bool {
  match (string_bytes_of(left), string_bytes_of(right)) {
    (Some(left_bytes), Some(right_bytes)) =>
      integer_arrays_equal(left_bytes, right_bytes)
    _ => left == right
  }
}

///|
fn is_valid_map_key(value : Value) -> Bool {
  match value {
    NullValue
    | BoolValue(_)
    | NumberValue(_)
    | StringValue(_)
    | RawStringValue(_)
    | RangeValue(_, _, _)
    | ClassValue(_)
    | CoreClassValue(_)
    | UserMetaClassValue(_) => true
    _ => false
  }
}

///|
fn invalid_map_key(_value : Value, span : SourceSpan) -> EvaluationResult {
  evaluation_error(InvalidMapKey, "Key must be a value type.", span)
}

///|
fn RuntimeContext::set_map_entry(
  self : RuntimeContext,
  identifier : Int32,
  key : Value,
  value : Value,
) -> Bool {
  if identifier < 0 || identifier >= self.maps.length() {
    return false
  }
  let entries = self.maps[identifier].entries
  match find_map_key(entries, key) {
    Some(index) => entries[index].value = value
    None => entries.push({ key, value, })
  }
  true
}

///|
fn runtime_value_to_text(
  value : Value,
  context : RuntimeContext,
  depth : Int32,
) -> String {
  if depth >= 8 {
    return match value {
      ListValue(_) => "[...]"
      MapValue(_) => "{...}"
      SequenceValue(_) => "(...)"
      _ => value.to_text()
    }
  }
  match value {
    RawStringValue(bytes) => string_display_from_bytes(bytes)
    ListValue(identifier) =>
      if identifier < 0 || identifier >= context.lists.length() {
        "<list>"
      } else {
        let items = context.lists[identifier].items
        let mut text = "["
        for index = 0; index < items.length(); index = index + 1 {
          if index > 0 {
            text = text + ", "
          }
          text = text + runtime_value_to_text(items[index], context, depth + 1)
        }
        text + "]"
      }
    MapValue(identifier) =>
      if identifier < 0 || identifier >= context.maps.length() {
        "<map>"
      } else {
        let entries = context.maps[identifier].entries
        let mut text = "{"
        for index = 0; index < entries.length(); index = index + 1 {
          if index > 0 {
            text = text + ", "
          }
          text = text +
            runtime_value_to_text(entries[index].key, context, depth + 1) +
            ": " +
            runtime_value_to_text(entries[index].value, context, depth + 1)
        }
        text + "}"
      }
    SequenceValue(identifier) =>
      if identifier < 0 || identifier >= context.sequences.length() {
        "<sequence>"
      } else {
        match context.sequences[identifier].kind {
          SequenceSnapshot(items) => {
            let mut text = "("
            for index = 0; index < items.length(); index = index + 1 {
              if index > 0 {
                text = text + ", "
              }
              text = text +
                runtime_value_to_text(items[index], context, depth + 1)
            }
            text + ")"
          }
          SequenceCoreProtocol(class_value, _, _, _) =>
            "instance of " + class_value.name()
          SequenceMapView(_, class_name) => "instance of " + class_name
          SequenceStringBytes(_) => "instance of StringByteSequence"
          SequenceStringCodePoints(_, _, _) =>
            "instance of StringCodePointSequence"
          SequenceMap(_, _) => "instance of MapSequence"
          SequenceWhere(_, _) => "instance of WhereSequence"
          SequenceSkip(_, _) => "instance of SkipSequence"
          SequenceTake(_, _) => "instance of TakeSequence"
        }
      }
    MapEntryValue(identifier) =>
      if identifier < 0 || identifier >= context.map_entries.length() {
        "<map entry>"
      } else {
        let entry = context.map_entries[identifier]
        runtime_value_to_text(entry.key, context, depth + 1) +
        ":" +
        runtime_value_to_text(entry.value, context, depth + 1)
      }
    InstanceValue(identifier) =>
      if identifier < 0 || identifier >= context.instances.length() {
        "<instance>"
      } else {
        let class_identifier = context.instances[identifier].class_identifier
        match
          find_method_in_class(
            context, class_identifier, "toString", 0, false, true, false,
          ) {
          Some(resolved) =>
            match
              invoke_user_method(
                identifier,
                resolved,
                [],
                SourceSpan::empty(),
                context,
              ) {
              EvaluationSucceeded(StringValue(text)) => text
              EvaluationSucceeded(RawStringValue(bytes)) =>
                string_display_from_bytes(bytes)
              EvaluationSucceeded(_) | EvaluationFailed(_) =>
                "[invalid toString]"
            }
          None => "instance of " + context.classes[class_identifier].name
        }
      }
    ClassValue(identifier) =>
      if identifier < 0 || identifier >= context.classes.length() {
        "<class>"
      } else {
        match
          find_method_in_class(
            context, identifier, "toString", 0, false, true, true,
          ) {
          Some(resolved) =>
            match
              invoke_static_method(
                identifier,
                resolved,
                [],
                SourceSpan::empty(),
                context,
              ) {
              EvaluationSucceeded(StringValue(text)) => text
              EvaluationSucceeded(RawStringValue(bytes)) =>
                string_display_from_bytes(bytes)
              EvaluationSucceeded(_) | EvaluationFailed(_) =>
                "[invalid toString]"
            }
          None => context.classes[identifier].name
        }
      }
    MetaClassValue(name) => name
    UserMetaClassValue(identifier) =>
      if identifier >= 0 && identifier < context.classes.length() {
        context.classes[identifier].name + " metaclass"
      } else {
        "<collected metaclass>"
      }
    ClassAttributesValue(_, _) => "<class attributes>"
    _ => value.to_text()
  }
}

///|
fn RuntimeContext::get_instance_field(
  self : RuntimeContext,
  identifier : Int32,
  owner_identifier : Int32,
  name : String,
) -> Value? {
  if identifier < 0 || identifier >= self.instances.length() {
    return None
  }
  for field in self.instances[identifier].fields {
    if field.owner_identifier == owner_identifier && field.name == name {
      return Some(field.value)
    }
  }
  Some(Value::null())
}

///|
fn RuntimeContext::set_instance_field(
  self : RuntimeContext,
  identifier : Int32,
  owner_identifier : Int32,
  name : String,
  value : Value,
) -> Bool {
  if identifier < 0 || identifier >= self.instances.length() {
    return false
  }
  let fields = self.instances[identifier].fields
  for field in fields {
    if field.owner_identifier == owner_identifier && field.name == name {
      field.value = value
      return true
    }
  }
  fields.push({ owner_identifier, name, value, })
  true
}

///|
fn RuntimeContext::get_static_field(
  self : RuntimeContext,
  class_identifier : Int32,
  name : String,
) -> Value? {
  if class_identifier < 0 || class_identifier >= self.classes.length() {
    return None
  }
  for field in self.classes[class_identifier].static_fields {
    if field.name == name {
      return Some(field.value)
    }
  }
  Some(Value::null())
}

///|
fn RuntimeContext::set_static_field(
  self : RuntimeContext,
  class_identifier : Int32,
  name : String,
  value : Value,
) -> Bool {
  if class_identifier < 0 || class_identifier >= self.classes.length() {
    return false
  }
  let fields = self.classes[class_identifier].static_fields
  for field in fields {
    if field.name == name {
      field.value = value
      return true
    }
  }
  fields.push({ owner_identifier: class_identifier, name, value, })
  true
}

///|
priv enum StatementResult {
  StatementCompleted(Value)
  StatementReturned(Value, SourceSpan)
  StatementBroken(SourceSpan)
  StatementContinued(SourceSpan)
  StatementFailed(Diagnostic)
}
