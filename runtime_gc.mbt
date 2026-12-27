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
