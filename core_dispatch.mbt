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
