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
