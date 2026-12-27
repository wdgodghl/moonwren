///|
fn undefined_module_export(
  specifier : String,
  name : String,
  module_environment : Environment,
  span : SourceSpan,
  context : RuntimeContext,
) -> Diagnostic {
  for module_value in context.modules {
    if module_value.state == 0 &&
      physical_equal(module_value.environment, module_environment) {
      return Diagnostic::new(
        Runtime,
        UndefinedExport,
        "circular import of '\{specifier}' from '\{context.current_source}': '\{name}' is unavailable while initializing '\{module_value.name}'",
        span,
      ).with_source(context.current_source)
    }
  }
  Diagnostic::new(
    Runtime,
    UndefinedExport,
    "module '\{specifier}' does not define '\{name}'",
    span,
  ).with_source(context.current_source)
}

///|
fn bind_imported_values(
  specifier : String,
  bindings : Array[ImportBinding],
  module_environment : Environment,
  environment : Environment,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberStatementStep {
  for binding in bindings {
    let value = match module_environment.get(binding.name) {
      Some(value) => value
      None =>
        return FiberStatementFailed(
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
      return FiberStatementFailed(
        Diagnostic::new(
          Runtime,
          DuplicateVariable,
          "imported name '\{binding.local_name}' is already declared in this scope",
          span,
        ).with_source(context.current_source),
      )
    }
  }
  FiberStatementCompleted(StatementCompleted(Value::null()))
}

///|
fn continue_fiber_module(
  step : FiberStatementStep,
  module_index : Int32,
  module_name : String,
  importer : String,
  specifier : String,
  bindings : Array[ImportBinding],
  environment : Environment,
  span : SourceSpan,
  context : RuntimeContext,
) -> FiberStatementStep {
  let import_frame = CallFrame::new("import \"\{specifier}\"", importer, span)
  match step {
    FiberStatementReady => abort("module statement was not executed")
    FiberStatementFailed(issue) => {
      context.modules[module_index].state = 2
      context.current_source = importer
      FiberStatementFailed(
        issue.with_source(module_name).with_frame(import_frame),
      )
    }
    FiberStatementYielded(value, continuation) => {
      context.current_source = importer
      FiberStatementYielded(value, fn(resumed) {
        context.current_source = module_name
        continue_fiber_module(
          continuation(resumed),
          module_index,
          module_name,
          importer,
          specifier,
          bindings,
          environment,
          span,
          context,
        )
      })
    }
    FiberStatementCompleted(result) =>
      match result {
        StatementCompleted(_) => {
          context.modules[module_index].state = 1
          let module_environment = context.modules[module_index].environment
          context.current_source = importer
          bind_imported_values(
            specifier, bindings, module_environment, environment, span, context,
          )
        }
        StatementFailed(issue) => {
          context.modules[module_index].state = 2
          context.current_source = importer
          FiberStatementFailed(
            issue.with_source(module_name).with_frame(import_frame),
          )
        }
        StatementReturned(_, return_span) => {
          context.modules[module_index].state = 2
          context.current_source = importer
          FiberStatementFailed(
            Diagnostic::new(
              Runtime,
              ReturnOutsideFunction,
              "return can only be used inside a function",
              return_span,
            ).with_source(module_name),
          )
        }
        StatementBroken(control_span) | StatementContinued(control_span) => {
          context.modules[module_index].state = 2
          context.current_source = importer
          FiberStatementFailed(
            Diagnostic::new(
              Runtime,
              BreakOutsideLoop,
              "loop control cannot escape a module",
              control_span,
            ).with_source(module_name),
          )
        }
      }
  }
}

///|
fn prepare_fiber_import(
  specifier : String,
  bindings : Array[ImportBinding],
  span : SourceSpan,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let importer = context.current_source
  let loaded = match optional_module_source(specifier) {
    Some(source) => ModuleLoaded(specifier, source)
    None => (context.loader)(importer, specifier)
  }
  let (module_name, source) = match loaded {
    ModuleLoadFailed(message) =>
      return FiberStatementFailed(
        Diagnostic::new(Runtime, ModuleNotFound, message, span).with_source(
          importer,
        ),
      )
    ModuleLoaded(name, source) => (name, source)
  }
  if source.length() > context.max_source_characters {
    return FiberStatementFailed(
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "module '\{module_name}' exceeds the source size limit",
        span,
      ).with_source(importer),
    )
  }
  match find_runtime_module(context, module_name) {
    Some(index) =>
      if context.modules[index].state == 2 {
        return FiberStatementFailed(
          Diagnostic::new(
            Runtime,
            ModuleNotFound,
            "module '\{module_name}' previously failed to load",
            span,
          ).with_source(importer),
        )
      } else {
        return bind_imported_values(
          specifier,
          bindings,
          context.modules[index].environment,
          environment,
          span,
          context,
        )
      }
    None => ()
  }
  if context.modules.length() >= context.max_modules {
    return FiberStatementFailed(
      Diagnostic::new(
        Runtime,
        ExecutionLimit,
        "module count limit exceeded",
        span,
      ).with_source(importer),
    )
  }
  let module_environment = Environment::new()
  bind_core_globals(module_environment)
  let module_index = context.modules.length()
  context.modules.push({
    name: module_name,
    environment: module_environment,
    state: 0,
  })
  let statements = match parse_program(source) {
    ProgramParseFailed(issues) => {
      context.modules[module_index].state = 2
      return FiberStatementFailed(
        Diagnostic::new(
          Runtime,
          issues[0].code,
          "could not compile module '\{specifier}': \{issues[0].message}",
          span,
        ).with_source(importer),
      )
    }
    ProgramParsed(statements) => statements
  }
  let resolution_issues = resolve_program(statements)
  if !resolution_issues.is_empty() {
    context.modules[module_index].state = 2
    return FiberStatementFailed(
      Diagnostic::new(
        Runtime,
        resolution_issues[0].code,
        "could not compile module '\{specifier}': \{resolution_issues[0].message}",
        span,
      ).with_source(importer),
    )
  }
  for statement in statements {
    match statement {
      VariableStatement(binding_name, _, _)
      | ClassStatement(binding_name, _, _, _, _, _) =>
        if !module_environment.has_current(binding_name) {
          ignore(module_environment.bind(binding_name, Value::null()))
        }
      ImportStatement(_, imported_bindings, _) =>
        for binding in imported_bindings {
          if !module_environment.has_current(binding.local_name) {
            ignore(module_environment.bind(binding.local_name, Value::null()))
          }
        }
      _ => ()
    }
  }
  context.current_source = module_name
  continue_fiber_module(
    execute_fiber_sequence(
      statements,
      0,
      Value::null(),
      module_environment,
      context,
    ),
    module_index,
    module_name,
    importer,
    specifier,
    bindings,
    environment,
    span,
    context,
  )
}

///|
fn prepare_fiber_statement(
  statement : Stmt,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let span = match statement {
    ImportStatement(_, _, span)
    | ExpressionStatement(_, span)
    | VariableStatement(_, Some(_), span)
    | ReturnStatement(Some(_), span) => span
    _ => return FiberStatementReady
  }
  if context.step(span, environment) is Some(issue) {
    return FiberStatementFailed(issue)
  }
  match statement {
    ImportStatement(specifier, bindings, span) =>
      prepare_fiber_import(specifier, bindings, span, environment, context)
    ExpressionStatement(expression, span) =>
      match prepare_fiber_expression(expression, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberStatementCompleted(
            execute_prepared_statement_in(
              ExpressionStatement(prepared, span),
              environment,
              context,
            ),
          )
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberStatementYielded(yielded, fn(resumed) {
            execute_fiber_statement(
              ExpressionStatement(continuation(resumed), span),
              environment,
              context,
            )
          })
      }
    VariableStatement(name, Some(initializer), span) =>
      match prepare_fiber_expression(initializer, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberStatementCompleted(
            execute_prepared_statement_in(
              VariableStatement(name, Some(prepared), span),
              environment,
              context,
            ),
          )
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberStatementYielded(yielded, fn(resumed) {
            execute_fiber_statement(
              VariableStatement(name, Some(continuation(resumed)), span),
              environment,
              context,
            )
          })
      }
    ReturnStatement(Some(value), span) =>
      match prepare_fiber_expression(value, environment, context) {
        FiberExpressionReady(prepared) =>
          FiberStatementCompleted(
            execute_prepared_statement_in(
              ReturnStatement(Some(prepared), span),
              environment,
              context,
            ),
          )
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(yielded, continuation) =>
          FiberStatementYielded(yielded, fn(resumed) {
            execute_fiber_statement(
              ReturnStatement(Some(continuation(resumed)), span),
              environment,
              context,
            )
          })
      }
    _ => FiberStatementReady
  }
}

///|
fn continue_fiber_sequence(
  step : FiberStatementStep,
  statements : Array[Stmt],
  next : Int32,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberStatementReady => abort("fiber statement was not executed")
    FiberStatementFailed(issue) => FiberStatementFailed(issue)
    FiberStatementYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_sequence(
          continuation(resumed),
          statements,
          next,
          last,
          environment,
          context,
        )
      })
    FiberStatementCompleted(result) =>
      match result {
        StatementCompleted(value) =>
          execute_fiber_sequence(statements, next, value, environment, context)
        StatementReturned(_, _)
        | StatementBroken(_)
        | StatementContinued(_)
        | StatementFailed(_) => FiberStatementCompleted(result)
      }
  }
}

///|
fn execute_fiber_sequence(
  statements : Array[Stmt],
  next : Int32,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let mut index = next
  let mut result = last
  while index < statements.length() {
    let step = execute_fiber_statement(statements[index], environment, context)
    match step {
      FiberStatementCompleted(StatementCompleted(value)) => result = value
      _ =>
        return continue_fiber_sequence(
          step,
          statements,
          index + 1,
          result,
          environment,
          context,
        )
    }
    index = index + 1
  }
  FiberStatementCompleted(StatementCompleted(result))
}

///|
fn finish_fiber_scope(
  step : FiberStatementStep,
  environment : Environment,
) -> FiberStatementStep {
  match step {
    FiberStatementReady => abort("fiber statement was not executed")
    FiberStatementFailed(issue) => {
      ignore(environment.pop_scope())
      FiberStatementFailed(issue)
    }
    FiberStatementCompleted(result) => {
      ignore(environment.pop_scope())
      FiberStatementCompleted(result)
    }
    FiberStatementYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        finish_fiber_scope(continuation(resumed), environment)
      })
  }
}

///|
fn continue_fiber_while(
  step : FiberStatementStep,
  condition : Expr,
  body : Stmt,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberStatementReady => abort("fiber statement was not executed")
    FiberStatementFailed(issue) => FiberStatementFailed(issue)
    FiberStatementYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_while(
          continuation(resumed),
          condition,
          body,
          last,
          environment,
          context,
        )
      })
    FiberStatementCompleted(result) =>
      match result {
        StatementCompleted(value) =>
          execute_fiber_while(condition, body, value, environment, context)
        StatementContinued(_) =>
          execute_fiber_while(condition, body, last, environment, context)
        StatementBroken(_) => FiberStatementCompleted(StatementCompleted(last))
        StatementReturned(_, _) | StatementFailed(_) =>
          FiberStatementCompleted(result)
      }
  }
}

///|
fn execute_fiber_while(
  condition : Expr,
  body : Stmt,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let mut result = last
  while true {
    let step = prepare_fiber_expression(condition, environment, context)
    match step {
      FiberExpressionReady(prepared) => {
        match evaluate_expression_in(prepared, environment, context) {
          EvaluationFailed(issue) => return FiberStatementFailed(issue)
          EvaluationSucceeded(value) =>
            if !value.is_truthy() {
              return FiberStatementCompleted(StatementCompleted(result))
            }
        }
        let body_step = execute_fiber_statement(body, environment, context)
        match body_step {
          FiberStatementCompleted(StatementCompleted(value)) => result = value
          FiberStatementCompleted(StatementContinued(_)) => ()
          _ =>
            return continue_fiber_while(
              body_step, condition, body, result, environment, context,
            )
        }
      }
      _ =>
        return continue_fiber_while_condition(
          step, condition, body, result, environment, context,
        )
    }
  }
  FiberStatementCompleted(StatementCompleted(result))
}

///|
fn continue_fiber_while_condition(
  step : FiberExpressionStep,
  condition : Expr,
  body : Stmt,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberExpressionFailed(issue) => FiberStatementFailed(issue)
    FiberExpressionYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_while_condition(
          prepare_fiber_expression(continuation(resumed), environment, context),
          condition,
          body,
          last,
          environment,
          context,
        )
      })
    FiberExpressionReady(prepared) =>
      match evaluate_expression_in(prepared, environment, context) {
        EvaluationFailed(issue) => FiberStatementFailed(issue)
        EvaluationSucceeded(value) =>
          if !value.is_truthy() {
            FiberStatementCompleted(StatementCompleted(last))
          } else {
            continue_fiber_while(
              execute_fiber_statement(body, environment, context),
              condition,
              body,
              last,
              environment,
              context,
            )
          }
      }
  }
}

///|
fn continue_fiber_for(
  step : FiberStatementStep,
  name : String,
  iterable : Value,
  iterator : Value,
  body : Stmt,
  span : SourceSpan,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberStatementReady => abort("fiber statement was not executed")
    FiberStatementFailed(issue) => FiberStatementFailed(issue)
    FiberStatementYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_for(
          continuation(resumed),
          name,
          iterable,
          iterator,
          body,
          span,
          last,
          environment,
          context,
        )
      })
    FiberStatementCompleted(result) =>
      match result {
        StatementCompleted(value) =>
          execute_fiber_for_iteration(
            name, iterable, iterator, body, span, value, environment, context,
          )
        StatementContinued(_) =>
          execute_fiber_for_iteration(
            name, iterable, iterator, body, span, last, environment, context,
          )
        StatementBroken(_) => FiberStatementCompleted(StatementCompleted(last))
        StatementReturned(_, _) | StatementFailed(_) =>
          FiberStatementCompleted(result)
      }
  }
}

///|
fn execute_fiber_for_iteration(
  name : String,
  iterable : Value,
  iterator : Value,
  body : Stmt,
  span : SourceSpan,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  let mut current = iterator
  let mut result = last
  while true {
    let step = advance_fiber_iterable(iterable, current, span, context)
    match step {
      FiberIteratorAdvanced(next, value) => {
        current = next
        environment.push_scope()
        ignore(environment.bind(name, value))
        let body_step = finish_fiber_scope(
          execute_fiber_statement(body, environment, context),
          environment,
        )
        match body_step {
          FiberStatementCompleted(StatementCompleted(value)) => result = value
          FiberStatementCompleted(StatementContinued(_)) => ()
          _ =>
            return continue_fiber_for(
              body_step, name, iterable, current, body, span, result, environment,
              context,
            )
        }
      }
      _ =>
        return continue_fiber_for_advance(
          step, name, iterable, body, span, result, environment, context,
        )
    }
  }
  FiberStatementCompleted(StatementCompleted(result))
}

///|
fn continue_fiber_for_advance(
  step : FiberIteratorStep,
  name : String,
  iterable : Value,
  body : Stmt,
  span : SourceSpan,
  last : Value,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match step {
    FiberIteratorFailed(issue) => FiberStatementFailed(issue)
    FiberIteratorComplete => FiberStatementCompleted(StatementCompleted(last))
    FiberIteratorYielded(value, continuation) =>
      FiberStatementYielded(value, fn(resumed) {
        continue_fiber_for_advance(
          continuation(resumed),
          name,
          iterable,
          body,
          span,
          last,
          environment,
          context,
        )
      })
    FiberIteratorAdvanced(next, item) => {
      environment.push_scope()
      ignore(environment.bind(name, item))
      continue_fiber_for(
        finish_fiber_scope(
          execute_fiber_statement(body, environment, context),
          environment,
        ),
        name,
        iterable,
        next,
        body,
        span,
        last,
        environment,
        context,
      )
    }
  }
}

///|
fn execute_fiber_statement(
  statement : Stmt,
  environment : Environment,
  context : RuntimeContext,
) -> FiberStatementStep {
  match statement {
    BlockStatement(statements, span) => {
      match context.step(span, environment) {
        Some(issue) => return FiberStatementFailed(issue)
        None => ()
      }
      environment.push_scope()
      finish_fiber_scope(
        execute_fiber_sequence(
          statements,
          0,
          Value::null(),
          environment,
          context,
        ),
        environment,
      )
    }
    IfStatement(condition, then_branch, else_branch, span) => {
      match context.step(span, environment) {
        Some(issue) => return FiberStatementFailed(issue)
        None => ()
      }
      match prepare_fiber_expression(condition, environment, context) {
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(value, continuation) =>
          FiberStatementYielded(value, fn(resumed) {
            execute_fiber_statement(
              IfStatement(continuation(resumed), then_branch, else_branch, span),
              environment,
              context,
            )
          })
        FiberExpressionReady(prepared_condition) =>
          match
            evaluate_expression_in(prepared_condition, environment, context) {
            EvaluationFailed(issue) => FiberStatementFailed(issue)
            EvaluationSucceeded(value) =>
              if value.is_truthy() {
                execute_fiber_statement(then_branch, environment, context)
              } else {
                match else_branch {
                  Some(branch) =>
                    execute_fiber_statement(branch, environment, context)
                  None =>
                    FiberStatementCompleted(StatementCompleted(Value::null()))
                }
              }
          }
      }
    }
    WhileStatement(condition, body, span) => {
      match context.step(span, environment) {
        Some(issue) => return FiberStatementFailed(issue)
        None => ()
      }
      execute_fiber_while(condition, body, Value::null(), environment, context)
    }
    ForStatement(name, sequence, body, span) => {
      match context.step(span, environment) {
        Some(issue) => return FiberStatementFailed(issue)
        None => ()
      }
      match prepare_fiber_expression(sequence, environment, context) {
        FiberExpressionFailed(issue) => FiberStatementFailed(issue)
        FiberExpressionYielded(value, continuation) =>
          FiberStatementYielded(value, fn(resumed) {
            execute_fiber_statement(
              ForStatement(name, continuation(resumed), body, span),
              environment,
              context,
            )
          })
        FiberExpressionReady(prepared_sequence) =>
          match
            evaluate_expression_in(prepared_sequence, environment, context) {
            EvaluationFailed(issue) => FiberStatementFailed(issue)
            EvaluationSucceeded(iterable) => {
              environment.push_scope()
              ignore(environment.bind(name, Value::null()))
              finish_fiber_scope(
                execute_fiber_for_iteration(
                  name,
                  iterable,
                  Value::null(),
                  body,
                  span,
                  Value::null(),
                  environment,
                  context,
                ),
                environment,
              )
            }
          }
      }
    }
    _ =>
      match prepare_fiber_statement(statement, environment, context) {
        FiberStatementFailed(issue) => FiberStatementFailed(issue)
        FiberStatementYielded(value, continuation) =>
          FiberStatementYielded(value, continuation)
        FiberStatementCompleted(result) => FiberStatementCompleted(result)
        FiberStatementReady =>
          FiberStatementCompleted(
            execute_statement_in(statement, environment, context),
          )
      }
  }
}

///|
fn restore_fiber_caller(
  context : RuntimeContext,
  previous_fiber : Int32,
  previous_source : String,
) -> Unit {
  context.current_fiber = previous_fiber
  context.current_source = previous_source
  context.pop_call()
}

///|
fn fiber_failure_value(issue : Diagnostic, context : RuntimeContext) -> Value {
  if issue.code == FiberAborted || issue.code == ForeignCallFailed {
    if context.script_abort is Some(value) {
      return value
    }
  }
  Value::string(issue.message)
}

///|
fn abort_runtime_fiber(
  identifier : Int32,
  issue : Diagnostic,
  previous_fiber : Int32,
  previous_source : String,
  call_span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  let fiber = context.fibers[identifier]
  fiber.state = 4
  fiber.error = fiber_failure_value(issue, context)
  fiber.pending = None
  restore_fiber_caller(context, previous_fiber, previous_source)
  let closure = context.closures[fiber.function_identifier]
  if fiber.root_module != -1 {
    if fiber.root_module >= 0 {
      context.modules[fiber.root_module].state = 2
    }
    return EvaluationFailed(issue.with_source(closure.source_name))
  }
  trace_call_failure(
    EvaluationFailed(issue),
    closure.source_name,
    if fiber.is_call_frame {
      closure.callable
    } else {
      "Fiber"
    },
    previous_source,
    call_span,
  )
}

///|
fn resume_runtime_fiber(
  identifier : Int32,
  input : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if identifier <= 0 || identifier >= context.fibers.length() {
    return evaluation_error(
      InvalidFiberState,
      "fiber is not available in this runtime",
      span,
    )
  }
  let fiber = context.fibers[identifier]
  if fiber.state == 1 {
    return evaluation_error(
      InvalidFiberState,
      "cannot resume a running fiber",
      span,
    )
  }
  if fiber.state == 3 {
    return evaluation_error(
      InvalidFiberState,
      "cannot resume a completed fiber",
      span,
    )
  }
  if fiber.state == 4 {
    return evaluation_error(
      InvalidFiberState,
      "cannot resume an aborted fiber",
      span,
    )
  }
  if fiber.function_identifier < 0 ||
    fiber.function_identifier >= context.closures.length() {
    return evaluation_error(
      InvalidFiberState,
      "fiber function is not available",
      span,
    )
  }
  if context.call_depth >= context.max_call_depth {
    return evaluation_error(
      CallStackLimit,
      "fiber call depth limit exceeded",
      span,
    )
  }
  let closure = context.closures[fiber.function_identifier]
  if !fiber.initialized {
    if fiber.is_call_frame &&
      fiber.arguments.length() < closure.parameters.length() {
      return evaluation_error(
        InvalidArity,
        "Function expects more arguments.",
        span,
      )
    }
    fiber.environment = closure.environment.capture()
    fiber.environment.push_scope()
    if fiber.is_call_frame {
      for index = 0; index < closure.parameters.length(); index = index + 1 {
        ignore(
          fiber.environment.bind(
            closure.parameters[index],
            fiber.arguments[index],
          ),
        )
      }
    } else if closure.parameters.length() == 1 {
      ignore(fiber.environment.bind(closure.parameters[0], input))
    }
    fiber.initialized = true
  }
  let previous_fiber = context.current_fiber
  let previous_source = context.current_source
  context.current_fiber = fiber.identity
  context.current_source = closure.source_name
  context.push_call()
  fiber.state = 1
  let mut pending_input = Some(input)
  while true {
    let step = match fiber.pending {
      Some(continuation) => {
        fiber.pending = None
        let resumed = match pending_input {
          Some(value) => value
          None => Value::null()
        }
        pending_input = None
        continuation(resumed)
      }
      None => {
        if fiber.next_statement >= closure.body.length() {
          fiber.state = 3
          if fiber.root_module >= 0 {
            context.modules[fiber.root_module].state = 1
          }
          let result = fiber.last
          restore_fiber_caller(context, previous_fiber, previous_source)
          return EvaluationSucceeded(result)
        }
        let current = closure.body[fiber.next_statement]
        fiber.next_statement = fiber.next_statement + 1
        execute_fiber_statement(current, fiber.environment, context)
      }
    }
    match step {
      FiberStatementFailed(issue) =>
        return abort_runtime_fiber(
          identifier, issue, previous_fiber, previous_source, span, context,
        )
      FiberStatementYielded(value, continuation) => {
        fiber.pending = Some(continuation)
        fiber.state = 2
        restore_fiber_caller(context, previous_fiber, previous_source)
        return EvaluationSucceeded(value)
      }
      FiberStatementReady => abort("fiber statement was not executed")
      FiberStatementCompleted(result) =>
        match result {
          StatementCompleted(value) => fiber.last = value
          StatementReturned(value, _) => {
            fiber.state = 3
            fiber.last = value
            restore_fiber_caller(context, previous_fiber, previous_source)
            return EvaluationSucceeded(value)
          }
          StatementBroken(break_span) =>
            return abort_runtime_fiber(
              identifier,
              Diagnostic::new(
                Runtime,
                BreakOutsideLoop,
                "break cannot cross a fiber boundary",
                break_span,
              ),
              previous_fiber,
              previous_source,
              span,
              context,
            )
          StatementContinued(continue_span) =>
            return abort_runtime_fiber(
              identifier,
              Diagnostic::new(
                Runtime,
                ContinueOutsideLoop,
                "continue cannot cross a fiber boundary",
                continue_span,
              ),
              previous_fiber,
              previous_source,
              span,
              context,
            )
          StatementFailed(issue) =>
            return abort_runtime_fiber(
              identifier, issue, previous_fiber, previous_source, span, context,
            )
        }
    }
  }
  EvaluationSucceeded(Value::null())
}

///|
fn transfer_target_issue(
  identifier : Int32,
  span : SourceSpan,
  context : RuntimeContext,
) -> Diagnostic? {
  let message = if identifier < 0 || identifier >= context.fibers.length() {
    "fiber is not available in this runtime"
  } else if identifier == 0 {
    return None
  } else {
    match context.fibers[identifier].state {
      3 => "Cannot transfer to a finished fiber."
      4 => "Cannot transfer to an aborted fiber."
      _ => return None
    }
  }
  Some(Diagnostic::new(Runtime, InvalidFiberState, message, span))
}

///|
fn fiber_abort_message(value : Value) -> String {
  match value {
    StringValue(text) => text
    RawStringValue(bytes) => string_display_from_bytes(bytes)
    _ => "[error object]"
  }
}

///|
fn transfer_fiber_error(
  identifier : Int32,
  value : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> Diagnostic {
  let fiber = context.fibers[identifier]
  fiber.state = 4
  fiber.error = value
  fiber.pending = None
  context.script_abort = Some(value)
  Diagnostic::new(Runtime, FiberAborted, fiber_abort_message(value), span)
}

///|
fn invoke_fiber_method(
  identifier : Int32,
  name : String,
  arguments : Array[Value],
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  if identifier < 0 || identifier >= context.fibers.length() {
    return evaluation_error(
      InvalidFiberState,
      "fiber is not available in this runtime",
      span,
    )
  }
  match name {
    "call" | "try" | "transfer" => {
      if arguments.length() > 1 {
        return evaluation_error(
          InvalidArity,
          "Fiber.\{name} expects zero or one argument, received \{arguments.length()}",
          span,
        )
      }
      if identifier == 0 {
        return evaluation_error(
          InvalidFiberState,
          "the main fiber can only be a transfer target from a running fiber",
          span,
        )
      }
      let target_fiber = context.fibers[identifier]
      if name != "transfer" && target_fiber.root_module != -1 {
        return evaluation_error(
          InvalidFiberState,
          "Cannot call root fiber.",
          span,
        )
      }
      if target_fiber.state == 1 ||
        (name != "transfer" && target_fiber.caller >= 0) {
        return evaluation_error(
          InvalidFiberState,
          "Fiber has already been called.",
          span,
        )
      }
      if target_fiber.state == 3 {
        return evaluation_error(
          InvalidFiberState,
          if name == "try" {
            "Cannot try a finished fiber."
          } else {
            "Cannot call a finished fiber."
          },
          span,
        )
      }
      if target_fiber.state == 4 {
        return evaluation_error(
          InvalidFiberState,
          if name == "try" {
            "Cannot try an aborted fiber."
          } else {
            "Cannot call an aborted fiber."
          },
          span,
        )
      }
      let input = if arguments.length() == 0 {
        Value::null()
      } else {
        arguments[0]
      }
      let caller = context.current_fiber
      if name != "transfer" {
        target_fiber.caller = caller
        target_fiber.catches_error = name == "try"
      }
      match resume_fiber_transfer_chain(identifier, input, span, context) {
        EvaluationSucceeded(value) => {
          if name == "transfer" && caller == 0 && !context.transferred_to_main {
            context.terminate_main = true
          }
          EvaluationSucceeded(value)
        }
        EvaluationFailed(issue) =>
          if name == "try" {
            let error = fiber_failure_value(issue, context)
            context.script_abort = None
            EvaluationSucceeded(error)
          } else {
            EvaluationFailed(issue)
          }
      }
    }
    "transferError" => {
      if arguments.length() != 1 {
        return invalid_collection_arity(
          "Fiber",
          name,
          1,
          arguments.length(),
          span,
        )
      }
      if transfer_target_issue(identifier, span, context) is Some(issue) {
        return EvaluationFailed(issue)
      }
      if arguments[0] == Value::null() {
        return invoke_fiber_method(
          identifier, "transfer", arguments, span, context,
        )
      }
      EvaluationFailed(
        transfer_fiber_error(identifier, arguments[0], span, context),
      )
    }
    _ =>
      evaluation_error(
        UndefinedMethod,
        "Fiber does not implement '\{call_signature(name, arguments.length())}'.",
        span,
      )
  }
}

///|
fn resume_fiber_transfer_chain(
  identifier : Int32,
  input : Value,
  span : SourceSpan,
  context : RuntimeContext,
) -> EvaluationResult {
  let mut target = identifier
  let mut transferred = input
  context.transferred_to_main = false
  while true {
    context.transfer_target = -1
    context.transfer_error_span = None
    let mut result = resume_runtime_fiber(target, transferred, span, context)
    if context.transfer_target >= 0 &&
      context.transfer_error_span is Some(error_span) {
      target = context.transfer_target
      context.transfer_target = -1
      context.transfer_error_span = None
      match result {
        EvaluationSucceeded(value) =>
          result = EvaluationFailed(
            transfer_fiber_error(target, value, error_span, context),
          )
        EvaluationFailed(_) => ()
      }
    }
    match result {
      EvaluationFailed(issue) => {
        let mut failed = target
        while true {
          let fiber = context.fibers[failed]
          let caller = fiber.caller
          let catches_error = fiber.catches_error
          fiber.caller = -1
          if caller <= 0 || context.fibers[caller].state != 2 {
            return EvaluationFailed(issue)
          }
          if catches_error {
            target = caller
            transferred = fiber_failure_value(issue, context)
            context.script_abort = None
            break
          }
          let parent = context.fibers[caller]
          parent.state = 4
          parent.error = fiber_failure_value(issue, context)
          parent.pending = None
          if parent.root_module >= 0 {
            context.modules[parent.root_module].state = 2
          }
          failed = caller
        }
      }
      EvaluationSucceeded(value) => {
        if context.vm_suspended {
          return EvaluationSucceeded(value)
        }
        let next = context.transfer_target
        if next == 0 {
          context.transferred_to_main = true
          return EvaluationSucceeded(value)
        }
        if next < 0 {
          let fiber = context.fibers[target]
          let caller = fiber.caller
          fiber.caller = -1
          if caller > 0 && context.fibers[caller].state == 2 {
            target = caller
            transferred = value
            continue
          }
          return EvaluationSucceeded(value)
        }
        if next >= context.fibers.length() {
          return evaluation_error(
            InvalidFiberState,
            "transfer target is not available in this runtime",
            span,
          )
        }
        if context.fibers[next].state == 1 {
          // A synchronous caller is still on the MoonBit stack. Unwind to
          // that boundary instead of trying to enter its running Fiber again.
          if next == context.current_fiber {
            context.transfer_target = -1
          }
          return EvaluationSucceeded(value)
        }
        target = next
        transferred = value
      }
    }
  }
  EvaluationSucceeded(Value::null())
}
