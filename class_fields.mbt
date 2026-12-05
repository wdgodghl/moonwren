///|
/// Count lexical instance-field slots, including fields captured by closures.
/// A nested class owns its method fields independently of the enclosing class.
fn class_own_field_count(methods : Array[MethodDecl]) -> Int32 {
  let fields : Array[String] = []
  let statements : Array[Stmt] = []
  let expressions : Array[Expr] = []
  for declaration in methods {
    for statement in declaration.body {
      statements.push(statement)
    }
  }
  let mut statement_index = 0
  let mut expression_index = 0
  while statement_index < statements.length() ||
        expression_index < expressions.length() {
    if statement_index < statements.length() {
      let statement = statements[statement_index]
      statement_index = statement_index + 1
      match statement {
        ExpressionStatement(expression, _) => expressions.push(expression)
        VariableStatement(_, value, _) | ReturnStatement(value, _) =>
          if value is Some(expression) {
            expressions.push(expression)
          }
        BlockStatement(body, _) =>
          for item in body {
            statements.push(item)
          }
        IfStatement(condition, yes, no, _) => {
          expressions.push(condition)
          statements.push(yes)
          if no is Some(other) {
            statements.push(other)
          }
        }
        WhileStatement(condition, body, _)
        | ForStatement(_, condition, body, _) => {
          expressions.push(condition)
          statements.push(body)
        }
        ClassStatement(_, superclass, _, _, _, _) =>
          if superclass is Some(expression) {
            expressions.push(expression)
          }
        BreakStatement(_) | ContinueStatement(_) | ImportStatement(_, _, _) =>
          ()
      }
    } else {
      let expression = expressions[expression_index]
      expression_index = expression_index + 1
      match expression {
        FieldGet(name, _) =>
          if !string_array_contains(fields, name) {
            fields.push(name)
          }
        FieldAssign(name, value, _) => {
          if !string_array_contains(fields, name) {
            fields.push(name)
          }
          expressions.push(value)
        }
        Assign(_, value, _)
        | StaticFieldAssign(_, value, _)
        | PropertyGet(value, _, _)
        | Unary(_, value, _)
        | Grouping(value, _) => expressions.push(value)
        SubscriptGet(left, right, _)
        | Binary(left, _, right, _)
        | PropertySet(left, _, right, _) => {
          expressions.push(left)
          expressions.push(right)
        }
        SubscriptSet(first, second, third, _)
        | Conditional(first, second, third, _) => {
          expressions.push(first)
          expressions.push(second)
          expressions.push(third)
        }
        ListLiteral(items, _) | SuperConstructorCall(items, _) =>
          for item in items {
            expressions.push(item)
          }
        MapLiteral(items, _) =>
          for item in items {
            expressions.push(item.key)
            expressions.push(item.value)
          }
        MethodCall(receiver, _, arguments, _) => {
          expressions.push(receiver)
          for item in arguments {
            expressions.push(item)
          }
        }
        FunctionLiteral(_, body, _) =>
          for item in body {
            statements.push(item)
          }
        Literal(_, _)
        | Variable(_, _)
        | StaticFieldGet(_, _)
        | FiberCallResume(_, _, _, _)
        | FiberSequenceResume(_, _, _, _, _, _, _, _, _) => ()
      }
    }
  }
  fields.length()
}
