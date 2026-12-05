///|
fn core_helper_class_source(class_value : CoreClass) -> String? {
  let source = match class_value {
    SystemClass =>
      (
        #|class System {
        #|}
      )
    ClassAttributesClass =>
      (
        #|class ClassAttributes {
        #|  construct new(attributes, methods) {
        #|    _attributes = attributes
        #|    _methods = methods
        #|  }
        #|  self { _attributes }
        #|  methods { _methods }
        #|  toString { "attributes:%(_attributes) methods:%(_methods)" }
        #|}
      )
    MapSequenceClass =>
      (
        #|class MapSequence is Sequence {
        #|  construct new(source, callback) {
        #|    _source = source
        #|    _callback = callback
        #|  }
        #|  iterate(cursor) { _source.iterate(cursor) }
        #|  iteratorValue(cursor) { _callback.call(_source.iteratorValue(cursor)) }
        #|}
      )
    WhereSequenceClass =>
      (
        #|class WhereSequence is Sequence {
        #|  construct new(source, callback) {
        #|    _source = source
        #|    _callback = callback
        #|  }
        #|  iterate(cursor) {
        #|    while (cursor = _source.iterate(cursor)) {
        #|      if (_callback.call(_source.iteratorValue(cursor))) break
        #|    }
        #|    return cursor
        #|  }
        #|  iteratorValue(cursor) { _source.iteratorValue(cursor) }
        #|}
      )
    SkipSequenceClass =>
      (
        #|class SkipSequence is Sequence {
        #|  construct new(source, count) {
        #|    _source = source
        #|    _limit = count
        #|  }
        #|  iterate(cursor) {
        #|    if (cursor) return _source.iterate(cursor)
        #|    cursor = _source.iterate(cursor)
        #|    var remaining = _limit
        #|    while (remaining > 0 && cursor) {
        #|      cursor = _source.iterate(cursor)
        #|      remaining = remaining - 1
        #|    }
        #|    return cursor
        #|  }
        #|  iteratorValue(cursor) { _source.iteratorValue(cursor) }
        #|}
      )
    TakeSequenceClass =>
      (
        #|class TakeSequence is Sequence {
        #|  construct new(source, count) {
        #|    _source = source
        #|    _limit = count
        #|  }
        #|  iterate(cursor) {
        #|    if (!cursor) _taken = 1 else _taken = _taken + 1
        #|    return _taken > _limit ? null : _source.iterate(cursor)
        #|  }
        #|  iteratorValue(cursor) { _source.iteratorValue(cursor) }
        #|}
      )
    StringByteSequenceClass =>
      (
        #|class StringByteSequence is Sequence {
        #|  construct new(source) { _source = source }
        #|  [index] { _source.byteAt_(index) }
        #|  iterate(cursor) { _source.iterateByte_(cursor) }
        #|  iteratorValue(cursor) { _source.byteAt_(cursor) }
        #|  count { _source.byteCount_ }
        #|}
      )
    StringCodePointSequenceClass =>
      (
        #|class StringCodePointSequence is Sequence {
        #|  construct new(source) { _source = source }
        #|  [index] { _source.codePointAt_(index) }
        #|  iterate(cursor) { _source.iterate(cursor) }
        #|  iteratorValue(cursor) { _source.codePointAt_(cursor) }
        #|  count { _source.count }
        #|}
      )
    MapKeySequenceClass =>
      (
        #|class MapKeySequence is Sequence {
        #|  construct new(source) { _source = source }
        #|  iterate(cursor) { _source.iterate(cursor) }
        #|  iteratorValue(cursor) { _source.keyIteratorValue_(cursor) }
        #|}
      )
    MapValueSequenceClass =>
      (
        #|class MapValueSequence is Sequence {
        #|  construct new(source) { _source = source }
        #|  iterate(cursor) { _source.iterate(cursor) }
        #|  iteratorValue(cursor) { _source.valueIteratorValue_(cursor) }
        #|}
      )
    MapEntryClass =>
      (
        #|class MapEntry {
        #|  construct new(key, value) {
        #|    _key = key
        #|    _value = value
        #|  }
        #|  key { _key }
        #|  value { _value }
        #|  toString { "%(_key):%(_value)" }
        #|}
      )
    _ => return None
  }
  Some(source)
}

///|
fn core_list_sort_helper(
  receiver : Value,
  name : String,
  context : RuntimeContext,
) -> Int32 {
  let source = if name == "partition_" {
    (
      #|Fn.new { |low, high, callback|
      #|  var pivot = items[high]
      #|  var boundary = low - 1
      #|  for (cursor in low..(high - 1)) {
      #|    if (callback.call(items[cursor], pivot)) {
      #|      boundary = boundary + 1
      #|      var saved = items[boundary]
      #|      items[boundary] = items[cursor]
      #|      items[cursor] = saved
      #|    }
      #|  }
      #|  var saved = items[boundary + 1]
      #|  items[boundary + 1] = items[high]
      #|  items[high] = saved
      #|  return boundary + 1
      #|}
    )
  } else {
    (
      #|Fn.new { |low, high, callback|
      #|  var pending = [[low, high]]
      #|  while (!pending.isEmpty) {
      #|    var range = pending.removeAt(-1)
      #|    low = range[0]
      #|    high = range[1]
      #|    if (low < high) {
      #|      var pivot = items.partition_(low, high, callback)
      #|      pending.add([pivot + 1, high])
      #|      pending.add([low, pivot - 1])
      #|    }
      #|  }
      #|}
    )
  }
  let environment = Environment::new()
  bind_core_globals(environment)
  ignore(environment.bind("items", receiver))
  core_protocol_closure(source, environment, context)
}
