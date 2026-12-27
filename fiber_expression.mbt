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
