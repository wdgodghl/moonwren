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
fn string_range_bytes(
  bytes : Array[Int32],
  start : Int32,
  count : Int32,
  step : Int32,
) -> Array[Int32] {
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
    if code_point > 0x10ffff {
      // A complete four-byte sequence can exceed the scalar range. It still
      // occupies four bytes in a range, unlike a truncated sequence.
      for offset = 0; offset < 4; offset = offset + 1 {
        result.push(bytes[index + offset])
      }
    } else if code_point >= 0 {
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
  result
}

///|
fn string_slice_bytes(
  source : Array[Int32],
  start : Int32,
  end : Int32,
) -> Array[Int32] {
  string_range_bytes(source, start, end - start, 1)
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
