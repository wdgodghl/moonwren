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
