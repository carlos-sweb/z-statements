const std = @import("std");
const testing = std.testing;
const zstatements = @import("zstatements");
const zparser = @import("zparser");
const helpers = @import("helpers.zig");

fn firstDeclPattern(stmt: *zstatements.Statement) *const zstatements.BindingPattern {
    return stmt.data.variable.declarators[0].pattern;
}

test "array pattern: elision holes are null elements" {
    try helpers.parseAndCheck("let [, x, , y] = arr;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const arr = firstDeclPattern(stmt).array;
            try testing.expectEqual(@as(usize, 4), arr.elements.len);
            try testing.expect(arr.elements[0] == null);
            try testing.expectEqualStrings("x", arr.elements[1].?.pattern.identifier.name);
            try testing.expect(arr.elements[2] == null);
            try testing.expectEqualStrings("y", arr.elements[3].?.pattern.identifier.name);
            try testing.expect(arr.rest == null);
        }
    }.check);
}

test "array pattern: trailing comma adds no hole" {
    try helpers.parseAndCheck("let [a,] = arr;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            try testing.expectEqual(@as(usize, 1), firstDeclPattern(stmt).array.elements.len);
        }
    }.check);
}

test "array pattern: defaults and rest" {
    try helpers.parseAndCheck("let [a = 1, ...rest] = arr;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const arr = firstDeclPattern(stmt).array;
            try testing.expectEqual(@as(usize, 1), arr.elements.len);
            try testing.expect(arr.elements[0].?.default != null);
            try testing.expect(arr.elements[0].?.default.?.data == .number_literal);
            try testing.expectEqualStrings("rest", arr.rest.?.identifier.name);
        }
    }.check);
}

test "array pattern: nested patterns recurse" {
    try helpers.parseAndCheck("let [[a], {b}] = arr;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const arr = firstDeclPattern(stmt).array;
            try testing.expect(arr.elements[0].?.pattern.* == .array);
            try testing.expect(arr.elements[1].?.pattern.* == .object);
        }
    }.check);
}

test "array pattern: rest must be last" {
    try helpers.expectParseError("let [...a, b] = arr;", zstatements.ParseError.RestElementMustBeLast);
    try helpers.expectParseError("let [...a = []] = arr;", zstatements.ParseError.RestElementMustBeLast);
}

test "object pattern: shorthand, rename, defaults" {
    try helpers.parseAndCheck("let {x, y: z, w = 3, v: u = 4} = obj;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const obj = firstDeclPattern(stmt).object;
            try testing.expectEqual(@as(usize, 4), obj.properties.len);
            // {x} shorthand
            try testing.expectEqualStrings("x", obj.properties[0].key);
            try testing.expectEqualStrings("x", obj.properties[0].value.identifier.name);
            try testing.expect(obj.properties[0].default == null);
            // {y: z} rename
            try testing.expectEqualStrings("y", obj.properties[1].key);
            try testing.expectEqualStrings("z", obj.properties[1].value.identifier.name);
            // {w = 3} shorthand default
            try testing.expectEqualStrings("w", obj.properties[2].key);
            try testing.expect(obj.properties[2].default != null);
            // {v: u = 4} rename + default
            try testing.expectEqualStrings("u", obj.properties[3].value.identifier.name);
            try testing.expect(obj.properties[3].default != null);
        }
    }.check);
}

test "object pattern: nested value patterns" {
    try helpers.parseAndCheck("let {a: {b}, c: [d]} = obj;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const obj = firstDeclPattern(stmt).object;
            try testing.expect(obj.properties[0].value.* == .object);
            try testing.expect(obj.properties[1].value.* == .array);
        }
    }.check);
}

test "object pattern: rest is identifier-only and must be last" {
    try helpers.parseAndCheck("let {a, ...r} = obj;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const obj = firstDeclPattern(stmt).object;
            try testing.expectEqual(@as(usize, 1), obj.properties.len);
            try testing.expectEqualStrings("r", obj.rest.?.name);
        }
    }.check);
    try helpers.expectParseError("let {...r, a} = obj;", zstatements.ParseError.RestElementMustBeLast);
    try helpers.expectParseError("let {...{a}} = obj;", zstatements.ParseError.UnexpectedToken);
}

test "object pattern: keyword keys with rename are legal, keyword shorthand is not" {
    try helpers.parseAndCheck("let {if: x} = obj;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const obj = firstDeclPattern(stmt).object;
            try testing.expectEqualStrings("if", obj.properties[0].key);
            try testing.expectEqualStrings("x", obj.properties[0].value.identifier.name);
        }
    }.check);
    try helpers.expectParseError("let {if} = obj;", zstatements.ParseError.UnexpectedToken);
}

test "patterns in a multi-declarator list" {
    try helpers.parseAndCheck("let a = 1, [b] = arr, {c} = obj;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const decls = stmt.data.variable.declarators;
            try testing.expectEqual(@as(usize, 3), decls.len);
            try testing.expect(decls[0].pattern.* == .identifier);
            try testing.expect(decls[1].pattern.* == .array);
            try testing.expect(decls[2].pattern.* == .object);
        }
    }.check);
}

test "const patterns still require an initializer" {
    try helpers.expectParseError("const [a];", zstatements.ParseError.MissingConstInitializer);
}

test "for-in declared object pattern" {
    try helpers.parseAndCheck("for (const {length} in obj) x;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const binding = stmt.data.for_stmt.head.for_in.binding;
            try testing.expect(binding.declared.pattern.* == .object);
        }
    }.check);
}

test "for-of over existing bindings accepts a destructuring assignment pattern" {
    try helpers.parseAndCheck("for ([k, v] of pairs) x;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const binding = stmt.data.for_stmt.head.for_of.binding;
            try testing.expect(binding == .existing_pattern);
            try testing.expect(binding.existing_pattern.data == .array_literal);
        }
    }.check);
}

test "for-in over existing bindings accepts a destructuring assignment pattern" {
    try helpers.parseAndCheck("for ([a, b] in obj) x;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const binding = stmt.data.for_stmt.head.for_in.binding;
            try testing.expect(binding == .existing_pattern);
        }
    }.check);
}

test "invalid patterns in for heads are rejected at parse time" {
    try helpers.expectParseError("for ([1] of arr) x;", zstatements.ParseError.InvalidAssignmentTarget);
    try helpers.expectParseError("for ([a + b] in obj) x;", zstatements.ParseError.InvalidAssignmentTarget);
}

test "object pattern accepts numeric and string property keys with colon, rejects shorthand" {
    try helpers.parseAndCheck("const { 0: a, 1.5: b, 0x10: c, 1e2: d, \"a-b\": e, \"\": f } = obj;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const props = stmt.data.variable.declarators[0].pattern.object.properties;
            try testing.expectEqual(@as(usize, 6), props.len);
            try testing.expectEqualStrings("0", props[0].key);
            try testing.expectEqualStrings("1.5", props[1].key);
            try testing.expectEqualStrings("16", props[2].key);
            try testing.expectEqualStrings("100", props[3].key);
            try testing.expectEqualStrings("a-b", props[4].key);
            try testing.expectEqualStrings("", props[5].key);
        }
    }.check);
    try helpers.expectParseError("const { 0 } = obj;", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("const { \"a\" } = obj;", zstatements.ParseError.UnexpectedToken);
}

test "object pattern accepts computed property keys with colon, rejects shorthand" {
    try helpers.parseAndCheck("const { [k]: x, [fn()]: { a } = def, ...rest } = obj;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const obj = stmt.data.variable.declarators[0].pattern.object;
            try testing.expectEqual(@as(usize, 2), obj.properties.len);
            try testing.expect(obj.properties[0].computed_key != null);
            try testing.expectEqualStrings("k", obj.properties[0].computed_key.?.data.identifier);
            try testing.expectEqualStrings("x", obj.properties[0].value.identifier.name);
            try testing.expect(obj.properties[0].default == null);
            try testing.expect(obj.properties[1].computed_key != null);
            try testing.expect(obj.properties[1].computed_key.?.data == .call);
            try testing.expect(obj.properties[1].value.* == .object);
            try testing.expect(obj.properties[1].default != null);
            try testing.expectEqualStrings("rest", obj.rest.?.name);
        }
    }.check);
    try helpers.expectParseError("const { [k] } = obj;", zstatements.ParseError.UnexpectedToken);
    try helpers.expectParseError("const { [k] = 1 } = obj;", zstatements.ParseError.UnexpectedToken);
}

test "object pattern accepts BigInt literal property keys" {
    try helpers.parseAndCheck("let { 1n: a, 0x10n: b, 1_000n: c } = obj;", {}, struct {
        fn check(_: void, stmt: *zstatements.Statement) !void {
            const props = stmt.data.variable.declarators[0].pattern.object.properties;
            try testing.expectEqual(@as(usize, 3), props.len);
            try testing.expectEqualStrings("1", props[0].key);
            try testing.expectEqualStrings("a", props[0].value.identifier.name);
            try testing.expectEqualStrings("16", props[1].key);
            try testing.expectEqualStrings("b", props[1].value.identifier.name);
            try testing.expectEqualStrings("1000", props[2].key);
            try testing.expectEqualStrings("c", props[2].value.identifier.name);
        }
    }.check);
    try helpers.expectParseError("let { 1n } = obj;", zstatements.ParseError.UnexpectedToken);
}
