//! ECMAScript statements and declarations parser (ECMA-262 section 14).
//!
//! Initialize `Parser` with an arena allocator and a source string, then call
//! `Parser.parseProgram` to obtain the statement AST. Expressions are represented
//! by z-parser nodes. The arena must outlive the parser and the returned AST.

const ast_mod = @import("ast.zig");
const parser_mod = @import("parser.zig");

pub const Statement = ast_mod.Statement;
pub const StatementData = ast_mod.StatementData;
pub const VariableKind = ast_mod.VariableKind;
pub const BindingName = ast_mod.BindingName;
pub const BindingPattern = ast_mod.BindingPattern;
pub const ArrayPattern = ast_mod.ArrayPattern;
pub const ArrayPatternElement = ast_mod.ArrayPatternElement;
pub const ObjectPattern = ast_mod.ObjectPattern;
pub const ObjectPatternProperty = ast_mod.ObjectPatternProperty;
pub const Declarator = ast_mod.Declarator;
pub const CatchClause = ast_mod.CatchClause;
pub const SwitchCase = ast_mod.SwitchCase;
pub const ForInit = ast_mod.ForInit;
pub const ForBinding = ast_mod.ForBinding;
pub const ForHead = ast_mod.ForHead;
pub const ImportPhase = ast_mod.ImportPhase;
pub const ImportAttribute = ast_mod.ImportAttribute;
pub const ImportSpecifier = ast_mod.ImportSpecifier;
pub const ImportDecl = ast_mod.ImportDecl;
pub const ExportSpecifier = ast_mod.ExportSpecifier;
pub const ExportDecl = ast_mod.ExportDecl;

pub const Parser = parser_mod.Parser;
pub const ParseError = parser_mod.ParseError;
pub const StatementHooks = parser_mod.StatementHooks;
pub const StatementHookResult = parser_mod.StatementHookResult;

test {
    _ = @import("ast.zig");
    _ = @import("parser.zig");
}
