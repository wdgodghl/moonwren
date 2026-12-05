///|
/// Runtime values available before object and class support is introduced.
#derive(Eq, Debug)
pub(all) enum CoreClass {
  ObjectClass
  BoolClass
  ClassClass
  ClassAttributesClass
  FiberClass
  FnClass
  ListClass
  MapClass
  MapEntryClass
  MapKeySequenceClass
  MapValueSequenceClass
  NullClass
  NumClass
  RangeClass
  SequenceClass
  MapSequenceClass
  WhereSequenceClass
  SkipSequenceClass
  TakeSequenceClass
  SystemClass
  StringClass
  StringByteSequenceClass
  StringCodePointSequenceClass
}

///|
pub extend CoreClass with Eq::{equal, not_equal}

///|
pub extend CoreClass with Debug::{to_repr}

///|
pub fn CoreClass::name(self : CoreClass) -> String {
  match self {
    ObjectClass => "Object"
    BoolClass => "Bool"
    ClassClass => "Class"
    ClassAttributesClass => "ClassAttributes"
    FiberClass => "Fiber"
    FnClass => "Fn"
    ListClass => "List"
    MapClass => "Map"
    MapEntryClass => "MapEntry"
    MapKeySequenceClass => "MapKeySequence"
    MapValueSequenceClass => "MapValueSequence"
    NullClass => "Null"
    NumClass => "Num"
    RangeClass => "Range"
    SequenceClass => "Sequence"
    MapSequenceClass => "MapSequence"
    WhereSequenceClass => "WhereSequence"
    SkipSequenceClass => "SkipSequence"
    TakeSequenceClass => "TakeSequence"
    SystemClass => "System"
    StringClass => "String"
    StringByteSequenceClass => "StringByteSequence"
    StringCodePointSequenceClass => "StringCodePointSequence"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Value {
  NullValue
  BoolValue(Bool)
  NumberValue(Double)
  StringValue(String)
  RawStringValue(Array[Int32])
  RangeValue(Double, Double, Bool)
  ListValue(Int32)
  MapValue(Int32)
  SequenceValue(Int32)
  FunctionValue(Int32)
  FiberValue(Int32)
  ClassValue(Int32)
  UserMetaClassValue(Int32)
  MetaClassValue(String)
  ClassAttributesValue(Int32, Int32)
  InstanceValue(Int32)
  SuperValue(Int32, Int32, String, Bool)
  SuperClassValue(Int32, Int32)
  CoreClassValue(CoreClass)
  IteratorValue(Int32)
  MapEntryValue(Int32)
  SystemValue
}

///|
/// Result of converting a dynamically typed Wren value at the host boundary.
pub(all) enum ValueConversionResult[T] {
  ValueConverted(T)
  ValueConversionFailed(String, String)
}

///|
pub extend Value with Eq::{equal, not_equal}

///|
pub extend Value with Debug::{to_repr}

///|
pub fn Value::null() -> Value {
  NullValue
}

///|
pub fn Value::bool(value : Bool) -> Value {
  BoolValue(value)
}

///|
pub fn Value::number(value : Double) -> Value {
  NumberValue(value)
}

///|
pub fn Value::string(value : String) -> Value {
  StringValue(value)
}

///|
/// Construct a String from bytes that are not required to be valid UTF-8.
/// This is used by Wren's byte-oriented String primitives.
fn Value::raw_string(bytes : Array[Int32]) -> Value {
  RawStringValue(bytes)
}

///|
pub fn Value::range(from : Double, to : Double, inclusive : Bool) -> Value {
  RangeValue(from, to, inclusive)
}

///|
pub fn Value::as_bool(self : Value) -> ValueConversionResult[Bool] {
  match self {
    BoolValue(value) => ValueConverted(value)
    _ => ValueConversionFailed("Bool", self.type_name())
  }
}

///|
pub fn Value::as_number(self : Value) -> ValueConversionResult[Double] {
  match self {
    NumberValue(value) => ValueConverted(value)
    _ => ValueConversionFailed("Num", self.type_name())
  }
}

///|
pub fn Value::as_string(self : Value) -> ValueConversionResult[String] {
  match self {
    StringValue(value) => ValueConverted(value)
    RawStringValue(_) => ValueConversionFailed("valid UTF-8 String", "String")
    _ => ValueConversionFailed("String", self.type_name())
  }
}

///|
pub fn Value::as_range(
  self : Value,
) -> ValueConversionResult[(Double, Double, Bool)] {
  match self {
    RangeValue(from, to, inclusive) => ValueConverted((from, to, inclusive))
    _ => ValueConversionFailed("Range", self.type_name())
  }
}

///|
fn Value::list(identifier : Int32) -> Value {
  ListValue(identifier)
}

///|
fn Value::map(identifier : Int32) -> Value {
  MapValue(identifier)
}

///|
fn Value::sequence(identifier : Int32) -> Value {
  SequenceValue(identifier)
}

///|
fn Value::function(identifier : Int32) -> Value {
  FunctionValue(identifier)
}

///|
fn Value::fiber(identifier : Int32) -> Value {
  FiberValue(identifier)
}

///|
fn Value::class_value(identifier : Int32) -> Value {
  ClassValue(identifier)
}

///|
fn Value::meta_class(name : String) -> Value {
  MetaClassValue(name)
}

///|
fn Value::instance(identifier : Int32) -> Value {
  InstanceValue(identifier)
}

///|
fn Value::system() -> Value {
  SystemValue
}

///|
fn Value::core_class(value : CoreClass) -> Value {
  CoreClassValue(value)
}

///|
fn Value::iterator(identifier : Int32) -> Value {
  IteratorValue(identifier)
}

///|
fn Value::map_entry(identifier : Int32) -> Value {
  MapEntryValue(identifier)
}

///|
/// Wren considers `false` and `null` falsey; every other value is truthy.
pub fn Value::is_truthy(self : Value) -> Bool {
  match self {
    NullValue | BoolValue(false) => false
    _ => true
  }
}

///|
/// Wren 0.4 formats numbers with 14 significant decimal digits. MoonBit's
/// shortest spelling can omit significant subnormal digits. Expand the exact
/// binary rational before applying decimal ties-to-even rounding.
fn wren_number_to_text(number : Double) -> String {
  if number.is_nan() {
    return "nan"
  }
  if number.is_pos_inf() {
    return "infinity"
  }
  if number.is_neg_inf() {
    return "-infinity"
  }
  let bits = number.reinterpret_as_uint64()
  let negative = (bits & 0x8000000000000000UL) != 0UL
  if number == 0.0 {
    return if negative { "-0" } else { "0" }
  }
  if number.abs() < 1.0e14 && number == number.to_int64().to_double() {
    return number.to_int64().to_string()
  }
  let encoded_exponent = ((bits >> 52) & 0x7ffUL).to_int()
  let significand = (bits & 0x000fffffffffffffUL) |
    (if encoded_exponent == 0 { 0UL } else { 0x0010000000000000UL })
  let exponent = if encoded_exponent == 0 {
    -1074
  } else {
    encoded_exponent - 1075
  }
  let coefficient = @bigint.BigInt::from_uint64(significand)
  let coefficient = if exponent >= 0 {
    coefficient.shl(exponent)
  } else {
    coefficient *
    @bigint.BigInt::from_int(5).pow(@bigint.BigInt::from_int(-exponent))
  }
  let raw = coefficient.to_string().to_array()
  let digits : Array[Int32] = []
  for character in raw {
    digits.push(character.to_int() - 48)
  }
  let decimal_position = digits.length() +
    (if exponent < 0 { exponent } else { 0 })
  let significant : Array[Int32] = []
  for digit_index = 0
      digit_index < digits.length() && significant.length() < 14
      digit_index = digit_index + 1 {
    significant.push(digits[digit_index])
  }
  let mut scientific_exponent = decimal_position - 1
  let mut remainder = false
  for index = 15; index < digits.length(); index = index + 1 {
    if digits[index] != 0 {
      remainder = true
    }
  }
  if digits.length() > 14 &&
    (
      digits[14] > 5 ||
      (digits[14] == 5 && (remainder || significant[13] % 2 != 0))
    ) {
    let mut carry_index = significant.length() - 1
    let mut carry = true
    while carry && carry_index >= 0 {
      if significant[carry_index] == 9 {
        significant[carry_index] = 0
        carry_index = carry_index - 1
      } else {
        significant[carry_index] = significant[carry_index] + 1
        carry = false
      }
    }
    if carry {
      significant[0] = 1
      for reset_index = 1
          reset_index < significant.length()
          reset_index = reset_index + 1 {
        significant[reset_index] = 0
      }
      scientific_exponent = scientific_exponent + 1
    }
  }
  while significant.length() > 1 && significant[significant.length() - 1] == 0 {
    ignore(significant.pop())
  }
  let mut text = if negative { "-" } else { "" }
  let digit_text = fn(digit : Int32) -> String {
    (digit + 48).unsafe_to_char().to_string()
  }
  if scientific_exponent < -4 || scientific_exponent >= 14 {
    text = text + digit_text(significant[0])
    if significant.length() > 1 {
      text = text + "."
      for digit_index = 1
          digit_index < significant.length()
          digit_index = digit_index + 1 {
        text = text + digit_text(significant[digit_index])
      }
    }
    let exponent_sign_text = if scientific_exponent >= 0 { "+" } else { "-" }
    text = text + "e" + exponent_sign_text
    let magnitude = if scientific_exponent >= 0 {
      scientific_exponent
    } else {
      -scientific_exponent
    }
    return text +
      (if magnitude < 10 { "0" } else { "" }) +
      magnitude.to_string()
  }
  let fixed_position = scientific_exponent + 1
  if fixed_position <= 0 {
    text = text + "0."
    for zero_index = fixed_position; zero_index < 0; zero_index = zero_index + 1 {
      text = text + "0"
    }
    for digit in significant {
      text = text + digit_text(digit)
    }
    return text
  }
  for digit_index = 0
      digit_index < fixed_position
      digit_index = digit_index + 1 {
    if digit_index < significant.length() {
      text = text + digit_text(significant[digit_index])
    } else {
      text = text + "0"
    }
  }
  if fixed_position < significant.length() {
    text = text + "."
    for digit_index = fixed_position
        digit_index < significant.length()
        digit_index = digit_index + 1 {
      text = text + digit_text(significant[digit_index])
    }
  }
  text
}

///|
pub fn Value::type_name(self : Value) -> String {
  match self {
    NullValue => "Null"
    BoolValue(_) => "Bool"
    NumberValue(_) => "Num"
    StringValue(_) | RawStringValue(_) => "String"
    RangeValue(_, _, _) => "Range"
    ListValue(_) => "List"
    MapValue(_) => "Map"
    SequenceValue(_) => "Sequence"
    FunctionValue(_) => "Fn"
    FiberValue(_) => "Fiber"
    ClassValue(_) => "Class"
    MetaClassValue(_) => "Class"
    UserMetaClassValue(_) => "Class"
    ClassAttributesValue(_, _) => "ClassAttributes"
    InstanceValue(_) => "Instance"
    SuperValue(_, _, _, _) => "Super"
    SuperClassValue(_, _) => "SuperClass"
    CoreClassValue(_) => "Class"
    IteratorValue(_) => "Iterator"
    MapEntryValue(_) => "MapEntry"
    SystemValue => "System"
  }
}

///|
/// Convert a primitive value to its Wren-facing textual representation.
pub fn Value::to_text(self : Value) -> String {
  match self {
    NullValue => "null"
    BoolValue(true) => "true"
    BoolValue(false) => "false"
    NumberValue(number) => wren_number_to_text(number)
    StringValue(text) => text
    RawStringValue(_) => "�"
    RangeValue(from, to, true) =>
      wren_number_to_text(from) + ".." + wren_number_to_text(to)
    RangeValue(from, to, false) =>
      wren_number_to_text(from) + "..." + wren_number_to_text(to)
    ListValue(_) => "<list>"
    MapValue(_) => "<map>"
    SequenceValue(_) => "<sequence>"
    FunctionValue(_) => "<fn>"
    FiberValue(_) => "<fiber>"
    ClassValue(_) => "<class>"
    MetaClassValue(name) => name
    UserMetaClassValue(_) => "<metaclass>"
    ClassAttributesValue(_, _) => "<class attributes>"
    InstanceValue(_) => "<instance>"
    SuperValue(_, _, _, _) => "<super>"
    SuperClassValue(_, _) => "<superclass>"
    CoreClassValue(class_value) => class_value.name()
    IteratorValue(_) => "<iterator>"
    MapEntryValue(_) => "<map entry>"
    SystemValue => "System"
  }
}
