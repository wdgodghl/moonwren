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
  mut source_current : Value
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

///|
fn RuntimeContext::step(
  self : RuntimeContext,
  span : SourceSpan,
  environment : Environment,
) -> Diagnostic? {
  if (self.should_cancel)() {
    return Some(
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "execution cancelled by host",
        span,
      ),
    )
  }
  self.steps = self.steps + 1
  if self.steps > self.max_steps {
    Some(
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "execution step limit exceeded",
        span,
      ),
    )
  } else if self.allocated_objects() > self.max_objects {
    Some(
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "runtime object limit exceeded",
        span,
      ),
    )
  } else {
    self.debug_before_statement(span, environment)
  }
}

///|
fn evaluation_error(
  code : DiagnosticCode,
  message : String,
  span : SourceSpan,
) -> EvaluationResult {
  EvaluationFailed(Diagnostic::new(Runtime, code, message, span))
}

///|
fn invalid_unary(
  operator : String,
  value : Value,
  span : SourceSpan,
) -> EvaluationResult {
  evaluation_error(
    InvalidOperand,
    "operator '\{operator}' does not accept \{value.type_name()}",
    span,
  )
}

///|
fn invalid_binary(
  operator : String,
  left : Value,
  right : Value,
  span : SourceSpan,
) -> EvaluationResult {
  ignore(right)
  if (left is StringValue(_) || left is RawStringValue(_)) &&
    (
      operator == "+" ||
      operator == "<" ||
      operator == "<=" ||
      operator == ">" ||
      operator == ">="
    ) {
    return evaluation_error(
      InvalidOperand,
      "Right operand must be a string.",
      span,
    )
  }
  if left is NumberValue(_) {
    return evaluation_error(
      InvalidOperand,
      "Right operand must be a number.",
      span,
    )
  }
  evaluation_error(
    InvalidOperand,
    "\{left.type_name()} does not implement '\{operator}(_)'.",
    span,
  )
}

///|
fn evaluate_unary(
  operator : UnaryOperator,
  value : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match value {
    InstanceValue(identifier) => {
      let name = match operator {
        LogicalNot => "!"
        Negate => "-"
        BitwiseNot => "~"
      }
      if identifier >= 0 && identifier < context.instances.length() {
        let class_identifier = context.instances[identifier].class_identifier
        match
          find_method_in_class(
            context, class_identifier, name, 0, false, false, false,
          ) {
          Some(resolved) =>
            return invoke_user_method(identifier, resolved, [], span, context)
          None => ()
        }
      }
    }
    ClassValue(identifier) => {
      let name = match operator {
        LogicalNot => "!"
        Negate => "-"
        BitwiseNot => "~"
      }
      match
        find_method_in_class(context, identifier, name, 0, false, false, true) {
        Some(resolved) =>
          return invoke_static_method(identifier, resolved, [], span, context)
        None => ()
      }
    }
    _ => ()
  }
  match (operator, value) {
    (LogicalNot, value) => EvaluationSucceeded(Value::bool(!value.is_truthy()))
    (Negate, NumberValue(number)) =>
      EvaluationSucceeded(
        Value::number(
          (number.reinterpret_as_uint64() ^ 0x8000_0000_0000_0000UL).reinterpret_as_double(),
        ),
      )
    (BitwiseNot, NumberValue(number)) =>
      EvaluationSucceeded(Value::number(wren_u32(number).lnot().to_double()))
    (Negate, value) => invalid_unary("-", value, span)
    (BitwiseNot, value) => invalid_unary("~", value, span)
  }
}

///|
fn wren_u32(number : Double) -> UInt32 {
  let mut normalized = number % 4294967296.0
  if normalized < 0.0 {
    normalized = normalized + 4294967296.0
  }
  if normalized >= 2147483648.0 {
    (normalized - 2147483648.0).to_int().reinterpret_as_uint() + 0x80000000U
  } else {
    normalized.to_int().reinterpret_as_uint()
  }
}

///|
fn number_binary(
  operator : BinaryOperator,
  left : Double,
  right : Double,
  span : SourceSpan,
) -> EvaluationResult {
  match operator {
    Add => EvaluationSucceeded(Value::number(left + right))
    Subtract => EvaluationSucceeded(Value::number(left - right))
    Multiply => EvaluationSucceeded(Value::number(left * right))
    Divide => EvaluationSucceeded(Value::number(left / right))
    Remainder => EvaluationSucceeded(Value::number(left % right))
    LessThan => EvaluationSucceeded(Value::bool(left < right))
    LessThanOrEqual => EvaluationSucceeded(Value::bool(left <= right))
    GreaterThan => EvaluationSucceeded(Value::bool(left > right))
    GreaterThanOrEqual => EvaluationSucceeded(Value::bool(left >= right))
    BitwiseAnd =>
      EvaluationSucceeded(
        Value::number(wren_u32(left).land(wren_u32(right)).to_double()),
      )
    BitwiseOr =>
      EvaluationSucceeded(
        Value::number(wren_u32(left).lor(wren_u32(right)).to_double()),
      )
    BitwiseXor =>
      EvaluationSucceeded(
        Value::number(wren_u32(left).lxor(wren_u32(right)).to_double()),
      )
    ShiftLeft =>
      EvaluationSucceeded(
        Value::number((wren_u32(left) << (right.to_int() & 31)).to_double()),
      )
    ShiftRight =>
      EvaluationSucceeded(
        Value::number((wren_u32(left) >> (right.to_int() & 31)).to_double()),
      )
    _ => invalid_binary("binary", NumberValue(left), NumberValue(right), span)
  }
}

///|
fn evaluate_binary_values(
  operator : BinaryOperator,
  left : Value,
  right : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match left {
    InstanceValue(identifier) => {
      let name = match operator {
        Add => "+"
        Subtract => "-"
        Multiply => "*"
        Divide => "/"
        Remainder => "%"
        EqualTo => "=="
        NotEqualTo => "!="
        LessThan => "<"
        LessThanOrEqual => "<="
        GreaterThan => ">"
        GreaterThanOrEqual => ">="
        BitwiseAnd => "&"
        BitwiseOr => "|"
        BitwiseXor => "^"
        ShiftLeft => "<<"
        ShiftRight => ">>"
        InclusiveRange => ".."
        ExclusiveRange => "..."
        IsType => "is"
        LogicalAnd | LogicalOr => ""
      }
      if name != "" &&
        identifier >= 0 &&
        identifier < context.instances.length() {
        let class_identifier = context.instances[identifier].class_identifier
        match
          find_method_in_class(
            context, class_identifier, name, 1, false, false, false,
          ) {
          Some(resolved) =>
            return invoke_user_method(
              identifier,
              resolved,
              [right],
              span,
              context,
            )
          None => ()
        }
      }
    }
    ClassValue(identifier) => {
      let name = match operator {
        Add => "+"
        Subtract => "-"
        Multiply => "*"
        Divide => "/"
        Remainder => "%"
        EqualTo => "=="
        NotEqualTo => "!="
        LessThan => "<"
        LessThanOrEqual => "<="
        GreaterThan => ">"
        GreaterThanOrEqual => ">="
        BitwiseAnd => "&"
        BitwiseOr => "|"
        BitwiseXor => "^"
        ShiftLeft => "<<"
        ShiftRight => ">>"
        InclusiveRange => ".."
        ExclusiveRange => "..."
        IsType => "is"
        LogicalAnd | LogicalOr => ""
      }
      if name != "" {
        match
          find_method_in_class(context, identifier, name, 1, false, false, true) {
          Some(resolved) =>
            return invoke_static_method(
              identifier,
              resolved,
              [right],
              span,
              context,
            )
          None => ()
        }
      }
    }
    _ => ()
  }
  match operator {
    EqualTo =>
      EvaluationSucceeded(Value::bool(runtime_values_equal(left, right)))
    NotEqualTo =>
      EvaluationSucceeded(Value::bool(!runtime_values_equal(left, right)))
    Add =>
      match (left, right) {
        (NumberValue(left), NumberValue(right)) =>
          number_binary(Add, left, right, span)
        (StringValue(_) | RawStringValue(_), StringValue(_) | RawStringValue(_)) => {
          let left_bytes = match string_bytes_of(left) {
            Some(bytes) => bytes
            None => []
          }
          let right_bytes = match string_bytes_of(right) {
            Some(bytes) => bytes
            None => []
          }
          for byte in right_bytes {
            left_bytes.push(byte)
          }
          EvaluationSucceeded(string_value_from_bytes(left_bytes))
        }
        (ListValue(identifier), iterable) => {
          if identifier < 0 || identifier >= context.lists.length() {
            return evaluation_error(
              InvalidOperand,
              "list is not available",
              span,
            )
          }
          let values : Array[Value] = []
          for value in context.lists[identifier].items {
            values.push(value)
          }
          match collect_iterable_values(iterable, span, context) {
            ValueCollectionFailed(issue) => EvaluationFailed(issue)
            ValuesCollected(other) => {
              for value in other {
                values.push(value)
              }
              EvaluationSucceeded(context.new_list(values))
            }
          }
        }
        _ => invalid_binary("+", left, right, span)
      }
    Multiply =>
      match (left, right) {
        (NumberValue(left), NumberValue(right)) =>
          number_binary(Multiply, left, right, span)
        (StringValue(_) | RawStringValue(_), count_value) =>
          match non_negative_count(count_value) {
            None =>
              evaluation_error(
                InvalidOperand,
                "Count must be a non-negative integer.",
                span,
              )
            Some(count) => {
              let bytes = match string_bytes_of(left) {
                Some(bytes) => bytes
                None => []
              }
              let result : Array[Int32] = []
              for index = 0; index < count; index = index + 1 {
                for byte in bytes {
                  result.push(byte)
                }
              }
              EvaluationSucceeded(string_value_from_bytes(result))
            }
          }
        (ListValue(identifier), count_value) =>
          if identifier < 0 || identifier >= context.lists.length() {
            evaluation_error(InvalidOperand, "list is not available", span)
          } else {
            match non_negative_count(count_value) {
              None =>
                evaluation_error(
                  InvalidOperand,
                  "List repetition count must be a non-negative integer",
                  span,
                )
              Some(count) => {
                let values : Array[Value] = []
                for repeat_index = 0
                    repeat_index < count
                    repeat_index = repeat_index + 1 {
                  for value in context.lists[identifier].items {
                    values.push(value)
                  }
                }
                EvaluationSucceeded(context.new_list(values))
              }
            }
          }
        _ => invalid_binary("*", left, right, span)
      }
    InclusiveRange | ExclusiveRange =>
      match (left, right) {
        (NumberValue(from), NumberValue(to)) =>
          EvaluationSucceeded(
            Value::range(from, to, operator == InclusiveRange),
          )
        _ => invalid_binary("range", left, right, span)
      }
    IsType => evaluate_is_type(left, right, span, context)
    _ =>
      match (left, right) {
        (NumberValue(left), NumberValue(right)) =>
          number_binary(operator, left, right, span)
        _ => invalid_binary("binary", left, right, span)
      }
  }
}

///|
fn class_is_subclass(
  context : RuntimeContext,
  candidate : Int32,
  target : Int32,
) -> Bool {
  let mut current = Some(candidate)
  while true {
    match current {
      None => return false
      Some(identifier) => {
        if identifier == target {
          return true
        }
        if identifier < 0 || identifier >= context.classes.length() {
          return false
        }
        current = context.classes[identifier].superclass
      }
    }
  }
  false
}

///|
fn core_class_for_value(value : Value, context : RuntimeContext) -> Value {
  match value {
    NullValue => Value::core_class(NullClass)
    BoolValue(_) => Value::core_class(BoolClass)
    NumberValue(_) => Value::core_class(NumClass)
    StringValue(_) | RawStringValue(_) => Value::core_class(StringClass)
    RangeValue(_, _, _) => Value::core_class(RangeClass)
    ListValue(_) => Value::core_class(ListClass)
    MapValue(_) => Value::core_class(MapClass)
    SequenceValue(identifier) =>
      if identifier >= 0 && identifier < context.sequences.length() {
        match context.sequences[identifier].kind {
          SequenceMap(_, _) => Value::core_class(MapSequenceClass)
          SequenceCoreProtocol(class_value, _, _, _) =>
            Value::core_class(class_value)
          SequenceWhere(_, _) => Value::core_class(WhereSequenceClass)
          SequenceSkip(_, _) => Value::core_class(SkipSequenceClass)
          SequenceTake(_, _) => Value::core_class(TakeSequenceClass)
          SequenceMapView(_, "MapKeySequence") =>
            Value::core_class(MapKeySequenceClass)
          SequenceMapView(_, "MapValueSequence") =>
            Value::core_class(MapValueSequenceClass)
          SequenceStringBytes(_) => Value::core_class(StringByteSequenceClass)
          SequenceStringCodePoints(_, _, _) =>
            Value::core_class(StringCodePointSequenceClass)
          _ => Value::core_class(SequenceClass)
        }
      } else {
        Value::core_class(SequenceClass)
      }
    FunctionValue(_) => Value::core_class(FnClass)
    FiberValue(_) => Value::core_class(FiberClass)
    InstanceValue(identifier) =>
      if identifier >= 0 && identifier < context.instances.length() {
        let class_identifier = context.instances[identifier].class_identifier
        match context.classes[class_identifier].builtin_core {
          Some(class_value) => Value::core_class(class_value)
          None => Value::class_value(class_identifier)
        }
      } else {
        Value::core_class(ObjectClass)
      }
    ClassValue(_)
    | UserMetaClassValue(_)
    | MetaClassValue(_)
    | CoreClassValue(_)
    | SystemValue => Value::core_class(ClassClass)
    ClassAttributesValue(_, _) => Value::core_class(ClassAttributesClass)
    MapEntryValue(_) => Value::core_class(MapEntryClass)
    IteratorValue(_) => Value::core_class(ObjectClass)
    SuperValue(_, instance_identifier, _, _) =>
      if instance_identifier >= 0 &&
        instance_identifier < context.instances.length() {
        Value::class_value(
          context.instances[instance_identifier].class_identifier,
        )
      } else {
        Value::core_class(ObjectClass)
      }
    SuperClassValue(_, _) => Value::core_class(ClassClass)
  }
}

///|
fn value_is_core_class(
  value : Value,
  target : CoreClass,
  context : RuntimeContext,
) -> Bool {
  if target == ObjectClass {
    return true
  }
  match value {
    NullValue => target == NullClass
    BoolValue(_) => target == BoolClass
    NumberValue(_) => target == NumClass
    StringValue(_) | RawStringValue(_) =>
      target == StringClass || target == SequenceClass
    RangeValue(_, _, _) => target == RangeClass || target == SequenceClass
    ListValue(_) => target == ListClass || target == SequenceClass
    MapValue(_) => target == MapClass || target == SequenceClass
    SequenceValue(identifier) =>
      if target == SequenceClass {
        true
      } else if identifier >= 0 && identifier < context.sequences.length() {
        match context.sequences[identifier].kind {
          SequenceMap(_, _) => target == MapSequenceClass
          SequenceCoreProtocol(class_value, _, _, _) => target == class_value
          SequenceWhere(_, _) => target == WhereSequenceClass
          SequenceSkip(_, _) => target == SkipSequenceClass
          SequenceTake(_, _) => target == TakeSequenceClass
          SequenceMapView(_, "MapKeySequence") => target == MapKeySequenceClass
          SequenceMapView(_, "MapValueSequence") =>
            target == MapValueSequenceClass
          SequenceStringBytes(_) => target == StringByteSequenceClass
          SequenceStringCodePoints(_, _, _) =>
            target == StringCodePointSequenceClass
          _ => false
        }
      } else {
        false
      }
    FunctionValue(_) => target == FnClass
    FiberValue(_) => target == FiberClass
    ClassValue(_)
    | UserMetaClassValue(_)
    | MetaClassValue(_)
    | CoreClassValue(_)
    | SystemValue => target == ClassClass
    ClassAttributesValue(_, _) => target == ClassAttributesClass
    MapEntryValue(_) => target == MapEntryClass
    InstanceValue(identifier) => {
      if identifier < 0 || identifier >= context.instances.length() {
        return false
      }
      let mut current = context.instances[identifier].class_identifier
      if target == SequenceClass && context.classes[current].inherits_sequence {
        return true
      }
      while current >= 0 {
        if context.classes[current].builtin_core == Some(target) {
          return true
        }
        current = match context.classes[current].superclass {
          Some(parent) => parent
          None => -1
        }
      }
      false
    }
    IteratorValue(_) => false
    SuperValue(_, _, _, _) => false
    SuperClassValue(_, _) => target == ClassClass
  }
}

///|
fn evaluate_is_type(
  value : Value,
  type_value : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match type_value {
    SystemValue =>
      EvaluationSucceeded(
        Value::bool(value_is_core_class(value, SystemClass, context)),
      )
    CoreClassValue(target) =>
      EvaluationSucceeded(
        Value::bool(value_is_core_class(value, target, context)),
      )
    ClassValue(target) =>
      match value {
        InstanceValue(identifier) =>
          if identifier < 0 || identifier >= context.instances.length() {
            EvaluationSucceeded(Value::bool(false))
          } else {
            EvaluationSucceeded(
              Value::bool(
                class_is_subclass(
                  context,
                  context.instances[identifier].class_identifier,
                  target,
                ),
              ),
            )
          }
        ClassValue(_) => EvaluationSucceeded(Value::bool(false))
        _ => EvaluationSucceeded(Value::bool(false))
      }
    UserMetaClassValue(target) =>
      EvaluationSucceeded(
        Value::bool(value is ClassValue(candidate) && candidate == target),
      )
    MetaClassValue(target) => {
      let matches = match value {
        CoreClassValue(class_value) =>
          target == class_value.name() + " metaclass"
        SystemValue => target == "System metaclass"
        _ => false
      }
      EvaluationSucceeded(Value::bool(matches))
    }
    _ =>
      evaluation_error(InvalidOperand, "Right operand must be a class.", span)
  }
}

///|
fn trace_call_failure(
  result : EvaluationResult,
  definition_source : String,
  callable : String,
  caller_source : String,
  span : SourceSpan,
) -> EvaluationResult {
  match result {
    EvaluationSucceeded(value) => EvaluationSucceeded(value)
    EvaluationFailed(issue) => {
      if (definition_source == "random" || definition_source == "meta") &&
        caller_source != definition_source {
        return EvaluationFailed(
          Diagnostic::new(issue.phase, issue.code, issue.message, span).with_source(
            caller_source,
          ),
        )
      }
      EvaluationFailed(
        issue
        .with_source(definition_source)
        .with_frame(CallFrame::new(callable, caller_source, span)),
      )
    }
  }
}

///|
fn invoke_function(
  identifier : Int32,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if identifier < 0 || identifier >= context.closures.length() {
    return evaluation_error(
      UndefinedMethod,
      "function is not available in this runtime",
      span,
    )
  }
  let closure = context.closures[identifier]
  if arguments.length() < closure.parameters.length() {
    return evaluation_error(
      InvalidArity,
      "Function expects more arguments.",
      span,
    )
  }
  if context.call_depth >= context.max_call_depth {
    return evaluation_error(
      CallStackLimit,
      "function call depth limit exceeded",
      span,
    )
  }
  let environment = closure.environment.capture()
  environment.push_scope()
  for index = 0; index < closure.parameters.length(); index = index + 1 {
    ignore(environment.bind(closure.parameters[index], arguments[index]))
  }
  let caller_source = context.current_source
  context.current_source = closure.source_name
  context.push_call()
  let result = execute_statements_in(closure.body, environment, context)
  context.pop_call()
  context.current_source = caller_source
  ignore(environment.pop_scope())
  let evaluation = match result {
    StatementCompleted(value) | StatementReturned(value, _) =>
      EvaluationSucceeded(value)
    StatementBroken(span) =>
      evaluation_error(
        BreakOutsideLoop,
        "break cannot cross a function boundary",
        span,
      )
    StatementContinued(span) =>
      evaluation_error(
        ContinueOutsideLoop,
        "continue cannot cross a function boundary",
        span,
      )
    StatementFailed(issue) => EvaluationFailed(issue)
  }
  trace_call_failure(
    evaluation,
    closure.source_name,
    "Fn.call",
    caller_source,
    span,
  )
}

///|
fn find_method_in_class(
  context : RuntimeContext,
  class_identifier : Int32,
  name : String,
  arity : Int32,
  is_constructor : Bool,
  is_getter : Bool,
  is_static : Bool,
) -> ResolvedMethod? {
  if class_identifier < 0 || class_identifier >= context.classes.length() {
    return None
  }
  let class_definition = context.classes[class_identifier]
  for declaration in class_definition.methods {
    if declaration.name == name &&
      declaration.parameters.length() == arity &&
      declaration.is_constructor == is_constructor &&
      declaration.is_getter == is_getter &&
      declaration.is_static == is_static {
      return Some({ declaration, owner_identifier: class_identifier, })
    }
  }
  if !is_constructor && !is_static {
    match class_definition.superclass {
      Some(superclass) =>
        return find_method_in_class(
          context, superclass, name, arity, false, is_getter, is_static,
        )
      None => ()
    }
  }
  None
}

///|
fn method_signature(declaration : MethodDecl) -> String {
  if declaration.is_getter {
    return declaration.name
  }
  let mut signature = declaration.name + "("
  for index = 0; index < declaration.parameters.length(); index = index + 1 {
    if index > 0 {
      signature = signature + ","
    }
    signature = signature + "_"
  }
  signature + ")"
}

///|
fn attribute_method_signature(declaration : MethodDecl) -> String {
  let mut signature = if declaration.is_static { "static " } else { "" }
  signature = signature + declaration.name
  if declaration.is_getter {
    return signature
  }
  signature = signature + "("
  for index = 0; index < declaration.parameters.length(); index = index + 1 {
    if index > 0 {
      signature = signature + ","
    }
    signature = signature + "_"
  }
  signature + ")"
}

///|
fn build_attribute_map(
  attributes : Array[AttributeDecl],
  context : RuntimeContext,
) -> Int32 {
  if attributes.is_empty() {
    return -1
  }
  let outer = context.new_map()
  let outer_identifier = match outer {
    MapValue(identifier) => identifier
    _ => -1
  }
  for attribute in attributes {
    let group_key = match attribute.group {
      Some(group) => Value::string(group)
      None => Value::null()
    }
    let group_identifier = match
      find_map_key(context.maps[outer_identifier].entries, group_key) {
      Some(index) =>
        match context.maps[outer_identifier].entries[index].value {
          MapValue(identifier) => identifier
          _ => -1
        }
      None => {
        let group = context.new_map()
        let identifier = match group {
          MapValue(identifier) => identifier
          _ => -1
        }
        ignore(context.set_map_entry(outer_identifier, group_key, group))
        identifier
      }
    }
    let key = Value::string(attribute.key)
    match find_map_key(context.maps[group_identifier].entries, key) {
      Some(index) =>
        match context.maps[group_identifier].entries[index].value {
          ListValue(identifier) =>
            context.lists[identifier].items.push(attribute.value)
          _ => ()
        }
      None => {
        let values = context.new_list([attribute.value])
        ignore(context.set_map_entry(group_identifier, key, values))
      }
    }
  }
  outer_identifier
}

///|
fn build_class_attributes(
  class_attributes : Array[AttributeDecl],
  methods : Array[MethodDecl],
  context : RuntimeContext,
) -> Value {
  let self_identifier = build_attribute_map(class_attributes, context)
  let mut methods_identifier = -1
  for declaration in methods {
    let attributes_identifier = build_attribute_map(
      declaration.attributes,
      context,
    )
    if attributes_identifier >= 0 {
      if methods_identifier < 0 {
        let map = context.new_map()
        methods_identifier = match map {
          MapValue(identifier) => identifier
          _ => -1
        }
      }
      ignore(
        context.set_map_entry(
          methods_identifier,
          Value::string(attribute_method_signature(declaration)),
          Value::map(attributes_identifier),
        ),
      )
    }
  }
  if self_identifier < 0 && methods_identifier < 0 {
    Value::null()
  } else {
    let class_identifier = ensure_core_helper_class(
      ClassAttributesClass,
      context,
    ).unwrap()
    let instance = context.new_instance(class_identifier, None)
    ignore(
      context.set_instance_field(
        instance,
        class_identifier,
        "_attributes",
        if self_identifier < 0 {
          Value::null()
        } else {
          Value::map(self_identifier)
        },
      ),
    )
    ignore(
      context.set_instance_field(
        instance,
        class_identifier,
        "_methods",
        if methods_identifier < 0 {
          Value::null()
        } else {
          Value::map(methods_identifier)
        },
      ),
    )
    Value::instance(instance)
  }
}

///|
fn find_foreign_class_binding(
  context : RuntimeContext,
  module_name : String,
  class_name : String,
) -> Int32? {
  for index = 0; index < context.foreign_classes.length(); index = index + 1 {
    if context.foreign_classes[index].matches(module_name, class_name) {
      return Some(index)
    }
  }
  None
}

///|
fn materialize_foreign_value(
  value : ForeignOwnedValue,
  context : RuntimeContext,
) -> Result[Value, String] {
  match value {
    ForeignNull => Ok(Value::null())
    ForeignBool(value) => Ok(Value::bool(value))
    ForeignNumber(value) => Ok(Value::number(value))
    ForeignString(value) => Ok(Value::string(value))
    ForeignBytes(bytes) => Ok(Value::raw_string(bytes.copy()))
    ForeignRange(from, to, inclusive) => Ok(Value::range(from, to, inclusive))
    ForeignExisting(value) => Ok(value)
    ForeignList(items) => {
      let values : Array[Value] = []
      for item in items {
        match materialize_foreign_value(item, context) {
          Ok(value) => values.push(value)
          Err(message) => return Err(message)
        }
      }
      Ok(context.new_list(values))
    }
    ForeignMap(entries) => {
      let map = context.new_map()
      let identifier = match map {
        MapValue(value) => value
        _ => return Err("could not allocate foreign Map result")
      }
      for entry in entries {
        let key = match materialize_foreign_value(entry.key, context) {
          Ok(value) => value
          Err(message) => return Err(message)
        }
        if !is_valid_map_key(key) {
          return Err(
            "foreign Map key must be immutable, received \{key.type_name()}",
          )
        }
        let entry_value = match
          materialize_foreign_value(entry.value, context) {
          Ok(value) => value
          Err(message) => return Err(message)
        }
        ignore(context.set_map_entry(identifier, key, entry_value))
      }
      Ok(map)
    }
  }
}

///|
fn finish_foreign_context_call(
  result : ForeignContextResult,
  span : SourceSpan,
  owner : ClassDefinition,
  signature : String,
  context : RuntimeContext,
) -> EvaluationResult {
  match result {
    ForeignContextAborted(message) => {
      context.script_abort = Some(Value::string(message))
      evaluation_error(
        ForeignCallFailed,
        "foreign method \{owner.name}.\{signature} failed: \{message}",
        span,
      )
    }
    ForeignContextReturned(value) =>
      match materialize_foreign_value(value, context) {
        Ok(value) => EvaluationSucceeded(value)
        Err(message) =>
          evaluation_error(
            ForeignCallFailed,
            "foreign method \{owner.name}.\{signature} returned an invalid value: \{message}",
            span,
          )
      }
  }
}

///|
fn normalize_meta_module_name(name : String) -> String {
  let mut normalized = name.replace_all(old="\\", new="/")
  while normalized.has_prefix("./") {
    normalized = normalized[2:].to_owned()
  }
  if normalized.has_suffix(".wren") {
    normalized[:normalized.length() - 5].to_owned()
  } else {
    normalized
  }
}

///|
fn find_meta_module(
  context : RuntimeContext,
  requested : String,
) -> RuntimeModule? {
  for runtime_module in context.modules {
    if runtime_module.name == requested {
      return Some(runtime_module)
    }
  }
  let requested_name = normalize_meta_module_name(requested)
  for runtime_module in context.modules {
    let candidate = normalize_meta_module_name(runtime_module.name)
    if candidate == requested_name ||
      candidate.has_suffix("/" + requested_name) ||
      requested_name.has_suffix("/" + candidate) {
      return Some(runtime_module)
    }
  }
  None
}

///|
fn compile_meta_closure(
  source : String,
  expression : Bool,
  context : RuntimeContext,
) -> EvaluationResult {
  let body : Array[Stmt] = if expression {
    match parse_expression(source) {
      ExpressionParseFailed(_) => return EvaluationSucceeded(Value::null())
      ExpressionParsed(parsed) => [ReturnStatement(Some(parsed), parsed.span())]
    }
  } else {
    match parse_program(source) {
      ProgramParseFailed(_) => return EvaluationSucceeded(Value::null())
      ProgramParsed(statements) => statements
    }
  }
  let environment = match find_meta_module(context, context.current_source) {
    Some(runtime_module) => runtime_module.environment
    None => Environment::new()
  }
  let identifier = context.closures.length()
  context.closures.push({
    parameters: [],
    body,
    environment: environment.capture(),
    source_name: context.current_source,
    callable: "Fn.call",
    alive: true,
  })
  EvaluationSucceeded(Value::function(identifier))
}

///|
fn invoke_builtin_meta_method(
  signature : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match signature {
    "getModuleVariables(_)" =>
      match arguments[0] {
        StringValue(name) =>
          match find_meta_module(context, name) {
            None =>
              evaluation_error(
                InvalidOperand,
                "Could not find a module named '\{name}'.",
                span,
              )
            Some(runtime_module) => {
              let values : Array[Value] = []
              for variable in runtime_module.environment.binding_names() {
                values.push(Value::string(variable))
              }
              EvaluationSucceeded(context.new_list(values))
            }
          }
        _ =>
          evaluation_error(
            InvalidOperand,
            "Module name must be a string.",
            span,
          )
      }
    "compileExpression(_)" | "compile(_)" | "eval(_)" =>
      match arguments[0] {
        StringValue(source) => {
          let compiled = compile_meta_closure(
            source,
            signature == "compileExpression(_)",
            context,
          )
          if signature != "eval(_)" {
            compiled
          } else {
            match compiled {
              EvaluationSucceeded(FunctionValue(identifier)) =>
                invoke_function(identifier, [], span, context)
              EvaluationSucceeded(_) =>
                evaluation_error(
                  InvalidOperand,
                  "Could not compile source code.",
                  span,
                )
              EvaluationFailed(issue) => EvaluationFailed(issue)
            }
          }
        }
        _ =>
          evaluation_error(
            InvalidOperand,
            "Source code must be a string.",
            span,
          )
      }
    _ =>
      evaluation_error(
        ForeignBindingMissing,
        "no built-in Meta binding for \{signature}",
        span,
      )
  }
}

///|
fn invoke_foreign_method(
  receiver : Value,
  owner : ClassDefinition,
  declaration : MethodDecl,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  let signature = method_signature(declaration)
  if owner.source_name == "meta" && owner.name == "Meta" {
    return invoke_builtin_meta_method(signature, arguments, span, context)
  }
  for binding in context.foreign_methods {
    if binding.matches(
        owner.source_name,
        owner.name,
        declaration.is_static,
        signature,
      ) {
      context.foreign_calls = context.foreign_calls + 1
      if binding.accepts_context() {
        let context_result = match receiver {
          InstanceValue(identifier) =>
            if identifier >= 0 &&
              identifier < context.instances.length() &&
              binding.accepts_handle() {
              match context.instances[identifier].foreign_handle {
                Some(handle) =>
                  binding.call_handle_context(handle, receiver, arguments)
                None =>
                  ForeignContextAborted(
                    "receiver does not contain foreign data",
                  )
              }
            } else {
              binding.call_context(receiver, arguments)
            }
          _ => binding.call_context(receiver, arguments)
        }
        return finish_foreign_context_call(
          context_result, span, owner, signature, context,
        )
      }
      let call_result = match receiver {
        InstanceValue(identifier) =>
          if identifier >= 0 &&
            identifier < context.instances.length() &&
            binding.accepts_handle() {
            match context.instances[identifier].foreign_handle {
              Some(handle) => binding.call_handle(handle, arguments)
              None =>
                ForeignCallFailed("receiver does not contain foreign data")
            }
          } else {
            binding.call(receiver, arguments)
          }
        _ => binding.call(receiver, arguments)
      }
      return match call_result {
        ForeignCallSucceeded(value) => EvaluationSucceeded(value)
        ForeignCallFailed(message) => {
          context.script_abort = Some(Value::string(message))
          evaluation_error(
            ForeignCallFailed,
            "foreign method \{owner.name}.\{signature} failed: \{message}",
            span,
          )
        }
      }
    }
  }
  evaluation_error(
    ForeignBindingMissing,
    "no foreign binding for \{owner.source_name}:\{owner.name}.\{signature}",
    span,
  )
}

///|
fn invoke_user_method(
  instance_identifier : Int32,
  resolved : ResolvedMethod,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if instance_identifier < 0 ||
    instance_identifier >= context.instances.length() {
    return evaluation_error(
      UndefinedMethod,
      "instance is not available in this runtime",
      span,
    )
  }
  if !context.instances[instance_identifier].alive {
    return evaluation_error(
      UndefinedMethod,
      "instance was released by the runtime garbage collector",
      span,
    )
  }
  if context.call_depth >= context.max_call_depth {
    return evaluation_error(
      CallStackLimit,
      "method call depth limit exceeded",
      span,
    )
  }
  if resolved.owner_identifier < 0 ||
    resolved.owner_identifier >= context.classes.length() {
    return evaluation_error(
      UndefinedMethod,
      "instance class is not available in this runtime",
      span,
    )
  }
  let declaration = resolved.declaration
  let owner = context.classes[resolved.owner_identifier]
  if owner.source_name == "random" {
    match
      invoke_builtin_random_collection_method(
        instance_identifier,
        declaration.name,
        arguments,
        span,
        context,
      ) {
      Some(result) =>
        return trace_call_failure(
          result,
          owner.source_name,
          "\{owner.name}.\{declaration.name}",
          context.current_source,
          span,
        )
      None => ()
    }
  }
  if declaration.is_foreign {
    return trace_call_failure(
      invoke_foreign_method(
        Value::instance(instance_identifier),
        owner,
        declaration,
        arguments,
        span,
        context,
      ),
      owner.source_name,
      "\{owner.name}.\{declaration.name}",
      context.current_source,
      span,
    )
  }
  let environment = owner.environment.capture()
  environment.push_scope()
  ignore(environment.bind("$method", Value::null()))
  ignore(environment.bind("this", Value::instance(instance_identifier)))
  ignore(
    environment.bind("$class", Value::class_value(resolved.owner_identifier)),
  )
  ignore(
    environment.bind(
      "$super",
      SuperValue(
        owner.superclass.unwrap_or(-1),
        instance_identifier,
        declaration.name,
        declaration.is_constructor,
      ),
    ),
  )
  for index = 0; index < declaration.parameters.length(); index = index + 1 {
    ignore(environment.bind(declaration.parameters[index], arguments[index]))
  }
  let caller_source = context.current_source
  context.current_source = owner.source_name
  context.push_call()
  let result = execute_statements_in(declaration.body, environment, context)
  context.pop_call()
  context.current_source = caller_source
  ignore(environment.pop_scope())
  let evaluation = match result {
    StatementCompleted(value) | StatementReturned(value, _) =>
      EvaluationSucceeded(value)
    StatementBroken(span) =>
      evaluation_error(
        BreakOutsideLoop,
        "break cannot cross a method boundary",
        span,
      )
    StatementContinued(span) =>
      evaluation_error(
        ContinueOutsideLoop,
        "continue cannot cross a method boundary",
        span,
      )
    StatementFailed(issue) => EvaluationFailed(issue)
  }
  trace_call_failure(
    evaluation,
    owner.source_name,
    "\{owner.name}.\{declaration.name}",
    caller_source,
    span,
  )
}

///|
fn invoke_static_method(
  receiver_class : Int32,
  resolved : ResolvedMethod,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if receiver_class < 0 ||
    receiver_class >= context.classes.length() ||
    resolved.owner_identifier < 0 ||
    resolved.owner_identifier >= context.classes.length() {
    return evaluation_error(
      UndefinedMethod,
      "class is not available in this runtime",
      span,
    )
  }
  if context.call_depth >= context.max_call_depth {
    return evaluation_error(
      CallStackLimit,
      "static method call depth limit exceeded",
      span,
    )
  }
  let declaration = resolved.declaration
  let owner = context.classes[resolved.owner_identifier]
  if declaration.is_foreign {
    return trace_call_failure(
      invoke_foreign_method(
        Value::class_value(receiver_class),
        owner,
        declaration,
        arguments,
        span,
        context,
      ),
      owner.source_name,
      "\{owner.name}.\{declaration.name}",
      context.current_source,
      span,
    )
  }
  let environment = owner.environment.capture()
  environment.push_scope()
  ignore(environment.bind("$method", Value::null()))
  ignore(environment.bind("this", Value::class_value(receiver_class)))
  ignore(
    environment.bind("$class", Value::class_value(resolved.owner_identifier)),
  )
  ignore(environment.bind("$super", SuperClassValue(-1, receiver_class)))
  for index = 0; index < declaration.parameters.length(); index = index + 1 {
    ignore(environment.bind(declaration.parameters[index], arguments[index]))
  }
  let caller_source = context.current_source
  context.current_source = owner.source_name
  context.push_call()
  let result = execute_statements_in(declaration.body, environment, context)
  context.pop_call()
  context.current_source = caller_source
  ignore(environment.pop_scope())
  let evaluation = match result {
    StatementCompleted(value) | StatementReturned(value, _) =>
      EvaluationSucceeded(value)
    StatementBroken(span) =>
      evaluation_error(
        BreakOutsideLoop,
        "break cannot cross a method boundary",
        span,
      )
    StatementContinued(span) =>
      evaluation_error(
        ContinueOutsideLoop,
        "continue cannot cross a method boundary",
        span,
      )
    StatementFailed(issue) => EvaluationFailed(issue)
  }
  trace_call_failure(
    evaluation,
    owner.source_name,
    "\{owner.name}.\{declaration.name}",
    caller_source,
    span,
  )
}

///|
fn construct_instance(
  class_identifier : Int32,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if class_identifier < 0 || class_identifier >= context.classes.length() {
    return evaluation_error(
      UndefinedMethod,
      "class is not available in this runtime",
      span,
    )
  }
  let class_definition = context.classes[class_identifier]
  match
    find_method_in_class(
      context,
      class_identifier,
      name,
      arguments.length(),
      true,
      false,
      false,
    ) {
    None =>
      evaluation_error(
        UndefinedMethod,
        "\{class_definition.name} metaclass does not implement '\{call_signature(name, arguments.length())}'.",
        span,
      )
    Some(resolved) => {
      let foreign_handle = if class_definition.is_foreign {
        match class_definition.foreign_binding {
          None =>
            return evaluation_error(
              ForeignClassBindingMissing,
              "no foreign class binding for \{class_definition.source_name}:\{class_definition.name}",
              span,
            )
          Some(binding_identifier) =>
            match
              context.foreign_classes[binding_identifier].allocate(arguments) {
              ForeignAllocationSucceeded(handle) => Some(handle)
              ForeignAllocationFailed(message) =>
                return evaluation_error(
                  ForeignObjectAllocationFailed,
                  "foreign class \{class_definition.name} allocation failed: \{message}",
                  span,
                )
            }
        }
      } else {
        None
      }
      let instance_identifier = context.new_instance(
        class_identifier, foreign_handle,
      )
      match
        invoke_user_method(
          instance_identifier, resolved, arguments, span, context,
        ) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(_) =>
          EvaluationSucceeded(Value::instance(instance_identifier))
      }
    }
  }
}

///|
fn invoke_super_constructor(
  superclass : Int32,
  instance_identifier : Int32,
  method_name : String,
  is_constructor : Bool,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match
    find_method_in_class(
      context,
      superclass,
      method_name,
      arguments.length(),
      is_constructor,
      false,
      false,
    ) {
    Some(resolved) =>
      match
        invoke_user_method(
          instance_identifier, resolved, arguments, span, context,
        ) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(_) =>
          EvaluationSucceeded(Value::instance(instance_identifier))
      }
    None =>
      evaluation_error(
        UndefinedMethod,
        "superclass does not implement method '\{method_name}' with \{arguments.length()} arguments",
        span,
      )
  }
}

///|
fn invoke_instance_method(
  instance_identifier : Int32,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if instance_identifier < 0 ||
    instance_identifier >= context.instances.length() {
    return evaluation_error(
      UndefinedMethod,
      "instance is not available in this runtime",
      span,
    )
  }
  let class_identifier = context.instances[instance_identifier].class_identifier
  let class_definition = context.classes[class_identifier]
  match
    find_method_in_class(
      context,
      class_identifier,
      name,
      arguments.length(),
      false,
      false,
      false,
    ) {
    Some(resolved) =>
      invoke_user_method(
        instance_identifier, resolved, arguments, span, context,
      )
    None =>
      if class_definition.inherits_sequence {
        invoke_sequence_operation(
          Value::instance(instance_identifier),
          name,
          arguments,
          span,
          context,
        )
      } else {
        evaluation_error(
          UndefinedMethod,
          "\{class_definition.name} does not implement '\{call_signature(name, arguments.length())}'.",
          span,
        )
      }
  }
}

///|
priv enum CollectionIndexResult {
  CollectionIndexSucceeded(Int32)
  CollectionIndexFailed(Diagnostic)
}

///|
priv enum CollectionRangeResult {
  CollectionRangeSucceeded(Int32, Int32, Int32)
  CollectionRangeFailed(Diagnostic)
}

///|
fn collection_index(
  value : Value,
  length : Int32,
  allow_end : Bool,
  span : SourceSpan,
  label~ : String = "Index",
) -> CollectionIndexResult {
  match value {
    NumberValue(number) => {
      let index = if number < 0.0 {
        number + length.to_double()
      } else {
        number
      }
      if number.floor() != number {
        CollectionIndexFailed(
          Diagnostic::new(
            Runtime,
            InvalidIndex,
            "\{label} must be an integer.",
            span,
          ),
        )
      } else if index < 0.0 ||
        (if allow_end {
          index > length.to_double()
        } else {
          index >= length.to_double()
        }) {
        CollectionIndexFailed(
          Diagnostic::new(
            Runtime,
            IndexOutOfBounds,
            "\{label} out of bounds.",
            span,
          ),
        )
      } else {
        CollectionIndexSucceeded(index.to_int())
      }
    }
    _ =>
      CollectionIndexFailed(
        Diagnostic::new(
          Runtime,
          InvalidIndex,
          "\{label} must be a number.",
          span,
        ),
      )
  }
}

///|
fn collection_range(
  length : Int32,
  from : Double,
  to : Double,
  inclusive : Bool,
  span : SourceSpan,
) -> CollectionRangeResult {
  if from == length.to_double() &&
    to == (if inclusive { -1.0 } else { length.to_double() }) {
    return CollectionRangeSucceeded(0, 0, 0)
  }
  let start = match
    collection_index(
      Value::number(from),
      length,
      false,
      span,
      label="Range start",
    ) {
    CollectionIndexSucceeded(index) => index
    CollectionIndexFailed(issue) => return CollectionRangeFailed(issue)
  }
  let raw_end = to.to_int()
  if raw_end.to_double() != to {
    return CollectionRangeFailed(
      Diagnostic::new(
        Runtime,
        InvalidIndex,
        "Range end must be an integer.",
        span,
      ),
    )
  }
  let mut end = if raw_end < 0 { length + raw_end } else { raw_end }
  if !inclusive {
    if end == start {
      return CollectionRangeSucceeded(start, 0, 0)
    }
    end = end + (if end >= start { -1 } else { 1 })
  }
  if end < 0 || end >= length {
    return CollectionRangeFailed(
      Diagnostic::new(
        Runtime,
        IndexOutOfBounds,
        "Range end out of bounds.",
        span,
      ),
    )
  }
  let count = (start - end).abs() + 1
  let step = if start < end { 1 } else { -1 }
  CollectionRangeSucceeded(start, count, step)
}

///|
fn read_list_range(
  items : Array[Value],
  from : Double,
  to : Double,
  inclusive : Bool,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  let (start, count, step) = match
    collection_range(items.length(), from, to, inclusive, span) {
    CollectionRangeSucceeded(start, count, step) => (start, count, step)
    CollectionRangeFailed(issue) => return EvaluationFailed(issue)
  }
  let result : Array[Value] = []
  let mut index = start
  let mut remaining = count
  while remaining > 0 {
    result.push(items[index])
    index = index + step
    remaining = remaining - 1
  }
  EvaluationSucceeded(context.new_list(result))
}

///|
fn read_string_range(
  bytes : Array[Int32],
  from : Double,
  to : Double,
  inclusive : Bool,
  span : SourceSpan,
) -> EvaluationResult {
  let (start, count, step) = match
    collection_range(bytes.length(), from, to, inclusive, span) {
    CollectionRangeSucceeded(start, count, step) => (start, count, step)
    CollectionRangeFailed(issue) => return EvaluationFailed(issue)
  }
  let mut index = start
  let result : Array[Int32] = []
  let mut remaining = count
  while remaining > 0 {
    let code_point = wren_code_point_at(bytes, index)
    if code_point >= 0 {
      for byte in string_bytes_from_code_point(code_point) {
        result.push(byte)
      }
    } else if !is_continuation_byte(bytes[index]) {
      result.push(bytes[index])
    }
    index = index + step
    remaining = remaining - 1
  }
  EvaluationSucceeded(string_value_from_bytes(result))
}

///|
fn read_subscript(
  receiver : Value,
  index : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match receiver {
    InstanceValue(identifier) =>
      invoke_instance_method(identifier, "[]", [index], span, context)
    ClassValue(identifier) =>
      match
        find_method_in_class(context, identifier, "[]", 1, false, false, true) {
        Some(resolved) =>
          invoke_static_method(identifier, resolved, [index], span, context)
        None =>
          evaluation_error(
            UndefinedMethod,
            "\{context.classes[identifier].name} does not implement static subscript with one argument",
            span,
          )
      }
    ListValue(identifier) =>
      if identifier < 0 || identifier >= context.lists.length() {
        evaluation_error(InvalidOperand, "list is not available", span)
      } else {
        let items = context.lists[identifier].items
        match index {
          RangeValue(from, to, inclusive) =>
            read_list_range(items, from, to, inclusive, span, context)
          value if !(value is NumberValue(_)) =>
            evaluation_error(
              InvalidIndex,
              "Subscript must be a number or a range.",
              span,
            )
          value =>
            match
              collection_index(
                value,
                items.length(),
                false,
                span,
                label="Subscript",
              ) {
              CollectionIndexSucceeded(index) =>
                EvaluationSucceeded(items[index])
              CollectionIndexFailed(issue) => EvaluationFailed(issue)
            }
        }
      }
    MapValue(identifier) =>
      if identifier < 0 || identifier >= context.maps.length() {
        evaluation_error(InvalidOperand, "map is not available", span)
      } else if !is_valid_map_key(index) {
        invalid_map_key(index, span)
      } else {
        let entries = context.maps[identifier].entries
        match find_map_key(entries, index) {
          Some(position) => EvaluationSucceeded(entries[position].value)
          None => EvaluationSucceeded(Value::null())
        }
      }
    StringValue(_) | RawStringValue(_) => {
      let bytes = match string_bytes_of(receiver) {
        Some(bytes) => bytes
        None => []
      }
      let byte_length = bytes.length()
      match index {
        RangeValue(from, to, inclusive) =>
          read_string_range(bytes, from, to, inclusive, span)
        value =>
          match string_primitive_index(value, byte_length, "Subscript", span) {
            CollectionIndexSucceeded(index) =>
              match string_value_at_byte_from_bytes(bytes, index) {
                Some(value) => EvaluationSucceeded(value)
                None =>
                  evaluation_error(
                    IndexOutOfBounds,
                    "string index is outside the valid range",
                    span,
                  )
              }
            CollectionIndexFailed(issue) => EvaluationFailed(issue)
          }
      }
    }
    SequenceValue(identifier) =>
      if identifier < 0 || identifier >= context.sequences.length() {
        evaluation_error(InvalidOperand, "sequence is not available", span)
      } else {
        if context.sequences[identifier].kind
          is SequenceCoreProtocol(class_value, _, value_function, _) {
          if class_value == StringByteSequenceClass ||
            class_value == StringCodePointSequenceClass {
            return invoke_function(value_function, [index], span, context)
          }
          return evaluation_error(
            UndefinedMethod,
            "\{class_value.name()} does not implement '[_]'.",
            span,
          )
        }
        let indexed = match context.sequences[identifier].kind {
          SequenceSnapshot(items) => items
          SequenceStringBytes(items) => items
          SequenceStringCodePoints(items, _, _) => items
          _ =>
            return evaluation_error(
              InvalidOperand,
              "lazy Sequence values cannot be indexed",
              span,
            )
        }
        match string_primitive_index(index, indexed.length(), "Index", span) {
          CollectionIndexSucceeded(position) =>
            EvaluationSucceeded(indexed[position])
          CollectionIndexFailed(issue) => EvaluationFailed(issue)
        }
      }
    other =>
      evaluation_error(
        InvalidOperand,
        "subscript receiver must be a List, Map, or String, received \{other.type_name()}",
        span,
      )
  }
}

///|
fn write_subscript(
  receiver : Value,
  index : Value,
  value : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match receiver {
    InstanceValue(identifier) =>
      invoke_instance_method(identifier, "[]=", [index, value], span, context)
    ClassValue(identifier) =>
      match
        find_method_in_class(context, identifier, "[]=", 2, false, false, true) {
        Some(resolved) =>
          invoke_static_method(
            identifier,
            resolved,
            [index, value],
            span,
            context,
          )
        None =>
          evaluation_error(
            UndefinedMethod,
            "\{context.classes[identifier].name} does not implement static subscript setter with two arguments",
            span,
          )
      }
    ListValue(identifier) =>
      if identifier < 0 || identifier >= context.lists.length() {
        evaluation_error(InvalidOperand, "list is not available", span)
      } else {
        let items = context.lists[identifier].items
        match
          collection_index(
            index,
            items.length(),
            false,
            span,
            label="Subscript",
          ) {
          CollectionIndexSucceeded(index) => {
            items[index] = value
            EvaluationSucceeded(value)
          }
          CollectionIndexFailed(issue) => EvaluationFailed(issue)
        }
      }
    MapValue(identifier) =>
      if !is_valid_map_key(index) {
        invalid_map_key(index, span)
      } else if context.set_map_entry(identifier, index, value) {
        EvaluationSucceeded(value)
      } else {
        evaluation_error(InvalidOperand, "map is not available", span)
      }
    StringValue(_) | RawStringValue(_) =>
      evaluation_error(
        InvalidOperand,
        "String values are immutable and cannot be assigned by subscript",
        span,
      )
    other =>
      evaluation_error(
        InvalidOperand,
        "subscript receiver must be a List or Map, received \{other.type_name()}",
        span,
      )
  }
}

///|
fn value_dispatch_name(value : Value, context : RuntimeContext) -> String {
  match value {
    InstanceValue(identifier) =>
      context.classes[context.instances[identifier].class_identifier].name
    ClassValue(identifier) => context.classes[identifier].name + " metaclass"
    CoreClassValue(ClassClass) | UserMetaClassValue(_) | MetaClassValue(_) =>
      "Class"
    CoreClassValue(class_value) => class_value.name() + " metaclass"
    SystemValue => "System metaclass"
    SequenceValue(_) =>
      match core_class_for_value(value, context) {
        CoreClassValue(class_value) => class_value.name()
        _ => "Sequence"
      }
    _ => value.type_name()
  }
}

///|
fn call_signature(name : String, arity : Int32) -> String {
  let parameters = Array::make(arity, "_").join(",")
  if name == "[]" {
    "[\{parameters}]"
  } else if name == "[]=" {
    "[\{Array::make(arity - 1, "_").join(",")}]=(_)"
  } else if arity == 0 && (name == "-" || name == "!" || name == "~") {
    name
  } else {
    "\{name}(\{parameters})"
  }
}

///|
fn invalid_collection_arity(
  owner : String,
  name : String,
  _expected : Int32,
  received : Int32,
  span : SourceSpan,
) -> EvaluationResult {
  let owner = if name == "new" ||
    (owner == "List" && name == "filled") ||
    (owner == "Num" && name == "fromString") ||
    (owner == "String" && (name == "fromByte" || name == "fromCodePoint")) ||
    owner == "System" ||
    (owner == "Object" && name == "same") ||
    (
      owner == "Fiber" &&
      (name == "abort" || name == "yield" || name == "suspend")
    ) {
    owner + " metaclass"
  } else {
    owner
  }
  evaluation_error(
    InvalidArity,
    "\{owner} does not implement '\{call_signature(name, received)}'.",
    span,
  )
}

///|
fn indexed_iterator(
  owner : String,
  items : Array[Value],
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
) -> EvaluationResult {
  if arguments.length() != 1 {
    return invalid_collection_arity(owner, name, 1, arguments.length(), span)
  }
  if name == "iterate" {
    match arguments[0] {
      NullValue =>
        if items.length() == 0 {
          EvaluationSucceeded(Value::bool(false))
        } else {
          EvaluationSucceeded(Value::number(0.0))
        }
      NumberValue(number) =>
        if number.floor() != number {
          evaluation_error(InvalidOperand, "Iterator must be an integer.", span)
        } else if number < 0.0 || number >= (items.length() - 1).to_double() {
          EvaluationSucceeded(Value::bool(false))
        } else if number + 1.0 < items.length().to_double() {
          EvaluationSucceeded(Value::number(number + 1.0))
        } else {
          EvaluationSucceeded(Value::bool(false))
        }
      _ => evaluation_error(InvalidOperand, "Iterator must be a number.", span)
    }
  } else if name == "iteratorValue" {
    match
      collection_index(
        arguments[0],
        items.length(),
        false,
        span,
        label="Iterator",
      ) {
      CollectionIndexFailed(issue) => EvaluationFailed(issue)
      CollectionIndexSucceeded(index) => EvaluationSucceeded(items[index])
    }
  } else {
    evaluation_error(
      UndefinedMethod,
      "\{owner} does not implement '\{call_signature(name, arguments.length())}'.",
      span,
    )
  }
}

///|
fn sparse_indexed_iterator(
  owner : String,
  items : Array[Value],
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
) -> EvaluationResult {
  if arguments.length() != 1 {
    return invalid_collection_arity(owner, name, 1, arguments.length(), span)
  }
  if name == "iteratorValue" {
    let raw = match arguments[0] {
      NumberValue(number) => {
        let index = number.to_int()
        if index.to_double() != number {
          return evaluation_error(
            InvalidOperand,
            "Iterator must be an integer.",
            span,
          )
        }
        index
      }
      _ =>
        return evaluation_error(
          InvalidOperand,
          "Iterator must be a number.",
          span,
        )
    }
    if raw < 0 || raw % 2 != 0 || raw / 2 >= items.length() {
      return evaluation_error(IndexOutOfBounds, "Iterator out of bounds.", span)
    }
    return EvaluationSucceeded(items[raw / 2])
  }
  let next = match arguments[0] {
    NullValue => 0
    NumberValue(number) => {
      let current = number.to_int()
      if current.to_double() != number {
        return evaluation_error(
          InvalidOperand,
          "Iterator must be an integer.",
          span,
        )
      }
      if current < 0 {
        return EvaluationSucceeded(Value::bool(false))
      }
      (current / 2 + 1) * 2
    }
    _ =>
      return evaluation_error(
        InvalidOperand,
        "Iterator must be a number.",
        span,
      )
  }
  if next / 2 >= items.length() {
    EvaluationSucceeded(Value::bool(false))
  } else {
    EvaluationSucceeded(Value::number(next.to_double()))
  }
}

///|
fn indexed_string_view_iterator(
  owner : String,
  items : Array[Value],
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
) -> EvaluationResult {
  if name == "iteratorValue" && arguments.length() == 1 {
    return match
      string_primitive_index(arguments[0], items.length(), "Index", span) {
      CollectionIndexSucceeded(index) => EvaluationSucceeded(items[index])
      CollectionIndexFailed(issue) => EvaluationFailed(issue)
    }
  }
  indexed_iterator(owner, items, name, arguments, span)
}

///|
fn string_primitive_index(
  value : Value,
  length : Int32,
  label : String,
  span : SourceSpan,
) -> CollectionIndexResult {
  let number = match value {
    NumberValue(number) => number
    _ =>
      return CollectionIndexFailed(
        Diagnostic::new(
          Runtime,
          InvalidIndex,
          if label == "Subscript" {
            "Subscript must be a number or a range."
          } else {
            "\{label} must be a number."
          },
          span,
        ),
      )
  }
  if number.floor() != number {
    return CollectionIndexFailed(
      Diagnostic::new(
        Runtime,
        InvalidIndex,
        "\{label} must be an integer.",
        span,
      ),
    )
  }
  let normalized = if number < 0.0 {
    number + length.to_double()
  } else {
    number
  }
  if normalized < 0.0 || normalized >= length.to_double() {
    CollectionIndexFailed(
      Diagnostic::new(
        Runtime,
        IndexOutOfBounds,
        "\{label} out of bounds.",
        span,
      ),
    )
  } else {
    CollectionIndexSucceeded(normalized.to_int())
  }
}

///|
fn code_point_view_iterator(
  items : Array[Value],
  bytes : Array[Int32],
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
) -> EvaluationResult {
  if name == "iteratorValue" {
    return indexed_string_view_iterator(
      "StringCodePointSequence", items, name, arguments, span,
    )
  }
  if arguments.length() != 1 {
    return invalid_collection_arity(
      "StringCodePointSequence",
      name,
      1,
      arguments.length(),
      span,
    )
  }
  match arguments[0] {
    NullValue =>
      if items.length() == 0 {
        EvaluationSucceeded(Value::bool(false))
      } else {
        EvaluationSucceeded(Value::number(0.0))
      }
    NumberValue(number) => {
      let current = number.to_int()
      if current.to_double() != number {
        return evaluation_error(
          InvalidOperand,
          "Iterator must be an integer.",
          span,
        )
      }
      if current < 0 || current >= items.length() {
        return EvaluationSucceeded(Value::bool(false))
      }
      let mut next = current + 1
      while next < items.length() && is_continuation_byte(bytes[next]) {
        next = next + 1
      }
      if next < items.length() {
        EvaluationSucceeded(Value::number(next.to_double()))
      } else {
        EvaluationSucceeded(Value::bool(false))
      }
    }
    _ => evaluation_error(InvalidOperand, "Iterator must be a number.", span)
  }
}

///|
fn string_iterator(
  bytes : Array[Int32],
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
) -> EvaluationResult {
  if arguments.length() != 1 {
    return invalid_collection_arity("String", name, 1, arguments.length(), span)
  }
  if name == "iteratorValue" {
    return match arguments[0] {
      NumberValue(number) => {
        let raw = number.to_int()
        let index = if raw < 0 { bytes.length() + raw } else { raw }
        if raw.to_double() != number {
          evaluation_error(InvalidOperand, "Iterator must be an integer.", span)
        } else {
          match string_value_at_byte_from_bytes(bytes, index) {
            Some(value) => EvaluationSucceeded(value)
            None =>
              evaluation_error(InvalidOperand, "Iterator out of bounds.", span)
          }
        }
      }
      _ => evaluation_error(InvalidOperand, "Iterator must be a number.", span)
    }
  }
  match arguments[0] {
    NullValue =>
      if bytes.length() == 0 {
        EvaluationSucceeded(Value::bool(false))
      } else {
        EvaluationSucceeded(Value::number(0.0))
      }
    NumberValue(number) => {
      let current = number.to_int()
      if current.to_double() != number {
        return evaluation_error(
          InvalidOperand,
          "Iterator must be an integer.",
          span,
        )
      }
      if current < 0 || current >= bytes.length() {
        return EvaluationSucceeded(Value::bool(false))
      }
      let mut next = current + 1
      while next < bytes.length() && is_continuation_byte(bytes[next]) {
        next = next + 1
      }
      if next < bytes.length() {
        EvaluationSucceeded(Value::number(next.to_double()))
      } else {
        EvaluationSucceeded(Value::bool(false))
      }
    }
    _ => evaluation_error(InvalidOperand, "Iterator must be a number.", span)
  }
}

///|
fn utf8_bytes(text : String) -> Array[Int32] {
  let bytes : Array[Int32] = []
  for character in text.to_array() {
    let code = character.to_int()
    if code <= 0x7f {
      bytes.push(code)
    } else if code <= 0x7ff {
      bytes.push(0xc0 | (code >> 6))
      bytes.push(0x80 | (code & 0x3f))
    } else if code <= 0xffff {
      bytes.push(0xe0 | (code >> 12))
      bytes.push(0x80 | ((code >> 6) & 0x3f))
      bytes.push(0x80 | (code & 0x3f))
    } else {
      bytes.push(0xf0 | (code >> 18))
      bytes.push(0x80 | ((code >> 12) & 0x3f))
      bytes.push(0x80 | ((code >> 6) & 0x3f))
      bytes.push(0x80 | (code & 0x3f))
    }
  }
  bytes
}

///|
fn string_bytes_of(value : Value) -> Array[Int32]? {
  match value {
    StringValue(text) => Some(utf8_bytes(text))
    RawStringValue(bytes) => {
      let copied : Array[Int32] = []
      for byte in bytes {
        copied.push(byte)
      }
      Some(copied)
    }
    _ => None
  }
}

///|
fn is_continuation_byte(byte : Int32) -> Bool {
  byte >= 0x80 && byte <= 0xbf
}

///|
fn decode_utf8_at(bytes : Array[Int32], index : Int32) -> (Int32, Int32)? {
  if index < 0 || index >= bytes.length() {
    return None
  }
  let first = bytes[index]
  if first >= 0 && first <= 0x7f {
    return Some((first, 1))
  }
  if first >= 0xc2 && first <= 0xdf && index + 1 < bytes.length() {
    let second = bytes[index + 1]
    if is_continuation_byte(second) {
      return Some((((first & 0x1f) << 6) | (second & 0x3f), 2))
    }
  }
  if first >= 0xe0 && first <= 0xef && index + 2 < bytes.length() {
    let second = bytes[index + 1]
    let third = bytes[index + 2]
    let second_valid = is_continuation_byte(second) &&
      (first != 0xe0 || second >= 0xa0) &&
      (first != 0xed || second <= 0x9f)
    if second_valid && is_continuation_byte(third) {
      return Some(
        (((first & 0x0f) << 12) | ((second & 0x3f) << 6) | (third & 0x3f), 3),
      )
    }
  }
  if first >= 0xf0 && first <= 0xf4 && index + 3 < bytes.length() {
    let second = bytes[index + 1]
    let third = bytes[index + 2]
    let fourth = bytes[index + 3]
    let second_valid = is_continuation_byte(second) &&
      (first != 0xf0 || second >= 0x90) &&
      (first != 0xf4 || second <= 0x8f)
    if second_valid &&
      is_continuation_byte(third) &&
      is_continuation_byte(fourth) {
      return Some(
        (
          ((first & 0x07) << 18) |
          ((second & 0x3f) << 12) |
          ((third & 0x3f) << 6) |
          (fourth & 0x3f),
          4,
        ),
      )
    }
  }
  None
}

///|
/// Wren's code-point view accepts structurally complete sequences, including
/// overlong encodings and surrogate code points. Storage conversion continues
/// to use the strict decoder above so that it never changes the original bytes.
fn wren_code_point_at(bytes : Array[Int32], index : Int32) -> Int32 {
  if index < 0 || index >= bytes.length() {
    return -1
  }
  let first = bytes[index]
  if first < 0x80 {
    return first
  }
  let width = if first >= 0xc0 && first <= 0xdf {
    2
  } else if first >= 0xe0 && first <= 0xef {
    3
  } else if first >= 0xf0 && first <= 0xf7 {
    4
  } else {
    return -1
  }
  if index + width > bytes.length() {
    return -1
  }
  let mut value = first & (0x7f >> width)
  for offset = 1; offset < width; offset = offset + 1 {
    let byte = bytes[index + offset]
    if !is_continuation_byte(byte) {
      return -1
    }
    value = (value << 6) | (byte & 0x3f)
  }
  value
}

///|
fn string_bytes_from_code_point(code : Int32) -> Array[Int32] {
  if code < 0 || code > 0x10ffff {
    []
  } else if code <= 0x7f {
    [code]
  } else if code <= 0x7ff {
    [0xc0 | (code >> 6), 0x80 | (code & 0x3f)]
  } else if code <= 0xffff {
    [0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f)]
  } else {
    [
      0xf0 | (code >> 18),
      0x80 | ((code >> 12) & 0x3f),
      0x80 | ((code >> 6) & 0x3f),
      0x80 | (code & 0x3f),
    ]
  }
}

///|
fn string_value_from_bytes(bytes : Array[Int32]) -> Value {
  let characters : Array[Char] = []
  let mut index = 0
  while index < bytes.length() {
    match decode_utf8_at(bytes, index) {
      Some((code_point, width)) => {
        characters.push(code_point.unsafe_to_char())
        index = index + width
      }
      None => return Value::raw_string(bytes)
    }
  }
  Value::string(String::from_array(characters))
}

///|
fn string_display_from_bytes(bytes : Array[Int32]) -> String {
  let characters : Array[Char] = []
  let mut index = 0
  while index < bytes.length() {
    match decode_utf8_at(bytes, index) {
      Some((code_point, width)) => {
        characters.push(code_point.unsafe_to_char())
        index = index + width
      }
      None => {
        characters.push((0xfffd).unsafe_to_char())
        index = index + 1
      }
    }
  }
  String::from_array(characters)
}

///|
fn string_code_point_views_from_bytes(
  bytes : Array[Int32],
) -> (Array[Value], Array[Value]) {
  let indexed : Array[Value] = []
  let iterated : Array[Value] = []
  for index = 0; index < bytes.length(); index = index + 1 {
    indexed.push(Value::number(wren_code_point_at(bytes, index).to_double()))
  }
  let mut index = 0
  while index < bytes.length() {
    iterated.push(indexed[index])
    index = index + 1
    while index < bytes.length() && is_continuation_byte(bytes[index]) {
      index = index + 1
    }
  }
  (indexed, iterated)
}

///|
fn string_value_at_byte_from_bytes(
  bytes : Array[Int32],
  byte_index : Int32,
) -> Value? {
  if byte_index < 0 || byte_index >= bytes.length() {
    return None
  }
  let code_point = wren_code_point_at(bytes, byte_index)
  if code_point < 0 {
    Some(Value::raw_string([bytes[byte_index]]))
  } else {
    Some(string_value_from_bytes(string_bytes_from_code_point(code_point)))
  }
}

///|
fn string_items_from_bytes(bytes : Array[Int32]) -> Array[Value] {
  let items : Array[Value] = []
  let mut index = 0
  while index < bytes.length() {
    match string_value_at_byte_from_bytes(bytes, index) {
      Some(value) => items.push(value)
      None => ()
    }
    index = index + 1
    while index < bytes.length() && is_continuation_byte(bytes[index]) {
      index = index + 1
    }
  }
  items
}

///|
fn string_count_from_bytes(bytes : Array[Int32]) -> Int32 {
  string_items_from_bytes(bytes).length()
}

///|
fn invalid_string_argument(
  name : String,
  position : Int32,
  value : Value,
  span : SourceSpan,
) -> EvaluationResult {
  ignore(value)
  let message = if name == "trim" || name == "trimStart" || name == "trimEnd" {
    "Characters must be a string."
  } else if name == "split" {
    "Delimiter must be a non-empty string."
  } else if name == "replace" && position == 1 {
    "From must be a non-empty string."
  } else if name == "replace" {
    "To must be a string."
  } else {
    "Argument must be a string."
  }
  evaluation_error(InvalidOperand, message, span)
}

///|
fn string_index_of(
  source : Array[Int32],
  search : Array[Int32],
  start : Int32,
) -> Int32 {
  if search.length() == 0 {
    return start
  }
  for index = start
      index + search.length() <= source.length()
      index = index + 1 {
    let mut matches = true
    for offset = 0; offset < search.length(); offset = offset + 1 {
      if source[index + offset] != search[offset] {
        matches = false
      }
    }
    if matches {
      return index
    }
  }
  -1
}

///|
fn bytes_have_prefix(source : Array[Int32], prefix : Array[Int32]) -> Bool {
  if prefix.length() > source.length() {
    return false
  }
  for index = 0; index < prefix.length(); index = index + 1 {
    if source[index] != prefix[index] {
      return false
    }
  }
  true
}

///|
fn bytes_have_suffix(source : Array[Int32], suffix : Array[Int32]) -> Bool {
  if suffix.length() > source.length() {
    return false
  }
  let start = source.length() - suffix.length()
  for index = 0; index < suffix.length(); index = index + 1 {
    if source[start + index] != suffix[index] {
      return false
    }
  }
  true
}

///|
fn string_slice_bytes(
  source : Array[Int32],
  start : Int32,
  end : Int32,
) -> Array[Int32] {
  let result : Array[Int32] = []
  for index = start; index < end; index = index + 1 {
    let code_point = wren_code_point_at(source, index)
    if code_point >= 0 {
      for byte in string_bytes_from_code_point(code_point) {
        result.push(byte)
      }
    } else if !is_continuation_byte(source[index]) {
      result.push(source[index])
    }
  }
  result
}

///|
fn code_point_is_in(code_point : Int32, values : Array[Int32]) -> Bool {
  for value in values {
    if value == code_point {
      return true
    }
  }
  false
}

///|
fn invoke_string_bytes_method(
  receiver : Value,
  bytes : Array[Int32],
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if name == "byteAt_" || name == "codePointAt_" {
    if arguments.length() != 1 {
      return invalid_collection_arity(
        "String",
        name,
        1,
        arguments.length(),
        span,
      )
    }
    return match
      string_primitive_index(arguments[0], bytes.length(), "Index", span) {
      CollectionIndexFailed(issue) => EvaluationFailed(issue)
      CollectionIndexSucceeded(index) =>
        EvaluationSucceeded(
          Value::number(
            (if name == "byteAt_" {
              bytes[index]
            } else {
              wren_code_point_at(bytes, index)
            }).to_double(),
          ),
        )
    }
  }
  if name == "iterateByte_" {
    return indexed_string_view_iterator(
      "StringByteSequence",
      bytes.map(fn(byte) { Value::number(byte.to_double()) }),
      "iterate",
      arguments,
      span,
    )
  }
  if name == "iterate" || name == "iteratorValue" {
    return string_iterator(bytes, name, arguments, span)
  }
  match name {
    "contains" | "startsWith" | "endsWith" | "split" =>
      if arguments.length() != 1 {
        invalid_collection_arity("String", name, 1, arguments.length(), span)
      } else {
        let needle = match string_bytes_of(arguments[0]) {
          Some(value) => value
          None => return invalid_string_argument(name, 1, arguments[0], span)
        }
        match name {
          "contains" =>
            EvaluationSucceeded(
              Value::bool(string_index_of(bytes, needle, 0) >= 0),
            )
          "startsWith" =>
            EvaluationSucceeded(Value::bool(bytes_have_prefix(bytes, needle)))
          "endsWith" =>
            EvaluationSucceeded(Value::bool(bytes_have_suffix(bytes, needle)))
          "split" =>
            if needle.length() == 0 {
              evaluation_error(
                InvalidOperand,
                "Delimiter must be a non-empty string.",
                span,
              )
            } else {
              let parts : Array[Value] = []
              let mut start = 0
              while start <= bytes.length() {
                let found = string_index_of(bytes, needle, start)
                if found < 0 {
                  parts.push(
                    string_value_from_bytes(
                      string_slice_bytes(bytes, start, bytes.length()),
                    ),
                  )
                  break
                }
                parts.push(
                  string_value_from_bytes(
                    string_slice_bytes(bytes, start, found),
                  ),
                )
                start = found + needle.length()
              }
              EvaluationSucceeded(context.new_list(parts))
            }
          _ =>
            evaluation_error(UndefinedMethod, "unreachable String method", span)
        }
      }
    "indexOf" => {
      if arguments.length() != 1 && arguments.length() != 2 {
        return evaluation_error(
          InvalidArity,
          "String.indexOf expects one or two arguments, received \{arguments.length()}",
          span,
        )
      }
      let needle = match string_bytes_of(arguments[0]) {
        Some(value) => value
        None => return invalid_string_argument(name, 1, arguments[0], span)
      }
      let length = bytes.length()
      let start = if arguments.length() == 1 {
        0
      } else {
        match arguments[1] {
          NumberValue(number) => {
            let raw = number.to_int()
            if raw.to_double() != number {
              return evaluation_error(
                InvalidOperand,
                "Start must be an integer.",
                span,
              )
            }
            let normalized = if raw < 0 { length + raw } else { raw }
            if normalized < 0 || normalized >= length {
              return evaluation_error(
                IndexOutOfBounds,
                "Start out of bounds.",
                span,
              )
            }
            normalized
          }
          _ =>
            return evaluation_error(
              InvalidOperand,
              "Start must be a number.",
              span,
            )
        }
      }
      EvaluationSucceeded(
        Value::number(string_index_of(bytes, needle, start).to_double()),
      )
    }
    "trim" | "trimStart" | "trimEnd" | "trim_" => {
      if (name == "trim_" && arguments.length() != 3) ||
        (name != "trim_" && arguments.length() > 1) {
        return evaluation_error(
          InvalidArity,
          "String.\{name} expects zero or one argument, received \{arguments.length()}",
          span,
        )
      }
      let characters = if arguments.length() == 0 {
        [9, 10, 13, 32]
      } else {
        match string_bytes_of(arguments[0]) {
          Some(value) => {
            let characters : Array[Int32] = []
            let mut index = 0
            while index < value.length() {
              characters.push(wren_code_point_at(value, index))
              index = index + 1
              while index < value.length() && is_continuation_byte(value[index]) {
                index = index + 1
              }
            }
            characters
          }
          None => return invalid_string_argument("trim", 1, arguments[0], span)
        }
      }
      let mut start = 0
      let mut end = bytes.length()
      if name == "trim" ||
        name == "trimStart" ||
        (name == "trim_" && arguments[1].is_truthy()) {
        while start < end &&
              code_point_is_in(wren_code_point_at(bytes, start), characters) {
          start = start + 1
          while start < end && is_continuation_byte(bytes[start]) {
            start = start + 1
          }
        }
      }
      if name == "trim" ||
        name == "trimEnd" ||
        (name == "trim_" && arguments[2].is_truthy()) {
        let mut last = end - 1
        while last >= start {
          let code_point = wren_code_point_at(bytes, last)
          if code_point >= 0 && !code_point_is_in(code_point, characters) {
            break
          }
          last = last - 1
        }
        if last < start {
          end = start
        } else {
          // Include every byte of the final retained code point.
          let first = bytes[last]
          let width = if first < 0x80 {
            1
          } else if first < 0xe0 {
            2
          } else if first < 0xf0 {
            3
          } else {
            4
          }
          end = last + width
        }
      }
      EvaluationSucceeded(
        string_value_from_bytes(string_slice_bytes(bytes, start, end)),
      )
    }
    "replace" =>
      if arguments.length() != 2 {
        invalid_collection_arity("String", name, 2, arguments.length(), span)
      } else {
        let old = match string_bytes_of(arguments[0]) {
          Some(value) => value
          None => return invalid_string_argument(name, 1, arguments[0], span)
        }
        let replacement = match string_bytes_of(arguments[1]) {
          Some(value) => value
          None => return invalid_string_argument(name, 2, arguments[1], span)
        }
        if old.length() == 0 {
          evaluation_error(
            InvalidOperand,
            "From must be a non-empty string.",
            span,
          )
        } else {
          let result : Array[Int32] = []
          let mut start = 0
          while start < bytes.length() {
            let found = string_index_of(bytes, old, start)
            if found < 0 {
              for byte in string_slice_bytes(bytes, start, bytes.length()) {
                result.push(byte)
              }
              break
            }
            for byte in string_slice_bytes(bytes, start, found) {
              result.push(byte)
            }
            for byte in replacement {
              result.push(byte)
            }
            start = found + old.length()
          }
          EvaluationSucceeded(string_value_from_bytes(result))
        }
      }
    _ => invoke_sequence_operation(receiver, name, arguments, span, context)
  }
}

///|
fn invoke_string_method(
  text : String,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  invoke_string_bytes_method(
    Value::string(text),
    utf8_bytes(text),
    name,
    arguments,
    span,
    context,
  )
}

///|
fn invoke_raw_string_method(
  bytes : Array[Int32],
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  invoke_string_bytes_method(
    Value::raw_string(bytes),
    bytes,
    name,
    arguments,
    span,
    context,
  )
}

///|
fn invoke_range_method(
  from : Double,
  to : Double,
  inclusive : Bool,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if name != "iterate" && name != "iteratorValue" {
    return invoke_sequence_operation(
      Value::range(from, to, inclusive),
      name,
      arguments,
      span,
      context,
    )
  }
  if arguments.length() != 1 {
    return invalid_collection_arity("Range", name, 1, arguments.length(), span)
  }
  if name == "iteratorValue" {
    return EvaluationSucceeded(arguments[0])
  }
  let step = if from <= to { 1.0 } else { -1.0 }
  let next = match arguments[0] {
    NullValue => from
    NumberValue(current) => current + step
    _ =>
      return evaluation_error(
        InvalidOperand,
        "Iterator must be a number.",
        span,
      )
  }
  let has_next = if step > 0.0 {
    if inclusive {
      next <= to
    } else {
      next < to
    }
  } else if inclusive {
    next >= to
  } else {
    next > to
  }
  if has_next {
    EvaluationSucceeded(Value::number(next))
  } else {
    EvaluationSucceeded(Value::bool(false))
  }
}

///|
fn advance_iterable(
  iterable : Value,
  iterator : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> IteratorAdvanceResult {
  match invoke_method(iterable, "iterate", [iterator], span, context) {
    EvaluationFailed(issue) => IteratorAdvanceFailed(issue)
    EvaluationSucceeded(value) if !value.is_truthy() => IteratorComplete
    EvaluationSucceeded(next) =>
      match invoke_method(iterable, "iteratorValue", [next], span, context) {
        EvaluationFailed(issue) => IteratorAdvanceFailed(issue)
        EvaluationSucceeded(value) => IteratorAdvanced(next, value)
      }
  }
}

///|
fn advance_sequence_iterator(
  iterator_identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if iterator_identifier < 0 ||
    iterator_identifier >= context.iterators.length() {
    return evaluation_error(
      InvalidOperand,
      "sequence iterator is not available",
      span,
    )
  }
  let iterator = context.iterators[iterator_identifier]
  if iterator.completed {
    return EvaluationSucceeded(Value::bool(false))
  }
  let sequence_identifier = iterator.sequence_identifier
  if sequence_identifier < 0 ||
    sequence_identifier >= context.sequences.length() {
    return evaluation_error(InvalidOperand, "sequence is not available", span)
  }
  let complete = fn() -> EvaluationResult {
    iterator.completed = true
    EvaluationSucceeded(Value::bool(false))
  }
  match context.sequences[sequence_identifier].kind {
    SequenceCoreProtocol(_, iterate_function, value_function, _) =>
      match
        invoke_function(
          iterate_function,
          [iterator.source_iterator],
          span,
          context,
        ) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(next) =>
          if !next.is_truthy() {
            complete()
          } else {
            iterator.source_iterator = next
            match invoke_function(value_function, [next], span, context) {
              EvaluationFailed(issue) => EvaluationFailed(issue)
              EvaluationSucceeded(value) => {
                iterator.current = value
                iterator.yielded = iterator.yielded + 1
                EvaluationSucceeded(Value::iterator(iterator_identifier))
              }
            }
          }
      }
    SequenceSnapshot(items) =>
      if iterator.yielded >= items.length() {
        complete()
      } else {
        iterator.current = items[iterator.yielded]
        iterator.yielded = iterator.yielded + 1
        EvaluationSucceeded(Value::iterator(iterator_identifier))
      }
    SequenceMapView(map, class_name) => {
      let items = map_view_items(map, class_name, context)
      if iterator.yielded >= items.length() {
        complete()
      } else {
        iterator.current = items[iterator.yielded]
        iterator.yielded = iterator.yielded + 1
        EvaluationSucceeded(Value::iterator(iterator_identifier))
      }
    }
    SequenceStringBytes(items) =>
      if iterator.yielded >= items.length() {
        complete()
      } else {
        iterator.current = items[iterator.yielded]
        iterator.yielded = iterator.yielded + 1
        EvaluationSucceeded(Value::iterator(iterator_identifier))
      }
    SequenceStringCodePoints(_, iterated, _) =>
      if iterator.yielded >= iterated.length() {
        complete()
      } else {
        iterator.current = iterated[iterator.yielded]
        iterator.yielded = iterator.yielded + 1
        EvaluationSucceeded(Value::iterator(iterator_identifier))
      }
    SequenceMap(source, _) =>
      invoke_method(
        source,
        "iterate",
        [iterator.source_iterator],
        span,
        context,
      )
    SequenceWhere(source, function_identifier) => {
      while true {
        match
          advance_iterable(source, iterator.source_iterator, span, context) {
          IteratorAdvanceFailed(issue) => return EvaluationFailed(issue)
          IteratorComplete => return complete()
          IteratorAdvanced(next, value) => {
            iterator.source_iterator = next
            match invoke_function(function_identifier, [value], span, context) {
              EvaluationFailed(issue) => return EvaluationFailed(issue)
              EvaluationSucceeded(selected) =>
                if selected.is_truthy() {
                  iterator.yielded = iterator.yielded + 1
                  return EvaluationSucceeded(
                    Value::iterator(iterator_identifier),
                  )
                }
            }
          }
        }
      }
      complete()
    }
    SequenceSkip(source, count) => {
      let skipped = if iterator.started { 0 } else { count }
      iterator.started = true
      for index = 0; ; index = index + 1 {
        match
          invoke_method(
            source,
            "iterate",
            [iterator.source_iterator],
            span,
            context,
          ) {
          EvaluationFailed(issue) => return EvaluationFailed(issue)
          EvaluationSucceeded(next) =>
            if !next.is_truthy() {
              iterator.completed = true
              return EvaluationSucceeded(next)
            } else {
              iterator.source_iterator = next
              if index == skipped {
                return EvaluationSucceeded(Value::iterator(iterator_identifier))
              }
            }
        }
      }
    }
    SequenceTake(source, count) =>
      if iterator.yielded >= count {
        iterator.completed = true
        EvaluationSucceeded(Value::null())
      } else {
        match
          invoke_method(
            source,
            "iterate",
            [iterator.source_iterator],
            span,
            context,
          ) {
          EvaluationFailed(issue) => EvaluationFailed(issue)
          EvaluationSucceeded(next) =>
            if !next.is_truthy() {
              iterator.completed = true
              EvaluationSucceeded(next)
            } else {
              iterator.source_iterator = next
              iterator.yielded = iterator.yielded + 1
              EvaluationSucceeded(Value::iterator(iterator_identifier))
            }
        }
      }
  }
}

///|
fn complete_fiber_iterator(
  iterator_identifier : Int32,
  context : RuntimeContext,
) -> FiberIteratorStep {
  context.iterators[iterator_identifier].completed = true
  FiberIteratorComplete
}

///|
fn continue_fiber_map_callback(
  call_identifier : Int32,
  input : Value,
  iterator_identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberIteratorStep {
  match resume_runtime_fiber(call_identifier, input, span, context) {
    EvaluationFailed(issue) => FiberIteratorFailed(issue)
    EvaluationSucceeded(mapped) =>
      if context.fibers[call_identifier].state == 2 {
        FiberIteratorYielded(mapped, fn(resumed) {
          continue_fiber_map_callback(
            call_identifier, resumed, iterator_identifier, span, context,
          )
        })
      } else {
        let iterator = context.iterators[iterator_identifier]
        iterator.current = mapped
        iterator.yielded = iterator.yielded + 1
        FiberIteratorAdvanced(Value::iterator(iterator_identifier), mapped)
      }
  }
}

///|
fn continue_fiber_map_source(
  step : FiberIteratorStep,
  iterator_identifier : Int32,
  function_identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberIteratorStep {
  match step {
    FiberIteratorFailed(issue) => FiberIteratorFailed(issue)
    FiberIteratorComplete =>
      complete_fiber_iterator(iterator_identifier, context)
    FiberIteratorYielded(value, continuation) =>
      FiberIteratorYielded(value, fn(resumed) {
        continue_fiber_map_source(
          continuation(resumed),
          iterator_identifier,
          function_identifier,
          span,
          context,
        )
      })
    FiberIteratorAdvanced(next, value) => {
      context.iterators[iterator_identifier].source_iterator = next
      context.iterators[iterator_identifier].source_current = value
      let call_identifier = context.new_function_fiber(
        function_identifier,
        [value],
        context.current_fiber,
      )
      continue_fiber_map_callback(
        call_identifier,
        Value::null(),
        iterator_identifier,
        span,
        context,
      )
    }
  }
}

///|
fn continue_fiber_iterator_value_callback(
  call_identifier : Int32,
  input : Value,
  iterator : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberIteratorStep {
  match resume_runtime_fiber(call_identifier, input, span, context) {
    EvaluationFailed(issue) => FiberIteratorFailed(issue)
    EvaluationSucceeded(value) =>
      if context.fibers[call_identifier].state == 2 {
        FiberIteratorYielded(value, fn(resumed) {
          continue_fiber_iterator_value_callback(
            call_identifier, resumed, iterator, span, context,
          )
        })
      } else {
        FiberIteratorAdvanced(iterator, value)
      }
  }
}

///|
fn uses_scripted_sequence_protocol(
  value : Value,
  context : RuntimeContext,
) -> Bool {
  value is InstanceValue(_) ||
  (
    value is SequenceValue(identifier) &&
    context.sequences[identifier].kind is SequenceCoreProtocol(_, _, _, _)
  )
}

///|
fn read_fiber_iterator_value(
  iterable : Value,
  iterator : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberIteratorStep {
  match (iterable, iterator) {
    (SequenceValue(sequence_identifier), IteratorValue(iterator_identifier)) =>
      if sequence_identifier >= 0 &&
        sequence_identifier < context.sequences.length() &&
        iterator_identifier >= 0 &&
        iterator_identifier < context.iterators.length() {
        let state = context.iterators[iterator_identifier]
        if state.sequence_identifier == sequence_identifier {
          match context.sequences[sequence_identifier].kind {
            SequenceMap(_, function_identifier) => {
              let call_identifier = context.new_function_fiber(
                function_identifier,
                [state.source_current],
                context.current_fiber,
              )
              return continue_fiber_iterator_value_callback(
                call_identifier,
                Value::null(),
                iterator,
                span,
                context,
              )
            }
            SequenceWhere(source, _)
            | SequenceSkip(source, _)
            | SequenceTake(source, _) =>
              return read_fiber_iterator_value(
                source,
                state.source_iterator,
                span,
                context,
              )
            _ => ()
          }
        }
      }
    _ => ()
  }
  if iterable is SequenceValue(identifier) &&
    context.sequences[identifier].kind is SequenceMap(_, _) {
    return continue_fiber_protocol_call(
      prepare_evaluated_method_call(
        iterable,
        "iteratorValue",
        [iterator],
        span,
        context,
      ),
      iterable,
      Some(iterator),
      span,
      context,
    )
  }
  if uses_scripted_sequence_protocol(iterable, context) {
    return continue_fiber_protocol_call(
      prepare_evaluated_method_call(
        iterable,
        "iteratorValue",
        [iterator],
        span,
        context,
      ),
      iterable,
      Some(iterator),
      span,
      context,
    )
  }
  match invoke_method(iterable, "iteratorValue", [iterator], span, context) {
    EvaluationFailed(issue) => FiberIteratorFailed(issue)
    EvaluationSucceeded(value) => FiberIteratorAdvanced(iterator, value)
  }
}

///|
fn continue_fiber_where_selected(
  step : FiberIteratorStep,
  iterator_identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberIteratorStep {
  match step {
    FiberIteratorFailed(issue) => FiberIteratorFailed(issue)
    FiberIteratorComplete => FiberIteratorComplete
    FiberIteratorYielded(value, continuation) =>
      FiberIteratorYielded(value, fn(resumed) {
        continue_fiber_where_selected(
          continuation(resumed),
          iterator_identifier,
          span,
          context,
        )
      })
    FiberIteratorAdvanced(_, value) => {
      let iterator = context.iterators[iterator_identifier]
      iterator.current = value
      iterator.yielded = iterator.yielded + 1
      FiberIteratorAdvanced(Value::iterator(iterator_identifier), value)
    }
  }
}

///|
fn continue_fiber_where_callback(
  call_identifier : Int32,
  input : Value,
  iterator_identifier : Int32,
  position_only : Bool,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberIteratorStep {
  match resume_runtime_fiber(call_identifier, input, span, context) {
    EvaluationFailed(issue) => FiberIteratorFailed(issue)
    EvaluationSucceeded(selected) =>
      if context.fibers[call_identifier].state == 2 {
        FiberIteratorYielded(selected, fn(resumed) {
          continue_fiber_where_callback(
            call_identifier, resumed, iterator_identifier, position_only, span, context,
          )
        })
      } else if selected.is_truthy() {
        let iterator = context.iterators[iterator_identifier]
        if position_only {
          iterator.yielded = iterator.yielded + 1
          return FiberIteratorAdvanced(
            Value::iterator(iterator_identifier),
            Value::null(),
          )
        }
        let source = match
          context.sequences[iterator.sequence_identifier].kind {
          SequenceWhere(value, _) => value
          _ => abort("invalid where iterator")
        }
        continue_fiber_where_selected(
          read_fiber_iterator_value(
            source,
            iterator.source_iterator,
            span,
            context,
          ),
          iterator_identifier,
          span,
          context,
        )
      } else {
        advance_fiber_sequence_iterator(
          iterator_identifier,
          span,
          context,
          position_only~,
        )
      }
  }
}

///|
fn continue_fiber_where_source(
  step : FiberIteratorStep,
  iterator_identifier : Int32,
  function_identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
  position_only : Bool,
) -> FiberIteratorStep {
  match step {
    FiberIteratorFailed(issue) => FiberIteratorFailed(issue)
    FiberIteratorComplete =>
      complete_fiber_iterator(iterator_identifier, context)
    FiberIteratorYielded(value, continuation) =>
      FiberIteratorYielded(value, fn(resumed) {
        continue_fiber_where_source(
          continuation(resumed),
          iterator_identifier,
          function_identifier,
          span,
          context,
          position_only,
        )
      })
    FiberIteratorAdvanced(next, value) => {
      context.iterators[iterator_identifier].source_iterator = next
      let call_identifier = context.new_function_fiber(
        function_identifier,
        [value],
        context.current_fiber,
      )
      continue_fiber_where_callback(
        call_identifier,
        Value::null(),
        iterator_identifier,
        position_only,
        span,
        context,
      )
    }
  }
}

///|
fn continue_fiber_skip_source(
  step : FiberIteratorStep,
  iterator_identifier : Int32,
  count : Int32,
  span : SourceSpan,
  context : RuntimeContext,
  position_only : Bool,
) -> FiberIteratorStep {
  match step {
    FiberIteratorFailed(issue) => FiberIteratorFailed(issue)
    FiberIteratorComplete =>
      complete_fiber_iterator(iterator_identifier, context)
    FiberIteratorYielded(value, continuation) =>
      FiberIteratorYielded(value, fn(resumed) {
        continue_fiber_skip_source(
          continuation(resumed),
          iterator_identifier,
          count,
          span,
          context,
          position_only,
        )
      })
    FiberIteratorAdvanced(next, _) => {
      let iterator = context.iterators[iterator_identifier]
      iterator.source_iterator = next
      let source = match context.sequences[iterator.sequence_identifier].kind {
        SequenceSkip(value, _) => value
        _ => abort("invalid skip iterator")
      }
      if iterator.skipped < count {
        iterator.skipped = iterator.skipped + 1
        continue_fiber_skip_source(
          advance_fiber_position(
            source,
            iterator.source_iterator,
            span,
            context,
          ),
          iterator_identifier,
          count,
          span,
          context,
          position_only,
        )
      } else if position_only {
        iterator.yielded = iterator.yielded + 1
        FiberIteratorAdvanced(
          Value::iterator(iterator_identifier),
          Value::null(),
        )
      } else {
        continue_fiber_where_selected(
          read_fiber_iterator_value(source, next, span, context),
          iterator_identifier,
          span,
          context,
        )
      }
    }
  }
}

///|
fn continue_fiber_take_source(
  step : FiberIteratorStep,
  iterator_identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberIteratorStep {
  match step {
    FiberIteratorFailed(issue) => FiberIteratorFailed(issue)
    FiberIteratorComplete =>
      complete_fiber_iterator(iterator_identifier, context)
    FiberIteratorYielded(value, continuation) =>
      FiberIteratorYielded(value, fn(resumed) {
        continue_fiber_take_source(
          continuation(resumed),
          iterator_identifier,
          span,
          context,
        )
      })
    FiberIteratorAdvanced(next, value) => {
      let iterator = context.iterators[iterator_identifier]
      iterator.source_iterator = next
      iterator.current = value
      iterator.yielded = iterator.yielded + 1
      FiberIteratorAdvanced(Value::iterator(iterator_identifier), value)
    }
  }
}

///|
fn advance_fiber_sequence_iterator(
  iterator_identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
  position_only~ : Bool = false,
) -> FiberIteratorStep {
  if iterator_identifier < 0 ||
    iterator_identifier >= context.iterators.length() {
    return FiberIteratorFailed(
      Diagnostic::new(
        Runtime,
        InvalidOperand,
        "sequence iterator is not available",
        span,
      ),
    )
  }
  let iterator = context.iterators[iterator_identifier]
  if iterator.completed {
    return FiberIteratorComplete
  }
  let sequence_identifier = iterator.sequence_identifier
  if sequence_identifier < 0 ||
    sequence_identifier >= context.sequences.length() {
    return FiberIteratorFailed(
      Diagnostic::new(
        Runtime,
        InvalidOperand,
        "sequence is not available",
        span,
      ),
    )
  }
  match context.sequences[sequence_identifier].kind {
    SequenceMap(source, function_identifier) =>
      continue_fiber_map_source(
        advance_fiber_iterable(source, iterator.source_iterator, span, context),
        iterator_identifier,
        function_identifier,
        span,
        context,
      )
    SequenceWhere(source, function_identifier) =>
      continue_fiber_where_source(
        advance_fiber_iterable(source, iterator.source_iterator, span, context),
        iterator_identifier,
        function_identifier,
        span,
        context,
        position_only,
      )
    SequenceSkip(source, count) =>
      continue_fiber_skip_source(
        advance_fiber_position(source, iterator.source_iterator, span, context),
        iterator_identifier,
        count,
        span,
        context,
        position_only,
      )
    SequenceTake(source, count) =>
      if iterator.yielded >= count {
        complete_fiber_iterator(iterator_identifier, context)
      } else {
        continue_fiber_take_source(
          if position_only {
            advance_fiber_position(
              source,
              iterator.source_iterator,
              span,
              context,
            )
          } else {
            advance_fiber_iterable(
              source,
              iterator.source_iterator,
              span,
              context,
            )
          },
          iterator_identifier,
          span,
          context,
        )
      }
    _ =>
      match advance_sequence_iterator(iterator_identifier, span, context) {
        EvaluationFailed(issue) => FiberIteratorFailed(issue)
        EvaluationSucceeded(value) if !value.is_truthy() =>
          FiberIteratorComplete
        EvaluationSucceeded(next) =>
          match
            invoke_sequence_method(
              sequence_identifier,
              "iteratorValue",
              [next],
              span,
              context,
            ) {
            EvaluationFailed(issue) => FiberIteratorFailed(issue)
            EvaluationSucceeded(value) => FiberIteratorAdvanced(next, value)
          }
      }
  }
}

///|
fn continue_fiber_protocol_call(
  step : FiberExpressionStep,
  iterable : Value,
  iterator : Value?,
  span : SourceSpan,
  context : RuntimeContext,
  position_only~ : Bool = false,
) -> FiberIteratorStep {
  match step {
    FiberExpressionFailed(issue) => FiberIteratorFailed(issue)
    FiberExpressionYielded(value, continuation) =>
      FiberIteratorYielded(value, fn(resumed) {
        continue_fiber_protocol_call(
          prepare_fiber_expression(
            continuation(resumed),
            Environment::new(),
            context,
          ),
          iterable,
          iterator,
          span,
          context,
          position_only~,
        )
      })
    FiberExpressionReady(Literal(value, _)) =>
      match iterator {
        Some(next) => FiberIteratorAdvanced(next, value)
        None =>
          if !value.is_truthy() {
            FiberIteratorComplete
          } else if position_only {
            FiberIteratorAdvanced(value, Value::null())
          } else {
            read_fiber_iterator_value(iterable, value, span, context)
          }
      }
    FiberExpressionReady(_) => abort("iterator call must produce a value")
  }
}

///|
fn advance_fiber_position(
  iterable : Value,
  previous : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberIteratorStep {
  if iterable is SequenceValue(identifier) {
    match context.sequences[identifier].kind {
      SequenceMap(source, _) =>
        return advance_fiber_position(source, previous, span, context)
      SequenceSkip(_, _) | SequenceTake(_, _) | SequenceWhere(_, _) =>
        return advance_fiber_iterable(
          iterable,
          previous,
          span,
          context,
          position_only=true,
        )
      _ => ()
    }
  }
  continue_fiber_protocol_call(
    if uses_scripted_sequence_protocol(iterable, context) {
      prepare_evaluated_method_call(
        iterable,
        "iterate",
        [previous],
        span,
        context,
      )
    } else {
      match invoke_method(iterable, "iterate", [previous], span, context) {
        EvaluationSucceeded(token) => FiberExpressionReady(Literal(token, span))
        EvaluationFailed(issue) => FiberExpressionFailed(issue)
      }
    },
    iterable,
    None,
    span,
    context,
    position_only=true,
  )
}

///|
fn advance_fiber_iterable(
  iterable : Value,
  iterator : Value,
  span : SourceSpan,
  context : RuntimeContext,
  position_only~ : Bool = false,
) -> FiberIteratorStep {
  if uses_scripted_sequence_protocol(iterable, context) {
    return continue_fiber_protocol_call(
      prepare_evaluated_method_call(
        iterable,
        "iterate",
        [iterator],
        span,
        context,
      ),
      iterable,
      None,
      span,
      context,
      position_only~,
    )
  }
  match iterable {
    InstanceValue(_) =>
      return continue_fiber_protocol_call(
        prepare_evaluated_method_call(
          iterable,
          "iterate",
          [iterator],
          span,
          context,
        ),
        iterable,
        None,
        span,
        context,
      )
    SequenceValue(sequence_identifier) => {
      let is_lazy_sequence = match context.sequences[sequence_identifier].kind {
        SequenceMap(_, _)
        | SequenceWhere(_, _)
        | SequenceSkip(_, _)
        | SequenceTake(_, _) => true
        _ => false
      }
      if is_lazy_sequence {
        let iterator_identifier = match iterator {
          NullValue => {
            let next = context.iterators.length()
            context.iterators.push({
              sequence_identifier,
              source_iterator: Value::null(),
              source_current: Value::null(),
              current: Value::null(),
              yielded: 0,
              skipped: 0,
              started: false,
              completed: false,
              alive: true,
            })
            next
          }
          IteratorValue(existing) =>
            if existing < 0 ||
              existing >= context.iterators.length() ||
              context.iterators[existing].sequence_identifier !=
              sequence_identifier {
              return FiberIteratorFailed(
                Diagnostic::new(
                  Runtime,
                  InvalidOperand,
                  "Sequence iterator does not belong to this sequence",
                  span,
                ),
              )
            } else {
              existing
            }
          value =>
            return FiberIteratorFailed(
              Diagnostic::new(
                Runtime,
                InvalidOperand,
                "Sequence iterator must be null or Iterator, received \{value.type_name()}",
                span,
              ),
            )
        }
        return advance_fiber_sequence_iterator(
          iterator_identifier,
          span,
          context,
          position_only~,
        )
      }
    }
    _ => ()
  }
  match advance_iterable(iterable, iterator, span, context) {
    IteratorAdvanceFailed(issue) => FiberIteratorFailed(issue)
    IteratorComplete => FiberIteratorComplete
    IteratorAdvanced(next, value) => FiberIteratorAdvanced(next, value)
  }
}

///|
fn collect_iterable_values(
  iterable : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> CollectedValuesResult {
  let values : Array[Value] = []
  let mut iterator = Value::null()
  while true {
    match invoke_method(iterable, "iterate", [iterator], span, context) {
      EvaluationFailed(issue) => return ValueCollectionFailed(issue)
      EvaluationSucceeded(value) if !value.is_truthy() => break
      EvaluationSucceeded(next) => iterator = next
    }
    match invoke_method(iterable, "iteratorValue", [iterator], span, context) {
      EvaluationFailed(issue) => return ValueCollectionFailed(issue)
      EvaluationSucceeded(value) => values.push(value)
    }
  }
  ValuesCollected(values)
}

///|
fn sequence_callback_identifier(
  value : Value,
  arity : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> Int32 {
  if value is FunctionValue(identifier) {
    return identifier
  }
  let environment = Environment::new()
  ignore(environment.bind("$callback", value))
  let parameters = if arity == 1 { ["value"] } else { ["left", "right"] }
  let arguments = parameters.map(fn(name) { Expr::Variable(name, span) })
  let identifier = context.closures.length()
  context.closures.push({
    parameters,
    body: [
      ReturnStatement(
        Some(MethodCall(Variable("$callback", span), "call", arguments, span)),
        span,
      ),
    ],
    environment,
    source_name: context.current_source,
    callable: "Fn.call",
    alive: true,
  })
  identifier
}

///|
fn non_negative_count(value : Value) -> Int32? {
  match value {
    NumberValue(number) => {
      let count = number.to_int()
      if count >= 0 && count.to_double() == number {
        Some(count)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn invalid_function_argument(
  _owner : String,
  _name : String,
  span : SourceSpan,
) -> EvaluationResult {
  evaluation_error(InvalidOperand, "Comparer must be a function.", span)
}

///|
priv enum FiberExpressionStep {
  FiberExpressionReady(Expr)
  FiberExpressionYielded(Value, (Value) -> Expr)
  FiberExpressionFailed(Diagnostic)
}

///|
fn suspend_fiber_expression(
  value : Value,
  continuation : (Value) -> FiberExpressionStep,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  let identifier = if context.free_expression_resumes.length() > 0 {
    match context.free_expression_resumes.pop() {
      Some(reused) => {
        context.expression_resumes[reused] = Some(continuation)
        reused
      }
      None => abort("missing expression continuation slot")
    }
  } else {
    let next = context.expression_resumes.length()
    context.expression_resumes.push(Some(continuation))
    next
  }
  FiberExpressionYielded(value, fn(resumed) {
    FiberSequenceResume(
      identifier,
      resumed,
      Value::null(),
      Value::null(),
      -1,
      "$expression",
      Value::null(),
      0,
      span,
    )
  })
}

///|
fn resume_stored_fiber_expression(
  identifier : Int32,
  input : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  if identifier < 0 || identifier >= context.expression_resumes.length() {
    return FiberExpressionFailed(
      Diagnostic::new(
        Runtime,
        InvalidFiberState,
        "expression continuation is not available",
        span,
      ),
    )
  }
  let continuation = match context.expression_resumes[identifier] {
    Some(callback) => callback
    None =>
      return FiberExpressionFailed(
        Diagnostic::new(
          Runtime,
          InvalidFiberState,
          "expression continuation was already resumed",
          span,
        ),
      )
  }
  context.expression_resumes[identifier] = None
  context.free_expression_resumes.push(identifier)
  continuation(input)
}

///|
fn fiber_iterator_expression_step(
  step : FiberIteratorStep,
  span : SourceSpan,
  context : RuntimeContext,
  read_value~ : Bool = false,
) -> FiberExpressionStep {
  match step {
    FiberIteratorFailed(issue) => FiberExpressionFailed(issue)
    FiberIteratorComplete =>
      FiberExpressionReady(Literal(Value::bool(false), span))
    FiberIteratorAdvanced(next, value) =>
      FiberExpressionReady(Literal(if read_value { value } else { next }, span))
    FiberIteratorYielded(value, continuation) =>
      suspend_fiber_expression(
        value,
        fn(resumed) {
          fiber_iterator_expression_step(
            continuation(resumed),
            span,
            context,
            read_value~,
          )
        },
        span,
        context,
      )
  }
}

///|
fn prepare_fiber_display(
  value : Value,
  span : SourceSpan,
  context : RuntimeContext,
  ancestors : Array[Value],
) -> FiberExpressionStep {
  if ancestors.contains(value) {
    return FiberExpressionReady(
      Literal(
        Value::string(
          match value {
            ListValue(_) => "[...]"
            MapValue(_) => "{...}"
            _ => value.to_text()
          },
        ),
        span,
      ),
    )
  }
  let parts : Array[Value] = []
  match value {
    ListValue(identifier) => {
      parts.push(Value::string("["))
      for item in context.lists[identifier].items {
        if parts.length() > 1 {
          parts.push(Value::string(", "))
        }
        parts.push(item)
      }
      parts.push(Value::string("]"))
    }
    MapValue(identifier) => {
      parts.push(Value::string("{"))
      for entry in context.maps[identifier].entries {
        if parts.length() > 1 {
          parts.push(Value::string(", "))
        }
        parts.push(entry.key)
        parts.push(Value::string(": "))
        parts.push(entry.value)
      }
      parts.push(Value::string("}"))
    }
    MapEntryValue(identifier) => {
      let entry = context.map_entries[identifier]
      parts.push(entry.key)
      parts.push(Value::string(":"))
      parts.push(entry.value)
    }
    InstanceValue(_) | ClassValue(_) =>
      return prepare_evaluated_property_get(value, "toString", span, context)
    StringValue(_) | RawStringValue(_) =>
      return FiberExpressionReady(Literal(value, span))
    _ =>
      return FiberExpressionReady(
        Literal(Value::string(runtime_value_to_text(value, context, 0)), span),
      )
  }
  let path = ancestors.copy()
  path.push(value)
  format_fiber_display_parts(
    parts,
    0,
    Value::string(""),
    None,
    span,
    context,
    path,
  )
}

///|
fn format_fiber_display_parts(
  parts : Array[Value],
  start : Int32,
  prefix : Value,
  pending : FiberExpressionStep?,
  span : SourceSpan,
  context : RuntimeContext,
  ancestors : Array[Value],
) -> FiberExpressionStep {
  for index = start, text = prefix, result = pending {
    if index >= parts.length() {
      return FiberExpressionReady(Literal(text, span))
    }
    let part = match result {
      Some(step) => step
      None => prepare_fiber_display(parts[index], span, context, ancestors)
    }
    match part {
      FiberExpressionFailed(issue) => return FiberExpressionFailed(issue)
      FiberExpressionReady(Literal(value, _)) =>
        match evaluate_binary_values(Add, text, value, span, context) {
          EvaluationFailed(issue) => return FiberExpressionFailed(issue)
          EvaluationSucceeded(next) => continue index + 1, next, None
        }
      FiberExpressionReady(_) => abort("display part must produce a value")
      FiberExpressionYielded(value, continuation) =>
        return suspend_fiber_expression(
          value,
          fn(input) {
            format_fiber_display_parts(
              parts,
              index,
              text,
              Some(
                prepare_fiber_expression(
                  continuation(input),
                  Environment::new(),
                  context,
                ),
              ),
              span,
              context,
              ancestors,
            )
          },
          span,
          context,
        )
    }
  }
}

///|
fn finish_fiber_print(
  step : FiberExpressionStep,
  object : Value,
  newline : Bool,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  match step {
    FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
    FiberExpressionReady(Literal(formatted, _)) => {
      let text = match formatted {
        StringValue(text) => text
        RawStringValue(bytes) => string_display_from_bytes(bytes)
        _ => "[invalid toString]"
      }
      if context.write_output(text, newline) {
        FiberExpressionReady(Literal(object, span))
      } else {
        FiberExpressionFailed(
          Diagnostic::new(
            Runtime,
            ExecutionLimit,
            "captured output limit exceeded",
            span,
          ),
        )
      }
    }
    FiberExpressionReady(_) => abort("toString must produce a value")
    FiberExpressionYielded(value, continuation) =>
      suspend_fiber_expression(
        value,
        fn(resumed) {
          finish_fiber_print(
            prepare_fiber_expression(
              continuation(resumed),
              Environment::new(),
              context,
            ),
            object,
            newline,
            span,
            context,
          )
        },
        span,
        context,
      )
  }
}

///|
fn finish_fiber_emptiness(
  step : FiberExpressionStep,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  match step {
    FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
    FiberExpressionReady(Literal(token, _)) =>
      FiberExpressionReady(Literal(Value::bool(!token.is_truthy()), span))
    FiberExpressionReady(_) => abort("iterate must produce a value")
    FiberExpressionYielded(value, continuation) =>
      suspend_fiber_expression(
        value,
        fn(resumed) {
          finish_fiber_emptiness(
            prepare_fiber_expression(
              continuation(resumed),
              Environment::new(),
              context,
            ),
            span,
            context,
          )
        },
        span,
        context,
      )
  }
}

///|
fn prepare_fiber_mapped_value(
  step : FiberIteratorStep,
  mapper : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  match step {
    FiberIteratorFailed(issue) => FiberExpressionFailed(issue)
    FiberIteratorComplete => FiberExpressionReady(Literal(Value::null(), span))
    FiberIteratorAdvanced(_, value) =>
      start_fiber_expression_call(mapper, [value], None, span, context)
    FiberIteratorYielded(value, continuation) =>
      suspend_fiber_expression(
        value,
        fn(resumed) {
          prepare_fiber_mapped_value(
            continuation(resumed),
            mapper,
            span,
            context,
          )
        },
        span,
        context,
      )
  }
}

///|
priv enum FiberStatementStep {
  FiberStatementReady
  FiberStatementCompleted(StatementResult)
  FiberStatementYielded(Value, (Value) -> FiberStatementStep)
  FiberStatementFailed(Diagnostic)
}

///|
fn method_call_closure(
  receiver : Value,
  resolved : ResolvedMethod,
  context : RuntimeContext,
) -> Int32? {
  if resolved.owner_identifier < 0 ||
    resolved.owner_identifier >= context.classes.length() ||
    resolved.declaration.is_foreign {
    return None
  }
  let owner = context.classes[resolved.owner_identifier]
  let environment = owner.environment.capture()
  environment.push_scope()
  ignore(environment.bind("$method", Value::null()))
  match receiver {
    InstanceValue(instance_identifier) => {
      ignore(environment.bind("this", receiver))
      ignore(
        environment.bind(
          "$class",
          Value::class_value(resolved.owner_identifier),
        ),
      )
      ignore(
        environment.bind(
          "$super",
          SuperValue(
            owner.superclass.unwrap_or(-1),
            instance_identifier,
            resolved.declaration.name,
            resolved.declaration.is_constructor,
          ),
        ),
      )
    }
    ClassValue(receiver_class) => {
      ignore(environment.bind("this", receiver))
      ignore(
        environment.bind(
          "$class",
          Value::class_value(resolved.owner_identifier),
        ),
      )
      ignore(environment.bind("$super", SuperClassValue(-1, receiver_class)))
    }
    _ => return None
  }
  let identifier = context.closures.length()
  context.closures.push({
    parameters: resolved.declaration.parameters,
    body: resolved.declaration.body,
    environment,
    source_name: owner.source_name,
    callable: "\{owner.name}.\{resolved.declaration.name}",
    alive: true,
  })
  Some(identifier)
}

///|
fn instance_has_method(
  receiver : Value,
  name : String,
  arity : Int32,
  context : RuntimeContext,
) -> Bool {
  match receiver {
    InstanceValue(identifier) =>
      if identifier >= 0 && identifier < context.instances.length() {
        let class_identifier = context.instances[identifier].class_identifier
        match
          find_method_in_class(
            context, class_identifier, name, arity, false, false, false,
          ) {
          Some(_) => true
          None => false
        }
      } else {
        false
      }
    ClassValue(identifier) =>
      match
        find_method_in_class(
          context, identifier, name, arity, false, false, true,
        ) {
        Some(_) => true
        None => false
      }
    _ => false
  }
}

///|
fn receiver_has_getter(
  receiver : Value,
  name : String,
  context : RuntimeContext,
) -> Bool {
  match receiver {
    InstanceValue(identifier) =>
      if identifier >= 0 && identifier < context.instances.length() {
        match
          find_method_in_class(
            context,
            context.instances[identifier].class_identifier,
            name,
            0,
            false,
            true,
            false,
          ) {
          Some(_) => true
          None => false
        }
      } else {
        false
      }
    ClassValue(identifier) =>
      match
        find_method_in_class(context, identifier, name, 0, false, true, true) {
        Some(_) => true
        None => false
      }
    _ => false
  }
}

///|
fn unary_method_name(operator : UnaryOperator) -> String {
  match operator {
    LogicalNot => "!"
    Negate => "-"
    BitwiseNot => "~"
  }
}

///|
fn binary_method_name(operator : BinaryOperator) -> String {
  match operator {
    Add => "+"
    Subtract => "-"
    Multiply => "*"
    Divide => "/"
    Remainder => "%"
    EqualTo => "=="
    NotEqualTo => "!="
    LessThan => "<"
    LessThanOrEqual => "<="
    GreaterThan => ">"
    GreaterThanOrEqual => ">="
    BitwiseAnd => "&"
    BitwiseOr => "|"
    BitwiseXor => "^"
    ShiftLeft => "<<"
    ShiftRight => ">>"
    InclusiveRange => ".."
    ExclusiveRange => "..."
    LogicalAnd | LogicalOr | IsType => ""
  }
}

///|
fn finish_fiber_sequence_operation(
  name : String,
  aggregate : Value,
  count : Int32,
  span : SourceSpan,
) -> FiberExpressionStep {
  if name == "reduce:first" {
    return FiberExpressionFailed(
      Diagnostic::new(
        Runtime,
        InvalidOperand,
        "Can't reduce an empty sequence.",
        span,
      ),
    )
  }
  FiberExpressionReady(
    Literal(
      if name == "count" {
        Value::number(count.to_double())
      } else if name == "each" {
        Value::null()
      } else {
        aggregate
      },
      span,
    ),
  )
}

///|
fn resume_fiber_sequence_callback(
  call_identifier : Int32,
  input : Value,
  iterable : Value,
  iterator : Value,
  function_identifier : Int32,
  name : String,
  aggregate : Value,
  count : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  match resume_runtime_fiber(call_identifier, input, span, context) {
    EvaluationFailed(issue) => FiberExpressionFailed(issue)
    EvaluationSucceeded(result) => {
      let call_fiber = context.fibers[call_identifier]
      if call_fiber.state == 2 {
        FiberExpressionYielded(result, fn(resumed) {
          FiberSequenceResume(
            call_identifier, resumed, iterable, iterator, function_identifier, name,
            aggregate, count, span,
          )
        })
      } else if name == "all" && !result.is_truthy() {
        FiberExpressionReady(Literal(result, span))
      } else if name == "any" && result.is_truthy() {
        FiberExpressionReady(Literal(result, span))
      } else {
        execute_fiber_sequence_operation(
          iterable,
          iterator,
          function_identifier,
          name,
          if name == "all" || name == "any" || name == "reduce" {
            result
          } else {
            aggregate
          },
          if name == "count" && result.is_truthy() {
            count + 1
          } else {
            count
          },
          span,
          context,
        )
      }
    }
  }
}

///|
fn continue_fiber_sequence_advance(
  step : FiberIteratorStep,
  iterable : Value,
  function_identifier : Int32,
  name : String,
  aggregate : Value,
  count : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  match step {
    FiberIteratorFailed(issue) => FiberExpressionFailed(issue)
    FiberIteratorComplete =>
      finish_fiber_sequence_operation(name, aggregate, count, span)
    FiberIteratorYielded(value, continuation) =>
      suspend_fiber_expression(
        value,
        fn(resumed) {
          continue_fiber_sequence_advance(
            continuation(resumed),
            iterable,
            function_identifier,
            name,
            aggregate,
            count,
            span,
            context,
          )
        },
        span,
        context,
      )
    FiberIteratorAdvanced(next, value) => {
      if name == "reduce:first" {
        return execute_fiber_sequence_operation(
          iterable, next, function_identifier, "reduce", value, count, span, context,
        )
      }
      let arguments = if name == "reduce" {
        [aggregate, value]
      } else {
        [value]
      }
      let call_identifier = context.new_function_fiber(
        function_identifier,
        arguments,
        context.current_fiber,
      )
      resume_fiber_sequence_callback(
        call_identifier,
        Value::null(),
        iterable,
        next,
        function_identifier,
        name,
        aggregate,
        count,
        span,
        context,
      )
    }
  }
}

///|
fn execute_fiber_sequence_operation(
  iterable : Value,
  iterator : Value,
  function_identifier : Int32,
  name : String,
  aggregate : Value,
  count : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  let mut current = iterator
  let mut operation = name
  let mut result = aggregate
  let mut matches = count
  while true {
    let step = advance_fiber_iterable(iterable, current, span, context)
    match step {
      FiberIteratorAdvanced(next, item) => {
        current = next
        if operation == "reduce:first" {
          operation = "reduce"
          result = item
          continue
        }
        let arguments = if operation == "reduce" {
          [result, item]
        } else {
          [item]
        }
        let call_identifier = context.new_function_fiber(
          function_identifier,
          arguments,
          context.current_fiber,
        )
        match
          resume_runtime_fiber(call_identifier, Value::null(), span, context) {
          EvaluationFailed(issue) => return FiberExpressionFailed(issue)
          EvaluationSucceeded(value) => {
            if context.fibers[call_identifier].state == 2 {
              let saved_operation = operation
              let saved_iterator = current
              let saved_result = result
              let saved_matches = matches
              return FiberExpressionYielded(value, fn(resumed) {
                FiberSequenceResume(
                  call_identifier, resumed, iterable, saved_iterator, function_identifier,
                  saved_operation, saved_result, saved_matches, span,
                )
              })
            }
            if (operation == "all" && !value.is_truthy()) ||
              (operation == "any" && value.is_truthy()) {
              return FiberExpressionReady(Literal(value, span))
            }
            if operation == "all" || operation == "any" || operation == "reduce" {
              result = value
            }
            if operation == "count" && value.is_truthy() {
              matches = matches + 1
            }
          }
        }
      }
      _ =>
        return continue_fiber_sequence_advance(
          step, iterable, function_identifier, operation, result, matches, span,
          context,
        )
    }
  }
  finish_fiber_sequence_operation(operation, result, matches, span)
}

///|
priv enum FiberSequenceConsumer {
  CountElements(Int32)
  FindElement(Value)
  JoinElements(Value, Value, Bool)
  CollectElements(Int32)
  AppendElements(Int32, Value)
  WriteElements(Bool)
  TestEmpty
}

///|
fn consume_fiber_sequence(
  iterable : Value,
  initial_step : FiberIteratorStep,
  initial_consumer : FiberSequenceConsumer,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  for step = initial_step, consumer = initial_consumer {
    match step {
      FiberIteratorFailed(issue) => return FiberExpressionFailed(issue)
      FiberIteratorComplete => {
        let result = match consumer {
          CountElements(count) => Value::number(count.to_double())
          FindElement(_) => Value::bool(false)
          JoinElements(_, text, _) => text
          CollectElements(identifier) => Value::list(identifier)
          AppendElements(_, source) => source
          TestEmpty => Value::bool(true)
          WriteElements(newline) => {
            if newline && !context.write_output("", true) {
              return FiberExpressionFailed(
                Diagnostic::new(
                  Runtime,
                  ExecutionLimit,
                  "captured output limit exceeded",
                  span,
                ),
              )
            }
            Value::null()
          }
        }
        return FiberExpressionReady(Literal(result, span))
      }
      FiberIteratorYielded(value, continuation) =>
        return suspend_fiber_expression(
          value,
          fn(resumed) {
            consume_fiber_sequence(
              iterable,
              continuation(resumed),
              consumer,
              span,
              context,
            )
          },
          span,
          context,
        )
      FiberIteratorAdvanced(next, value) => {
        let consumer = match consumer {
          JoinElements(separator, text, false) =>
            match evaluate_binary_values(Add, text, separator, span, context) {
              EvaluationFailed(issue) => return FiberExpressionFailed(issue)
              EvaluationSucceeded(prefix) =>
                JoinElements(separator, prefix, true)
            }
          _ => consumer
        }
        if (
            value is InstanceValue(_) ||
            value is ClassValue(_) ||
            value is ListValue(_) ||
            value is MapValue(_) ||
            value is MapEntryValue(_)
          ) &&
          (consumer is JoinElements(_, _, _) || consumer is WriteElements(_)) {
          return consume_fiber_element_result(
            prepare_fiber_display(value, span, context, []),
            iterable,
            next,
            consumer,
            span,
            context,
          )
        }
        let updated = match consumer {
          TestEmpty =>
            return FiberExpressionReady(Literal(Value::bool(false), span))
          CountElements(count) => CountElements(count + 1)
          FindElement(target) => {
            if instance_has_method(target, "==", 1, context) {
              return consume_fiber_element_result(
                prepare_evaluated_method_call(
                  target,
                  "==",
                  [value],
                  span,
                  context,
                ),
                iterable,
                next,
                consumer,
                span,
                context,
              )
            }
            if value == target {
              return FiberExpressionReady(Literal(Value::bool(true), span))
            } else {
              consumer
            }
          }
          JoinElements(separator, text, _) => {
            let formatted = if value is StringValue(_) ||
              value is RawStringValue(_) {
              value
            } else {
              Value::string(runtime_value_to_text(value, context, 0))
            }
            match evaluate_binary_values(Add, text, formatted, span, context) {
              EvaluationFailed(issue) => return FiberExpressionFailed(issue)
              EvaluationSucceeded(joined) =>
                JoinElements(separator, joined, false)
            }
          }
          CollectElements(identifier) | AppendElements(identifier, _) => {
            context.lists[identifier].items.push(value)
            consumer
          }
          WriteElements(_) => {
            if !context.write_output(
                runtime_value_to_text(value, context, 0),
                false,
              ) {
              return FiberExpressionFailed(
                Diagnostic::new(
                  Runtime,
                  ExecutionLimit,
                  "captured output limit exceeded",
                  span,
                ),
              )
            }
            consumer
          }
        }
        continue advance_fiber_iterable(iterable, next, span, context), updated
      }
    }
  }
}

///|
fn consume_fiber_element_result(
  step : FiberExpressionStep,
  iterable : Value,
  next : Value,
  consumer : FiberSequenceConsumer,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  match step {
    FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
    FiberExpressionReady(Literal(value, _)) => {
      if consumer is FindElement(_) {
        return if value.is_truthy() {
          FiberExpressionReady(Literal(Value::bool(true), span))
        } else {
          consume_fiber_sequence(
            iterable,
            advance_fiber_iterable(iterable, next, span, context),
            consumer,
            span,
            context,
          )
        }
      }
      if consumer is JoinElements(_, _, _) &&
        !(value is StringValue(_) || value is RawStringValue(_)) {
        return FiberExpressionFailed(
          Diagnostic::new(
            Runtime,
            InvalidOperand,
            "Right operand must be a string.",
            span,
          ),
        )
      }
      let formatted = if value is StringValue(_) || value is RawStringValue(_) {
        value
      } else {
        Value::string("[invalid toString]")
      }
      consume_fiber_sequence(
        iterable,
        FiberIteratorAdvanced(next, formatted),
        consumer,
        span,
        context,
      )
    }
    FiberExpressionReady(_) => abort("toString must produce a value")
    FiberExpressionYielded(value, continuation) =>
      suspend_fiber_expression(
        value,
        fn(resumed) {
          consume_fiber_element_result(
            prepare_fiber_expression(
              continuation(resumed),
              Environment::new(),
              context,
            ),
            iterable,
            next,
            consumer,
            span,
            context,
          )
        },
        span,
        context,
      )
  }
}

///|
fn compare_list_elements(
  left : Value,
  right : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match (left, right) {
    (StringValue(a), StringValue(b)) => EvaluationSucceeded(Value::bool(a < b))
    _ => evaluate_binary_values(LessThan, left, right, span, context)
  }
}

///|
fn sort_fiber_list(
  list : Value,
  items : Array[Value],
  comparer : Int32?,
  ranges : Array[(Int32, Int32)],
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  while ranges.pop() is Some((low, high)) {
    if low < high {
      if high >= items.length() {
        return FiberExpressionFailed(
          Diagnostic::new(
            Runtime,
            InvalidOperand,
            "List changed length while sorting",
            span,
          ),
        )
      }
      return partition_fiber_list(
        list,
        items,
        comparer,
        ranges,
        low,
        high,
        low,
        low,
        items[high],
        None,
        span,
        context,
      )
    }
  }
  FiberExpressionReady(Literal(list, span))
}

///|
fn partition_fiber_list(
  list : Value,
  items : Array[Value],
  comparer : Int32?,
  ranges : Array[(Int32, Int32)],
  low : Int32,
  high : Int32,
  scan : Int32,
  boundary : Int32,
  pivot : Value,
  pending : FiberExpressionStep?,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  for index = scan, position = boundary, result = pending {
    if high >= items.length() {
      return FiberExpressionFailed(
        Diagnostic::new(
          Runtime,
          InvalidOperand,
          "List changed length while sorting",
          span,
        ),
      )
    }
    if index == high {
      let previous = items[position]
      items[position] = items[high]
      items[high] = previous
      ranges.push((position + 1, high))
      ranges.push((low, position - 1))
      return sort_fiber_list(list, items, comparer, ranges, span, context)
    }
    let step = match result {
      Some(step) => step
      None =>
        match comparer {
          Some(identifier) =>
            start_fiber_expression_call(
              identifier,
              [items[index], pivot],
              None,
              span,
              context,
            )
          None => {
            let item = items[index]
            if instance_has_method(item, "<", 1, context) {
              prepare_evaluated_method_call(item, "<", [pivot], span, context)
            } else {
              match compare_list_elements(item, pivot, span, context) {
                EvaluationSucceeded(value) =>
                  FiberExpressionReady(Literal(value, span))
                EvaluationFailed(issue) => FiberExpressionFailed(issue)
              }
            }
          }
        }
    }
    match step {
      FiberExpressionFailed(issue) => return FiberExpressionFailed(issue)
      FiberExpressionYielded(value, continuation) =>
        return suspend_fiber_expression(
          value,
          fn(resumed) {
            partition_fiber_list(
              list,
              items,
              comparer,
              ranges,
              low,
              high,
              index,
              position,
              pivot,
              Some(
                prepare_fiber_expression(
                  continuation(resumed),
                  Environment::new(),
                  context,
                ),
              ),
              span,
              context,
            )
          },
          span,
          context,
        )
      FiberExpressionReady(Literal(before, _)) => {
        if before.is_truthy() {
          if high >= items.length() {
            return FiberExpressionFailed(
              Diagnostic::new(
                Runtime,
                InvalidOperand,
                "List changed length while sorting",
                span,
              ),
            )
          }
          let previous = items[position]
          items[position] = items[index]
          items[index] = previous
          continue index + 1, position + 1, None
        }
        continue index + 1, position, None
      }
      FiberExpressionReady(_) => abort("sort comparer must produce a value")
    }
  }
}

///|
fn resume_fiber_expression_call(
  identifier : Int32,
  input : Value,
  result_override : Value?,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  match resume_runtime_fiber(identifier, input, span, context) {
    EvaluationFailed(issue) => FiberExpressionFailed(issue)
    EvaluationSucceeded(value) => {
      let fiber = context.fibers[identifier]
      if fiber.state == 2 {
        FiberExpressionYielded(value, fn(resumed) {
          FiberCallResume(identifier, resumed, result_override, span)
        })
      } else {
        FiberExpressionReady(
          Literal(
            match result_override {
              Some(overridden_result) => overridden_result
              None => value
            },
            span,
          ),
        )
      }
    }
  }
}

///|
fn start_fiber_expression_call(
  function_identifier : Int32,
  arguments : Array[Value],
  result_override : Value?,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  if function_identifier < 0 || function_identifier >= context.closures.length() {
    return FiberExpressionFailed(
      Diagnostic::new(
        Runtime,
        UndefinedMethod,
        "function is not available in this runtime",
        span,
      ),
    )
  }
  let closure = context.closures[function_identifier]
  if arguments.length() < closure.parameters.length() {
    return FiberExpressionFailed(
      Diagnostic::new(
        Runtime,
        InvalidArity,
        "Function expects more arguments.",
        span,
      ),
    )
  }
  let identifier = context.new_function_fiber(
    function_identifier,
    arguments,
    context.current_fiber,
  )
  resume_fiber_expression_call(
    identifier,
    Value::null(),
    result_override,
    span,
    context,
  )
}

///|
fn super_reaches_sequence(
  superclass : Int32,
  instance_identifier : Int32,
  context : RuntimeContext,
) -> Bool {
  if superclass >= 0 && superclass < context.classes.length() {
    context.classes[superclass].inherits_sequence
  } else if instance_identifier >= 0 &&
    instance_identifier < context.instances.length() {
    context.classes[context.instances[instance_identifier].class_identifier].inherits_sequence
  } else {
    false
  }
}

///|
fn prepare_evaluated_method_call(
  receiver : Value,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  let inherited_sequence = match receiver {
    SuperValue(superclass, instance_identifier, _, _) =>
      super_reaches_sequence(superclass, instance_identifier, context) &&
      find_method_in_class(
        context,
        superclass,
        name,
        arguments.length(),
        false,
        false,
        false,
      )
      is None
    _ => false
  }
  let receiver = if inherited_sequence {
    match receiver {
      SuperValue(_, instance_identifier, _, _) =>
        Value::instance(instance_identifier)
      _ => receiver
    }
  } else {
    receiver
  }
  if receiver is SequenceValue(identifier) &&
    context.sequences[identifier].kind
    is SequenceCoreProtocol(class_value, iterate_function, value_function, _) {
    let function_identifier = if name == "iterate" {
      Some(iterate_function)
    } else if name == "iteratorValue" ||
      (
        name == "[]" &&
        (
          class_value == StringByteSequenceClass ||
          class_value == StringCodePointSequenceClass
        )
      ) {
      Some(value_function)
    } else {
      None
    }
    if function_identifier is Some(function_identifier) {
      return start_fiber_expression_call(
        function_identifier,
        arguments,
        None,
        span,
        context,
      )
    }
  }
  if receiver is FiberValue(_) &&
    (name == "call" || name == "try" || name == "transfer") {
    return match invoke_method(receiver, name, arguments, span, context) {
      EvaluationFailed(issue) => FiberExpressionFailed(issue)
      EvaluationSucceeded(value) =>
        if context.vm_suspended || context.transfer_target >= 0 {
          FiberExpressionYielded(value, fn(input) { Literal(input, span) })
        } else {
          FiberExpressionReady(Literal(value, span))
        }
    }
  }
  if receiver is SequenceValue(identifier) &&
    arguments.length() == 1 &&
    context.sequences[identifier].kind is SequenceMap(source, mapper) {
    if name == "iterate" {
      return prepare_evaluated_method_call(
        source, name, arguments, span, context,
      )
    }
    if name == "iteratorValue" {
      return prepare_fiber_mapped_value(
        read_fiber_iterator_value(source, arguments[0], span, context),
        mapper,
        span,
        context,
      )
    }
  }
  match receiver {
    ListValue(_) if (name == "quicksort_" || name == "partition_") &&
      arguments.length() == 3 =>
      return start_fiber_expression_call(
        core_list_sort_helper(receiver, name, context),
        arguments,
        None,
        span,
        context,
      )
    ListValue(identifier) if name == "sort" && arguments.is_empty() => {
      let items = context.lists[identifier].items
      return sort_fiber_list(
        receiver,
        items,
        None,
        [(0, items.length() - 1)],
        span,
        context,
      )
    }
    SystemValue if (
        name == "print" || name == "write" || name == "writeObject_"
      ) &&
      arguments[:] is [object] =>
      return finish_fiber_print(
        prepare_fiber_display(object, span, context, []),
        if name == "writeObject_" {
          Value::null()
        } else {
          object
        },
        name == "print",
        span,
        context,
      )
    ListValue(identifier) if name == "sort" &&
      arguments[:] is [FunctionValue(comparer)] => {
      let items = context.lists[identifier].items
      return sort_fiber_list(
        receiver,
        items,
        Some(comparer),
        [(0, items.length() - 1)],
        span,
        context,
      )
    }
    SystemValue if (name == "printAll" || name == "writeAll") &&
      arguments.length() == 1 =>
      return consume_fiber_sequence(
        arguments[0],
        advance_fiber_iterable(arguments[0], Value::null(), span, context),
        WriteElements(name == "printAll"),
        span,
        context,
      )
    ListValue(identifier) if name == "addAll" &&
      arguments.length() == 1 &&
      arguments[0] != receiver =>
      return consume_fiber_sequence(
        arguments[0],
        advance_fiber_iterable(arguments[0], Value::null(), span, context),
        AppendElements(identifier, arguments[0]),
        span,
        context,
      )
    SequenceValue(identifier) if name == "iterate" && arguments.length() == 1 => {
      if context.sequences[identifier].kind is SequenceTake(_, count) {
        let reached_limit = match arguments[0] {
          NullValue => count == 0
          IteratorValue(token) =>
            token >= 0 &&
            token < context.iterators.length() &&
            context.iterators[token].sequence_identifier == identifier &&
            context.iterators[token].yielded >= count
          _ => false
        }
        if reached_limit {
          return FiberExpressionReady(Literal(Value::null(), span))
        }
      }
      return fiber_iterator_expression_step(
        advance_fiber_position(receiver, arguments[0], span, context),
        span,
        context,
      )
    }
    SequenceValue(_) if name == "iteratorValue" && arguments.length() == 1 =>
      return fiber_iterator_expression_step(
        read_fiber_iterator_value(receiver, arguments[0], span, context),
        span,
        context,
        read_value=true,
      )
    _ => ()
  }
  let uses_sequence_methods = inherited_sequence ||
    (match receiver {
      InstanceValue(identifier) =>
        context.classes[context.instances[identifier].class_identifier].inherits_sequence &&
        !instance_has_method(receiver, name, arguments.length(), context)
      ListValue(_)
      | RangeValue(_, _, _)
      | SequenceValue(_)
      | StringValue(_)
      | RawStringValue(_)
      | MapValue(_) => true
      _ => false
    })
  if uses_sequence_methods &&
    (
      name == "join" ||
      !(receiver is StringValue(_) || receiver is RawStringValue(_))
    ) {
    let consumer = match (name, arguments[:]) {
      ("contains", [target]) => Some(FindElement(target))
      ("join", []) =>
        Some(JoinElements(Value::string(""), Value::string(""), true))
      ("join", [separator]) =>
        Some(JoinElements(separator, Value::string(""), true))
      _ => None
    }
    if consumer is Some(consumer) {
      return consume_fiber_sequence(
        receiver,
        advance_fiber_iterable(receiver, Value::null(), span, context),
        consumer,
        span,
        context,
      )
    }
  }
  if uses_sequence_methods &&
    (name == "all" || name == "any" || name == "count" || name == "each") &&
    arguments.length() == 1 {
    let function_identifier = sequence_callback_identifier(
      arguments[0],
      1,
      span,
      context,
    )
    return execute_fiber_sequence_operation(
      receiver,
      Value::null(),
      function_identifier,
      name,
      Value::bool(name == "all"),
      0,
      span,
      context,
    )
  }
  if uses_sequence_methods &&
    name == "reduce" &&
    (arguments.length() == 1 || arguments.length() == 2) {
    let function_position = arguments.length() - 1
    let function_identifier = sequence_callback_identifier(
      arguments[function_position],
      2,
      span,
      context,
    )
    return execute_fiber_sequence_operation(
      receiver,
      Value::null(),
      function_identifier,
      if arguments.length() == 1 {
        "reduce:first"
      } else {
        "reduce"
      },
      if arguments.length() == 1 {
        Value::null()
      } else {
        arguments[0]
      },
      0,
      span,
      context,
    )
  }
  if inherited_sequence {
    return match
      invoke_sequence_operation(receiver, name, arguments, span, context) {
      EvaluationSucceeded(value) => FiberExpressionReady(Literal(value, span))
      EvaluationFailed(issue) => FiberExpressionFailed(issue)
    }
  }
  let resolved = match receiver {
    InstanceValue(identifier) =>
      if identifier >= 0 && identifier < context.instances.length() {
        find_method_in_class(
          context,
          context.instances[identifier].class_identifier,
          name,
          arguments.length(),
          false,
          false,
          false,
        )
      } else {
        None
      }
    ClassValue(identifier) =>
      find_method_in_class(
        context,
        identifier,
        name,
        arguments.length(),
        false,
        false,
        true,
      )
    SuperValue(superclass, _, _, _) =>
      find_method_in_class(
        context,
        superclass,
        name,
        arguments.length(),
        false,
        false,
        false,
      )
    SuperClassValue(superclass, _) =>
      find_method_in_class(
        context,
        superclass,
        name,
        arguments.length(),
        false,
        false,
        true,
      )
    _ => None
  }
  match resolved {
    Some(resolved) => {
      let method_receiver = match receiver {
        SuperValue(_, instance_identifier, _, _) =>
          Value::instance(instance_identifier)
        SuperClassValue(_, receiver_class) => Value::class_value(receiver_class)
        value => value
      }
      match method_call_closure(method_receiver, resolved, context) {
        Some(function_identifier) =>
          start_fiber_expression_call(
            function_identifier,
            arguments,
            None,
            span,
            context,
          )
        None =>
          match invoke_method(receiver, name, arguments, span, context) {
            EvaluationSucceeded(value) =>
              FiberExpressionReady(Literal(value, span))
            EvaluationFailed(issue) => FiberExpressionFailed(issue)
          }
      }
    }
    None =>
      match receiver {
        ClassValue(identifier) if identifier >= 0 &&
          identifier < context.classes.length() => {
          let class_definition = context.classes[identifier]
          match
            find_method_in_class(
              context,
              identifier,
              name,
              arguments.length(),
              true,
              false,
              false,
            ) {
            Some(constructor_method) if !class_definition.is_foreign => {
              let instance_identifier = context.new_instance(identifier, None)
              let instance = Value::instance(instance_identifier)
              match method_call_closure(instance, constructor_method, context) {
                Some(function_identifier) =>
                  start_fiber_expression_call(
                    function_identifier,
                    arguments,
                    Some(instance),
                    span,
                    context,
                  )
                None =>
                  match
                    invoke_method(receiver, name, arguments, span, context) {
                    EvaluationSucceeded(value) =>
                      FiberExpressionReady(Literal(value, span))
                    EvaluationFailed(issue) => FiberExpressionFailed(issue)
                  }
              }
            }
            _ =>
              match invoke_method(receiver, name, arguments, span, context) {
                EvaluationSucceeded(value) =>
                  FiberExpressionReady(Literal(value, span))
                EvaluationFailed(issue) => FiberExpressionFailed(issue)
              }
          }
        }
        FunctionValue(identifier) if name == "call" =>
          start_fiber_expression_call(
            identifier,
            arguments,
            None,
            span,
            context,
          )
        _ =>
          match invoke_method(receiver, name, arguments, span, context) {
            EvaluationSucceeded(value) =>
              FiberExpressionReady(Literal(value, span))
            EvaluationFailed(issue) => FiberExpressionFailed(issue)
          }
      }
  }
}

///|
fn prepare_evaluated_property_get(
  receiver : Value,
  name : String,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberExpressionStep {
  let inherited_sequence = match receiver {
    SuperValue(superclass, instance_identifier, _, _) =>
      (name == "count" || name == "isEmpty" || name == "toList") &&
      super_reaches_sequence(superclass, instance_identifier, context) &&
      find_method_in_class(context, superclass, name, 0, false, true, false)
      is None
    _ => false
  }
  let receiver = if inherited_sequence {
    match receiver {
      SuperValue(_, instance_identifier, _, _) =>
        Value::instance(instance_identifier)
      _ => receiver
    }
  } else {
    receiver
  }
  if name == "count" &&
    receiver is SequenceValue(identifier) &&
    context.sequences[identifier].kind
    is SequenceCoreProtocol(_, _, _, Some(function_identifier)) {
    return start_fiber_expression_call(
      function_identifier,
      [],
      None,
      span,
      context,
    )
  }
  if name == "toString" &&
    (
      receiver is ListValue(_) ||
      receiver is MapValue(_) ||
      receiver is MapEntryValue(_)
    ) {
    return prepare_fiber_display(receiver, span, context, [])
  }
  let uses_sequence_getters = inherited_sequence ||
    (match receiver {
      SequenceValue(_) => true
      InstanceValue(identifier) =>
        context.classes[context.instances[identifier].class_identifier].inherits_sequence &&
        !receiver_has_getter(receiver, name, context)
      _ => false
    })
  if uses_sequence_getters && name == "isEmpty" {
    // Map's iterator tokens come from its source. Checking emptiness must not
    // evaluate its transformation.
    let mut source = receiver
    while source is SequenceValue(identifier) {
      match context.sequences[identifier].kind {
        SequenceMap(inner, _) => source = inner
        _ => break
      }
    }
    if uses_scripted_sequence_protocol(source, context) {
      return finish_fiber_emptiness(
        prepare_evaluated_method_call(
          source,
          "iterate",
          [Value::null()],
          span,
          context,
        ),
        span,
        context,
      )
    }
    return consume_fiber_sequence(
      source,
      advance_fiber_position(source, Value::null(), span, context),
      TestEmpty,
      span,
      context,
    )
  }
  if uses_sequence_getters && (name == "count" || name == "toList") {
    let consumer = if name == "count" {
      CountElements(0)
    } else {
      let values = context.new_list([])
      match values {
        ListValue(identifier) => CollectElements(identifier)
        _ => abort("toList aggregate must be a List")
      }
    }
    return consume_fiber_sequence(
      receiver,
      advance_fiber_iterable(receiver, Value::null(), span, context),
      consumer,
      span,
      context,
    )
  }
  let resolved = match receiver {
    InstanceValue(identifier) =>
      if identifier >= 0 && identifier < context.instances.length() {
        find_method_in_class(
          context,
          context.instances[identifier].class_identifier,
          name,
          0,
          false,
          true,
          false,
        )
      } else {
        None
      }
    ClassValue(identifier) =>
      find_method_in_class(context, identifier, name, 0, false, true, true)
    SuperValue(superclass, _, _, _) =>
      find_method_in_class(context, superclass, name, 0, false, true, false)
    SuperClassValue(superclass, _) =>
      find_method_in_class(context, superclass, name, 0, false, true, true)
    _ => None
  }
  match resolved {
    Some(resolved) => {
      let method_receiver = match receiver {
        SuperValue(_, instance_identifier, _, _) =>
          Value::instance(instance_identifier)
        SuperClassValue(_, receiver_class) => Value::class_value(receiver_class)
        value => value
      }
      match method_call_closure(method_receiver, resolved, context) {
        Some(function_identifier) =>
          start_fiber_expression_call(
            function_identifier,
            [],
            None,
            span,
            context,
          )
        None =>
          match read_property(receiver, name, span, context) {
            EvaluationSucceeded(value) =>
              FiberExpressionReady(Literal(value, span))
            EvaluationFailed(issue) => FiberExpressionFailed(issue)
          }
      }
    }
    None =>
      match read_property(receiver, name, span, context) {
        EvaluationSucceeded(value) => FiberExpressionReady(Literal(value, span))
        EvaluationFailed(issue) => FiberExpressionFailed(issue)
      }
  }
}

///|
fn prepare_fiber_expression(
  expression : Expr,
  environment : Environment,
  context : RuntimeContext,
) -> FiberExpressionStep {
  match expression {
    FiberCallResume(identifier, input, result_override, span) =>
      resume_fiber_expression_call(
        identifier, input, result_override, span, context,
      )
    FiberSequenceResume(
      call_identifier,
      input,
      iterable,
      iterator,
      function_identifier,
      name,
      aggregate,
      count,
      span,
    ) =>
      if name == "$expression" {
        resume_stored_fiber_expression(call_identifier, input, span, context)
      } else {
        resume_fiber_sequence_callback(
          call_identifier, input, iterable, iterator, function_identifier, name,
          aggregate, count, span, context,
        )
      }
    MethodCall(receiver, name, arguments, span) => {
      let prepared_receiver = match
        prepare_fiber_expression(receiver, environment, context) {
        FiberExpressionFailed(issue) => return FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          return FiberExpressionYielded(yielded, fn(resumed) {
            MethodCall(continuation(resumed), name, arguments, span)
          })
        FiberExpressionReady(prepared) => prepared
      }
      let prepared_arguments : Array[Expr] = []
      for index = 0; index < arguments.length(); index = index + 1 {
        match prepare_fiber_expression(arguments[index], environment, context) {
          FiberExpressionFailed(issue) => return FiberExpressionFailed(issue)
          FiberExpressionYielded(yielded, continuation) => {
            let argument_index = index
            return FiberExpressionYielded(yielded, fn(resumed) {
              let rebuilt : Array[Expr] = []
              for position = 0
                  position < arguments.length()
                  position = position + 1 {
                if position < argument_index {
                  rebuilt.push(prepared_arguments[position])
                } else if position == argument_index {
                  rebuilt.push(continuation(resumed))
                } else {
                  rebuilt.push(arguments[position])
                }
              }
              MethodCall(prepared_receiver, name, rebuilt, span)
            })
          }
          FiberExpressionReady(prepared) => prepared_arguments.push(prepared)
        }
      }
      let receiver_value = match
        evaluate_expression_in(prepared_receiver, environment, context) {
        EvaluationFailed(issue) => return FiberExpressionFailed(issue)
        EvaluationSucceeded(value) => value
      }
      let argument_values : Array[Value] = []
      for argument in prepared_arguments {
        match evaluate_expression_in(argument, environment, context) {
          EvaluationFailed(issue) => return FiberExpressionFailed(issue)
          EvaluationSucceeded(value) => argument_values.push(value)
        }
      }
      match receiver_value {
        CoreClassValue(FiberClass) if name == "yield" || name == "suspend" => {
          let valid_arity = if name == "suspend" {
            argument_values.length() == 0
          } else {
            argument_values.length() <= 1
          }
          if !valid_arity {
            return FiberExpressionFailed(
              Diagnostic::new(
                Runtime,
                InvalidArity,
                "Fiber.\{name} expects \{if name == "suspend" { "zero" } else { "zero or one" }} argument",
                span,
              ),
            )
          }
          let yielded = if argument_values.length() == 0 {
            Value::null()
          } else {
            argument_values[0]
          }
          if name == "suspend" {
            context.vm_suspended = true
            context.terminate_main = true
          }
          FiberExpressionYielded(yielded, fn(resumed) { Literal(resumed, span) })
        }
        FiberValue(target) if (name == "transfer" || name == "transferError") &&
          context.current_fiber != 0 => {
          if argument_values.length() > 1 ||
            (name == "transferError" && argument_values.is_empty()) {
            return FiberExpressionFailed(
              Diagnostic::new(
                Runtime,
                InvalidArity,
                "Fiber.\{name} expects \{if name == "transfer" { "zero or one" } else { "one" }} argument",
                span,
              ),
            )
          }
          if transfer_target_issue(target, span, context) is Some(issue) {
            return FiberExpressionFailed(issue)
          }
          let yielded = if argument_values.is_empty() {
            Value::null()
          } else {
            argument_values[0]
          }
          let is_error = name == "transferError" && yielded != Value::null()
          if target == context.current_fiber {
            if is_error {
              return FiberExpressionFailed(
                transfer_fiber_error(target, yielded, span, context),
              )
            }
            return FiberExpressionReady(Literal(yielded, span))
          }
          context.transfer_target = target
          context.transfer_error_span = if is_error { Some(span) } else { None }
          FiberExpressionYielded(yielded, fn(resumed) { Literal(resumed, span) })
        }
        _ =>
          prepare_evaluated_method_call(
            receiver_value, name, argument_values, span, context,
          )
      }
    }
    PropertyGet(receiver, name, span) => {
      let prepared_receiver = match
        prepare_fiber_expression(receiver, environment, context) {
        FiberExpressionFailed(issue) => return FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          return FiberExpressionYielded(yielded, fn(resumed) {
            PropertyGet(continuation(resumed), name, span)
          })
        FiberExpressionReady(prepared) => prepared
      }
      match evaluate_expression_in(prepared_receiver, environment, context) {
        EvaluationFailed(issue) => FiberExpressionFailed(issue)
        EvaluationSucceeded(receiver_value) =>
          prepare_evaluated_property_get(receiver_value, name, span, context)
      }
    }
    PropertySet(receiver, name, value, span) => {
      let prepared_receiver = match
        prepare_fiber_expression(receiver, environment, context) {
        FiberExpressionFailed(issue) => return FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          return FiberExpressionYielded(yielded, fn(resumed) {
            PropertySet(continuation(resumed), name, value, span)
          })
        FiberExpressionReady(prepared) => prepared
      }
      match prepare_fiber_expression(value, environment, context) {
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            PropertySet(prepared_receiver, name, continuation(resumed), span)
          })
        FiberExpressionReady(prepared_value) => {
          let receiver_value = match
            evaluate_expression_in(prepared_receiver, environment, context) {
            EvaluationFailed(issue) => return FiberExpressionFailed(issue)
            EvaluationSucceeded(result) => result
          }
          let assigned = match
            evaluate_expression_in(prepared_value, environment, context) {
            EvaluationFailed(issue) => return FiberExpressionFailed(issue)
            EvaluationSucceeded(result) => result
          }
          prepare_evaluated_method_call(
            receiver_value,
            name + "=",
            [assigned],
            span,
            context,
          )
        }
      }
    }
    Grouping(inner, span) =>
      match prepare_fiber_expression(inner, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberExpressionReady(Grouping(prepared, span))
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            Grouping(continuation(resumed), span)
          })
      }
    Unary(operator, right, span) =>
      match prepare_fiber_expression(right, environment, context) {
        FiberExpressionReady(prepared) => {
          let value = match
            evaluate_expression_in(prepared, environment, context) {
            EvaluationFailed(issue) => return FiberExpressionFailed(issue)
            EvaluationSucceeded(value) => value
          }
          let name = unary_method_name(operator)
          if instance_has_method(value, name, 0, context) {
            prepare_evaluated_method_call(value, name, [], span, context)
          } else {
            match evaluate_unary(operator, value, span, context) {
              EvaluationFailed(issue) => FiberExpressionFailed(issue)
              EvaluationSucceeded(result) =>
                FiberExpressionReady(Literal(result, span))
            }
          }
        }
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            Unary(operator, continuation(resumed), span)
          })
      }
    Binary(left, operator, right, span) =>
      match prepare_fiber_expression(left, environment, context) {
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            Binary(continuation(resumed), operator, right, span)
          })
        FiberExpressionReady(prepared_left) => {
          if operator == LogicalAnd || operator == LogicalOr {
            let left_value = match
              evaluate_expression_in(prepared_left, environment, context) {
              EvaluationFailed(issue) => return FiberExpressionFailed(issue)
              EvaluationSucceeded(value) => value
            }
            if (operator == LogicalAnd && !left_value.is_truthy()) ||
              (operator == LogicalOr && left_value.is_truthy()) {
              return FiberExpressionReady(Literal(left_value, span))
            }
            return prepare_fiber_expression(right, environment, context)
          }
          match prepare_fiber_expression(right, environment, context) {
            FiberExpressionReady(prepared_right) => {
              let left_value = match
                evaluate_expression_in(prepared_left, environment, context) {
                EvaluationFailed(issue) => return FiberExpressionFailed(issue)
                EvaluationSucceeded(value) => value
              }
              let right_value = match
                evaluate_expression_in(prepared_right, environment, context) {
                EvaluationFailed(issue) => return FiberExpressionFailed(issue)
                EvaluationSucceeded(value) => value
              }
              let name = binary_method_name(operator)
              if operator == Add && left_value is ListValue(identifier) {
                let copy = context.new_list(
                  context.lists[identifier].items.copy(),
                )
                let consumer = match copy {
                  ListValue(copy_identifier) => CollectElements(copy_identifier)
                  _ => abort("concatenation requires a List")
                }
                consume_fiber_sequence(
                  right_value,
                  advance_fiber_iterable(
                    right_value,
                    Value::null(),
                    span,
                    context,
                  ),
                  consumer,
                  span,
                  context,
                )
              } else if name != "" &&
                instance_has_method(left_value, name, 1, context) {
                prepare_evaluated_method_call(
                  left_value,
                  name,
                  [right_value],
                  span,
                  context,
                )
              } else {
                match
                  evaluate_binary_values(
                    operator, left_value, right_value, span, context,
                  ) {
                  EvaluationFailed(issue) => FiberExpressionFailed(issue)
                  EvaluationSucceeded(result) =>
                    FiberExpressionReady(Literal(result, span))
                }
              }
            }
            FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
            FiberExpressionYielded(yielded, continuation) =>
              FiberExpressionYielded(yielded, fn(resumed) {
                Binary(prepared_left, operator, continuation(resumed), span)
              })
          }
        }
      }
    Variable(name, span) => {
      if environment.has_method_scope() &&
        !starts_with_uppercase(name) &&
        environment.get_method_local(name) is None {
        if environment.get("this") is Some(receiver) {
          return prepare_evaluated_property_get(receiver, name, span, context)
        }
      }
      match evaluate_expression_in(expression, environment, context) {
        EvaluationSucceeded(value) => FiberExpressionReady(Literal(value, span))
        EvaluationFailed(issue) => FiberExpressionFailed(issue)
      }
    }
    Assign(name, value, span) =>
      match prepare_fiber_expression(value, environment, context) {
        FiberExpressionReady(prepared) => {
          if environment.has_method_scope() &&
            !starts_with_uppercase(name) &&
            environment.get_method_local(name) is None {
            if environment.get("this") is Some(receiver) {
              return prepare_fiber_expression(
                PropertySet(Literal(receiver, span), name, prepared, span),
                environment,
                context,
              )
            }
          }
          FiberExpressionReady(Assign(name, prepared, span))
        }
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            Assign(name, continuation(resumed), span)
          })
      }
    FieldAssign(name, value, span) =>
      match prepare_fiber_expression(value, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberExpressionReady(FieldAssign(name, prepared, span))
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            FieldAssign(name, continuation(resumed), span)
          })
      }
    StaticFieldAssign(name, value, span) =>
      match prepare_fiber_expression(value, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberExpressionReady(StaticFieldAssign(name, prepared, span))
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            StaticFieldAssign(name, continuation(resumed), span)
          })
      }
    SubscriptGet(receiver, index, span) =>
      match prepare_fiber_expression(receiver, environment, context) {
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            SubscriptGet(continuation(resumed), index, span)
          })
        FiberExpressionReady(prepared_receiver) =>
          match prepare_fiber_expression(index, environment, context) {
            FiberExpressionReady(prepared_index) => {
              let receiver_value = match
                evaluate_expression_in(prepared_receiver, environment, context) {
                EvaluationFailed(issue) => return FiberExpressionFailed(issue)
                EvaluationSucceeded(value) => value
              }
              let index_value = match
                evaluate_expression_in(prepared_index, environment, context) {
                EvaluationFailed(issue) => return FiberExpressionFailed(issue)
                EvaluationSucceeded(value) => value
              }
              if instance_has_method(receiver_value, "[]", 1, context) ||
                (
                  receiver_value is SequenceValue(identifier) &&
                  context.sequences[identifier].kind
                  is SequenceCoreProtocol(_, _, _, _)
                ) {
                prepare_evaluated_method_call(
                  receiver_value,
                  "[]",
                  [index_value],
                  span,
                  context,
                )
              } else {
                match
                  read_subscript(receiver_value, index_value, span, context) {
                  EvaluationFailed(issue) => FiberExpressionFailed(issue)
                  EvaluationSucceeded(result) =>
                    FiberExpressionReady(Literal(result, span))
                }
              }
            }
            FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
            FiberExpressionYielded(yielded, continuation) =>
              FiberExpressionYielded(yielded, fn(resumed) {
                SubscriptGet(prepared_receiver, continuation(resumed), span)
              })
          }
      }
    SubscriptSet(receiver, index, value, span) =>
      match prepare_fiber_expression(receiver, environment, context) {
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            SubscriptSet(continuation(resumed), index, value, span)
          })
        FiberExpressionReady(prepared_receiver) =>
          match prepare_fiber_expression(index, environment, context) {
            FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
            FiberExpressionYielded(yielded, continuation) =>
              FiberExpressionYielded(yielded, fn(resumed) {
                SubscriptSet(
                  prepared_receiver,
                  continuation(resumed),
                  value,
                  span,
                )
              })
            FiberExpressionReady(prepared_index) =>
              match prepare_fiber_expression(value, environment, context) {
                FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
                FiberExpressionYielded(yielded, continuation) =>
                  FiberExpressionYielded(yielded, fn(resumed) {
                    SubscriptSet(
                      prepared_receiver,
                      prepared_index,
                      continuation(resumed),
                      span,
                    )
                  })
                FiberExpressionReady(prepared_value) => {
                  let receiver_value = match
                    evaluate_expression_in(
                      prepared_receiver, environment, context,
                    ) {
                    EvaluationFailed(issue) =>
                      return FiberExpressionFailed(issue)
                    EvaluationSucceeded(result) => result
                  }
                  let index_value = match
                    evaluate_expression_in(prepared_index, environment, context) {
                    EvaluationFailed(issue) =>
                      return FiberExpressionFailed(issue)
                    EvaluationSucceeded(result) => result
                  }
                  let assigned = match
                    evaluate_expression_in(prepared_value, environment, context) {
                    EvaluationFailed(issue) =>
                      return FiberExpressionFailed(issue)
                    EvaluationSucceeded(result) => result
                  }
                  if instance_has_method(receiver_value, "[]=", 2, context) {
                    prepare_evaluated_method_call(
                      receiver_value,
                      "[]=",
                      [index_value, assigned],
                      span,
                      context,
                    )
                  } else {
                    match
                      write_subscript(
                        receiver_value, index_value, assigned, span, context,
                      ) {
                      EvaluationFailed(issue) => FiberExpressionFailed(issue)
                      EvaluationSucceeded(result) =>
                        FiberExpressionReady(Literal(result, span))
                    }
                  }
                }
              }
          }
      }
    SuperConstructorCall(arguments, span) => {
      let prepared : Array[Expr] = []
      for index = 0; index < arguments.length(); index = index + 1 {
        match prepare_fiber_expression(arguments[index], environment, context) {
          FiberExpressionFailed(issue) => return FiberExpressionFailed(issue)
          FiberExpressionYielded(yielded, continuation) => {
            let argument_index = index
            return FiberExpressionYielded(yielded, fn(resumed) {
              let rebuilt : Array[Expr] = []
              for position = 0
                  position < arguments.length()
                  position = position + 1 {
                if position < argument_index {
                  rebuilt.push(prepared[position])
                } else if position == argument_index {
                  rebuilt.push(continuation(resumed))
                } else {
                  rebuilt.push(arguments[position])
                }
              }
              SuperConstructorCall(rebuilt, span)
            })
          }
          FiberExpressionReady(argument) => prepared.push(argument)
        }
      }
      let values : Array[Value] = []
      for argument in prepared {
        match evaluate_expression_in(argument, environment, context) {
          EvaluationFailed(issue) => return FiberExpressionFailed(issue)
          EvaluationSucceeded(value) => values.push(value)
        }
      }
      match environment.get("$super") {
        Some(
          SuperValue(
            superclass,
            instance_identifier,
            method_name,
            is_constructor,
          ),
        ) =>
          match
            find_method_in_class(
              context,
              superclass,
              method_name,
              values.length(),
              is_constructor,
              false,
              false,
            ) {
            Some(resolved) => {
              let instance = Value::instance(instance_identifier)
              match method_call_closure(instance, resolved, context) {
                Some(function_identifier) =>
                  start_fiber_expression_call(
                    function_identifier,
                    values,
                    Some(instance),
                    span,
                    context,
                  )
                None =>
                  match
                    invoke_super_constructor(
                      superclass, instance_identifier, method_name, is_constructor,
                      values, span, context,
                    ) {
                    EvaluationFailed(issue) => FiberExpressionFailed(issue)
                    EvaluationSucceeded(result) =>
                      FiberExpressionReady(Literal(result, span))
                  }
              }
            }
            None =>
              FiberExpressionFailed(
                Diagnostic::new(
                  Runtime,
                  UndefinedMethod,
                  "superclass constructor is not available",
                  span,
                ),
              )
          }
        _ =>
          FiberExpressionFailed(
            Diagnostic::new(
              Runtime,
              UndefinedMethod,
              "super can only be used in a subclass constructor",
              span,
            ),
          )
      }
    }
    Conditional(condition, then_branch, else_branch, span) =>
      match prepare_fiber_expression(condition, environment, context) {
        FiberExpressionFailed(issue) => FiberExpressionFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberExpressionYielded(yielded, fn(resumed) {
            Conditional(continuation(resumed), then_branch, else_branch, span)
          })
        FiberExpressionReady(prepared_condition) =>
          match
            evaluate_expression_in(prepared_condition, environment, context) {
            EvaluationFailed(issue) => FiberExpressionFailed(issue)
            EvaluationSucceeded(value) =>
              prepare_fiber_expression(
                if value.is_truthy() {
                  then_branch
                } else {
                  else_branch
                },
                environment,
                context,
              )
          }
      }
    ListLiteral(items, span) => {
      let prepared : Array[Expr] = []
      for index = 0; index < items.length(); index = index + 1 {
        match prepare_fiber_expression(items[index], environment, context) {
          FiberExpressionFailed(issue) => return FiberExpressionFailed(issue)
          FiberExpressionYielded(yielded, continuation) => {
            let item_index = index
            return FiberExpressionYielded(yielded, fn(resumed) {
              let rebuilt : Array[Expr] = []
              for position = 0
                  position < items.length()
                  position = position + 1 {
                if position < item_index {
                  rebuilt.push(prepared[position])
                } else if position == item_index {
                  rebuilt.push(continuation(resumed))
                } else {
                  rebuilt.push(items[position])
                }
              }
              ListLiteral(rebuilt, span)
            })
          }
          FiberExpressionReady(item) => prepared.push(item)
        }
      }
      FiberExpressionReady(ListLiteral(prepared, span))
    }
    _ => FiberExpressionReady(expression)
  }
}

///|
fn undefined_module_export(
  specifier : String,
  name : String,
  module_environment : Environment,
  span : SourceSpan,
  context : RuntimeContext,
) -> Diagnostic {
  for module_value in context.modules {
    if module_value.state == 0 &&
      physical_equal(module_value.environment, module_environment) {
      return Diagnostic::new(
        Runtime,
        UndefinedExport,
        "circular import of '\{specifier}' from '\{context.current_source}': '\{name}' is unavailable while initializing '\{module_value.name}'",
        span,
      ).with_source(context.current_source)
    }
  }
  Diagnostic::new(
    Runtime,
    UndefinedExport,
    "module '\{specifier}' does not define '\{name}'",
    span,
  ).with_source(context.current_source)
}

///|
fn bind_imported_values(
  specifier : String,
  bindings : Array[ImportBinding],
  module_environment : Environment,
  environment : Environment,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberStatementStep {
  for binding in bindings {
    let value = match module_environment.get(binding.name) {
      Some(value) => value
      None =>
        return FiberStatementFailed(
          undefined_module_export(
            specifier,
            binding.name,
            module_environment,
            span,
            context,
          ),
        )
    }
    if environment.has_current(binding.local_name) {
      ignore(environment.assign(binding.local_name, value))
    } else if !environment.bind(binding.local_name, value) {
      return FiberStatementFailed(
        Diagnostic::new(
          Runtime,
          DuplicateVariable,
          "imported name '\{binding.local_name}' is already declared in this scope",
          span,
        ).with_source(context.current_source),
      )
    }
  }
  FiberStatementCompleted(StatementCompleted(Value::null()))
}

///|
fn continue_fiber_module(
  step : FiberStatementStep,
  module_index : Int32,
  module_name : String,
  importer : String,
  specifier : String,
  bindings : Array[ImportBinding],
  environment : Environment,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberStatementStep {
  let import_frame = CallFrame::new("import \"\{specifier}\"", importer, span)
  match step {
    FiberStatementReady => abort("module statement was not executed")
    FiberStatementFailed(issue) => {
      context.modules[module_index].state = 2
      context.current_source = importer
      FiberStatementFailed(
        issue.with_source(module_name).with_frame(import_frame),
      )
    }
    FiberStatementYielded(value, continuation) => {
      context.current_source = importer
      FiberStatementYielded(value, fn(resumed) {
        context.current_source = module_name
        continue_fiber_module(
          continuation(resumed),
          module_index,
          module_name,
          importer,
          specifier,
          bindings,
          environment,
          span,
          context,
        )
      })
    }
    FiberStatementCompleted(result) =>
      match result {
        StatementCompleted(_) => {
          context.modules[module_index].state = 1
          let module_environment = context.modules[module_index].environment
          context.current_source = importer
          bind_imported_values(
            specifier, bindings, module_environment, environment, span, context,
          )
        }
        StatementFailed(issue) => {
          context.modules[module_index].state = 2
          context.current_source = importer
          FiberStatementFailed(
            issue.with_source(module_name).with_frame(import_frame),
          )
        }
        StatementReturned(_, return_span) => {
          context.modules[module_index].state = 2
          context.current_source = importer
          FiberStatementFailed(
            Diagnostic::new(
              Runtime,
              ReturnOutsideFunction,
              "return can only be used inside a function",
              return_span,
            ).with_source(module_name),
          )
        }
        StatementBroken(control_span) | StatementContinued(control_span) => {
          context.modules[module_index].state = 2
          context.current_source = importer
          FiberStatementFailed(
            Diagnostic::new(
              Runtime,
              BreakOutsideLoop,
              "loop control cannot escape a module",
              control_span,
            ).with_source(module_name),
          )
        }
      }
  }
}

///|
fn prepare_fiber_import(
  specifier : String,
  bindings : Array[ImportBinding],
  span : SourceSpan,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let importer = context.current_source
  let loaded = match optional_module_source(specifier) {
    Some(source) => ModuleLoaded(specifier, source)
    None => (context.loader)(importer, specifier)
  }
  let (module_name, source) = match loaded {
    ModuleLoadFailed(message) =>
      return FiberStatementFailed(
        Diagnostic::new(Runtime, ModuleNotFound, message, span).with_source(
          importer,
        ),
      )
    ModuleLoaded(name, source) => (name, source)
  }
  if source.length() > context.max_source_characters {
    return FiberStatementFailed(
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "module '\{module_name}' exceeds the source size limit",
        span,
      ).with_source(importer),
    )
  }
  match find_runtime_module(context, module_name) {
    Some(index) =>
      if context.modules[index].state == 2 {
        return FiberStatementFailed(
          Diagnostic::new(
            Runtime,
            ModuleNotFound,
            "module '\{module_name}' previously failed to load",
            span,
          ).with_source(importer),
        )
      } else {
        return bind_imported_values(
          specifier,
          bindings,
          context.modules[index].environment,
          environment,
          span,
          context,
        )
      }
    None => ()
  }
  if context.modules.length() >= context.max_modules {
    return FiberStatementFailed(
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "module count limit exceeded",
        span,
      ).with_source(importer),
    )
  }
  let module_environment = Environment::new()
  bind_core_globals(module_environment)
  let module_index = context.modules.length()
  context.modules.push({
    name: module_name,
    environment: module_environment,
    state: 0,
  })
  let statements = match parse_program(source) {
    ProgramParseFailed(issues) => {
      context.modules[module_index].state = 2
      return FiberStatementFailed(
        Diagnostic::new(
          Runtime,
          issues[0].code,
          "could not compile module '\{specifier}': \{issues[0].message}",
          span,
        ).with_source(importer),
      )
    }
    ProgramParsed(statements) => statements
  }
  let resolution_issues = resolve_program(statements)
  if !resolution_issues.is_empty() {
    context.modules[module_index].state = 2
    return FiberStatementFailed(
      Diagnostic::new(
        Runtime,
        resolution_issues[0].code,
        "could not compile module '\{specifier}': \{resolution_issues[0].message}",
        span,
      ).with_source(importer),
    )
  }
  for statement in statements {
    match statement {
      VariableStatement(binding_name, _, _)
      | ClassStatement(binding_name, _, _, _, _, _) =>
        if !module_environment.has_current(binding_name) {
          ignore(module_environment.bind(binding_name, Value::null()))
        }
      ImportStatement(_, imported_bindings, _) =>
        for binding in imported_bindings {
          if !module_environment.has_current(binding.local_name) {
            ignore(module_environment.bind(binding.local_name, Value::null()))
          }
        }
      _ => ()
    }
  }
  context.current_source = module_name
  continue_fiber_module(
    execute_fiber_sequence(
      statements,
      0,
      Value::null(),
      module_environment,
      context,
    ),
    module_index,
    module_name,
    importer,
    specifier,
    bindings,
    environment,
    span,
    context,
  )
}

///|
fn prepare_fiber_statement(
  statement : Stmt,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let span = match statement {
    ImportStatement(_, _, span)
    | ExpressionStatement(_, span)
    | VariableStatement(_, Some(_), span)
    | ReturnStatement(Some(_), span) => span
    _ => return FiberStatementReady
  }
  if context.step(span, environment) is Some(issue) {
    return FiberStatementFailed(issue)
  }
  match statement {
    ImportStatement(specifier, bindings, span) =>
      prepare_fiber_import(specifier, bindings, span, environment, context)
    ExpressionStatement(expression, span) =>
      match prepare_fiber_expression(expression, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberStatementCompleted(
            execute_prepared_statement_in(
              ExpressionStatement(prepared, span),
              environment,
              context,
            ),
          )
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberStatementYielded(yielded, fn(resumed) {
            execute_fiber_statement(
              ExpressionStatement(continuation(resumed), span),
              environment,
              context,
            )
          })
      }
    VariableStatement(name, Some(initializer), span) =>
      match prepare_fiber_expression(initializer, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberStatementCompleted(
            execute_prepared_statement_in(
              VariableStatement(name, Some(prepared), span),
              environment,
              context,
            ),
          )
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberStatementYielded(yielded, fn(resumed) {
            execute_fiber_statement(
              VariableStatement(name, Some(continuation(resumed)), span),
              environment,
              context,
            )
          })
      }
    ReturnStatement(Some(value), span) =>
      match prepare_fiber_expression(value, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberStatementCompleted(
            execute_prepared_statement_in(
              ReturnStatement(Some(prepared), span),
              environment,
              context,
            ),
          )
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberStatementYielded(yielded, fn(resumed) {
            execute_fiber_statement(
              ReturnStatement(Some(continuation(resumed)), span),
              environment,
              context,
            )
          })
      }
    _ => FiberStatementReady
  }
}

///|
fn continue_fiber_sequence(
  step : FiberStatementStep,
  statements : Array[Stmt],
  next : Int32,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberStatementReady => abort("fiber statement was not executed")
    FiberStatementFailed(issue) => FiberStatementFailed(issue)
    FiberStatementYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_sequence(
          continuation(resumed),
          statements,
          next,
          last,
          environment,
          context,
        )
      })
    FiberStatementCompleted(result) =>
      match result {
        StatementCompleted(value) =>
          execute_fiber_sequence(statements, next, value, environment, context)
        StatementReturned(_, _)
        | StatementBroken(_)
        | StatementContinued(_)
        | StatementFailed(_) => FiberStatementCompleted(result)
      }
  }
}

///|
fn execute_fiber_sequence(
  statements : Array[Stmt],
  next : Int32,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let mut index = next
  let mut result = last
  while index < statements.length() {
    let step = execute_fiber_statement(statements[index], environment, context)
    match step {
      FiberStatementCompleted(StatementCompleted(value)) => result = value
      _ =>
        return continue_fiber_sequence(
          step,
          statements,
          index + 1,
          result,
          environment,
          context,
        )
    }
    index = index + 1
  }
  FiberStatementCompleted(StatementCompleted(result))
}

///|
fn finish_fiber_scope(
  step : FiberStatementStep,
  environment : Environment,
) -> FiberStatementStep {
  match step {
    FiberStatementReady => abort("fiber statement was not executed")
    FiberStatementFailed(issue) => {
      ignore(environment.pop_scope())
      FiberStatementFailed(issue)
    }
    FiberStatementCompleted(result) => {
      ignore(environment.pop_scope())
      FiberStatementCompleted(result)
    }
    FiberStatementYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        finish_fiber_scope(continuation(resumed), environment)
      })
  }
}

///|
fn continue_fiber_while(
  step : FiberStatementStep,
  condition : Expr,
  body : Stmt,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberStatementReady => abort("fiber statement was not executed")
    FiberStatementFailed(issue) => FiberStatementFailed(issue)
    FiberStatementYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_while(
          continuation(resumed),
          condition,
          body,
          last,
          environment,
          context,
        )
      })
    FiberStatementCompleted(result) =>
      match result {
        StatementCompleted(value) =>
          execute_fiber_while(condition, body, value, environment, context)
        StatementContinued(_) =>
          execute_fiber_while(condition, body, last, environment, context)
        StatementBroken(_) => FiberStatementCompleted(StatementCompleted(last))
        StatementReturned(_, _) | StatementFailed(_) =>
          FiberStatementCompleted(result)
      }
  }
}

///|
fn execute_fiber_while(
  condition : Expr,
  body : Stmt,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let mut result = last
  while true {
    let step = prepare_fiber_expression(condition, environment, context)
    match step {
      FiberExpressionReady(prepared) => {
        match evaluate_expression_in(prepared, environment, context) {
          EvaluationFailed(issue) => return FiberStatementFailed(issue)
          EvaluationSucceeded(value) =>
            if !value.is_truthy() {
              return FiberStatementCompleted(StatementCompleted(result))
            }
        }
        let body_step = execute_fiber_statement(body, environment, context)
        match body_step {
          FiberStatementCompleted(StatementCompleted(value)) => result = value
          FiberStatementCompleted(StatementContinued(_)) => ()
          _ =>
            return continue_fiber_while(
              body_step, condition, body, result, environment, context,
            )
        }
      }
      _ =>
        return continue_fiber_while_condition(
          step, condition, body, result, environment, context,
        )
    }
  }
  FiberStatementCompleted(StatementCompleted(result))
}

///|
fn continue_fiber_while_condition(
  step : FiberExpressionStep,
  condition : Expr,
  body : Stmt,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberExpressionFailed(issue) => FiberStatementFailed(issue)
    FiberExpressionYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_while_condition(
          prepare_fiber_expression(continuation(resumed), environment, context),
          condition,
          body,
          last,
          environment,
          context,
        )
      })
    FiberExpressionReady(prepared) =>
      match evaluate_expression_in(prepared, environment, context) {
        EvaluationFailed(issue) => FiberStatementFailed(issue)
        EvaluationSucceeded(value) =>
          if !value.is_truthy() {
            FiberStatementCompleted(StatementCompleted(last))
          } else {
            continue_fiber_while(
              execute_fiber_statement(body, environment, context),
              condition,
              body,
              last,
              environment,
              context,
            )
          }
      }
  }
}

///|
fn continue_fiber_for(
  step : FiberStatementStep,
  name : String,
  iterable : Value,
  iterator : Value,
  body : Stmt,
  span : SourceSpan,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberStatementReady => abort("fiber statement was not executed")
    FiberStatementFailed(issue) => FiberStatementFailed(issue)
    FiberStatementYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_for(
          continuation(resumed),
          name,
          iterable,
          iterator,
          body,
          span,
          last,
          environment,
          context,
        )
      })
    FiberStatementCompleted(result) =>
      match result {
        StatementCompleted(value) =>
          execute_fiber_for_iteration(
            name, iterable, iterator, body, span, value, environment, context,
          )
        StatementContinued(_) =>
          execute_fiber_for_iteration(
            name, iterable, iterator, body, span, last, environment, context,
          )
        StatementBroken(_) => FiberStatementCompleted(StatementCompleted(last))
        StatementReturned(_, _) | StatementFailed(_) =>
          FiberStatementCompleted(result)
      }
  }
}

///|
fn execute_fiber_for_iteration(
  name : String,
  iterable : Value,
  iterator : Value,
  body : Stmt,
  span : SourceSpan,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let mut current = iterator
  let mut result = last
  while true {
    let step = advance_fiber_iterable(iterable, current, span, context)
    match step {
      FiberIteratorAdvanced(next, value) => {
        current = next
        environment.push_scope()
        ignore(environment.bind(name, value))
        let body_step = finish_fiber_scope(
          execute_fiber_statement(body, environment, context),
          environment,
        )
        match body_step {
          FiberStatementCompleted(StatementCompleted(value)) => result = value
          FiberStatementCompleted(StatementContinued(_)) => ()
          _ =>
            return continue_fiber_for(
              body_step, name, iterable, current, body, span, result, environment,
              context,
            )
        }
      }
      _ =>
        return continue_fiber_for_advance(
          step, name, iterable, body, span, result, environment, context,
        )
    }
  }
  FiberStatementCompleted(StatementCompleted(result))
}

///|
fn continue_fiber_for_advance(
  step : FiberIteratorStep,
  name : String,
  iterable : Value,
  body : Stmt,
  span : SourceSpan,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberIteratorFailed(issue) => FiberStatementFailed(issue)
    FiberIteratorComplete => FiberStatementCompleted(StatementCompleted(last))
    FiberIteratorYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_for_advance(
          continuation(resumed),
          name,
          iterable,
          body,
          span,
          last,
          environment,
          context,
        )
      })
    FiberIteratorAdvanced(next, item) => {
      environment.push_scope()
      ignore(environment.bind(name, item))
      continue_fiber_for(
        finish_fiber_scope(
          execute_fiber_statement(body, environment, context),
          environment,
        ),
        name,
        iterable,
        next,
        body,
        span,
        last,
        environment,
        context,
      )
    }
  }
}

///|
fn execute_fiber_statement(
  statement : Stmt,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match statement {
    BlockStatement(statements, span) => {
      match context.step(span, environment) {
        Some(issue) => return FiberStatementFailed(issue)
        None => ()
      }
      environment.push_scope()
      finish_fiber_scope(
        execute_fiber_sequence(
          statements,
          0,
          Value::null(),
          environment,
          context,
        ),
        environment,
      )
    }
    IfStatement(condition, then_branch, else_branch, span) => {
      match context.step(span, environment) {
        Some(issue) => return FiberStatementFailed(issue)
        None => ()
      }
      match prepare_fiber_expression(condition, environment, context) {
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(value, continuation) =>
          FiberStatementYielded(value, fn(resumed) {
            execute_fiber_statement(
              IfStatement(continuation(resumed), then_branch, else_branch, span),
              environment,
              context,
            )
          })
        FiberExpressionReady(prepared_condition) =>
          match
            evaluate_expression_in(prepared_condition, environment, context) {
            EvaluationFailed(issue) => FiberStatementFailed(issue)
            EvaluationSucceeded(value) =>
              if value.is_truthy() {
                execute_fiber_statement(then_branch, environment, context)
              } else {
                match else_branch {
                  Some(branch) =>
                    execute_fiber_statement(branch, environment, context)
                  None =>
                    FiberStatementCompleted(StatementCompleted(Value::null()))
                }
              }
          }
      }
    }
    WhileStatement(condition, body, span) => {
      match context.step(span, environment) {
        Some(issue) => return FiberStatementFailed(issue)
        None => ()
      }
      execute_fiber_while(condition, body, Value::null(), environment, context)
    }
    ForStatement(name, sequence, body, span) => {
      match context.step(span, environment) {
        Some(issue) => return FiberStatementFailed(issue)
        None => ()
      }
      match prepare_fiber_expression(sequence, environment, context) {
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(value, continuation) =>
          FiberStatementYielded(value, fn(resumed) {
            execute_fiber_statement(
              ForStatement(name, continuation(resumed), body, span),
              environment,
              context,
            )
          })
        FiberExpressionReady(prepared_sequence) =>
          match
            evaluate_expression_in(prepared_sequence, environment, context) {
            EvaluationFailed(issue) => FiberStatementFailed(issue)
            EvaluationSucceeded(iterable) => {
              environment.push_scope()
              ignore(environment.bind(name, Value::null()))
              finish_fiber_scope(
                execute_fiber_for_iteration(
                  name,
                  iterable,
                  Value::null(),
                  body,
                  span,
                  Value::null(),
                  environment,
                  context,
                ),
                environment,
              )
            }
          }
      }
    }
    _ =>
      match prepare_fiber_statement(statement, environment, context) {
        FiberStatementFailed(issue) => FiberStatementFailed(issue)
        FiberStatementYielded(value, continuation) =>
          FiberStatementYielded(value, continuation)
        FiberStatementCompleted(result) => FiberStatementCompleted(result)
        FiberStatementReady =>
          FiberStatementCompleted(
            execute_statement_in(statement, environment, context),
          )
      }
  }
}

///|
fn restore_fiber_caller(
  context : RuntimeContext,
  previous_fiber : Int32,
  previous_source : String,
) -> Unit {
  context.current_fiber = previous_fiber
  context.current_source = previous_source
  context.pop_call()
}

///|
fn fiber_failure_value(issue : Diagnostic, context : RuntimeContext) -> Value {
  if issue.code == FiberAborted || issue.code == ForeignCallFailed {
    if context.script_abort is Some(value) {
      return value
    }
  }
  Value::string(issue.message)
}

///|
fn abort_runtime_fiber(
  identifier : Int32,
  issue : Diagnostic,
  previous_fiber : Int32,
  previous_source : String,
  call_span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  let fiber = context.fibers[identifier]
  fiber.state = 4
  fiber.error = fiber_failure_value(issue, context)
  fiber.pending = None
  restore_fiber_caller(context, previous_fiber, previous_source)
  let closure = context.closures[fiber.function_identifier]
  if fiber.root_module != -1 {
    if fiber.root_module >= 0 {
      context.modules[fiber.root_module].state = 2
    }
    return EvaluationFailed(issue.with_source(closure.source_name))
  }
  trace_call_failure(
    EvaluationFailed(issue),
    closure.source_name,
    if fiber.is_call_frame {
      closure.callable
    } else {
      "Fiber"
    },
    previous_source,
    call_span,
  )
}

///|
fn resume_runtime_fiber(
  identifier : Int32,
  input : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if identifier <= 0 || identifier >= context.fibers.length() {
    return evaluation_error(
      InvalidFiberState,
      "fiber is not available in this runtime",
      span,
    )
  }
  let fiber = context.fibers[identifier]
  if fiber.state == 1 {
    return evaluation_error(
      InvalidFiberState,
      "cannot resume a running fiber",
      span,
    )
  }
  if fiber.state == 3 {
    return evaluation_error(
      InvalidFiberState,
      "cannot resume a completed fiber",
      span,
    )
  }
  if fiber.state == 4 {
    return evaluation_error(
      InvalidFiberState,
      "cannot resume an aborted fiber",
      span,
    )
  }
  if fiber.function_identifier < 0 ||
    fiber.function_identifier >= context.closures.length() {
    return evaluation_error(
      InvalidFiberState,
      "fiber function is not available",
      span,
    )
  }
  if context.call_depth >= context.max_call_depth {
    return evaluation_error(
      CallStackLimit,
      "fiber call depth limit exceeded",
      span,
    )
  }
  let closure = context.closures[fiber.function_identifier]
  if !fiber.initialized {
    if fiber.is_call_frame &&
      fiber.arguments.length() < closure.parameters.length() {
      return evaluation_error(
        InvalidArity,
        "Function expects more arguments.",
        span,
      )
    }
    fiber.environment = closure.environment.capture()
    fiber.environment.push_scope()
    if fiber.is_call_frame {
      for index = 0; index < closure.parameters.length(); index = index + 1 {
        ignore(
          fiber.environment.bind(
            closure.parameters[index],
            fiber.arguments[index],
          ),
        )
      }
    } else if closure.parameters.length() == 1 {
      ignore(fiber.environment.bind(closure.parameters[0], input))
    }
    fiber.initialized = true
  }
  let previous_fiber = context.current_fiber
  let previous_source = context.current_source
  context.current_fiber = fiber.identity
  context.current_source = closure.source_name
  context.push_call()
  fiber.state = 1
  let mut pending_input = Some(input)
  while true {
    let step = match fiber.pending {
      Some(continuation) => {
        fiber.pending = None
        let resumed = match pending_input {
          Some(value) => value
          None => Value::null()
        }
        pending_input = None
        continuation(resumed)
      }
      None => {
        if fiber.next_statement >= closure.body.length() {
          fiber.state = 3
          if fiber.root_module >= 0 {
            context.modules[fiber.root_module].state = 1
          }
          let result = fiber.last
          restore_fiber_caller(context, previous_fiber, previous_source)
          return EvaluationSucceeded(result)
        }
        let current = closure.body[fiber.next_statement]
        fiber.next_statement = fiber.next_statement + 1
        execute_fiber_statement(current, fiber.environment, context)
      }
    }
    match step {
      FiberStatementFailed(issue) =>
        return abort_runtime_fiber(
          identifier, issue, previous_fiber, previous_source, span, context,
        )
      FiberStatementYielded(value, continuation) => {
        fiber.pending = Some(continuation)
        fiber.state = 2
        restore_fiber_caller(context, previous_fiber, previous_source)
        return EvaluationSucceeded(value)
      }
      FiberStatementReady => abort("fiber statement was not executed")
      FiberStatementCompleted(result) =>
        match result {
          StatementCompleted(value) => fiber.last = value
          StatementReturned(value, _) => {
            fiber.state = 3
            fiber.last = value
            restore_fiber_caller(context, previous_fiber, previous_source)
            return EvaluationSucceeded(value)
          }
          StatementBroken(break_span) =>
            return abort_runtime_fiber(
              identifier,
              Diagnostic::new(
                Runtime,
                BreakOutsideLoop,
                "break cannot cross a fiber boundary",
                break_span,
              ),
              previous_fiber,
              previous_source,
              span,
              context,
            )
          StatementContinued(continue_span) =>
            return abort_runtime_fiber(
              identifier,
              Diagnostic::new(
                Runtime,
                ContinueOutsideLoop,
                "continue cannot cross a fiber boundary",
                continue_span,
              ),
              previous_fiber,
              previous_source,
              span,
              context,
            )
          StatementFailed(issue) =>
            return abort_runtime_fiber(
              identifier, issue, previous_fiber, previous_source, span, context,
            )
        }
    }
  }
  EvaluationSucceeded(Value::null())
}

///|
fn transfer_target_issue(
  identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> Diagnostic? {
  let message = if identifier < 0 || identifier >= context.fibers.length() {
    "fiber is not available in this runtime"
  } else if identifier == 0 {
    return None
  } else {
    match context.fibers[identifier].state {
      3 => "Cannot transfer to a finished fiber."
      4 => "Cannot transfer to an aborted fiber."
      _ => return None
    }
  }
  Some(Diagnostic::new(Runtime, InvalidFiberState, message, span))
}

///|
fn fiber_abort_message(value : Value) -> String {
  match value {
    StringValue(text) => text
    RawStringValue(bytes) => string_display_from_bytes(bytes)
    _ => "[error object]"
  }
}

///|
fn transfer_fiber_error(
  identifier : Int32,
  value : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> Diagnostic {
  let fiber = context.fibers[identifier]
  fiber.state = 4
  fiber.error = value
  fiber.pending = None
  context.script_abort = Some(value)
  Diagnostic::new(Runtime, FiberAborted, fiber_abort_message(value), span)
}

///|
fn invoke_fiber_method(
  identifier : Int32,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if identifier < 0 || identifier >= context.fibers.length() {
    return evaluation_error(
      InvalidFiberState,
      "fiber is not available in this runtime",
      span,
    )
  }
  match name {
    "call" | "try" | "transfer" => {
      if arguments.length() > 1 {
        return evaluation_error(
          InvalidArity,
          "Fiber.\{name} expects zero or one argument, received \{arguments.length()}",
          span,
        )
      }
      if identifier == 0 {
        return evaluation_error(
          InvalidFiberState,
          "the main fiber can only be a transfer target from a running fiber",
          span,
        )
      }
      let target_fiber = context.fibers[identifier]
      if name != "transfer" && target_fiber.root_module != -1 {
        return evaluation_error(
          InvalidFiberState,
          "Cannot call root fiber.",
          span,
        )
      }
      if target_fiber.state == 1 ||
        (name != "transfer" && target_fiber.caller >= 0) {
        return evaluation_error(
          InvalidFiberState,
          "Fiber has already been called.",
          span,
        )
      }
      if target_fiber.state == 3 {
        return evaluation_error(
          InvalidFiberState,
          if name == "try" {
            "Cannot try a finished fiber."
          } else {
            "Cannot call a finished fiber."
          },
          span,
        )
      }
      if target_fiber.state == 4 {
        return evaluation_error(
          InvalidFiberState,
          if name == "try" {
            "Cannot try an aborted fiber."
          } else {
            "Cannot call an aborted fiber."
          },
          span,
        )
      }
      let input = if arguments.length() == 0 {
        Value::null()
      } else {
        arguments[0]
      }
      let caller = context.current_fiber
      if name != "transfer" {
        target_fiber.caller = caller
        target_fiber.catches_error = name == "try"
      }
      match resume_fiber_transfer_chain(identifier, input, span, context) {
        EvaluationSucceeded(value) => {
          if name == "transfer" && caller == 0 && !context.transferred_to_main {
            context.terminate_main = true
          }
          EvaluationSucceeded(value)
        }
        EvaluationFailed(issue) =>
          if name == "try" {
            let error = fiber_failure_value(issue, context)
            context.script_abort = None
            EvaluationSucceeded(error)
          } else {
            EvaluationFailed(issue)
          }
      }
    }
    "transferError" => {
      if arguments.length() != 1 {
        return invalid_collection_arity(
          "Fiber",
          name,
          1,
          arguments.length(),
          span,
        )
      }
      if transfer_target_issue(identifier, span, context) is Some(issue) {
        return EvaluationFailed(issue)
      }
      if arguments[0] == Value::null() {
        return invoke_fiber_method(
          identifier, "transfer", arguments, span, context,
        )
      }
      EvaluationFailed(
        transfer_fiber_error(identifier, arguments[0], span, context),
      )
    }
    _ =>
      evaluation_error(
        UndefinedMethod,
        "Fiber does not implement '\{call_signature(name, arguments.length())}'.",
        span,
      )
  }
}

///|
fn resume_fiber_transfer_chain(
  identifier : Int32,
  input : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  let mut target = identifier
  let mut transferred = input
  context.transferred_to_main = false
  while true {
    context.transfer_target = -1
    context.transfer_error_span = None
    let mut result = resume_runtime_fiber(target, transferred, span, context)
    if context.transfer_target >= 0 &&
      context.transfer_error_span is Some(error_span) {
      target = context.transfer_target
      context.transfer_target = -1
      context.transfer_error_span = None
      match result {
        EvaluationSucceeded(value) =>
          result = EvaluationFailed(
            transfer_fiber_error(target, value, error_span, context),
          )
        EvaluationFailed(_) => ()
      }
    }
    match result {
      EvaluationFailed(issue) => {
        let mut failed = target
        while true {
          let fiber = context.fibers[failed]
          let caller = fiber.caller
          let catches_error = fiber.catches_error
          fiber.caller = -1
          if caller <= 0 || context.fibers[caller].state != 2 {
            return EvaluationFailed(issue)
          }
          if catches_error {
            target = caller
            transferred = fiber_failure_value(issue, context)
            context.script_abort = None
            break
          }
          let parent = context.fibers[caller]
          parent.state = 4
          parent.error = fiber_failure_value(issue, context)
          parent.pending = None
          if parent.root_module >= 0 {
            context.modules[parent.root_module].state = 2
          }
          failed = caller
        }
      }
      EvaluationSucceeded(value) => {
        if context.vm_suspended {
          return EvaluationSucceeded(value)
        }
        let next = context.transfer_target
        if next == 0 {
          context.transferred_to_main = true
          return EvaluationSucceeded(value)
        }
        if next < 0 {
          let fiber = context.fibers[target]
          let caller = fiber.caller
          fiber.caller = -1
          if caller > 0 && context.fibers[caller].state == 2 {
            target = caller
            transferred = value
            continue
          }
          return EvaluationSucceeded(value)
        }
        if next >= context.fibers.length() {
          return evaluation_error(
            InvalidFiberState,
            "transfer target is not available in this runtime",
            span,
          )
        }
        if context.fibers[next].state == 1 {
          // A synchronous caller is still on the MoonBit stack. Unwind to
          // that boundary instead of trying to enter its running Fiber again.
          if next == context.current_fiber {
            context.transfer_target = -1
          }
          return EvaluationSucceeded(value)
        }
        target = next
        transferred = value
      }
    }
  }
  EvaluationSucceeded(Value::null())
}

///|
fn invoke_sequence_operation(
  receiver : Value,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  let owner = value_dispatch_name(receiver, context)
  match name {
    "all" | "any" | "count" | "each" | "map" | "where" => {
      if arguments.length() != 1 {
        return invalid_collection_arity(
          owner,
          name,
          1,
          arguments.length(),
          span,
        )
      }
      let function_identifier = sequence_callback_identifier(
        arguments[0],
        1,
        span,
        context,
      )
      if name == "map" {
        return EvaluationSucceeded(
          context.new_sequence_kind(SequenceMap(receiver, function_identifier)),
        )
      }
      if name == "where" {
        return EvaluationSucceeded(
          context.new_sequence_kind(
            SequenceWhere(receiver, function_identifier),
          ),
        )
      }
      let mut iterator = Value::null()
      let mut count = 0
      let mut aggregate = Value::bool(name == "all")
      while true {
        let value = match advance_iterable(receiver, iterator, span, context) {
          IteratorAdvanceFailed(issue) => return EvaluationFailed(issue)
          IteratorComplete => break
          IteratorAdvanced(next, value) => {
            iterator = next
            value
          }
        }
        match invoke_function(function_identifier, [value], span, context) {
          EvaluationFailed(issue) => return EvaluationFailed(issue)
          EvaluationSucceeded(result) => {
            if name == "all" && !result.is_truthy() {
              return EvaluationSucceeded(result)
            }
            if name == "any" && result.is_truthy() {
              return EvaluationSucceeded(result)
            }
            if name == "all" || name == "any" {
              aggregate = result
            }
            if name == "count" && result.is_truthy() {
              count = count + 1
            }
          }
        }
      }
      if name == "all" || name == "any" {
        EvaluationSucceeded(aggregate)
      } else if name == "count" {
        EvaluationSucceeded(Value::number(count.to_double()))
      } else {
        EvaluationSucceeded(Value::null())
      }
    }
    "contains" => {
      if arguments.length() != 1 {
        return invalid_collection_arity(
          owner,
          name,
          1,
          arguments.length(),
          span,
        )
      }
      let mut iterator = Value::null()
      while true {
        match advance_iterable(receiver, iterator, span, context) {
          IteratorAdvanceFailed(issue) => return EvaluationFailed(issue)
          IteratorComplete => break
          IteratorAdvanced(next, value) => {
            iterator = next
            match
              evaluate_binary_values(
                EqualTo,
                arguments[0],
                value,
                span,
                context,
              ) {
              EvaluationFailed(issue) => return EvaluationFailed(issue)
              EvaluationSucceeded(equal) =>
                if equal.is_truthy() {
                  return EvaluationSucceeded(Value::bool(true))
                }
            }
          }
        }
      }
      EvaluationSucceeded(Value::bool(false))
    }
    "join" => {
      if arguments.length() > 1 {
        return invalid_collection_arity(
          owner,
          name,
          1,
          arguments.length(),
          span,
        )
      }
      let separator = if arguments.length() == 0 {
        Value::string("")
      } else {
        arguments[0]
      }
      let mut iterator = Value::null()
      let mut text = Value::string("")
      let mut first = true
      while true {
        match advance_iterable(receiver, iterator, span, context) {
          IteratorAdvanceFailed(issue) => return EvaluationFailed(issue)
          IteratorComplete => break
          IteratorAdvanced(next, value) => {
            iterator = next
            if first {
              first = false
            } else {
              text = match
                evaluate_binary_values(Add, text, separator, span, context) {
                EvaluationFailed(issue) => return EvaluationFailed(issue)
                EvaluationSucceeded(joined) => joined
              }
            }
            let formatted = match
              read_property(value, "toString", span, context) {
              EvaluationFailed(issue) => return EvaluationFailed(issue)
              EvaluationSucceeded(formatted) => formatted
            }
            text = match
              evaluate_binary_values(Add, text, formatted, span, context) {
              EvaluationFailed(issue) => return EvaluationFailed(issue)
              EvaluationSucceeded(joined) => joined
            }
          }
        }
      }
      EvaluationSucceeded(text)
    }
    "reduce" => {
      if arguments.length() != 1 && arguments.length() != 2 {
        return invalid_collection_arity(
          owner,
          name,
          1,
          arguments.length(),
          span,
        )
      }
      let function_position = arguments.length() - 1
      let function_identifier = sequence_callback_identifier(
        arguments[function_position],
        2,
        span,
        context,
      )
      let mut iterator = Value::null()
      let mut accumulator = arguments[0]
      if arguments.length() == 1 {
        match advance_iterable(receiver, iterator, span, context) {
          IteratorAdvanceFailed(issue) => return EvaluationFailed(issue)
          IteratorComplete =>
            return evaluation_error(
              InvalidOperand,
              "Can't reduce an empty sequence.",
              span,
            )
          IteratorAdvanced(next, value) => {
            iterator = next
            accumulator = value
          }
        }
      }
      while true {
        let value = match advance_iterable(receiver, iterator, span, context) {
          IteratorAdvanceFailed(issue) => return EvaluationFailed(issue)
          IteratorComplete => break
          IteratorAdvanced(next, value) => {
            iterator = next
            value
          }
        }
        match
          invoke_function(
            function_identifier,
            [accumulator, value],
            span,
            context,
          ) {
          EvaluationFailed(issue) => return EvaluationFailed(issue)
          EvaluationSucceeded(value) => accumulator = value
        }
      }
      EvaluationSucceeded(accumulator)
    }
    "skip" | "take" => {
      if arguments.length() != 1 {
        return invalid_collection_arity(
          owner,
          name,
          1,
          arguments.length(),
          span,
        )
      }
      let count = match non_negative_count(arguments[0]) {
        Some(value) => value
        None =>
          return evaluation_error(
            InvalidOperand,
            "Count must be a non-negative integer.",
            span,
          )
      }
      let kind = if name == "skip" {
        SequenceSkip(receiver, count)
      } else {
        SequenceTake(receiver, count)
      }
      EvaluationSucceeded(context.new_sequence_kind(kind))
    }
    _ =>
      evaluation_error(
        UndefinedMethod,
        "\{owner} does not implement '\{call_signature(name, arguments.length())}'.",
        span,
      )
  }
}

///|
fn map_view_items(
  identifier : Int32,
  class_name : String,
  context : RuntimeContext,
) -> Array[Value] {
  let items : Array[Value] = []
  if identifier >= 0 && identifier < context.maps.length() {
    for entry in context.maps[identifier].entries {
      items.push(
        if class_name == "MapKeySequence" {
          entry.key
        } else {
          entry.value
        },
      )
    }
  }
  items
}

///|
fn invoke_sequence_method(
  identifier : Int32,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if identifier < 0 || identifier >= context.sequences.length() {
    return evaluation_error(InvalidOperand, "sequence is not available", span)
  }
  if name == "iterate" || name == "iteratorValue" {
    match context.sequences[identifier].kind {
      SequenceCoreProtocol(_, iterate_function, value_function, _) =>
        return invoke_function(
          if name == "iterate" {
            iterate_function
          } else {
            value_function
          },
          arguments,
          span,
          context,
        )
      SequenceSnapshot(items) =>
        return indexed_iterator("Sequence", items, name, arguments, span)
      SequenceMapView(map, class_name) =>
        return sparse_indexed_iterator(
          "Map sequence",
          map_view_items(map, class_name, context),
          name,
          arguments,
          span,
        )
      SequenceStringBytes(items) =>
        return indexed_string_view_iterator(
          "StringByteSequence", items, name, arguments, span,
        )
      SequenceStringCodePoints(indexed, _, bytes) =>
        return code_point_view_iterator(indexed, bytes, name, arguments, span)
      _ => ()
    }
  }
  if name != "iterate" && name != "iteratorValue" {
    return invoke_sequence_operation(
      Value::sequence(identifier),
      name,
      arguments,
      span,
      context,
    )
  }
  if arguments.length() != 1 {
    return invalid_collection_arity(
      "Sequence",
      name,
      1,
      arguments.length(),
      span,
    )
  }
  if context.sequences[identifier].kind is SequenceMap(source, mapper) {
    if name == "iterate" {
      return invoke_method(source, name, arguments, span, context)
    }
    return match invoke_method(source, name, arguments, span, context) {
      EvaluationFailed(issue) => EvaluationFailed(issue)
      EvaluationSucceeded(value) =>
        invoke_function(mapper, [value], span, context)
    }
  }
  if name == "iteratorValue" {
    return match arguments[0] {
      IteratorValue(iterator_identifier) =>
        if iterator_identifier < 0 ||
          iterator_identifier >= context.iterators.length() ||
          context.iterators[iterator_identifier].sequence_identifier !=
          identifier ||
          context.iterators[iterator_identifier].completed {
          evaluation_error(
            InvalidOperand,
            "Sequence iterator is outside the valid range",
            span,
          )
        } else {
          let state = context.iterators[iterator_identifier]
          match context.sequences[identifier].kind {
            SequenceWhere(source, _)
            | SequenceSkip(source, _)
            | SequenceTake(source, _) =>
              invoke_method(
                source,
                "iteratorValue",
                [state.source_iterator],
                span,
                context,
              )
            _ => EvaluationSucceeded(state.current)
          }
        }
      value =>
        evaluation_error(
          InvalidOperand,
          "Sequence iterator must be an Iterator, received \{value.type_name()}",
          span,
        )
    }
  }
  let iterator_identifier = match arguments[0] {
    NullValue => {
      let next = context.iterators.length()
      context.iterators.push({
        sequence_identifier: identifier,
        source_iterator: Value::null(),
        source_current: Value::null(),
        current: Value::null(),
        yielded: 0,
        skipped: 0,
        started: false,
        completed: false,
        alive: true,
      })
      next
    }
    IteratorValue(existing) =>
      if existing < 0 ||
        existing >= context.iterators.length() ||
        context.iterators[existing].sequence_identifier != identifier {
        return evaluation_error(
          InvalidOperand,
          "Sequence iterator does not belong to this sequence",
          span,
        )
      } else {
        existing
      }
    value =>
      return evaluation_error(
        InvalidOperand,
        "Sequence iterator must be null or Iterator, received \{value.type_name()}",
        span,
      )
  }
  advance_sequence_iterator(iterator_identifier, span, context)
}

///|
fn invoke_list_method(
  identifier : Int32,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if identifier < 0 || identifier >= context.lists.length() {
    return evaluation_error(InvalidOperand, "list is not available", span)
  }
  let items = context.lists[identifier].items
  if name == "quicksort_" || name == "partition_" {
    if arguments.length() != 3 {
      return invalid_collection_arity("List", name, 3, arguments.length(), span)
    }
    return invoke_function(
      core_list_sort_helper(Value::list(identifier), name, context),
      arguments,
      span,
      context,
    )
  }
  if name == "iterate" || name == "iteratorValue" {
    return indexed_iterator("List", items, name, arguments, span)
  }
  match name {
    "add" | "addCore_" =>
      if arguments.length() != 1 {
        invalid_collection_arity("List", name, 1, arguments.length(), span)
      } else {
        items.push(arguments[0])
        EvaluationSucceeded(
          if name == "addCore_" {
            Value::list(identifier)
          } else {
            arguments[0]
          },
        )
      }
    "addAll" =>
      if arguments.length() != 1 {
        invalid_collection_arity("List", name, 1, arguments.length(), span)
      } else {
        match collect_iterable_values(arguments[0], span, context) {
          ValueCollectionFailed(issue) => EvaluationFailed(issue)
          ValuesCollected(values) => {
            for value in values {
              items.push(value)
            }
            EvaluationSucceeded(arguments[0])
          }
        }
      }
    "insert" =>
      if arguments.length() != 2 {
        invalid_collection_arity("List", name, 2, arguments.length(), span)
      } else {
        match collection_index(arguments[0], items.length() + 1, false, span) {
          CollectionIndexFailed(issue) => EvaluationFailed(issue)
          CollectionIndexSucceeded(index) => {
            items.push(arguments[1])
            for position = items.length() - 1
                position > index
                position = position - 1 {
              items[position] = items[position - 1]
            }
            items[index] = arguments[1]
            EvaluationSucceeded(arguments[1])
          }
        }
      }
    "removeAt" =>
      if arguments.length() != 1 {
        invalid_collection_arity("List", name, 1, arguments.length(), span)
      } else {
        match collection_index(arguments[0], items.length(), false, span) {
          CollectionIndexFailed(issue) => EvaluationFailed(issue)
          CollectionIndexSucceeded(index) => {
            let removed = items[index]
            for position = index
                position + 1 < items.length()
                position = position + 1 {
              items[position] = items[position + 1]
            }
            ignore(items.pop())
            EvaluationSucceeded(removed)
          }
        }
      }
    "contains" =>
      if arguments.length() != 1 {
        invalid_collection_arity("List", name, 1, arguments.length(), span)
      } else {
        let mut found = false
        for item in items {
          if item == arguments[0] {
            found = true
          }
        }
        EvaluationSucceeded(Value::bool(found))
      }
    "indexOf" =>
      if arguments.length() != 1 {
        invalid_collection_arity("List", name, 1, arguments.length(), span)
      } else {
        let mut found = -1
        for index = 0; index < items.length(); index = index + 1 {
          if found == -1 && items[index] == arguments[0] {
            found = index
          }
        }
        EvaluationSucceeded(Value::number(found.to_double()))
      }
    "remove" =>
      if arguments.length() != 1 {
        invalid_collection_arity("List", name, 1, arguments.length(), span)
      } else {
        let mut found = -1
        for index = 0; index < items.length(); index = index + 1 {
          if found == -1 && items[index] == arguments[0] {
            found = index
          }
        }
        if found == -1 {
          EvaluationSucceeded(Value::null())
        } else {
          let removed = items[found]
          for position = found
              position + 1 < items.length()
              position = position + 1 {
            items[position] = items[position + 1]
          }
          ignore(items.pop())
          EvaluationSucceeded(removed)
        }
      }
    "swap" =>
      if arguments.length() != 2 {
        invalid_collection_arity("List", name, 2, arguments.length(), span)
      } else {
        let left = match
          collection_index(
            arguments[0],
            items.length(),
            false,
            span,
            label="Index 0",
          ) {
          CollectionIndexFailed(issue) => return EvaluationFailed(issue)
          CollectionIndexSucceeded(index) => index
        }
        let right = match
          collection_index(
            arguments[1],
            items.length(),
            false,
            span,
            label="Index 1",
          ) {
          CollectionIndexFailed(issue) => return EvaluationFailed(issue)
          CollectionIndexSucceeded(index) => index
        }
        let temporary = items[left]
        items[left] = items[right]
        items[right] = temporary
        EvaluationSucceeded(Value::null())
      }
    "sort" => {
      if arguments.length() > 1 {
        return invalid_collection_arity(
          "List",
          name,
          1,
          arguments.length(),
          span,
        )
      }
      let comparer = if arguments.length() == 0 {
        None
      } else {
        match arguments[0] {
          FunctionValue(identifier) => Some(identifier)
          _ => return invalid_function_argument("List", name, span)
        }
      }
      let ranges = [(0, items.length() - 1)]
      while ranges.pop() is Some((low, high)) {
        if low >= high {
          continue
        }
        if high >= items.length() {
          return evaluation_error(
            InvalidOperand,
            "List changed length while sorting",
            span,
          )
        }
        let pivot = items[high]
        let mut position = low
        for index = low; index < high; index = index + 1 {
          let comparison = match comparer {
            Some(function_identifier) =>
              invoke_function(
                function_identifier,
                [items[index], pivot],
                span,
                context,
              )
            None => compare_list_elements(items[index], pivot, span, context)
          }
          match comparison {
            EvaluationFailed(issue) => return EvaluationFailed(issue)
            EvaluationSucceeded(before) => {
              if high >= items.length() {
                return evaluation_error(
                  InvalidOperand,
                  "List changed length while sorting",
                  span,
                )
              }
              if before.is_truthy() {
                let previous = items[position]
                items[position] = items[index]
                items[index] = previous
                position = position + 1
              }
            }
          }
        }
        let previous = items[position]
        items[position] = items[high]
        items[high] = previous
        ranges.push((position + 1, high))
        ranges.push((low, position - 1))
      }
      EvaluationSucceeded(Value::list(identifier))
    }
    "clear" =>
      if arguments.length() != 0 {
        invalid_collection_arity("List", name, 0, arguments.length(), span)
      } else {
        while items.length() > 0 {
          ignore(items.pop())
        }
        EvaluationSucceeded(Value::null())
      }
    _ =>
      invoke_sequence_operation(
        Value::list(identifier),
        name,
        arguments,
        span,
        context,
      )
  }
}

///|
fn invoke_map_method(
  identifier : Int32,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if identifier < 0 || identifier >= context.maps.length() {
    return evaluation_error(InvalidOperand, "map is not available", span)
  }
  let entries = context.maps[identifier].entries
  if name == "addCore_" {
    if arguments.length() != 2 {
      return invalid_collection_arity("Map", name, 2, arguments.length(), span)
    }
    if !is_valid_map_key(arguments[0]) {
      return evaluation_error(InvalidOperand, "Key must be a value type.", span)
    }
    ignore(context.set_map_entry(identifier, arguments[0], arguments[1]))
    return EvaluationSucceeded(Value::map(identifier))
  }
  if name == "keyIteratorValue_" || name == "valueIteratorValue_" {
    let values = entries.map(fn(entry) {
      if name == "keyIteratorValue_" {
        entry.key
      } else {
        entry.value
      }
    })
    return sparse_indexed_iterator(
      "Map", values, "iteratorValue", arguments, span,
    )
  }
  if name == "iterate" || name == "iteratorValue" {
    if arguments.length() != 1 {
      return invalid_collection_arity("Map", name, 1, arguments.length(), span)
    }
    if name == "iterate" && entries.is_empty() {
      return EvaluationSucceeded(Value::bool(false))
    }
    if name == "iteratorValue" {
      let raw = match arguments[0] {
        NumberValue(number) => {
          let index = number.to_int()
          if index.to_double() != number {
            return evaluation_error(
              InvalidOperand,
              "Iterator must be an integer.",
              span,
            )
          }
          index
        }
        _ =>
          return evaluation_error(
            InvalidOperand,
            "Iterator must be a number.",
            span,
          )
      }
      if raw < 0 || raw % 2 != 0 || raw / 2 >= entries.length() {
        return evaluation_error(
          IndexOutOfBounds,
          "Iterator out of bounds.",
          span,
        )
      }
      let index = raw / 2
      return EvaluationSucceeded(
        context.new_map_entry(entries[index].key, entries[index].value),
      )
    }
    let next = match arguments[0] {
      NullValue => 0
      NumberValue(number) => {
        let current = number.to_int()
        if current.to_double() != number {
          return evaluation_error(
            InvalidOperand,
            "Iterator must be an integer.",
            span,
          )
        }
        if current < 0 {
          return EvaluationSucceeded(Value::bool(false))
        }
        (current / 2 + 1) * 2
      }
      _ =>
        return evaluation_error(
          InvalidOperand,
          "Iterator must be a number.",
          span,
        )
    }
    return if next / 2 >= entries.length() {
      EvaluationSucceeded(Value::bool(false))
    } else {
      EvaluationSucceeded(Value::number(next.to_double()))
    }
  }
  match name {
    "containsKey" =>
      if arguments.length() != 1 {
        invalid_collection_arity("Map", name, 1, arguments.length(), span)
      } else if !is_valid_map_key(arguments[0]) {
        invalid_map_key(arguments[0], span)
      } else {
        let found = match find_map_key(entries, arguments[0]) {
          Some(_) => true
          None => false
        }
        EvaluationSucceeded(Value::bool(found))
      }
    "remove" =>
      if arguments.length() != 1 {
        invalid_collection_arity("Map", name, 1, arguments.length(), span)
      } else if !is_valid_map_key(arguments[0]) {
        invalid_map_key(arguments[0], span)
      } else {
        match find_map_key(entries, arguments[0]) {
          None => EvaluationSucceeded(Value::null())
          Some(index) => {
            let removed = entries[index].value
            for position = index
                position + 1 < entries.length()
                position = position + 1 {
              entries[position] = entries[position + 1]
            }
            ignore(entries.pop())
            EvaluationSucceeded(removed)
          }
        }
      }
    "clear" =>
      if arguments.length() != 0 {
        invalid_collection_arity("Map", name, 0, arguments.length(), span)
      } else {
        while entries.length() > 0 {
          ignore(entries.pop())
        }
        EvaluationSucceeded(Value::null())
      }
    _ =>
      invoke_sequence_operation(
        Value::map(identifier),
        name,
        arguments,
        span,
        context,
      )
  }
}

///|
fn core_protocol_closure(
  source : String,
  environment : Environment,
  context : RuntimeContext,
) -> Int32 {
  let (parameters, body) = match parse_expression(source) {
    ExpressionParsed(FunctionLiteral(parameters, body, _)) => (parameters, body)
    _ => abort("invalid internal sequence protocol function")
  }
  let identifier = context.closures.length()
  context.closures.push({
    parameters,
    body,
    environment: environment.capture(),
    source_name: context.current_source,
    callable: "Fn.call",
    alive: true,
  })
  identifier
}

///|
fn new_core_sequence_protocol(
  class_value : CoreClass,
  arguments : Array[Value],
  context : RuntimeContext,
) -> Value {
  let environment = Environment::new()
  ignore(environment.bind("source", arguments[0]))
  if arguments.length() == 2 {
    ignore(environment.bind("callback", arguments[1]))
    ignore(environment.bind("limit", arguments[1]))
  }
  ignore(environment.bind("taken", Value::number(0.0)))
  let iterate_source = match class_value {
    SkipSequenceClass =>
      "Fn.new { |iterator|\n" +
      "if (iterator) return source.iterate(iterator)\n" +
      "var next = source.iterate(iterator)\nvar remaining = limit\n" +
      "while (remaining > 0 && next) {\nnext = source.iterate(next)\nremaining = remaining - 1\n}\nreturn next\n}"
    TakeSequenceClass =>
      "Fn.new { |iterator|\n" +
      "if (!iterator) taken = 1 else taken = taken + 1\n" +
      "return taken > limit ? null : source.iterate(iterator)\n}"
    WhereSequenceClass =>
      "Fn.new { |iterator|\n" +
      "while (iterator = source.iterate(iterator)) {\n" +
      "if (callback.call(source.iteratorValue(iterator))) return iterator\n}\nreturn iterator\n}"
    StringByteSequenceClass =>
      "Fn.new { |iterator| source.iterateByte_(iterator) }"
    _ => "Fn.new { |iterator| source.iterate(iterator) }"
  }
  let value_source = match class_value {
    MapSequenceClass =>
      "Fn.new { |iterator| callback.call(source.iteratorValue(iterator)) }"
    MapKeySequenceClass =>
      "Fn.new { |iterator| source.keyIteratorValue_(iterator) }"
    MapValueSequenceClass =>
      "Fn.new { |iterator| source.valueIteratorValue_(iterator) }"
    StringByteSequenceClass => "Fn.new { |iterator| source.byteAt_(iterator) }"
    StringCodePointSequenceClass =>
      "Fn.new { |iterator| source.codePointAt_(iterator) }"
    _ => "Fn.new { |iterator| source.iteratorValue(iterator) }"
  }
  let iterate_function = core_protocol_closure(
    iterate_source, environment, context,
  )
  let value_function = core_protocol_closure(value_source, environment, context)
  let count_function = match class_value {
    StringByteSequenceClass =>
      Some(
        core_protocol_closure(
          "Fn.new { source.byteCount_ }", environment, context,
        ),
      )
    StringCodePointSequenceClass =>
      Some(
        core_protocol_closure("Fn.new { source.count }", environment, context),
      )
    _ => None
  }
  context.new_sequence_kind(
    SequenceCoreProtocol(
      class_value, iterate_function, value_function, count_function,
    ),
  )
}

///|
fn invoke_core_class_method(
  class_value : CoreClass,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if name == "new" &&
    (
      class_value == MapSequenceClass ||
      class_value == WhereSequenceClass ||
      class_value == SkipSequenceClass ||
      class_value == TakeSequenceClass ||
      class_value == MapKeySequenceClass ||
      class_value == MapValueSequenceClass ||
      class_value == StringByteSequenceClass ||
      class_value == StringCodePointSequenceClass
    ) {
    let arity = if class_value == MapSequenceClass ||
      class_value == WhereSequenceClass ||
      class_value == SkipSequenceClass ||
      class_value == TakeSequenceClass {
      2
    } else {
      1
    }
    if arguments.length() != arity {
      return invalid_collection_arity(
        class_value.name(),
        name,
        arity,
        arguments.length(),
        span,
      )
    }
    return EvaluationSucceeded(
      new_core_sequence_protocol(class_value, arguments, context),
    )
  }
  match (class_value, name) {
    (ObjectClass, "same") =>
      if arguments.length() != 2 {
        invalid_collection_arity("Object", name, 2, arguments.length(), span)
      } else {
        EvaluationSucceeded(
          Value::bool(runtime_values_equal(arguments[0], arguments[1])),
        )
      }
    (FiberClass, "new") =>
      if arguments.length() != 1 {
        invalid_collection_arity("Fiber", name, 1, arguments.length(), span)
      } else {
        match arguments[0] {
          FunctionValue(identifier) =>
            if identifier < 0 || identifier >= context.closures.length() {
              evaluation_error(
                InvalidOperand,
                "Fiber.new function is not available",
                span,
              )
            } else if context.closures[identifier].parameters.length() > 1 {
              evaluation_error(
                InvalidArity,
                "Function cannot take more than one parameter.",
                span,
              )
            } else {
              EvaluationSucceeded(context.new_fiber(identifier))
            }
          _ =>
            evaluation_error(
              InvalidOperand,
              "Argument must be a function.",
              span,
            )
        }
      }
    (FiberClass, "abort") =>
      if arguments.length() != 1 {
        invalid_collection_arity("Fiber", name, 1, arguments.length(), span)
      } else {
        match arguments[0] {
          NullValue => EvaluationSucceeded(Value::null())
          value => {
            let message = fiber_abort_message(value)
            context.script_abort = Some(value)
            evaluation_error(FiberAborted, message, span)
          }
        }
      }
    (FiberClass, "yield") | (FiberClass, "suspend") => {
      if name == "suspend" {
        context.vm_suspended = true
      }
      context.terminate_main = true
      EvaluationSucceeded(Value::null())
    }
    (FnClass, "new") =>
      if arguments.length() != 1 {
        invalid_collection_arity("Fn", name, 1, arguments.length(), span)
      } else {
        match arguments[0] {
          FunctionValue(_) => EvaluationSucceeded(arguments[0])
          _ =>
            evaluation_error(
              InvalidOperand,
              "Argument must be a function.",
              span,
            )
        }
      }
    (ListClass, "new") =>
      if arguments.length() != 0 {
        invalid_collection_arity("List", name, 0, arguments.length(), span)
      } else {
        EvaluationSucceeded(context.new_list([]))
      }
    (ListClass, "filled") =>
      if arguments.length() != 2 {
        invalid_collection_arity("List", name, 2, arguments.length(), span)
      } else {
        match non_negative_count(arguments[0]) {
          None =>
            evaluation_error(
              InvalidOperand,
              match arguments[0] {
                NumberValue(number) =>
                  if number.floor() != number {
                    "Size must be an integer."
                  } else if number < 0.0 {
                    "Size cannot be negative."
                  } else {
                    "Size is too large."
                  }
                _ => "Size must be a number."
              },
              span,
            )
          Some(count) => {
            let values : Array[Value] = []
            for index = 0; index < count; index = index + 1 {
              values.push(arguments[1])
            }
            EvaluationSucceeded(context.new_list(values))
          }
        }
      }
    (MapClass, "new") =>
      if arguments.length() != 0 {
        invalid_collection_arity("Map", name, 0, arguments.length(), span)
      } else {
        EvaluationSucceeded(context.new_map())
      }
    (MapEntryClass, "new") =>
      if arguments.length() != 2 {
        invalid_collection_arity("MapEntry", name, 2, arguments.length(), span)
      } else {
        EvaluationSucceeded(context.new_map_entry(arguments[0], arguments[1]))
      }
    (ClassAttributesClass, "new") => {
      let identifier = ensure_core_helper_class(ClassAttributesClass, context).unwrap()
      construct_instance(identifier, name, arguments, span, context)
    }
    (NumClass, "fromString") =>
      if arguments.length() != 1 {
        invalid_collection_arity("Num", name, 1, arguments.length(), span)
      } else {
        match string_bytes_of(arguments[0]) {
          Some(bytes) =>
            match parse_wren_number_text(bytes) {
              NumberTextParsed(number) =>
                EvaluationSucceeded(Value::number(number))
              NumberTextInvalid => EvaluationSucceeded(Value::null())
              NumberTextOutOfRange =>
                evaluation_error(
                  InvalidNumber,
                  "Number literal is too large.",
                  span,
                )
            }
          None =>
            evaluation_error(InvalidOperand, "Argument must be a string.", span)
        }
      }
    (StringClass, "fromCodePoint") =>
      if arguments.length() != 1 {
        invalid_collection_arity("String", name, 1, arguments.length(), span)
      } else {
        match arguments[0] {
          NumberValue(number) =>
            if number.floor() != number {
              evaluation_error(
                InvalidOperand,
                "Code point must be an integer.",
                span,
              )
            } else if number < 0.0 {
              evaluation_error(
                InvalidOperand,
                "Code point cannot be negative.",
                span,
              )
            } else if number > 1114111.0 {
              evaluation_error(
                InvalidOperand,
                "Code point cannot be greater than 0x10ffff.",
                span,
              )
            } else {
              EvaluationSucceeded(
                string_value_from_bytes(
                  string_bytes_from_code_point(number.to_int()),
                ),
              )
            }
          _ =>
            evaluation_error(
              InvalidOperand,
              "Code point must be a number.",
              span,
            )
        }
      }
    (StringClass, "fromByte") =>
      if arguments.length() != 1 {
        invalid_collection_arity("String", name, 1, arguments.length(), span)
      } else {
        match arguments[0] {
          NumberValue(number) =>
            if number.floor() != number {
              evaluation_error(InvalidOperand, "Byte must be an integer.", span)
            } else if number < 0.0 {
              evaluation_error(InvalidOperand, "Byte cannot be negative.", span)
            } else if number > 255.0 {
              evaluation_error(
                InvalidOperand,
                "Byte cannot be greater than 0xff.",
                span,
              )
            } else if number <= 127.0 {
              EvaluationSucceeded(
                Value::string(number.to_int().unsafe_to_char().to_string()),
              )
            } else {
              EvaluationSucceeded(Value::raw_string([number.to_int()]))
            }
          _ => evaluation_error(InvalidOperand, "Byte must be a number.", span)
        }
      }
    _ =>
      evaluation_error(
        UndefinedMethod,
        "\{value_dispatch_name(Value::core_class(class_value), context)} does not implement '\{call_signature(name, arguments.length())}'.",
        span,
      )
  }
}

///|
fn number_argument(value : Value) -> Double? {
  match value {
    NumberValue(number) => Some(number)
    _ => None
  }
}

///|
fn invoke_number_method(
  number : Double,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
) -> EvaluationResult {
  if name != "atan" &&
    name != "min" &&
    name != "max" &&
    name != "pow" &&
    name != "clamp" {
    return evaluation_error(
      UndefinedMethod,
      "Num does not implement '\{call_signature(name, arguments.length())}'.",
      span,
    )
  }
  let expected = if name == "clamp" { 2 } else { 1 }
  if arguments.length() != expected {
    return invalid_collection_arity(
      "Num",
      name,
      expected,
      arguments.length(),
      span,
    )
  }
  let first = match number_argument(arguments[0]) {
    Some(value) => value
    None =>
      return evaluation_error(
        InvalidOperand,
        "\{if name == "pow" { "Power value" } else if name == "atan" { "x value" } else if name == "clamp" { "Min value" } else { "Other value" }} must be a number.",
        span,
      )
  }
  match name {
    "atan" => EvaluationSucceeded(Value::number(@math.atan2(number, first)))
    "min" =>
      EvaluationSucceeded(
        Value::number(if number <= first { number } else { first }),
      )
    "max" =>
      EvaluationSucceeded(
        Value::number(if number > first { number } else { first }),
      )
    "pow" => EvaluationSucceeded(Value::number(@math.pow(number, first)))
    "clamp" => {
      let maximum = match number_argument(arguments[1]) {
        Some(value) => value
        None =>
          return evaluation_error(
            InvalidOperand,
            "Max value must be a number.",
            span,
          )
      }
      EvaluationSucceeded(
        Value::number(
          if number < first {
            first
          } else if number > maximum {
            maximum
          } else {
            number
          },
        ),
      )
    }
    _ =>
      evaluation_error(
        UndefinedMethod,
        "Num does not implement '\{call_signature(name, arguments.length())}'.",
        span,
      )
  }
}

///|
fn RuntimeContext::write_output(
  self : RuntimeContext,
  text : String,
  newline : Bool,
) -> Bool {
  let characters : Array[Char] = []
  for character in text.to_array() {
    if character.to_int() == 0 {
      break
    }
    characters.push(character)
  }
  let visible = String::from_array(characters)
  if self.output_characters + visible.length() > self.max_output_characters {
    return false
  }
  self.output_characters = self.output_characters + visible.length()
  if self.output_line_open {
    let index = self.output.length() - 1
    self.output[index] = self.output[index] + visible
  } else {
    self.output.push(visible)
  }
  self.output_line_open = !newline
  true
}

///|
fn invoke_method(
  receiver : Value,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if context.vm_suspended {
    return EvaluationSucceeded(Value::null())
  }
  match receiver {
    SystemValue =>
      if name == "writeString_" {
        if arguments.length() != 1 {
          invalid_collection_arity("System", name, 1, arguments.length(), span)
        } else if string_bytes_of(arguments[0]) is Some(bytes) {
          if context.write_output(string_display_from_bytes(bytes), false) {
            EvaluationSucceeded(arguments[0])
          } else {
            evaluation_error(
              ExecutionLimit,
              "captured output limit exceeded",
              span,
            )
          }
        } else {
          evaluation_error(InvalidOperand, "Argument must be a string.", span)
        }
      } else if name == "print" || name == "write" || name == "writeObject_" {
        if arguments.length() == 0 {
          if name != "print" {
            invalid_collection_arity(
              "System",
              name,
              1,
              arguments.length(),
              span,
            )
          } else if context.write_output("", true) {
            EvaluationSucceeded(Value::null())
          } else {
            evaluation_error(
              ExecutionLimit,
              "captured output limit exceeded",
              span,
            )
          }
        } else if arguments.length() == 1 {
          let value = arguments[0]
          if context.write_output(
              runtime_value_to_text(value, context, 0),
              name == "print",
            ) {
            EvaluationSucceeded(
              if name == "writeObject_" {
                Value::null()
              } else {
                value
              },
            )
          } else {
            evaluation_error(
              ExecutionLimit,
              "captured output limit exceeded",
              span,
            )
          }
        } else {
          invalid_collection_arity("System", name, 1, arguments.length(), span)
        }
      } else if name == "printAll" || name == "writeAll" {
        if arguments.length() != 1 {
          return invalid_collection_arity(
            "System",
            name,
            1,
            arguments.length(),
            span,
          )
        }
        let iterable = arguments[0]
        for iterator = Value::null() {
          match advance_iterable(iterable, iterator, span, context) {
            IteratorAdvanceFailed(issue) => return EvaluationFailed(issue)
            IteratorComplete => break
            IteratorAdvanced(next, value) => {
              if !context.write_output(
                  runtime_value_to_text(value, context, 0),
                  false,
                ) {
                return evaluation_error(
                  ExecutionLimit,
                  "captured output limit exceeded",
                  span,
                )
              }
              continue next
            }
          }
        }
        if name == "printAll" {
          ignore(context.write_output("", true))
        }
        EvaluationSucceeded(Value::null())
      } else if name == "gc" {
        if arguments.length() != 0 {
          invalid_collection_arity("System", name, 0, arguments.length(), span)
        } else {
          context.gc_requested = true
          EvaluationSucceeded(Value::null())
        }
      } else {
        evaluation_error(
          UndefinedMethod,
          "System metaclass does not implement '\{call_signature(name, arguments.length())}'.",
          span,
        )
      }
    FunctionValue(identifier) =>
      if name == "call" {
        invoke_function(identifier, arguments, span, context)
      } else {
        evaluation_error(
          UndefinedMethod,
          "Fn does not implement '\{call_signature(name, arguments.length())}'.",
          span,
        )
      }
    FiberValue(identifier) =>
      invoke_fiber_method(identifier, name, arguments, span, context)
    NumberValue(number) => invoke_number_method(number, name, arguments, span)
    StringValue(text) =>
      invoke_string_method(text, name, arguments, span, context)
    RawStringValue(bytes) =>
      invoke_raw_string_method(bytes, name, arguments, span, context)
    ListValue(identifier) =>
      invoke_list_method(identifier, name, arguments, span, context)
    MapValue(identifier) =>
      invoke_map_method(identifier, name, arguments, span, context)
    SequenceValue(identifier) =>
      invoke_sequence_method(identifier, name, arguments, span, context)
    RangeValue(from, to, inclusive) =>
      invoke_range_method(from, to, inclusive, name, arguments, span, context)
    CoreClassValue(class_value) =>
      invoke_core_class_method(class_value, name, arguments, span, context)
    ClassValue(identifier) =>
      match
        find_method_in_class(
          context,
          identifier,
          name,
          arguments.length(),
          false,
          false,
          true,
        ) {
        Some(resolved) =>
          invoke_static_method(identifier, resolved, arguments, span, context)
        None => construct_instance(identifier, name, arguments, span, context)
      }
    InstanceValue(identifier) =>
      invoke_instance_method(identifier, name, arguments, span, context)
    SuperValue(superclass, instance_identifier, _, _) =>
      match
        find_method_in_class(
          context,
          superclass,
          name,
          arguments.length(),
          false,
          false,
          false,
        ) {
        Some(resolved) =>
          invoke_user_method(
            instance_identifier, resolved, arguments, span, context,
          )
        None =>
          evaluation_error(
            UndefinedMethod,
            "superclass does not implement method '\{name}' with \{arguments.length()} arguments",
            span,
          )
      }
    SuperClassValue(superclass, receiver_class) =>
      match
        find_method_in_class(
          context,
          superclass,
          name,
          arguments.length(),
          false,
          false,
          true,
        ) {
        Some(resolved) =>
          invoke_static_method(
            receiver_class, resolved, arguments, span, context,
          )
        None =>
          evaluation_error(
            UndefinedMethod,
            "Class does not implement '\{name}(\{Array::make(arguments.length(), "_").join(",")})'.",
            span,
          )
      }
    value =>
      evaluation_error(
        UndefinedMethod,
        "\{value_dispatch_name(value, context)} does not implement '\{call_signature(name, arguments.length())}'.",
        span,
      )
  }
}

///|
fn read_sequence_property(
  receiver : Value,
  name : String,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if name == "toString" {
    return EvaluationSucceeded(
      Value::string(runtime_value_to_text(receiver, context, 0)),
    )
  }
  if name != "count" && name != "isEmpty" && name != "toList" {
    return evaluation_error(
      UndefinedMethod,
      "\{value_dispatch_name(receiver, context)} does not implement '\{name}'.",
      span,
    )
  }
  if name == "isEmpty" {
    return match
      invoke_method(receiver, "iterate", [Value::null()], span, context) {
      EvaluationFailed(issue) => EvaluationFailed(issue)
      EvaluationSucceeded(token) =>
        EvaluationSucceeded(Value::bool(!token.is_truthy()))
    }
  }
  match collect_iterable_values(receiver, span, context) {
    ValueCollectionFailed(issue) => EvaluationFailed(issue)
    ValuesCollected(values) =>
      if name == "count" {
        EvaluationSucceeded(Value::number(values.length().to_double()))
      } else {
        EvaluationSucceeded(context.new_list(values))
      }
  }
}

///|
fn read_core_class_property(
  class_value : CoreClass,
  name : String,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if name == "attributes" {
    return EvaluationSucceeded(Value::null())
  }
  if name == "name" || name == "toString" {
    return EvaluationSucceeded(Value::string(class_value.name()))
  }
  if name == "supertype" {
    return if class_value == ObjectClass {
      EvaluationSucceeded(Value::null())
    } else if class_value == ListClass ||
      class_value == MapClass ||
      class_value == MapKeySequenceClass ||
      class_value == MapValueSequenceClass ||
      class_value == MapSequenceClass ||
      class_value == WhereSequenceClass ||
      class_value == SkipSequenceClass ||
      class_value == TakeSequenceClass ||
      class_value == RangeClass ||
      class_value == StringClass ||
      class_value == StringByteSequenceClass ||
      class_value == StringCodePointSequenceClass {
      EvaluationSucceeded(Value::core_class(SequenceClass))
    } else {
      EvaluationSucceeded(Value::core_class(ObjectClass))
    }
  }
  if class_value == FiberClass && name == "current" {
    return EvaluationSucceeded(Value::fiber(context.current_fiber))
  }
  if class_value == NumClass {
    return match name {
      "infinity" => EvaluationSucceeded(Value::number(@double.infinity))
      "nan" => EvaluationSucceeded(Value::number(@double.not_a_number))
      "pi" => EvaluationSucceeded(Value::number(@math.PI))
      "tau" => EvaluationSucceeded(Value::number(@math.PI * 2.0))
      "largest" => EvaluationSucceeded(Value::number(1.7976931348623157e308))
      "smallest" => EvaluationSucceeded(Value::number(2.2250738585072014e-308))
      "maxSafeInteger" => EvaluationSucceeded(Value::number(9007199254740991.0))
      "minSafeInteger" =>
        EvaluationSucceeded(Value::number(-9007199254740991.0))
      _ =>
        evaluation_error(
          UndefinedMethod,
          "Num metaclass does not implement '\{name}'.",
          span,
        )
    }
  }
  evaluation_error(
    UndefinedMethod,
    "\{value_dispatch_name(Value::core_class(class_value), context)} does not implement '\{name}'.",
    span,
  )
}

///|
fn wren_round(number : Double) -> Double {
  if number == 0.0 || number.is_nan() || number.is_inf() {
    return number
  }
  let magnitude = number.abs()
  let integer = magnitude.floor()
  // Comparing the fractional part avoids rounding an input just below 0.5
  // up to 1 through an intermediate addition of 0.5.
  let rounded = if magnitude - integer >= 0.5 { integer + 1.0 } else { integer }
  if number < 0.0 {
    -rounded
  } else {
    rounded
  }
}

///|
fn read_number_property(
  number : Double,
  name : String,
  span : SourceSpan,
) -> EvaluationResult {
  let truncated = if number < 0.0 { number.ceil() } else { number.floor() }
  match name {
    "abs" => EvaluationSucceeded(Value::number(number.abs()))
    "acos" => EvaluationSucceeded(Value::number(@math.acos(number)))
    "asin" => EvaluationSucceeded(Value::number(@math.asin(number)))
    "atan" => EvaluationSucceeded(Value::number(@math.atan(number)))
    "cbrt" => EvaluationSucceeded(Value::number(@math.cbrt(number)))
    "ceil" => EvaluationSucceeded(Value::number(number.ceil()))
    "cos" => EvaluationSucceeded(Value::number(@math.cos(number)))
    "exp" => EvaluationSucceeded(Value::number(@math.exp(number)))
    "floor" => EvaluationSucceeded(Value::number(number.floor()))
    "fraction" => {
      let fraction = number - truncated
      EvaluationSucceeded(
        Value::number(
          if fraction == 0.0 && number.reinterpret_as_uint64() >> 63 == 1UL {
            0x8000_0000_0000_0000UL.reinterpret_as_double()
          } else {
            fraction
          },
        ),
      )
    }
    "isInfinity" => EvaluationSucceeded(Value::bool(number.is_inf()))
    "isInteger" =>
      EvaluationSucceeded(
        Value::bool(!number.is_nan() && !number.is_inf() && truncated == number),
      )
    "isNan" => EvaluationSucceeded(Value::bool(number.is_nan()))
    "log" => EvaluationSucceeded(Value::number(@math.ln(number)))
    "log2" => EvaluationSucceeded(Value::number(@math.log2(number)))
    "round" => EvaluationSucceeded(Value::number(wren_round(number)))
    "sign" =>
      EvaluationSucceeded(
        Value::number(
          if number > 0.0 {
            1.0
          } else if number < 0.0 {
            -1.0
          } else {
            0.0
          },
        ),
      )
    "sin" => EvaluationSucceeded(Value::number(@math.sin(number)))
    "sqrt" => EvaluationSucceeded(Value::number(number.sqrt()))
    "tan" => EvaluationSucceeded(Value::number(@math.tan(number)))
    "truncate" => EvaluationSucceeded(Value::number(truncated))
    "toString" =>
      EvaluationSucceeded(Value::string(Value::number(number).to_text()))
    "type" => EvaluationSucceeded(Value::core_class(NumClass))
    _ =>
      evaluation_error(
        UndefinedMethod,
        "Num does not implement '\{name}'.",
        span,
      )
  }
}

///|
fn synchronous_display_value(
  value : Value,
  span : SourceSpan,
  context : RuntimeContext,
  ancestors : Array[Value],
) -> EvaluationResult {
  if value is StringValue(_) || value is RawStringValue(_) {
    return EvaluationSucceeded(value)
  }
  if value is InstanceValue(_) || value is ClassValue(_) {
    return read_property(value, "toString", span, context)
  }
  for ancestor in ancestors {
    if ancestor == value {
      return EvaluationSucceeded(
        Value::string(if value is ListValue(_) { "[...]" } else { "{...}" }),
      )
    }
  }
  let parts : Array[Value] = []
  match value {
    ListValue(identifier) => {
      parts.push(Value::string("["))
      for item in context.lists[identifier].items {
        if parts.length() > 1 {
          parts.push(Value::string(", "))
        }
        parts.push(item)
      }
      parts.push(Value::string("]"))
    }
    MapValue(identifier) => {
      parts.push(Value::string("{"))
      for item in context.maps[identifier].entries {
        if parts.length() > 1 {
          parts.push(Value::string(", "))
        }
        parts.push(item.key)
        parts.push(Value::string(": "))
        parts.push(item.value)
      }
      parts.push(Value::string("}"))
    }
    MapEntryValue(identifier) => {
      parts.push(context.map_entries[identifier].key)
      parts.push(Value::string(":"))
      parts.push(context.map_entries[identifier].value)
    }
    _ =>
      return EvaluationSucceeded(
        Value::string(runtime_value_to_text(value, context, 0)),
      )
  }
  let path = ancestors.copy()
  path.push(value)
  let mut result = Value::string("")
  for part in parts {
    let formatted = match synchronous_display_value(part, span, context, path) {
      EvaluationFailed(issue) => return EvaluationFailed(issue)
      EvaluationSucceeded(formatted) => formatted
    }
    result = match
      evaluate_binary_values(Add, result, formatted, span, context) {
      EvaluationFailed(issue) => return EvaluationFailed(issue)
      EvaluationSucceeded(joined) => joined
    }
  }
  EvaluationSucceeded(result)
}

///|
fn read_class_metadata(
  identifier : Int32,
  name : String,
  owner : String,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  let definition = context.classes[identifier]
  let value = match name {
    "name" | "toString" => Value::string(definition.name)
    "attributes" => definition.attributes
    "type" =>
      match definition.builtin_core {
        Some(class_value) =>
          Value::meta_class(class_value.name() + " metaclass")
        None => UserMetaClassValue(identifier)
      }
    "supertype" =>
      match definition.superclass {
        Some(parent) =>
          match context.classes[parent].builtin_core {
            Some(SystemClass) => Value::system()
            Some(class_value) => Value::core_class(class_value)
            None => Value::class_value(parent)
          }
        None =>
          Value::core_class(
            if definition.inherits_sequence {
              SequenceClass
            } else {
              ObjectClass
            },
          )
      }
    _ =>
      return evaluation_error(
        UndefinedMethod,
        "\{owner} does not implement '\{name}'.",
        span,
      )
  }
  EvaluationSucceeded(value)
}

///|
fn read_property(
  receiver : Value,
  name : String,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  match receiver {
    InstanceValue(identifier) => {
      if identifier < 0 || identifier >= context.instances.length() {
        return evaluation_error(
          UndefinedMethod,
          "instance is not available in this runtime",
          span,
        )
      }
      let class_identifier = context.instances[identifier].class_identifier
      let class_definition = context.classes[class_identifier]
      match
        find_method_in_class(
          context, class_identifier, name, 0, false, true, false,
        ) {
        Some(resolved) =>
          invoke_user_method(identifier, resolved, [], span, context)
        None =>
          if name == "toString" {
            EvaluationSucceeded(
              Value::string("instance of \{class_definition.name}"),
            )
          } else if name == "type" {
            EvaluationSucceeded(
              match class_definition.builtin_core {
                Some(class_value) => Value::core_class(class_value)
                None => Value::class_value(class_identifier)
              },
            )
          } else if class_definition.inherits_sequence {
            read_sequence_property(receiver, name, span, context)
          } else {
            evaluation_error(
              UndefinedMethod,
              "\{class_definition.name} does not implement '\{name}'.",
              span,
            )
          }
      }
    }
    SuperValue(superclass, instance_identifier, _, _) =>
      match
        find_method_in_class(context, superclass, name, 0, false, true, false) {
        Some(resolved) =>
          invoke_user_method(instance_identifier, resolved, [], span, context)
        None =>
          if name == "type" &&
            instance_identifier >= 0 &&
            instance_identifier < context.instances.length() {
            EvaluationSucceeded(
              Value::class_value(
                context.instances[instance_identifier].class_identifier,
              ),
            )
          } else if name == "toString" {
            if instance_identifier >= 0 &&
              instance_identifier < context.instances.length() {
              let class_identifier = context.instances[instance_identifier].class_identifier
              EvaluationSucceeded(
                Value::string(
                  "instance of \{context.classes[class_identifier].name}",
                ),
              )
            } else {
              evaluation_error(
                UndefinedMethod,
                "instance is not available in this runtime",
                span,
              )
            }
          } else if super_reaches_sequence(
              superclass, instance_identifier, context,
            ) {
            read_sequence_property(
              Value::instance(instance_identifier),
              name,
              span,
              context,
            )
          } else {
            evaluation_error(
              UndefinedMethod,
              "superclass does not implement getter '\{name}'",
              span,
            )
          }
      }
    ClassValue(identifier) =>
      match
        find_method_in_class(context, identifier, name, 0, false, true, true) {
        Some(resolved) =>
          invoke_static_method(identifier, resolved, [], span, context)
        None =>
          read_class_metadata(
            identifier,
            name,
            context.classes[identifier].name + " metaclass",
            span,
            context,
          )
      }
    CoreClassValue(class_value) =>
      if name == "type" {
        if class_value == ClassClass {
          EvaluationSucceeded(Value::core_class(ClassClass))
        } else {
          EvaluationSucceeded(
            Value::meta_class(class_value.name() + " metaclass"),
          )
        }
      } else {
        read_core_class_property(class_value, name, span, context)
      }
    UserMetaClassValue(identifier) =>
      if identifier < 0 || identifier >= context.classes.length() {
        evaluation_error(InvalidOperand, "metaclass is not available", span)
      } else if name == "name" || name == "toString" {
        EvaluationSucceeded(
          Value::string(context.classes[identifier].name + " metaclass"),
        )
      } else if name == "type" || name == "supertype" {
        EvaluationSucceeded(Value::core_class(ClassClass))
      } else if name == "attributes" {
        EvaluationSucceeded(Value::null())
      } else {
        evaluation_error(
          UndefinedMethod,
          "Class does not implement '\{name}'.",
          span,
        )
      }
    MetaClassValue(meta_name) =>
      if name == "name" || name == "toString" {
        EvaluationSucceeded(Value::string(meta_name))
      } else if name == "type" || name == "supertype" {
        EvaluationSucceeded(Value::core_class(ClassClass))
      } else if name == "attributes" {
        EvaluationSucceeded(Value::null())
      } else {
        evaluation_error(
          UndefinedMethod,
          "Class does not implement '\{name}'.",
          span,
        )
      }
    ClassAttributesValue(self_identifier, methods_identifier) =>
      if name == "self" {
        if self_identifier < 0 {
          EvaluationSucceeded(Value::null())
        } else {
          EvaluationSucceeded(Value::map(self_identifier))
        }
      } else if name == "methods" {
        if methods_identifier < 0 {
          EvaluationSucceeded(Value::null())
        } else {
          EvaluationSucceeded(Value::map(methods_identifier))
        }
      } else if name == "toString" {
        EvaluationSucceeded(Value::string("<class attributes>"))
      } else {
        evaluation_error(
          UndefinedMethod,
          "ClassAttributes does not implement '\{name}'.",
          span,
        )
      }
    SuperClassValue(superclass, receiver_class) =>
      match
        find_method_in_class(context, superclass, name, 0, false, true, true) {
        Some(resolved) =>
          invoke_static_method(receiver_class, resolved, [], span, context)
        None =>
          read_class_metadata(receiver_class, name, "Class", span, context)
      }
    FunctionValue(identifier) =>
      if name == "arity" {
        if identifier < 0 || identifier >= context.closures.length() {
          evaluation_error(InvalidOperand, "function is not available", span)
        } else {
          EvaluationSucceeded(
            Value::number(
              context.closures[identifier].parameters.length().to_double(),
            ),
          )
        }
      } else if name == "type" {
        EvaluationSucceeded(Value::core_class(FnClass))
      } else if name == "toString" {
        EvaluationSucceeded(Value::string("<fn>"))
      } else {
        evaluation_error(
          UndefinedMethod,
          "Fn does not implement '\{name}'.",
          span,
        )
      }
    NumberValue(number) => read_number_property(number, name, span)
    StringValue(text) =>
      match name {
        "byteCount_" =>
          EvaluationSucceeded(
            Value::number(utf8_bytes(text).length().to_double()),
          )
        "count" =>
          EvaluationSucceeded(
            Value::number(string_count_from_bytes(utf8_bytes(text)).to_double()),
          )
        "toString" => EvaluationSucceeded(receiver)
        "bytes" => {
          let values : Array[Value] = []
          for byte in utf8_bytes(text) {
            values.push(Value::number(byte.to_double()))
          }
          EvaluationSucceeded(
            context.new_sequence_kind(SequenceStringBytes(values)),
          )
        }
        "codePoints" => {
          let bytes = utf8_bytes(text)
          let (indexed, iterated) = string_code_point_views_from_bytes(bytes)
          EvaluationSucceeded(
            context.new_sequence_kind(
              SequenceStringCodePoints(indexed, iterated, bytes),
            ),
          )
        }
        "type" => EvaluationSucceeded(Value::core_class(StringClass))
        _ => read_sequence_property(receiver, name, span, context)
      }
    RawStringValue(bytes) =>
      match name {
        "byteCount_" =>
          EvaluationSucceeded(Value::number(bytes.length().to_double()))
        "count" =>
          EvaluationSucceeded(
            Value::number(string_count_from_bytes(bytes).to_double()),
          )
        "toString" => EvaluationSucceeded(receiver)
        "bytes" => {
          let values : Array[Value] = []
          for byte in bytes {
            values.push(Value::number(byte.to_double()))
          }
          EvaluationSucceeded(
            context.new_sequence_kind(SequenceStringBytes(values)),
          )
        }
        "codePoints" => {
          let (indexed, iterated) = string_code_point_views_from_bytes(bytes)
          EvaluationSucceeded(
            context.new_sequence_kind(
              SequenceStringCodePoints(indexed, iterated, bytes),
            ),
          )
        }
        "type" => EvaluationSucceeded(Value::core_class(StringClass))
        _ => read_sequence_property(receiver, name, span, context)
      }
    RangeValue(from, to, inclusive) =>
      match name {
        "toString" => EvaluationSucceeded(Value::string(receiver.to_text()))
        "from" => EvaluationSucceeded(Value::number(from))
        "to" => EvaluationSucceeded(Value::number(to))
        "min" =>
          EvaluationSucceeded(Value::number(if from < to { from } else { to }))
        "max" =>
          EvaluationSucceeded(Value::number(if from > to { from } else { to }))
        "isInclusive" => EvaluationSucceeded(Value::bool(inclusive))
        "type" => EvaluationSucceeded(Value::core_class(RangeClass))
        _ => read_sequence_property(receiver, name, span, context)
      }
    ListValue(identifier) =>
      if identifier < 0 || identifier >= context.lists.length() {
        evaluation_error(InvalidOperand, "list is not available", span)
      } else {
        match name {
          "count" =>
            EvaluationSucceeded(
              Value::number(
                context.lists[identifier].items.length().to_double(),
              ),
            )
          "toString" => synchronous_display_value(receiver, span, context, [])
          "type" => EvaluationSucceeded(Value::core_class(ListClass))
          _ => read_sequence_property(receiver, name, span, context)
        }
      }
    MapValue(identifier) =>
      if identifier < 0 || identifier >= context.maps.length() {
        evaluation_error(InvalidOperand, "map is not available", span)
      } else {
        match name {
          "count" =>
            EvaluationSucceeded(
              Value::number(
                context.maps[identifier].entries.length().to_double(),
              ),
            )
          "toString" => synchronous_display_value(receiver, span, context, [])
          "keys" =>
            EvaluationSucceeded(
              context.new_sequence_kind(
                SequenceMapView(identifier, "MapKeySequence"),
              ),
            )
          "values" =>
            EvaluationSucceeded(
              context.new_sequence_kind(
                SequenceMapView(identifier, "MapValueSequence"),
              ),
            )
          "type" => EvaluationSucceeded(Value::core_class(MapClass))
          _ => read_sequence_property(receiver, name, span, context)
        }
      }
    SequenceValue(identifier) =>
      if identifier < 0 || identifier >= context.sequences.length() {
        evaluation_error(InvalidOperand, "sequence is not available", span)
      } else if name == "count" &&
        context.sequences[identifier].kind
        is SequenceCoreProtocol(_, _, _, Some(function_identifier)) {
        invoke_function(function_identifier, [], span, context)
      } else if name == "type" {
        EvaluationSucceeded(core_class_for_value(receiver, context))
      } else {
        read_sequence_property(receiver, name, span, context)
      }
    FiberValue(identifier) =>
      if identifier < 0 || identifier >= context.fibers.length() {
        evaluation_error(InvalidFiberState, "fiber is not available", span)
      } else {
        let fiber = context.fibers[identifier]
        match name {
          "isDone" =>
            EvaluationSucceeded(
              Value::bool(fiber.state == 3 || fiber.state == 4),
            )
          "error" => EvaluationSucceeded(fiber.error)
          "type" => EvaluationSucceeded(Value::core_class(FiberClass))
          "toString" => EvaluationSucceeded(Value::string("<fiber>"))
          _ =>
            evaluation_error(
              UndefinedMethod,
              "Fiber does not implement '\{name}'.",
              span,
            )
        }
      }
    MapEntryValue(identifier) =>
      if identifier < 0 || identifier >= context.map_entries.length() {
        evaluation_error(InvalidOperand, "map entry is not available", span)
      } else {
        let entry = context.map_entries[identifier]
        match name {
          "key" => EvaluationSucceeded(entry.key)
          "value" => EvaluationSucceeded(entry.value)
          "toString" => synchronous_display_value(receiver, span, context, [])
          "type" => EvaluationSucceeded(Value::core_class(MapEntryClass))
          _ =>
            evaluation_error(
              UndefinedMethod,
              "MapEntry does not implement '\{name}'.",
              span,
            )
        }
      }
    SystemValue =>
      if name == "clock" {
        EvaluationSucceeded(
          Value::number(
            @bench.monotonic_clock_end(context.start_clock) / 1000000.0,
          ),
        )
      } else if name == "name" || name == "toString" {
        EvaluationSucceeded(Value::string("System"))
      } else if name == "type" {
        EvaluationSucceeded(Value::meta_class("System metaclass"))
      } else if name == "supertype" {
        EvaluationSucceeded(Value::core_class(ObjectClass))
      } else if name == "attributes" {
        EvaluationSucceeded(Value::null())
      } else {
        evaluation_error(
          UndefinedMethod,
          "System metaclass does not implement '\{name}'.",
          span,
        )
      }
    value =>
      if name == "toString" {
        EvaluationSucceeded(Value::string(value.to_text()))
      } else if name == "type" {
        EvaluationSucceeded(core_class_for_value(value, context))
      } else {
        evaluation_error(
          UndefinedMethod,
          "\{value.type_name()} does not implement '\{name}'.",
          span,
        )
      }
  }
}

///|
fn evaluate_expression_in(
  expression : Expr,
  environment : Environment,
  context : RuntimeContext,
) -> EvaluationResult {
  if context.vm_suspended {
    return EvaluationSucceeded(Value::null())
  }
  match expression {
    FiberCallResume(_, _, _, span)
    | FiberSequenceResume(_, _, _, _, _, _, _, _, span) =>
      evaluation_error(
        InvalidFiberState,
        "suspended call continuation escaped Fiber execution",
        span,
      )
    Literal(value, _) => EvaluationSucceeded(value)
    ListLiteral(expressions, _) => {
      let items : Array[Value] = []
      for expression in expressions {
        match evaluate_expression_in(expression, environment, context) {
          EvaluationFailed(issue) => return EvaluationFailed(issue)
          EvaluationSucceeded(value) => items.push(value)
        }
      }
      EvaluationSucceeded(context.new_list(items))
    }
    MapLiteral(expressions, _) => {
      let map = context.new_map()
      let identifier = match map {
        MapValue(identifier) => identifier
        _ => -1
      }
      for entry in expressions {
        let key = match
          evaluate_expression_in(entry.key, environment, context) {
          EvaluationFailed(issue) => return EvaluationFailed(issue)
          EvaluationSucceeded(value) => value
        }
        if !is_valid_map_key(key) {
          return invalid_map_key(key, entry.key.span())
        }
        let value = match
          evaluate_expression_in(entry.value, environment, context) {
          EvaluationFailed(issue) => return EvaluationFailed(issue)
          EvaluationSucceeded(value) => value
        }
        ignore(context.set_map_entry(identifier, key, value))
      }
      EvaluationSucceeded(map)
    }
    SubscriptGet(receiver, index, span) =>
      match evaluate_expression_in(receiver, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(receiver) =>
          match evaluate_expression_in(index, environment, context) {
            EvaluationFailed(issue) => EvaluationFailed(issue)
            EvaluationSucceeded(index) =>
              read_subscript(receiver, index, span, context)
          }
      }
    SubscriptSet(receiver, index, expression, span) =>
      match evaluate_expression_in(receiver, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(receiver) =>
          match evaluate_expression_in(index, environment, context) {
            EvaluationFailed(issue) => EvaluationFailed(issue)
            EvaluationSucceeded(index) =>
              match evaluate_expression_in(expression, environment, context) {
                EvaluationFailed(issue) => EvaluationFailed(issue)
                EvaluationSucceeded(value) =>
                  write_subscript(receiver, index, value, span, context)
              }
          }
      }
    Variable(name, span) => {
      if environment.has_method_scope() {
        match environment.get_method_local(name) {
          Some(value) => return EvaluationSucceeded(value)
          None => ()
        }
        if !starts_with_uppercase(name) {
          if environment.get("this") is Some(receiver) {
            return read_property(receiver, name, span, context)
          }
        }
      }
      let binding = if environment.has_method_scope() {
        environment.get_module_binding(name)
      } else {
        environment.get(name)
      }
      match binding {
        Some(value) => EvaluationSucceeded(value)
        None =>
          evaluation_error(
            UndefinedVariable,
            "undefined variable '\{name}'",
            span,
          )
      }
    }
    Assign(name, value, span) =>
      match evaluate_expression_in(value, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(value) => {
          if environment.has_method_scope() {
            if environment.assign_method_local(name, value) {
              return EvaluationSucceeded(value)
            }
            if !starts_with_uppercase(name) {
              if environment.get("this") is Some(receiver) {
                return invoke_method(
                  receiver,
                  name + "=",
                  [value],
                  span,
                  context,
                )
              }
            }
          }
          let assigned = if environment.has_method_scope() {
            environment.assign_module_binding(name, value)
          } else {
            environment.assign(name, value)
          }
          if assigned {
            EvaluationSucceeded(value)
          } else {
            evaluation_error(
              UndefinedVariable,
              "undefined variable '\{name}'",
              span,
            )
          }
        }
      }
    FieldGet(name, span) =>
      match environment.get("this") {
        Some(InstanceValue(identifier)) =>
          match environment.get("$class") {
            Some(ClassValue(owner_identifier)) =>
              match
                context.get_instance_field(identifier, owner_identifier, name) {
                Some(value) => EvaluationSucceeded(value)
                None =>
                  evaluation_error(
                    UndefinedVariable,
                    "instance field '\{name}' is not available",
                    span,
                  )
              }
            _ =>
              evaluation_error(
                UndefinedVariable,
                "instance field '\{name}' has no declaring class",
                span,
              )
          }
        _ =>
          evaluation_error(
            UndefinedVariable,
            "instance field '\{name}' can only be used inside a method",
            span,
          )
      }
    FieldAssign(name, expression, span) =>
      match evaluate_expression_in(expression, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(value) =>
          match environment.get("this") {
            Some(InstanceValue(identifier)) =>
              match environment.get("$class") {
                Some(ClassValue(owner_identifier)) =>
                  if context.set_instance_field(
                      identifier, owner_identifier, name, value,
                    ) {
                    EvaluationSucceeded(value)
                  } else {
                    evaluation_error(
                      UndefinedVariable,
                      "instance field '\{name}' is not available",
                      span,
                    )
                  }
                _ =>
                  evaluation_error(
                    UndefinedVariable,
                    "instance field '\{name}' has no declaring class",
                    span,
                  )
              }
            _ =>
              evaluation_error(
                UndefinedVariable,
                "instance field '\{name}' can only be assigned inside a method",
                span,
              )
          }
      }
    StaticFieldGet(name, span) =>
      match environment.get("$class") {
        Some(ClassValue(identifier)) =>
          match context.get_static_field(identifier, name) {
            Some(value) => EvaluationSucceeded(value)
            None =>
              evaluation_error(
                UndefinedVariable,
                "static field '\{name}' is not available",
                span,
              )
          }
        _ =>
          evaluation_error(
            UndefinedVariable,
            "static field '\{name}' can only be used inside a static method",
            span,
          )
      }
    StaticFieldAssign(name, expression, span) =>
      match evaluate_expression_in(expression, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(value) =>
          match environment.get("$class") {
            Some(ClassValue(identifier)) =>
              if context.set_static_field(identifier, name, value) {
                EvaluationSucceeded(value)
              } else {
                evaluation_error(
                  UndefinedVariable,
                  "static field '\{name}' is not available",
                  span,
                )
              }
            _ =>
              evaluation_error(
                UndefinedVariable,
                "static field '\{name}' can only be assigned inside a static method",
                span,
              )
          }
      }
    PropertyGet(receiver, name, span) =>
      match evaluate_expression_in(receiver, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(receiver) =>
          read_property(receiver, name, span, context)
      }
    PropertySet(receiver, name, expression, span) =>
      match evaluate_expression_in(receiver, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(receiver) =>
          match evaluate_expression_in(expression, environment, context) {
            EvaluationFailed(issue) => EvaluationFailed(issue)
            EvaluationSucceeded(value) =>
              invoke_method(receiver, name + "=", [value], span, context)
          }
      }
    MethodCall(receiver, name, arguments, span) =>
      match evaluate_expression_in(receiver, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(receiver) => {
          let values : Array[Value] = []
          for argument in arguments {
            match evaluate_expression_in(argument, environment, context) {
              EvaluationFailed(issue) => return EvaluationFailed(issue)
              EvaluationSucceeded(value) => values.push(value)
            }
          }
          invoke_method(receiver, name, values, span, context)
        }
      }
    SuperConstructorCall(arguments, span) => {
      let values : Array[Value] = []
      for argument in arguments {
        match evaluate_expression_in(argument, environment, context) {
          EvaluationFailed(issue) => return EvaluationFailed(issue)
          EvaluationSucceeded(value) => values.push(value)
        }
      }
      match environment.get("$super") {
        Some(
          SuperValue(
            superclass,
            instance_identifier,
            method_name,
            is_constructor,
          ),
        ) =>
          invoke_super_constructor(
            superclass, instance_identifier, method_name, is_constructor, values,
            span, context,
          )
        _ =>
          evaluation_error(
            UndefinedMethod,
            "super can only be used in a subclass method",
            span,
          )
      }
    }
    FunctionLiteral(parameters, body, _) => {
      let identifier = context.closures.length()
      context.closures.push({
        parameters,
        body,
        environment: environment.capture(),
        source_name: context.current_source,
        callable: "Fn.call",
        alive: true,
      })
      EvaluationSucceeded(Value::function(identifier))
    }
    Grouping(inner, _) => evaluate_expression_in(inner, environment, context)
    Unary(operator, right, span) =>
      match evaluate_expression_in(right, environment, context) {
        EvaluationSucceeded(value) =>
          evaluate_unary(operator, value, span, context)
        EvaluationFailed(issue) => EvaluationFailed(issue)
      }
    Binary(left, LogicalAnd, right, _) =>
      match evaluate_expression_in(left, environment, context) {
        EvaluationSucceeded(value) =>
          if value.is_truthy() {
            evaluate_expression_in(right, environment, context)
          } else {
            EvaluationSucceeded(value)
          }
        EvaluationFailed(issue) => EvaluationFailed(issue)
      }
    Binary(left, LogicalOr, right, _) =>
      match evaluate_expression_in(left, environment, context) {
        EvaluationSucceeded(value) =>
          if value.is_truthy() {
            EvaluationSucceeded(value)
          } else {
            evaluate_expression_in(right, environment, context)
          }
        EvaluationFailed(issue) => EvaluationFailed(issue)
      }
    Binary(left, IsType, right, span) =>
      match evaluate_expression_in(left, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(left_value) =>
          match evaluate_expression_in(right, environment, context) {
            EvaluationFailed(issue) => EvaluationFailed(issue)
            EvaluationSucceeded(right_value) =>
              evaluate_binary_values(
                IsType,
                left_value,
                right_value,
                span,
                context,
              )
          }
      }
    Binary(left, operator, right, span) =>
      match evaluate_expression_in(left, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(left_value) =>
          match evaluate_expression_in(right, environment, context) {
            EvaluationFailed(issue) => EvaluationFailed(issue)
            EvaluationSucceeded(right_value) =>
              evaluate_binary_values(
                operator, left_value, right_value, span, context,
              )
          }
      }
    Conditional(condition, then_branch, else_branch, _) =>
      match evaluate_expression_in(condition, environment, context) {
        EvaluationFailed(issue) => EvaluationFailed(issue)
        EvaluationSucceeded(value) =>
          if value.is_truthy() {
            evaluate_expression_in(then_branch, environment, context)
          } else {
            evaluate_expression_in(else_branch, environment, context)
          }
      }
  }
}

///|
fn execute_statements_in(
  statements : Array[Stmt],
  environment : Environment,
  context : RuntimeContext,
) -> StatementResult {
  let mut last = Value::null()
  for statement in statements {
    match execute_statement_in(statement, environment, context) {
      StatementCompleted(value) => last = value
      StatementReturned(value, span) => return StatementReturned(value, span)
      StatementBroken(span) => return StatementBroken(span)
      StatementContinued(span) => return StatementContinued(span)
      StatementFailed(issue) => return StatementFailed(issue)
    }
    if context.terminate_main {
      return StatementCompleted(Value::null())
    }
  }
  StatementCompleted(last)
}

///|
fn execute_block_in(
  statements : Array[Stmt],
  environment : Environment,
  context : RuntimeContext,
) -> StatementResult {
  environment.push_scope()
  let result = execute_statements_in(statements, environment, context)
  ignore(environment.pop_scope())
  result
}

///|
fn execute_iterable_for_in(
  name : String,
  sequence : Value,
  body : Stmt,
  span : SourceSpan,
  environment : Environment,
  context : RuntimeContext,
) -> StatementResult {
  let iterable = match sequence {
    ListValue(_) => sequence
    StringValue(text) =>
      context.new_sequence(string_items_from_bytes(utf8_bytes(text)))
    RawStringValue(bytes) =>
      context.new_sequence(string_items_from_bytes(bytes))
    value => value
  }
  match iterable {
    RangeValue(_, _, _)
    | ListValue(_)
    | MapValue(_)
    | StringValue(_)
    | RawStringValue(_)
    | SequenceValue(_)
    | InstanceValue(_) => ()
    value =>
      return StatementFailed(
        Diagnostic::new(
          Runtime,
          InvalidOperand,
          "for loop expects an iterable value, received \{value.type_name()}",
          span,
        ),
      )
  }
  let mut last = Value::null()
  let mut iterator = Value::null()
  while true {
    match invoke_method(iterable, "iterate", [iterator], span, context) {
      EvaluationFailed(issue) => return StatementFailed(issue)
      EvaluationSucceeded(value) if !value.is_truthy() => break
      EvaluationSucceeded(next) => iterator = next
    }
    let item = match
      invoke_method(iterable, "iteratorValue", [iterator], span, context) {
      EvaluationFailed(issue) => return StatementFailed(issue)
      EvaluationSucceeded(value) => value
    }
    environment.push_scope()
    ignore(environment.bind(name, item))
    let result = execute_statement_in(body, environment, context)
    ignore(environment.pop_scope())
    match result {
      StatementCompleted(value) => last = value
      StatementReturned(value, span) => return StatementReturned(value, span)
      StatementBroken(_) => return StatementCompleted(last)
      StatementContinued(_) => ()
      StatementFailed(issue) => return StatementFailed(issue)
    }
  }
  StatementCompleted(last)
}

///|
priv enum ModuleExecutionResult {
  ModuleExecuted(Environment, Value)
  ModuleExecutionFailed(Array[Diagnostic])
}

///|
fn find_runtime_module(context : RuntimeContext, name : String) -> Int32? {
  for index = 0; index < context.modules.length(); index = index + 1 {
    if context.modules[index].name == name {
      return Some(index)
    }
  }
  None
}

///|
fn execute_host_expression(
  expression : Expr,
  context : RuntimeContext,
) -> EvaluationResult {
  let environment = Environment::new()
  bind_core_globals(environment)
  let function_identifier = context.closures.length()
  context.closures.push({
    parameters: [],
    body: [ExpressionStatement(expression, expression.span())],
    environment,
    source_name: "<host>",
    callable: "<host>",
    alive: true,
  })
  let identifier = match context.new_fiber(function_identifier) {
    FiberValue(identifier) => identifier
    _ => abort("new_fiber must return a Fiber")
  }
  let root = context.fibers[identifier]
  root.root_module = -2
  root.environment = environment
  root.initialized = true
  resume_fiber_transfer_chain(
    identifier,
    Value::null(),
    expression.span(),
    context,
  )
}

///|
fn execute_module_source(
  name : String,
  source : String,
  context : RuntimeContext,
) -> ModuleExecutionResult {
  if source.length() > context.max_source_characters {
    return ModuleExecutionFailed([
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "module '\{name}' exceeds the source size limit",
        SourceSpan::empty(),
      ).with_source(name),
    ])
  }
  match find_runtime_module(context, name) {
    Some(index) =>
      if context.modules[index].state == 0 {
        return ModuleExecuted(context.modules[index].environment, Value::null())
      } else if context.modules[index].state == 1 {
        return ModuleExecuted(context.modules[index].environment, Value::null())
      } else {
        return ModuleExecutionFailed([
          Diagnostic::new(
            Runtime,
            ModuleNotFound,
            "module '\{name}' previously failed to load",
            SourceSpan::empty(),
          ).with_source(name),
        ])
      }
    None => ()
  }
  if context.modules.length() >= context.max_modules {
    return ModuleExecutionFailed([
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "module count limit exceeded",
        SourceSpan::empty(),
      ).with_source(name),
    ])
  }
  let environment = Environment::new()
  bind_core_globals(environment)
  let module_index = context.modules.length()
  context.modules.push({ name, environment, state: 0, })
  let statements = match parse_program(source) {
    ProgramParseFailed(diagnostics) => {
      context.modules[module_index].state = 2
      let issues : Array[Diagnostic] = []
      for diagnostic in diagnostics {
        issues.push(diagnostic.with_source(name))
      }
      return ModuleExecutionFailed(issues)
    }
    ProgramParsed(statements) => statements
  }
  let resolution_issues = resolve_program(statements)
  if !resolution_issues.is_empty() {
    context.modules[module_index].state = 2
    let issues : Array[Diagnostic] = []
    for diagnostic in resolution_issues {
      issues.push(diagnostic.with_source(name))
    }
    return ModuleExecutionFailed(issues)
  }
  for statement in statements {
    match statement {
      VariableStatement(binding_name, _, _)
      | ClassStatement(binding_name, _, _, _, _, _) =>
        if !environment.has_current(binding_name) {
          ignore(environment.bind(binding_name, Value::null()))
        }
      ImportStatement(_, bindings, _) =>
        for binding in bindings {
          if !environment.has_current(binding.local_name) {
            ignore(environment.bind(binding.local_name, Value::null()))
          }
        }
      _ => ()
    }
  }
  let previous_source = context.current_source
  context.current_source = name
  // Module entry points are real Fibers too: a host may retain Fiber.current
  // and transfer back after suspend(), including through a child call chain.
  let function_identifier = context.closures.length()
  context.closures.push({
    parameters: [],
    body: statements,
    environment,
    source_name: name,
    callable: "<script>",
    alive: true,
  })
  let identifier = match context.new_fiber(function_identifier) {
    FiberValue(identifier) => identifier
    _ => abort("new_fiber must return a Fiber")
  }
  let root = context.fibers[identifier]
  root.root_module = module_index
  root.environment = environment
  root.initialized = true
  let result = match
    resume_fiber_transfer_chain(
      identifier,
      Value::null(),
      SourceSpan::empty(),
      context,
    ) {
    EvaluationSucceeded(value) => StatementCompleted(value)
    EvaluationFailed(issue) => StatementFailed(issue)
  }
  context.current_source = previous_source
  match result {
    StatementCompleted(value) => {
      if root.state == 3 {
        context.modules[module_index].state = 1
      }
      ModuleExecuted(environment, value)
    }
    StatementFailed(issue) => {
      context.modules[module_index].state = 2
      ModuleExecutionFailed([issue.with_source(name)])
    }
    StatementReturned(_, span) => {
      context.modules[module_index].state = 2
      ModuleExecutionFailed([
        Diagnostic::new(
          Runtime,
          ReturnOutsideFunction,
          "return can only be used inside a function",
          span,
        ).with_source(name),
      ])
    }
    StatementBroken(span) => {
      context.modules[module_index].state = 2
      ModuleExecutionFailed([
        Diagnostic::new(
          Runtime,
          BreakOutsideLoop,
          "break can only be used inside a loop",
          span,
        ).with_source(name),
      ])
    }
    StatementContinued(span) => {
      context.modules[module_index].state = 2
      ModuleExecutionFailed([
        Diagnostic::new(
          Runtime,
          ContinueOutsideLoop,
          "continue can only be used inside a loop",
          span,
        ).with_source(name),
      ])
    }
  }
}

///|
fn load_imported_module(
  importer : String,
  specifier : String,
  span : SourceSpan,
  context : RuntimeContext,
) -> ModuleExecutionResult {
  match optional_module_source(specifier) {
    Some(source) =>
      return match execute_module_source(specifier, source, context) {
        ModuleExecuted(environment, value) => ModuleExecuted(environment, value)
        ModuleExecutionFailed(issues) => ModuleExecutionFailed(issues)
      }
    None => ()
  }
  match (context.loader)(importer, specifier) {
    ModuleLoadFailed(message) =>
      ModuleExecutionFailed([
        Diagnostic::new(Runtime, ModuleNotFound, message, span).with_source(
          importer,
        ),
      ])
    ModuleLoaded(name, source) =>
      match execute_module_source(name, source, context) {
        ModuleExecuted(environment, value) => ModuleExecuted(environment, value)
        ModuleExecutionFailed(issues) => {
          let traced : Array[Diagnostic] = []
          for issue in issues {
            if issue.phase == Runtime {
              traced.push(
                issue.with_frame(
                  CallFrame::new("import \"\{specifier}\"", importer, span),
                ),
              )
            } else {
              traced.push(
                Diagnostic::new(
                  Runtime,
                  issue.code,
                  "could not compile module '\{specifier}': \{issue.message}",
                  span,
                ).with_source(importer),
              )
            }
          }
          ModuleExecutionFailed(traced)
        }
      }
  }
}

///|
fn execute_statement_in(
  statement : Stmt,
  environment : Environment,
  context : RuntimeContext,
) -> StatementResult {
  match context.step(statement.span(), environment) {
    Some(issue) => return StatementFailed(issue)
    None => ()
  }
  execute_prepared_statement_in(statement, environment, context)
}

///|
fn execute_prepared_statement_in(
  statement : Stmt,
  environment : Environment,
  context : RuntimeContext,
) -> StatementResult {
  match statement {
    ExpressionStatement(expression, _) =>
      match evaluate_expression_in(expression, environment, context) {
        EvaluationSucceeded(value) => StatementCompleted(value)
        EvaluationFailed(issue) => StatementFailed(issue)
      }
    VariableStatement(name, initializer, span) => {
      let value = match initializer {
        None => Value::null()
        Some(expression) =>
          match evaluate_expression_in(expression, environment, context) {
            EvaluationSucceeded(value) => value
            EvaluationFailed(issue) => return StatementFailed(issue)
          }
      }
      if !environment.has_current(name) &&
        !environment.bind(name, Value::null()) {
        return StatementFailed(
          Diagnostic::new(
            Runtime,
            DuplicateVariable,
            "variable '\{name}' is already declared in this scope",
            span,
          ),
        )
      }
      ignore(environment.assign(name, value))
      StatementCompleted(value)
    }
    BlockStatement(statements, _) =>
      execute_block_in(statements, environment, context)
    IfStatement(condition, then_branch, else_branch, _) =>
      match evaluate_expression_in(condition, environment, context) {
        EvaluationFailed(issue) => StatementFailed(issue)
        EvaluationSucceeded(value) =>
          if value.is_truthy() {
            execute_statement_in(then_branch, environment, context)
          } else {
            match else_branch {
              Some(branch) => execute_statement_in(branch, environment, context)
              None => StatementCompleted(Value::null())
            }
          }
      }
    WhileStatement(condition, body, _) => {
      let mut last = Value::null()
      while true {
        match evaluate_expression_in(condition, environment, context) {
          EvaluationFailed(issue) => return StatementFailed(issue)
          EvaluationSucceeded(value) => if !value.is_truthy() { break }
        }
        match execute_statement_in(body, environment, context) {
          StatementCompleted(value) => last = value
          StatementReturned(value, span) =>
            return StatementReturned(value, span)
          StatementBroken(_) => break
          StatementContinued(_) => continue
          StatementFailed(issue) => return StatementFailed(issue)
        }
      }
      StatementCompleted(last)
    }
    ForStatement(name, sequence, body, span) =>
      match evaluate_expression_in(sequence, environment, context) {
        EvaluationFailed(issue) => StatementFailed(issue)
        EvaluationSucceeded(value) =>
          execute_iterable_for_in(name, value, body, span, environment, context)
      }
    ReturnStatement(value, span) =>
      match value {
        None => StatementReturned(Value::null(), span)
        Some(expression) =>
          match evaluate_expression_in(expression, environment, context) {
            EvaluationSucceeded(value) => StatementReturned(value, span)
            EvaluationFailed(issue) => StatementFailed(issue)
          }
      }
    BreakStatement(span) => StatementBroken(span)
    ContinueStatement(span) => StatementContinued(span)
    ImportStatement(specifier, bindings, span) =>
      match
        load_imported_module(context.current_source, specifier, span, context) {
        ModuleExecutionFailed(issues) => StatementFailed(issues[0])
        ModuleExecuted(module_environment, _) => {
          for binding in bindings {
            let value = match module_environment.get(binding.name) {
              Some(value) => value
              None =>
                return StatementFailed(
                  undefined_module_export(
                    specifier,
                    binding.name,
                    module_environment,
                    span,
                    context,
                  ),
                )
            }
            if environment.has_current(binding.local_name) {
              ignore(environment.assign(binding.local_name, value))
            } else if !environment.bind(binding.local_name, value) {
              return StatementFailed(
                Diagnostic::new(
                  Runtime,
                  DuplicateVariable,
                  "imported name '\{binding.local_name}' is already declared in this scope",
                  span,
                ).with_source(context.current_source),
              )
            }
          }
          StatementCompleted(Value::null())
        }
      }
    ClassStatement(
      name,
      superclass_expression,
      methods,
      class_attributes,
      is_foreign,
      span,
    ) => {
      for index = 0; index < methods.length(); index = index + 1 {
        for other = index + 1; other < methods.length(); other = other + 1 {
          let left = methods[index]
          let right = methods[other]
          if left.name == right.name &&
            left.parameters.length() == right.parameters.length() &&
            left.is_constructor == right.is_constructor &&
            left.is_getter == right.is_getter &&
            left.is_static == right.is_static {
            return StatementFailed(
              Diagnostic::new(
                Runtime,
                DuplicateMethod,
                "duplicate method '\{left.name}' with \{left.parameters.length()} parameters",
                right.span,
              ),
            )
          }
        }
      }
      if !environment.has_current(name) &&
        !environment.bind(name, Value::null()) {
        return StatementFailed(
          Diagnostic::new(
            Runtime,
            DuplicateVariable,
            "variable '\{name}' is already declared in this scope",
            span,
          ),
        )
      }
      let (superclass, inherits_sequence) = match superclass_expression {
        None => (None, false)
        Some(expression) =>
          match evaluate_expression_in(expression, environment, context) {
            EvaluationFailed(issue) => return StatementFailed(issue)
            EvaluationSucceeded(value) =>
              match value {
                ClassValue(identifier) =>
                  (
                    Some(identifier),
                    context.classes[identifier].inherits_sequence,
                  )
                CoreClassValue(SequenceClass) => (None, true)
                CoreClassValue(ObjectClass) => (None, false)
                SystemValue =>
                  (
                    Some(
                      ensure_core_helper_class(SystemClass, context).unwrap(),
                    ),
                    false,
                  )
                CoreClassValue(class_value) =>
                  match ensure_core_helper_class(class_value, context) {
                    Some(identifier) =>
                      (
                        Some(identifier),
                        context.classes[identifier].inherits_sequence,
                      )
                    None =>
                      return StatementFailed(
                        Diagnostic::new(
                          Runtime,
                          InvalidSuperclass,
                          "Class '\{name}' cannot inherit from built-in class '\{class_value.name()}'.",
                          span,
                        ),
                      )
                  }
                _ =>
                  return StatementFailed(
                    Diagnostic::new(
                      Runtime,
                      InvalidSuperclass,
                      "Class '\{name}' cannot inherit from a non-class object.",
                      span,
                    ),
                  )
              }
          }
      }
      let own_fields = class_own_field_count(methods)
      let inherited_fields = match superclass {
        Some(parent) => {
          let definition = context.classes[parent]
          let message = if definition.is_foreign {
            "Class '\{name}' cannot inherit from foreign class '\{definition.name}'."
          } else if is_foreign && definition.field_count > 0 {
            "Foreign class '\{name}' may not inherit from a class with fields."
          } else if own_fields + definition.field_count > 255 {
            "Class '\{name}' may not have more than 255 fields, including inherited ones."
          } else {
            ""
          }
          if message != "" {
            return StatementFailed(
              Diagnostic::new(Runtime, InvalidSuperclass, message, span),
            )
          }
          definition.field_count
        }
        None => 0
      }
      let foreign_binding = if is_foreign {
        find_foreign_class_binding(context, context.current_source, name)
      } else {
        None
      }
      for declaration in methods {
        if declaration.is_foreign {
          let signature = method_signature(declaration)
          let mut found = false
          for binding in context.foreign_methods {
            if binding.matches(
                context.current_source,
                name,
                declaration.is_static,
                signature,
              ) {
              found = true
              break
            }
          }
          if !found {
            return StatementFailed(
              Diagnostic::new(
                Runtime,
                ForeignBindingMissing,
                "no foreign binding for \{context.current_source}:\{name}.\{signature}",
                declaration.span,
              ),
            )
          }
        }
      }
      let attributes = build_class_attributes(
        class_attributes, methods, context,
      )
      let identifier = context.classes.length()
      context.classes.push({
        name,
        builtin_core: None,
        field_count: own_fields + inherited_fields,
        superclass,
        inherits_sequence,
        methods,
        is_foreign,
        foreign_binding,
        environment: environment.capture(),
        static_fields: [],
        attributes,
        source_name: context.current_source,
        alive: true,
      })
      let value = Value::class_value(identifier)
      ignore(environment.assign(name, value))
      StatementCompleted(value)
    }
  }
}

///|
priv struct ReachabilityMarks {
  closures : Array[Bool]
  classes : Array[Bool]
  instances : Array[Bool]
  lists : Array[Bool]
  maps : Array[Bool]
  map_entries : Array[Bool]
  sequences : Array[Bool]
  iterators : Array[Bool]
  fibers : Array[Bool]
  mut has_opaque_continuation : Bool
}

///|
fn bool_marks(length : Int32) -> Array[Bool] {
  let marks : Array[Bool] = []
  for index = 0; index < length; index = index + 1 {
    marks.push(false)
  }
  marks
}

///|
fn ReachabilityMarks::new(context : RuntimeContext) -> ReachabilityMarks {
  {
    closures: bool_marks(context.closures.length()),
    classes: bool_marks(context.classes.length()),
    instances: bool_marks(context.instances.length()),
    lists: bool_marks(context.lists.length()),
    maps: bool_marks(context.maps.length()),
    map_entries: bool_marks(context.map_entries.length()),
    sequences: bool_marks(context.sequences.length()),
    iterators: bool_marks(context.iterators.length()),
    fibers: bool_marks(context.fibers.length()),
    has_opaque_continuation: false,
  }
}

///|
fn mark_environment(
  environment : Environment,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  for value in environment.retained_values() {
    mark_runtime_value(value, context, marks)
  }
}

///|
fn mark_closure(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.closures.length() ||
    marks.closures[identifier] ||
    !context.closures[identifier].alive {
    return
  }
  marks.closures[identifier] = true
  mark_environment(context.closures[identifier].environment, context, marks)
}

///|
fn mark_class(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.classes.length() ||
    marks.classes[identifier] ||
    !context.classes[identifier].alive {
    return
  }
  marks.classes[identifier] = true
  let definition = context.classes[identifier]
  mark_environment(definition.environment, context, marks)
  match definition.superclass {
    Some(superclass) => mark_class(superclass, context, marks)
    None => ()
  }
  for field in definition.static_fields {
    mark_runtime_value(field.value, context, marks)
  }
  mark_runtime_value(definition.attributes, context, marks)
}

///|
fn mark_instance(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.instances.length() ||
    marks.instances[identifier] ||
    !context.instances[identifier].alive {
    return
  }
  marks.instances[identifier] = true
  let instance = context.instances[identifier]
  mark_class(instance.class_identifier, context, marks)
  for field in instance.fields {
    mark_runtime_value(field.value, context, marks)
  }
}

///|
fn mark_list(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.lists.length() ||
    marks.lists[identifier] ||
    !context.lists[identifier].alive {
    return
  }
  marks.lists[identifier] = true
  for value in context.lists[identifier].items {
    mark_runtime_value(value, context, marks)
  }
}

///|
fn mark_map(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.maps.length() ||
    marks.maps[identifier] ||
    !context.maps[identifier].alive {
    return
  }
  marks.maps[identifier] = true
  for entry in context.maps[identifier].entries {
    mark_runtime_value(entry.key, context, marks)
    mark_runtime_value(entry.value, context, marks)
  }
}

///|
fn mark_map_entry(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.map_entries.length() ||
    marks.map_entries[identifier] ||
    !context.map_entries[identifier].alive {
    return
  }
  marks.map_entries[identifier] = true
  let entry = context.map_entries[identifier]
  mark_runtime_value(entry.key, context, marks)
  mark_runtime_value(entry.value, context, marks)
}

///|
fn mark_sequence(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.sequences.length() ||
    marks.sequences[identifier] ||
    !context.sequences[identifier].alive {
    return
  }
  marks.sequences[identifier] = true
  match context.sequences[identifier].kind {
    SequenceSnapshot(values) | SequenceStringBytes(values) =>
      for value in values {
        mark_runtime_value(value, context, marks)
      }
    SequenceMapView(map, _) => mark_map(map, context, marks)
    SequenceStringCodePoints(values, offsets, _) => {
      for value in values {
        mark_runtime_value(value, context, marks)
      }
      for offset in offsets {
        mark_runtime_value(offset, context, marks)
      }
    }
    SequenceCoreProtocol(_, iterate_function, value_function, count_function) => {
      mark_closure(iterate_function, context, marks)
      mark_closure(value_function, context, marks)
      if count_function is Some(function_identifier) {
        mark_closure(function_identifier, context, marks)
      }
    }
    SequenceMap(source, function_identifier)
    | SequenceWhere(source, function_identifier) => {
      mark_runtime_value(source, context, marks)
      mark_closure(function_identifier, context, marks)
    }
    SequenceSkip(source, _) | SequenceTake(source, _) =>
      mark_runtime_value(source, context, marks)
  }
}

///|
fn mark_iterator(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.iterators.length() ||
    marks.iterators[identifier] ||
    !context.iterators[identifier].alive {
    return
  }
  marks.iterators[identifier] = true
  let iterator = context.iterators[identifier]
  mark_sequence(iterator.sequence_identifier, context, marks)
  mark_runtime_value(iterator.source_iterator, context, marks)
  mark_runtime_value(iterator.source_current, context, marks)
  mark_runtime_value(iterator.current, context, marks)
}

///|
fn mark_fiber(
  identifier : Int32,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  if identifier < 0 ||
    identifier >= marks.fibers.length() ||
    marks.fibers[identifier] ||
    !context.fibers[identifier].alive {
    return
  }
  marks.fibers[identifier] = true
  let fiber = context.fibers[identifier]
  mark_closure(fiber.function_identifier, context, marks)
  if fiber.caller > 0 {
    mark_fiber(fiber.caller, context, marks)
  }
  mark_environment(fiber.environment, context, marks)
  for value in fiber.arguments {
    mark_runtime_value(value, context, marks)
  }
  mark_runtime_value(fiber.last, context, marks)
  mark_runtime_value(fiber.error, context, marks)
  if fiber.pending is Some(_) {
    // MoonBit closures are opaque. Conservatively retain instances while a
    // suspended continuation may still capture local Wren values.
    marks.has_opaque_continuation = true
  }
}

///|
fn mark_runtime_value(
  value : Value,
  context : RuntimeContext,
  marks : ReachabilityMarks,
) -> Unit {
  match value {
    ListValue(identifier) => mark_list(identifier, context, marks)
    MapValue(identifier) => mark_map(identifier, context, marks)
    SequenceValue(identifier) => mark_sequence(identifier, context, marks)
    FunctionValue(identifier) => mark_closure(identifier, context, marks)
    FiberValue(identifier) => mark_fiber(identifier, context, marks)
    ClassValue(identifier) | UserMetaClassValue(identifier) =>
      mark_class(identifier, context, marks)
    ClassAttributesValue(self_identifier, methods_identifier) => {
      mark_map(self_identifier, context, marks)
      mark_map(methods_identifier, context, marks)
    }
    InstanceValue(identifier) => mark_instance(identifier, context, marks)
    SuperValue(class_identifier, instance_identifier, _, _) => {
      mark_class(class_identifier, context, marks)
      mark_instance(instance_identifier, context, marks)
    }
    SuperClassValue(class_identifier, receiver_identifier) => {
      mark_class(class_identifier, context, marks)
      mark_class(receiver_identifier, context, marks)
    }
    IteratorValue(identifier) => mark_iterator(identifier, context, marks)
    MapEntryValue(identifier) => mark_map_entry(identifier, context, marks)
    _ => ()
  }
}

///|
fn finalize_instance(context : RuntimeContext, identifier : Int32) -> Bool {
  let instance = context.instances[identifier]
  if instance.finalized {
    return false
  }
  match instance.foreign_handle {
    None => false
    Some(handle) => {
      let class_definition = context.classes[instance.class_identifier]
      match class_definition.foreign_binding {
        Some(binding_identifier) => {
          context.foreign_classes[binding_identifier].finalize(handle)
          instance.finalized = true
          true
        }
        None => false
      }
    }
  }
}

///|
fn collect_runtime_garbage(
  context : RuntimeContext,
  host_roots : Array[Value],
) -> VmGcStats {
  let marks = ReachabilityMarks::new(context)
  for identifier = 0
      identifier < context.classes.length()
      identifier = identifier + 1 {
    if context.classes[identifier].builtin_core is Some(_) {
      mark_class(identifier, context, marks)
    }
  }
  for module_value in context.modules {
    if module_value.state != 2 {
      mark_environment(module_value.environment, context, marks)
    }
  }
  if !context.fibers.is_empty() {
    mark_fiber(0, context, marks)
  }
  for root in host_roots {
    mark_runtime_value(root, context, marks)
  }
  if marks.has_opaque_continuation {
    // MoonBit does not expose values captured by continuation closures. Keep
    // every live registry object until all suspended continuations complete.
    for index = 0; index < context.closures.length(); index = index + 1 {
      if context.closures[index].alive {
        marks.closures[index] = true
      }
    }
    for index = 0; index < context.classes.length(); index = index + 1 {
      if context.classes[index].alive {
        marks.classes[index] = true
      }
    }
    for index = 0; index < context.instances.length(); index = index + 1 {
      if context.instances[index].alive {
        marks.instances[index] = true
      }
    }
    for index = 0; index < context.lists.length(); index = index + 1 {
      if context.lists[index].alive {
        marks.lists[index] = true
      }
    }
    for index = 0; index < context.maps.length(); index = index + 1 {
      if context.maps[index].alive {
        marks.maps[index] = true
      }
    }
    for index = 0; index < context.map_entries.length(); index = index + 1 {
      if context.map_entries[index].alive {
        marks.map_entries[index] = true
      }
    }
    for index = 0; index < context.sequences.length(); index = index + 1 {
      if context.sequences[index].alive {
        marks.sequences[index] = true
      }
    }
    for index = 0; index < context.iterators.length(); index = index + 1 {
      if context.iterators[index].alive {
        marks.iterators[index] = true
      }
    }
    for index = 0; index < context.fibers.length(); index = index + 1 {
      if context.fibers[index].alive {
        marks.fibers[index] = true
      }
    }
  }
  let before_objects = context.allocated_objects()
  let mut before = 0
  let mut reachable = 0
  let mut reclaimed = 0
  let mut finalized = 0
  for identifier = 0
      identifier < context.instances.length()
      identifier = identifier + 1 {
    let instance = context.instances[identifier]
    if !instance.alive {
      continue
    }
    before = before + 1
    if marks.instances[identifier] {
      reachable = reachable + 1
    } else {
      if finalize_instance(context, identifier) {
        finalized = finalized + 1
      }
      instance.fields.clear()
      instance.alive = false
      context.free_instances.push(identifier)
      reclaimed = reclaimed + 1
    }
  }
  let mut reclaimed_objects = reclaimed
  for identifier = 0
      identifier < context.closures.length()
      identifier = identifier + 1 {
    if context.closures[identifier].alive && !marks.closures[identifier] {
      context.closures[identifier] = {
        parameters: [],
        body: [],
        environment: Environment::new(),
        source_name: "<collected>",
        callable: "Fn.call",
        alive: false,
      }
      reclaimed_objects = reclaimed_objects + 1
    }
  }
  for identifier = 0
      identifier < context.lists.length()
      identifier = identifier + 1 {
    if context.lists[identifier].alive && !marks.lists[identifier] {
      context.lists[identifier].items.clear()
      context.lists[identifier].alive = false
      context.free_lists.push(identifier)
      reclaimed_objects = reclaimed_objects + 1
    }
  }
  for identifier = 0
      identifier < context.maps.length()
      identifier = identifier + 1 {
    if context.maps[identifier].alive && !marks.maps[identifier] {
      context.maps[identifier].entries.clear()
      context.maps[identifier].alive = false
      context.free_maps.push(identifier)
      reclaimed_objects = reclaimed_objects + 1
    }
  }
  for identifier = 0
      identifier < context.map_entries.length()
      identifier = identifier + 1 {
    if context.map_entries[identifier].alive && !marks.map_entries[identifier] {
      context.map_entries[identifier] = {
        key: Value::null(),
        value: Value::null(),
        alive: false,
      }
      context.free_map_entries.push(identifier)
      reclaimed_objects = reclaimed_objects + 1
    }
  }
  for identifier = 0
      identifier < context.sequences.length()
      identifier = identifier + 1 {
    if context.sequences[identifier].alive && !marks.sequences[identifier] {
      context.sequences[identifier] = {
        kind: SequenceSnapshot([]),
        alive: false,
      }
      context.free_sequences.push(identifier)
      reclaimed_objects = reclaimed_objects + 1
    }
  }
  for identifier = 0
      identifier < context.iterators.length()
      identifier = identifier + 1 {
    if context.iterators[identifier].alive && !marks.iterators[identifier] {
      context.iterators[identifier] = {
        sequence_identifier: -1,
        source_iterator: Value::null(),
        source_current: Value::null(),
        current: Value::null(),
        yielded: 0,
        skipped: 0,
        started: false,
        completed: true,
        alive: false,
      }
      reclaimed_objects = reclaimed_objects + 1
    }
  }
  for identifier = 1
      identifier < context.fibers.length()
      identifier = identifier + 1 {
    if context.fibers[identifier].alive && !marks.fibers[identifier] {
      context.fibers[identifier] = {
        function_identifier: -1,
        arguments: [],
        identity: identifier,
        is_call_frame: false,
        environment: Environment::new(),
        initialized: true,
        root_module: -1,
        caller: -1,
        catches_error: false,
        state: 2,
        next_statement: 0,
        pending: None,
        last: Value::null(),
        error: Value::null(),
        alive: false,
      }
      context.free_fibers.push(identifier)
      reclaimed_objects = reclaimed_objects + 1
    }
  }
  // Classes are retired last because foreign instance finalizers need their
  // binding metadata during the instance sweep above.
  for identifier = 0
      identifier < context.classes.length()
      identifier = identifier + 1 {
    if context.classes[identifier].alive && !marks.classes[identifier] {
      context.classes[identifier] = {
        name: "<collected>",
        builtin_core: None,
        field_count: 0,
        superclass: None,
        inherits_sequence: false,
        methods: [],
        is_foreign: false,
        foreign_binding: None,
        environment: Environment::new(),
        static_fields: [],
        attributes: Value::null(),
        source_name: "<collected>",
        alive: false,
      }
      reclaimed_objects = reclaimed_objects + 1
    }
  }
  {
    before_objects,
    reachable_objects: before_objects - reclaimed_objects,
    reclaimed_objects,
    before_instances: before,
    reachable_instances: reachable,
    reclaimed_instances: reclaimed,
    finalized_foreign_instances: finalized,
  }
}

///|
fn finalize_foreign_instances(context : RuntimeContext) -> Unit {
  for identifier = 0
      identifier < context.instances.length()
      identifier = identifier + 1 {
    let instance = context.instances[identifier]
    if instance.finalized {
      continue
    }
    ignore(finalize_instance(context, identifier))
  }
}

///|
/// Parse and evaluate one standalone expression.
pub fn evaluate(source : String) -> EvaluationResult {
  match parse_expression(source) {
    ExpressionParsed(expression) => {
      let environment = Environment::new()
      bind_core_globals(environment)
      evaluate_expression_in(
        expression,
        environment,
        RuntimeContext::new(100000),
      )
    }
    ExpressionParseFailed(diagnostics) => EvaluationFailed(diagnostics[0])
  }
}
