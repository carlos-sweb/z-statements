const std = @import("std");
const testing = std.testing;
const zstatements = @import("zstatements");
const helpers = @import("helpers.zig");

fn parseAsyncProgram(arena: std.mem.Allocator, source: []const u8) zstatements.ParseError![]const *zstatements.Statement {
    var parser = try zstatements.Parser.init(arena, source);
    parser.expr_parser.await_allowed = true;
    return parser.parseProgram();
}

fn expectAsyncParseError(source: []const u8) !void {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    var parser = try zstatements.Parser.init(arena_state.allocator(), source);
    parser.expr_parser.await_allowed = true;
    if (parser.parseProgram()) |_| {
        return error.TestUnexpectedResult;
    } else |_| {}
}

fn expectAnyParseError(source: []const u8) !void {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    var parser = try zstatements.Parser.init(arena_state.allocator(), source);
    if (parser.parseProgram()) |_| {
        return error.TestUnexpectedResult;
    } else |_| {}
}

test "block-scoped using declaration with single and multiple bindings" {
    try helpers.parseProgramAndCheck("{ using x = null; using a = 1, b = 2; }", {}, struct {
        fn check(_: void, program: []const *zstatements.Statement) !void {
            try testing.expectEqual(@as(usize, 1), program.len);
            const stmts = program[0].data.block;
            try testing.expectEqual(@as(usize, 2), stmts.len);
            try testing.expectEqual(zstatements.VariableKind.using, stmts[0].data.variable.kind);
            try testing.expectEqual(@as(usize, 1), stmts[0].data.variable.declarators.len);
            try testing.expectEqualStrings("x", stmts[0].data.variable.declarators[0].pattern.identifier.name);
            try testing.expect(stmts[0].data.variable.declarators[0].init != null);

            try testing.expectEqual(zstatements.VariableKind.using, stmts[1].data.variable.kind);
            try testing.expectEqual(@as(usize, 2), stmts[1].data.variable.declarators.len);
            try testing.expectEqualStrings("a", stmts[1].data.variable.declarators[0].pattern.identifier.name);
            try testing.expectEqualStrings("b", stmts[1].data.variable.declarators[1].pattern.identifier.name);
        }
    }.check);
}

test "using contextual edge cases: element access, line terminator, label" {
    try helpers.parseProgramAndCheck("{ using[x] = null; }", {}, struct {
        fn check(_: void, program: []const *zstatements.Statement) !void {
            const stmts = program[0].data.block;
            try testing.expectEqual(@as(usize, 1), stmts.len);
            try testing.expect(stmts[0].data == .expr_stmt);
        }
    }.check);

    try helpers.parseProgramAndCheck("{ using\nx = 1; }", {}, struct {
        fn check(_: void, program: []const *zstatements.Statement) !void {
            const stmts = program[0].data.block;
            try testing.expectEqual(@as(usize, 2), stmts.len);
            try testing.expect(stmts[0].data == .expr_stmt);
            try testing.expect(stmts[1].data == .expr_stmt);
        }
    }.check);

    try helpers.parseProgramAndCheck("{ using: while (false) {} }", {}, struct {
        fn check(_: void, program: []const *zstatements.Statement) !void {
            const stmts = program[0].data.block;
            try testing.expect(stmts[0].data == .labelled);
            try testing.expectEqualStrings("using", stmts[0].data.labelled.label);
        }
    }.check);
}

test "for statements with using: c-style, for-of, using of =, and using of of" {
    try helpers.parseProgramAndCheck(
        \\for (using x = null;;) break;
        \\for (using of = null;;) break;
        \\for (using x of arr) {}
        \\for (using of of [0, 1, 2]) {}
    , {}, struct {
        fn check(_: void, program: []const *zstatements.Statement) !void {
            try testing.expectEqual(@as(usize, 4), program.len);

            // 1. for (using x = null;;)
            const f0 = program[0].data.for_stmt.head.c_style.init.?.decl;
            try testing.expectEqual(zstatements.VariableKind.using, f0.kind);
            try testing.expectEqualStrings("x", f0.declarators[0].pattern.identifier.name);

            // 2. for (using of = null;;)
            const f1 = program[1].data.for_stmt.head.c_style.init.?.decl;
            try testing.expectEqual(zstatements.VariableKind.using, f1.kind);
            try testing.expectEqualStrings("of", f1.declarators[0].pattern.identifier.name);

            // 3. for (using x of arr)
            const f2 = program[2].data.for_stmt.head.for_of;
            try testing.expectEqual(zstatements.VariableKind.using, f2.binding.declared.kind);
            try testing.expectEqualStrings("x", f2.binding.declared.pattern.identifier.name);

            // 4. for (using of of [0, 1, 2]) -> existing identifier `using`, iterable `of[0, 1, 2]`
            const f3 = program[3].data.for_stmt.head.for_of;
            try testing.expect(f3.binding == .existing);
            try testing.expectEqualStrings("using", f3.binding.existing.name);
        }
    }.check);
}

test "await using in async context: block, element access, for-of, for-await-of, for (await using of of)" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const program = try parseAsyncProgram(arena_state.allocator(),
        \\{
        \\  await using x = null, y = null;
        \\  await using[0];
        \\  for (await using a = null;;) break;
        \\  for (await using b of arr) {}
        \\  for (await using of of []) {}
        \\  for await (using c of asyncArr) {}
        \\  for await (await using d of asyncArr) {}
        \\}
    );
    const stmts = program[0].data.block;
    try testing.expectEqual(@as(usize, 7), stmts.len);

    try testing.expectEqual(zstatements.VariableKind.await_using, stmts[0].data.variable.kind);
    try testing.expectEqual(@as(usize, 2), stmts[0].data.variable.declarators.len);
    try testing.expect(stmts[1].data == .expr_stmt);
    try testing.expectEqual(zstatements.VariableKind.await_using, stmts[2].data.for_stmt.head.c_style.init.?.decl.kind);
    try testing.expectEqual(zstatements.VariableKind.await_using, stmts[3].data.for_stmt.head.for_of.binding.declared.kind);
    try testing.expectEqual(zstatements.VariableKind.await_using, stmts[4].data.for_stmt.head.for_of.binding.declared.kind);
    try testing.expectEqualStrings("of", stmts[4].data.for_stmt.head.for_of.binding.declared.pattern.identifier.name);
    try testing.expect(stmts[5].data.for_stmt.head.for_of.is_await);
    try testing.expectEqual(zstatements.VariableKind.using, stmts[5].data.for_stmt.head.for_of.binding.declared.kind);
    try testing.expect(stmts[6].data.for_stmt.head.for_of.is_await);
    try testing.expectEqual(zstatements.VariableKind.await_using, stmts[6].data.for_stmt.head.for_of.binding.declared.kind);
}

test "using / await using syntax error rules" {
    // Top-level script forbidden
    try expectAnyParseError("using x = null;");
    try expectAnyParseError("await using x = null;");
    try expectAsyncParseError("await using x = null;");

    // Missing initializer
    try expectAnyParseError("{ using x; }");
    try expectAnyParseError("{ using x = null, y; }");
    try expectAnyParseError("{ using x, y = null; }");
    try expectAsyncParseError("{ await using x; }");
    try expectAsyncParseError("{ await using x = null, y; }");
    try expectAsyncParseError("{ await using x, y = null; }");

    // Destructuring forbidden
    try expectAnyParseError("{ using [] = null; }");
    try expectAnyParseError("{ using {} = null; }");
    try expectAnyParseError("{ using a = null, [b] = null; }");
    try expectAnyParseError("{ using a = null, {b} = null; }");
    try expectAsyncParseError("{ await using [] = null; }");
    try expectAsyncParseError("{ await using {} = null; }");
    try expectAsyncParseError("{ await using a = null, [b] = null; }");
    try expectAsyncParseError("{ await using a = null, {b} = null; }");

    // Single-statement positions forbidden
    try expectAnyParseError("if (true) using x = null;");
    try expectAnyParseError("{ if (true) using x = null; }");
    try expectAnyParseError("{ if (true) {} else using x = null; }");
    try expectAnyParseError("{ while (false) using x = null; }");
    try expectAnyParseError("{ do using x = null; while (false); }");
    try expectAnyParseError("{ for (;false;) using x = null; }");
    try expectAnyParseError("{ label: using x = null; }");
    try expectAsyncParseError("{ if (true) await using x = null; }");
    try expectAsyncParseError("{ while (false) await using x = null; }");
    try expectAsyncParseError("{ for (;false;) await using x = null; }");
    try expectAsyncParseError("{ label: await using x = null; }");

    // Switch case / default directly forbidden (block inside case is allowed)
    try expectAnyParseError("switch (0) { case 0: using x = null; break; }");
    try expectAnyParseError("switch (0) { default: using x = null; }");
    try expectAsyncParseError("{ switch (0) { case 0: await using x = null; break; } }");
    try expectAsyncParseError("{ switch (0) { default: await using x = null; } }");
    try helpers.parseProgramAndCheck("switch (0) { case 0: { using x = null; } break; }", {}, struct {
        fn check(_: void, program: []const *zstatements.Statement) !void {
            try testing.expect(program[0].data == .switch_stmt);
        }
    }.check);

    // for-in forbidden
    try expectAnyParseError("for (using x in obj) {}");
    try expectAsyncParseError("{ for (await using x in obj) {} }");

    // for-of / for-await-of initializer forbidden
    try expectAnyParseError("for (using x = null of []) {}");
    try expectAsyncParseError("{ for (await using x = null of []) {} }");
    try expectAsyncParseError("{ for await (using x = null of []) {} }");
    try expectAsyncParseError("{ for await (await using x = null of []) {} }");

    // for-of var redeclaration forbidden
    try expectAnyParseError("for (using x of []) { var x; }");
    try expectAsyncParseError("{ for (await using x of []) { var x; } }");

    // await using outside async context forbidden
    try expectAnyParseError("{ await using x = null; }");

    // await binding disallowed when await_binding_disallowed is set (class static block)
    {
        var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
        defer arena_state.deinit();
        var parser = try zstatements.Parser.init(arena_state.allocator(), "{ using await = null; }");
        parser.await_binding_disallowed = true;
        try testing.expectError(zstatements.ParseError.UnexpectedToken, parser.parseProgram());
    }
}
