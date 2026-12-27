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
            SequenceMap(source, function_identifier) =>
              return continue_fiber_protocol_call(
                prepare_fiber_mapped_value(
                  read_fiber_iterator_value(
                    source,
                    state.source_iterator,
                    span,
                    context,
                  ),
                  function_identifier,
                  span,
                  context,
                ),
                iterable,
                Some(iterator),
                span,
                context,
              )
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
