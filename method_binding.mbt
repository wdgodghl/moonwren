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
  // Wren sizes a range by leading bytes, then packs successfully decoded
  // characters at the front. Never expose uninitialized storage at the end.
  let mut size = 0
  while remaining > 0 {
    let first = bytes[index]
    size += if is_continuation_byte(first) {
      0
    } else if first >= 0xf0 && first <= 0xf7 {
      4
    } else if first >= 0xe0 && first <= 0xef {
      3
    } else if first >= 0xc0 && first <= 0xdf {
      2
    } else {
      1
    }
    let code_point = wren_code_point_at(bytes, index)
    if code_point >= 0 {
      for byte in string_bytes_from_code_point(code_point) {
        result.push(byte)
      }
    }
    index = index + step
    remaining = remaining - 1
  }
  while result.length() < size {
    result.push(0)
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
