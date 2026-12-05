for (text in ["", " ", "\t\r\n\v\f", "-0", "+0", "0x10", "-0X1.8P+2",
              "0x.8", "0x1.", "0x", ".5", "1.", " 1 ", "\u00a01", "1\u00a0",
              "1\0", "0e99999", "1e99999", "1e-99999", "1e999x", "1e-999x",
              "0x0p99999", "0x1p-1074", "0x1p-1075", "inf", "+INFINITY", "-inf",
              "infinit", "infinite", "1e+", "0x1p+"]) {
  System.print(Fiber.new { Num.fromString(text) }.try())
}
System.print(1 / Num.fromString("-0"))
System.print(Fiber.new { Num.fromString(42) }.try())
System.print(0x)
System.print(0x7fffffffffffffff)
