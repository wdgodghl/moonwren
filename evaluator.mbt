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
