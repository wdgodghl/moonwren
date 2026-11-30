for (value in [-3.5, -2.5, -1.5, -0.5, 0.5, 1.5, 2.5, 3.5]) {
  System.print(value.round)
}
for (value in [
  0.49999999999999994, 0.5, 0.5000000000000001,
  1.4999999999999998, 1.5, 1.5000000000000002,
  2.4999999999999996, 2.5, 2.5000000000000004,
  3.4999999999999996, 3.5, 3.5000000000000004
]) {
  System.print(value.round)
  System.print((-value).round)
}
// Construct subnormal inputs at runtime: Wren's C-library literal-underflow
// diagnostics differ between platforms, while their rounding agrees.
for (value in [
  0, -0, 0.25, -0.25,
  Num.smallest / 4503599627370496, -Num.smallest / 4503599627370496
]) {
  System.print(value.round == 0)
  System.print(1 / value.round == -Num.infinity)
}
System.print(4503599627370495.5.round == 4503599627370496)
System.print((-4503599627370495.5).round == -4503599627370496)
System.print(9007199254740992.round == 9007199254740992)
System.print(Num.largest.round == Num.largest)
System.print((-Num.largest).round == -Num.largest)
System.print(Num.smallest.round == 0)
System.print(1 / (-Num.smallest).round == -Num.infinity)
System.print(Num.infinity.round == Num.infinity)
System.print((-Num.infinity).round == -Num.infinity)
System.print(Num.nan.round.isNan)
for (text in [
  "0.49999999999999994", "0.5", "0.5000000000000001",
  "1.4999999999999998", "1.5", "1.5000000000000002",
  "2.4999999999999996", "2.5", "2.5000000000000004",
  "3.4999999999999996", "3.5", "3.5000000000000004"
]) {
  System.print(Num.fromString(text).round)
  System.print(Num.fromString("-" + text).round)
}
