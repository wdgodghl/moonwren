///|
fn rounding_vm() -> (@moonwren.Vm, @moonwren.VmHandle) raise {
  let vm = @moonwren.Vm::new(
    @moonwren.VmLimits::standard(100000),
    fn(_, name) { @moonwren.ModuleLoadFailed(name) },
    [],
    [],
  )
  match vm.interpret("main", "var round = Fn.new { |value| value.round }\n") {
    @moonwren.ProgramCompleted(_, _) => ()
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  let handle = match vm.capture("main", "round") {
    @moonwren.VmHandleCreated(handle) => handle
    @moonwren.VmHandleFailed(issue) => fail(issue.message)
  }
  (vm, handle)
}

///|
fn round_from_host(
  vm : @moonwren.Vm,
  handle : @moonwren.VmHandle,
  value : Double,
) -> Double raise {
  match vm.call(handle, [@moonwren.Value::number(value)]) {
    @moonwren.ProgramCompleted(result, _) =>
      match result.as_number() {
        @moonwren.ValueConverted(number) => number
        @moonwren.ValueConversionFailed(_, _) =>
          fail("round must return a number")
      }
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
}

///|
fn expect_numeric_bits(source : String, expected : UInt64) -> Unit raise {
  match @moonwren.evaluate(source) {
    @moonwren.EvaluationSucceeded(result) =>
      match result.as_number() {
        @moonwren.ValueConverted(number) =>
          assert_eq(number.reinterpret_as_uint64(), expected)
        _ => fail("expected a number: " + source)
      }
    @moonwren.EvaluationFailed(issue) => fail(issue.message)
  }
}

///|
test "numeric text preserves hexadecimal rounding signed zero and subnormals" {
  for
    (text, bits) in [
      ("0x1.00000000000008p0", 0x3ff0000000000000UL),
      ("0x1.00000000000018p0", 0x3ff0000000000002UL),
      ("0x1.fffffffffffffp1023", 0x7fefffffffffffffUL),
      ("0x1p-1074", 1UL),
      ("-0x1p-1074", 0x8000000000000001UL),
      ("-0e99999", 0x8000000000000000UL),
      ("0x0p99999", 0UL),
      ("+inf", 0x7ff0000000000000UL),
    ] {
    expect_numeric_bits("Num.fromString(\"\{text}\")", bits)
  }
  expect_numeric_bits("0x7fffffffffffffff", 0x43e0000000000000UL)
  expect_numeric_bits("0x20000000000001", 0x4340000000000000UL)
}

///|
test "numeric text accepts NaN and raw byte strings through the host API" {
  let vm = @moonwren.Vm::new(
    @moonwren.VmLimits::standard(100000),
    fn(_, name) { @moonwren.ModuleLoadFailed(name) },
    [],
    [],
  )
  match
    vm.interpret(
      "main", "var parse = Fn.new { |text| Num.fromString(text) }\nSystem.print(Num.fromString(\"-NaN(payload)\").isNan)\n",
    ) {
    @moonwren.ProgramCompleted(_, output) => assert_eq(output, ["true"])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  let handle = match vm.capture("main", "parse") {
    @moonwren.VmHandleCreated(handle) => handle
    @moonwren.VmHandleFailed(issue) => fail(issue.message)
  }
  match vm.call(handle, [@moonwren.RawStringValue([48, 120, 49, 48])]) {
    @moonwren.ProgramCompleted(value, _) =>
      assert_eq(value, @moonwren.Value::number(16.0))
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
  vm.close()
}

///|
fn rounding_decimal_cases() -> Array[(String, UInt64)] {
  [
    ("0.49999999999999994", 0x3fdf_ffff_ffff_ffffUL),
    ("0.5", 0x3fe0_0000_0000_0000UL),
    ("0.5000000000000001", 0x3fe0_0000_0000_0001UL),
    ("1.4999999999999998", 0x3ff7_ffff_ffff_ffffUL),
    ("1.5000000000000002", 0x3ff8_0000_0000_0001UL),
    ("2.4999999999999996", 0x4003_ffff_ffff_ffffUL),
    ("2.5000000000000004", 0x4004_0000_0000_0001UL),
    ("3.4999999999999996", 0x400b_ffff_ffff_ffffUL),
    ("3.5000000000000004", 0x400c_0000_0000_0001UL),
    ("0.1", 0x3fb9_9999_9999_999aUL),
    ("2.2250738585072014e-308", 0x0010_0000_0000_0000UL),
    ("1.7976931348623157e308", 0x7fef_ffff_ffff_ffffUL),
    ("4503599627370495.5", 0x432f_ffff_ffff_ffffUL),
  ]
}

///|
test "decimal literals preserve binary64 rounding boundaries and finite extremes" {
  for (text, bits) in rounding_decimal_cases() {
    expect_numeric_bits(text, bits)
    expect_numeric_bits("-" + text, bits | 0x8000_0000_0000_0000UL)
  }
  expect_numeric_bits("0.0", 0UL)
  expect_numeric_bits("-0.0", 0x8000_0000_0000_0000UL)
}

///|
test "Num.fromString preserves binary64 rounding boundaries and finite extremes" {
  for (text, bits) in rounding_decimal_cases() {
    expect_numeric_bits("Num.fromString(\"" + text + "\")", bits)
    expect_numeric_bits(
      "Num.fromString(\"-" + text + "\")",
      bits | 0x8000_0000_0000_0000UL,
    )
  }
}

///|
test "Num.round rounds positive and negative ties away from zero" {
  let source =
    #|for (value in [-3.5, -2.5, -1.5, -0.5, 0.5, 1.5, 2.5, 3.5]) {
    #|  System.print(value.round)
    #|}
  match @moonwren.run(source) {
    @moonwren.ProgramCompleted(_, output) =>
      assert_eq(output, ["-4", "-3", "-2", "-1", "1", "2", "3", "4"])
    @moonwren.ProgramFailed(issues, _) => fail(issues[0].message)
  }
}

///|
test "Num.round distinguishes the immediate binary64 neighbors of half integers" {
  let (vm, handle) = rounding_vm()
  let cases : Array[(UInt64, Double)] = [
    (0x3fdf_ffff_ffff_ffffUL, 0.0),
    (0x3fe0_0000_0000_0000UL, 1.0),
    (0x3fe0_0000_0000_0001UL, 1.0),
    (0x3ff7_ffff_ffff_ffffUL, 1.0),
    (0x3ff8_0000_0000_0000UL, 2.0),
    (0x3ff8_0000_0000_0001UL, 2.0),
    (0x4003_ffff_ffff_ffffUL, 2.0),
    (0x4004_0000_0000_0000UL, 3.0),
    (0x4004_0000_0000_0001UL, 3.0),
    (0x400b_ffff_ffff_ffffUL, 3.0),
    (0x400c_0000_0000_0000UL, 4.0),
    (0x400c_0000_0000_0001UL, 4.0),
    (0x432f_ffff_ffff_fffeUL, 4503599627370495.0),
    (0x432f_ffff_ffff_ffffUL, 4503599627370496.0),
    (0x4330_0000_0000_0000UL, 4503599627370496.0),
  ]
  for (bits, expected) in cases {
    for sign in [0UL, 0x8000_0000_0000_0000UL] {
      let actual = round_from_host(
        vm,
        handle,
        (bits | sign).reinterpret_as_double(),
      )
      assert_eq(
        actual.reinterpret_as_uint64(),
        expected.reinterpret_as_uint64() | sign,
      )
    }
  }
  vm.close()
}

///|
test "Num.round preserves signed zero and handles finite extremes infinity and NaN" {
  let (vm, handle) = rounding_vm()
  for sign in [0UL, 0x8000_0000_0000_0000UL] {
    for bits in [0UL, 1UL, 0x0010_0000_0000_0000UL, 0x3fd0_0000_0000_0000UL] {
      assert_eq(
        round_from_host(vm, handle, (bits | sign).reinterpret_as_double()).reinterpret_as_uint64(),
        sign,
      )
    }
    for
      bits in [
        0x4330_0000_0000_0001UL, 0x4340_0000_0000_0000UL, 0x7fef_ffff_ffff_ffffUL,
        0x7ff0_0000_0000_0000UL,
      ] {
      assert_eq(
        round_from_host(vm, handle, (bits | sign).reinterpret_as_double()).reinterpret_as_uint64(),
        bits | sign,
      )
    }
    assert_true(
      round_from_host(
        vm,
        handle,
        (0x7ff8_0000_0000_0000UL | sign).reinterpret_as_double(),
      ).is_nan(),
    )
  }
  vm.close()
}
