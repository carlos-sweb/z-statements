//! Module grammar (import/export declarations). Accepted at any
//! statement position (permissive); the interpreter enforces placement.
const std = @import("std");
const testing = std.testing;
const zstatements = @import("zstatements");
const helpers = @import("helpers.zig");

test "import forms produce the right ImportDecl shapes" {
    try helpers.parseAndCheck("import './efectos.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const imp = stmt.data.import_decl;
            try testing.expect(imp.default_local == null);
            try testing.expect(imp.namespace_local == null);
            try testing.expectEqual(@as(usize, 0), imp.named.len);
            try testing.expectEqualStrings("./efectos.js", imp.source);
        }
    }.check);
    try helpers.parseAndCheck("import def from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqualStrings("def", stmt.data.import_decl.default_local.?);
        }
    }.check);
    try helpers.parseAndCheck("import * as ns from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqualStrings("ns", stmt.data.import_decl.namespace_local.?);
        }
    }.check);
    try helpers.parseAndCheck("import { a, b as c } from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const named = stmt.data.import_decl.named;
            try testing.expectEqual(@as(usize, 2), named.len);
            try testing.expectEqualStrings("a", named[0].imported);
            try testing.expectEqualStrings("a", named[0].local);
            try testing.expectEqualStrings("b", named[1].imported);
            try testing.expectEqualStrings("c", named[1].local);
        }
    }.check);
    try helpers.parseAndCheck("import def, { a } from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const imp = stmt.data.import_decl;
            try testing.expectEqualStrings("def", imp.default_local.?);
            try testing.expectEqual(@as(usize, 1), imp.named.len);
        }
    }.check);
    try testing.expect(true);
}

test "export forms produce the right ExportDecl shapes" {
    try helpers.parseAndCheck("export const x = 1;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const inner = stmt.data.export_decl.declaration;
            try testing.expect(inner.data == .variable);
        }
    }.check);
    try helpers.parseAndCheck("export { a, b as c };", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const named = stmt.data.export_decl.named;
            try testing.expect(named.source == null);
            try testing.expectEqualStrings("b", named.specifiers[1].local);
            try testing.expectEqualStrings("c", named.specifiers[1].exported);
        }
    }.check);
    try helpers.parseAndCheck("export { a } from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqualStrings("./m.js", stmt.data.export_decl.named.source.?);
        }
    }.check);
    try helpers.parseAndCheck("export default 40 + 2;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expect(stmt.data.export_decl.default.data == .binary);
        }
    }.check);
    try helpers.parseAndCheck("export * from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqualStrings("./m.js", stmt.data.export_decl.all.source);
        }
    }.check);
}

test "import errors: missing source / missing from" {
    try helpers.expectParseError("import { a };", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("import from './m.js';", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("import * as ns './m.js';", zstatements.ParseError.UnexpectedToken);
}

test "export default class/function does not require a trailing semicolon" {
    const zparser = @import("zparser");
    var dummy: u8 = 0;
    const Stub = struct {
        fn skipBalanced(parser: *zparser.Parser) zparser.ParseError!usize {
            while (parser.current.type != .punct_lbrace and parser.current.type != .eof) {
                try parser.advance();
            }
            _ = try parser.expect(.punct_lbrace);
            const end = parser.current.end;
            _ = try parser.expect(.punct_rbrace);
            return end;
        }
        fn parseFn(ctx: *anyopaque, parser: *zparser.Parser) zparser.ParseError!zparser.FunctionHookResult {
            const end = try skipBalanced(parser);
            return .{ .node = ctx, .end = end };
        }
        fn parseMethod(ctx: *anyopaque, parser: *zparser.Parser, _: zparser.MethodKind, _: []const u8, _: bool, _: bool) zparser.ParseError!zparser.FunctionHookResult {
            const end = try skipBalanced(parser);
            return .{ .node = ctx, .end = end };
        }
    };
    const hooks: zparser.FunctionHooks = .{
        .ctx = @ptrCast(&dummy),
        .parseArrowFunction = Stub.parseFn,
        .parseFunctionExpression = Stub.parseFn,
        .parseMethod = Stub.parseMethod,
        .parseClassExpression = Stub.parseFn,
    };
    const cases = [_]struct { src: []const u8, second_tag: std.meta.Tag(zstatements.StatementData) }{
        .{ .src = "export default class {}\nconst x = 1;", .second_tag = .variable },
        .{ .src = "export default function() {} if (true) {}", .second_tag = .if_stmt },
    };
    for (cases) |c| {
        var arena = std.heap.ArenaAllocator.init(testing.allocator);
        defer arena.deinit();
        var parser = try zstatements.Parser.init(arena.allocator(), c.src);
        parser.expr_parser.function_hooks = hooks;
        const stmts = try parser.parseProgram();
        try testing.expectEqual(@as(usize, 2), stmts.len);
        try testing.expect(stmts[0].data == .export_decl);
        try testing.expectEqual(c.second_tag, std.meta.activeTag(stmts[1].data));
    }
}

test "ES2020/ES2022 module syntax: empty import, export * as ns, string export names, import.meta" {
    try helpers.parseAndCheck("import {} from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqualStrings("./m.js", stmt.data.import_decl.source);
            try testing.expectEqual(@as(usize, 0), stmt.data.import_decl.named.len);
        }
    }.check);
    try helpers.parseAndCheck("export * as ns from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqualStrings("./m.js", stmt.data.export_decl.all.source);
            try testing.expectEqualStrings("ns", stmt.data.export_decl.all.alias.?);
        }
    }.check);
    try helpers.parseAndCheck("export * as \"All\" from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqualStrings("All", stmt.data.export_decl.all.alias.?);
        }
    }.check);
    try helpers.parseAndCheck("import { \"a b\" as x } from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqualStrings("a b", stmt.data.import_decl.named[0].imported);
            try testing.expectEqualStrings("x", stmt.data.import_decl.named[0].local);
        }
    }.check);
    try helpers.parseAndCheck("export { \"a\" as \"b\" } from './m.js';", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const spec = stmt.data.export_decl.named.specifiers[0];
            try testing.expectEqualStrings("a", spec.local);
            try testing.expectEqualStrings("b", spec.exported);
        }
    }.check);
    try helpers.expectParseError("import { \"a\" } from './m.js';", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("export { \"a\" };", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("import a, from './m.js';", zstatements.ParseError.UnexpectedToken);

    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    var p = try zstatements.Parser.init(arena.allocator(), "import.meta;");
    p.setModuleMode(true);
    const stmts = try p.parseProgram();
    try testing.expectEqual(@as(usize, 1), stmts.len);
    try testing.expect(stmts[0].data == .expr_stmt);
    try testing.expect(stmts[0].data.expr_stmt.data == .import_meta);
}

test "dynamic import() statement dispatches as ExpressionStatement" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    var p = try zstatements.Parser.init(arena.allocator(), "import('./a.js');");
    const stmts = try p.parseProgram();
    try testing.expectEqual(@as(usize, 1), stmts.len);
    try testing.expect(stmts[0].data == .expr_stmt);
    try testing.expect(stmts[0].data.expr_stmt.data == .import_call);
}

test "module mode enables top-level await and rejects await bindings" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();

    var p_ok = try zstatements.Parser.init(alloc, "const x = await 1; for await (const y of z) {}");
    p_ok.setModuleMode(true);
    const stmts = try p_ok.parseProgram();
    try testing.expectEqual(@as(usize, 2), stmts.len);

    var p_bad1 = try zstatements.Parser.init(alloc, "let await = 1;");
    p_bad1.setModuleMode(true);
    try testing.expectError(zstatements.ParseError.UnexpectedToken, p_bad1.parseProgram());

    var p_bad2 = try zstatements.Parser.init(alloc, "import { await } from './a.js';");
    p_bad2.setModuleMode(true);
    try testing.expectError(zstatements.ParseError.UnexpectedToken, p_bad2.parseProgram());

    var p_ok2 = try zstatements.Parser.init(alloc, "import { await as x } from './a.js';");
    p_ok2.setModuleMode(true);
    _ = try p_ok2.parseProgram();
}

test "M4 static import attributes, import defer, and import source" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();

    var p = try zstatements.Parser.init(alloc,
        \\import j from './a.json' with { type: 'json', };
        \\import './b.js' with {};
        \\export * from './c.js' with { "type": "text" };
        \\export { x } from './d.js' with { type: 'json' };
        \\import defer * as ns from './e.js' with {};
        \\import defer from './f.js';
        \\import source mod from './g.js';
        \\import source from from './h.js';
        \\import source from './i.js';
        \\import
        \\source
        \\y from './j.js';
    );
    p.setModuleMode(true);
    const stmts = try p.parseProgram();
    try testing.expectEqual(@as(usize, 10), stmts.len);
    try testing.expectEqual(@as(usize, 1), stmts[0].data.import_decl.attributes.len);
    try testing.expectEqualStrings("type", stmts[0].data.import_decl.attributes[0].key);
    try testing.expectEqualStrings("json", stmts[0].data.import_decl.attributes[0].value);
    try testing.expectEqual(@as(usize, 0), stmts[1].data.import_decl.attributes.len);
    try testing.expectEqualStrings("text", stmts[2].data.export_decl.all.attributes[0].value);
    try testing.expectEqualStrings("json", stmts[3].data.export_decl.named.attributes[0].value);
    try testing.expectEqual(zstatements.ImportPhase.defer_phase, stmts[4].data.import_decl.phase);
    try testing.expectEqualStrings("ns", stmts[4].data.import_decl.namespace_local.?);
    try testing.expectEqual(zstatements.ImportPhase.evaluation, stmts[5].data.import_decl.phase);
    try testing.expectEqualStrings("defer", stmts[5].data.import_decl.default_local.?);
    try testing.expectEqual(zstatements.ImportPhase.source, stmts[6].data.import_decl.phase);
    try testing.expectEqualStrings("mod", stmts[6].data.import_decl.default_local.?);
    try testing.expectEqual(zstatements.ImportPhase.source, stmts[7].data.import_decl.phase);
    try testing.expectEqualStrings("from", stmts[7].data.import_decl.default_local.?);
    try testing.expectEqual(zstatements.ImportPhase.evaluation, stmts[8].data.import_decl.phase);
    try testing.expectEqualStrings("source", stmts[8].data.import_decl.default_local.?);
    try testing.expectEqual(zstatements.ImportPhase.source, stmts[9].data.import_decl.phase);
    try testing.expectEqualStrings("y", stmts[9].data.import_decl.default_local.?);

    try helpers.expectParseError("import x from './a.js' with { type: 'json', type: 'text' };", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("import defer x from './a.js';", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("import defer { x } from './a.js';", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("export defer * as ns from './a.js';", zstatements.ParseError.UnexpectedToken);
}
