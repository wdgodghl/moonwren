///|
priv enum NumberTextResult {
  NumberTextParsed(Double)
  NumberTextInvalid
  NumberTextOutOfRange
}

///|
/// Source hexadecimal literals use Wren's signed 64-bit strtoll path;
/// Num.fromString instead uses floating-point hexadecimal conversion.
fn parse_wren_number_literal(text : String) -> NumberTextResult {
  let bytes = utf8_bytes(text)
  if bytes.length() >= 2 && bytes[0] == 48 && bytes[1] == 120 {
    let mut value = 0UL
    for index = 2; index < bytes.length(); index = index + 1 {
      let digit = number_text_hex(bytes[index]).to_uint64()
      if value > (0x7fffffffffffffffUL - digit) / 16UL {
        return NumberTextOutOfRange
      }
      value = value * 16UL + digit
    }
    NumberTextParsed(value.to_double())
  } else {
    parse_wren_number_text(bytes)
  }
}

///|
fn number_text_space(byte : Int32) -> Bool {
  byte == 32 || (byte >= 9 && byte <= 13)
}

///|
fn number_text_decimal(byte : Int32) -> Bool {
  byte >= 48 && byte <= 57
}

///|
fn number_text_hex(byte : Int32) -> Int32 {
  if number_text_decimal(byte) {
    byte - 48
  } else if byte >= 65 && byte <= 70 {
    byte - 55
  } else if byte >= 97 && byte <= 102 {
    byte - 87
  } else {
    -1
  }
}

///|
fn number_text_word(bytes : Array[Int32], start : Int32, word : String) -> Bool {
  let letters = word.to_array()
  if start + letters.length() > bytes.length() {
    return false
  }
  for offset = 0; offset < letters.length(); offset = offset + 1 {
    let byte = bytes[start + offset]
    let lower = if byte >= 65 && byte <= 90 { byte + 32 } else { byte }
    if lower != letters[offset].to_int() {
      return false
    }
  }
  true
}

///|
/// Return the original position when an exponent marker has no digits.
fn number_text_exponent(
  bytes : Array[Int32],
  marker : Int32,
) -> (Double, Int32) {
  let mut cursor = marker + 1
  let mut negative = false
  if cursor < bytes.length() && (bytes[cursor] == 43 || bytes[cursor] == 45) {
    negative = bytes[cursor] == 45
    cursor = cursor + 1
  }
  let first = cursor
  let mut exponent = 0.0
  while cursor < bytes.length() && number_text_decimal(bytes[cursor]) {
    if exponent < 1.0e20 {
      exponent = exponent * 10.0 + (bytes[cursor] - 48).to_double()
    }
    cursor = cursor + 1
  }
  if cursor == first {
    (0.0, marker)
  } else {
    (if negative { -exponent } else { exponent }, cursor)
  }
}

///|
/// Exact binary subnormals need no decimal underflow diagnostic. Cancel
/// trailing decimal zeroes first, then test the remaining denominator's fives.
fn decimal_subnormal_is_exact(digits : Array[Int32], scale : Double) -> Bool {
  let mut first = 0
  let mut end = digits.length()
  let mut exponent = scale
  while first < end && digits[first] == 0 {
    first = first + 1
  }
  while end > first && digits[end - 1] == 0 {
    end = end - 1
    exponent = exponent + 1.0
  }
  if first == end || exponent >= 0.0 {
    return true
  }
  if exponent < -1074.0 {
    return false
  }
  let coefficient : Array[Int32] = []
  for cursor = first; cursor < end; cursor = cursor + 1 {
    coefficient.push(digits[cursor])
  }
  first = 0
  for remaining = (-exponent).to_int(); remaining > 0; remaining = remaining - 1 {
    if coefficient[coefficient.length() - 1] % 5 != 0 {
      return false
    }
    let mut carry = 0
    for cursor = first; cursor < coefficient.length(); cursor = cursor + 1 {
      let value = carry * 10 + coefficient[cursor]
      coefficient[cursor] = value / 5
      carry = value % 5
    }
    while first + 1 < coefficient.length() && coefficient[first] == 0 {
      first = first + 1
    }
  }
  true
}

///|
/// Round an arbitrarily long hexadecimal significand once, directly into
/// binary64, using a guard bit and a sticky bit instead of intermediate doubles.
fn number_text_hex_value(
  digits : Array[Int32],
  scale : Double,
  negative : Bool,
) -> NumberTextResult {
  let sign = if negative { 0x8000000000000000UL } else { 0UL }
  let mut first = 0
  while first < digits.length() && digits[first] == 0 {
    first = first + 1
  }
  if first == digits.length() {
    return NumberTextParsed(sign.reinterpret_as_double())
  }
  let leading = digits[first]
  let width = if leading >= 8 {
    4
  } else if leading >= 4 {
    3
  } else if leading >= 2 {
    2
  } else {
    1
  }
  let bits = (digits.length() - first - 1).to_double() * 4.0 + width.to_double()
  let mut exponent = scale + bits - 1.0
  if exponent > 1023.0 || exponent < -1075.0 {
    return NumberTextOutOfRange
  }
  let subnormal = exponent < -1022.0
  let keep = if subnormal { (exponent + 1075.0).to_int() } else { 53 }
  let mut significand = 0UL
  let mut used = 0
  let mut has_guard = false
  let mut round_bit = false
  let mut sticky = false
  for cursor = first; cursor < digits.length(); cursor = cursor + 1 {
    let high = if cursor == first { width - 1 } else { 3 }
    for bit = high; bit >= 0; bit = bit - 1 {
      let value = (digits[cursor] >> bit) & 1
      if used < keep {
        significand = (significand << 1) | value.to_uint64()
        used = used + 1
      } else if !has_guard {
        has_guard = true
        round_bit = value != 0
      } else if value != 0 {
        sticky = true
      }
    }
  }
  if used < keep {
    significand = significand << (keep - used)
  }
  let inexact = round_bit || sticky
  if round_bit && (sticky || (significand & 1UL) != 0UL) {
    significand = significand + 1UL
  }
  if subnormal {
    if significand < 0x0010000000000000UL && inexact {
      return NumberTextOutOfRange
    }
    return NumberTextParsed((sign | significand).reinterpret_as_double())
  }
  if significand == 0x0020000000000000UL {
    significand = significand >> 1
    exponent = exponent + 1.0
  }
  if exponent > 1023.0 {
    return NumberTextOutOfRange
  }
  let encoded = ((exponent.to_int() + 1023).to_uint64() << 52) |
    (significand & 0x000fffffffffffffUL) |
    sign
  NumberTextParsed(encoded.reinterpret_as_double())
}

///|
fn parse_wren_number_text(bytes : Array[Int32]) -> NumberTextResult {
  if bytes.is_empty() {
    return NumberTextInvalid
  }
  let mut start = 0
  while start < bytes.length() && number_text_space(bytes[start]) {
    start = start + 1
  }
  // Wren's nonempty whitespace-only case follows strtod's unconsumed end pointer.
  if start == bytes.length() {
    return NumberTextParsed(0.0)
  }
  let token_start = start
  let mut negative = false
  if bytes[start] == 43 || bytes[start] == 45 {
    negative = bytes[start] == 45
    start = start + 1
  }
  let mut end = start
  let result = if number_text_word(bytes, start, "inf") {
    end = start +
      (if number_text_word(bytes, start, "infinity") { 8 } else { 3 })
    NumberTextParsed(
      if negative {
        -@double.infinity
      } else {
        @double.infinity
      },
    )
  } else if number_text_word(bytes, start, "nan") {
    end = start + 3
    if end < bytes.length() && bytes[end] == 40 {
      let mut cursor = end + 1
      while cursor < bytes.length() &&
            (
              number_text_decimal(bytes[cursor]) ||
              (bytes[cursor] >= 65 && bytes[cursor] <= 90) ||
              (bytes[cursor] >= 97 && bytes[cursor] <= 122) ||
              bytes[cursor] == 95
            ) {
        cursor = cursor + 1
      }
      if cursor < bytes.length() && bytes[cursor] == 41 {
        end = cursor + 1
      }
    }
    let sign = if negative { 0x8000000000000000UL } else { 0UL }
    NumberTextParsed((sign | 0x7ff8000000000000UL).reinterpret_as_double())
  } else {
    let mut hexadecimal = start + 1 < bytes.length() &&
      bytes[start] == 48 &&
      (bytes[start + 1] == 120 || bytes[start + 1] == 88)
    let digits : Array[Int32] = []
    let mut fraction = 0
    let mut after_point = false
    let mut cursor = if hexadecimal { start + 2 } else { start }
    while cursor < bytes.length() {
      let digit = if hexadecimal {
        number_text_hex(bytes[cursor])
      } else if number_text_decimal(bytes[cursor]) {
        bytes[cursor] - 48
      } else {
        -1
      }
      if digit >= 0 {
        digits.push(digit)
        if after_point {
          fraction = fraction + 1
        }
      } else if bytes[cursor] == 46 && !after_point {
        after_point = true
      } else {
        break
      }
      cursor = cursor + 1
    }
    if digits.is_empty() {
      if !hexadecimal {
        return NumberTextInvalid
      }
      // An incomplete 0x prefix still has the valid decimal prefix zero.
      hexadecimal = false
      cursor = start + 1
      digits.push(0)
      fraction = 0
    }
    let mut exponent = 0.0
    if cursor < bytes.length() &&
      (if hexadecimal {
        bytes[cursor] == 112 || bytes[cursor] == 80
      } else {
        bytes[cursor] == 101 || bytes[cursor] == 69
      }) {
      let (value, next) = number_text_exponent(bytes, cursor)
      exponent = value
      cursor = next
    }
    end = cursor
    if hexadecimal {
      number_text_hex_value(
        digits,
        exponent - 4.0 * fraction.to_double(),
        negative,
      )
    } else {
      let mut nonzero = false
      for digit in digits {
        if digit != 0 {
          nonzero = true
        }
      }
      if !nonzero {
        NumberTextParsed(
          (if negative { 0x8000000000000000UL } else { 0UL }).reinterpret_as_double(),
        )
      } else {
        let token : Array[Char] = []
        for index = token_start; index < end; index = index + 1 {
          token.push(bytes[index].unsafe_to_char())
        }
        let text = String::from_array(token)
        let number = @string.parse_double(text[:]) catch {
          _ => return NumberTextOutOfRange
        }
        let magnitude = number.abs()
        if number.is_inf() ||
          magnitude == 0.0 ||
          (
            magnitude < 2.2250738585072014e-308 &&
            !decimal_subnormal_is_exact(digits, exponent - fraction.to_double())
          ) {
          NumberTextOutOfRange
        } else {
          NumberTextParsed(number)
        }
      }
    }
  }
  // ERANGE takes precedence over an otherwise invalid trailing character.
  if result is NumberTextOutOfRange {
    return result
  }
  while end < bytes.length() && number_text_space(bytes[end]) {
    end = end + 1
  }
  if end == bytes.length() {
    result
  } else {
    NumberTextInvalid
  }
}
