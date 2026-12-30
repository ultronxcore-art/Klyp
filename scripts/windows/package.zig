//
// package.zig
//
// Every Windows package uses the same executable and no bundled OCR module.

const std = @import("std");
const Io = std.Io;
const mem = std.mem;
const Build = @This();

const max_archive = 16 * 1024 * 1024;

io: Io,
arena: mem.Allocator,
out: Io.Dir,
root: []const u8,
zig: []const u8,

fn path(b: Build, sub: []const u8) ![]const u8 {
    // NSIS requires native separators even inside a command-line definition.
    return std.fs.path.resolve(b.arena, &.{ b.root, sub });
}

fn run(b: Build, argv: []const []const u8) !void {
    var child = std.process.spawn(b.io, .{ .argv = argv }) catch |err| {
        std.log.err("Cannot start {s}: {s}", .{ argv[0], @errorName(err) });
        return err;
    };
    if (!(try child.wait(b.io)).success()) {
        std.log.err("{s} failed", .{argv[0]});
        return error.ToolFailed;
    }
}

fn package(b: Build, budget: usize, nsis: []const u8) !void {
    try b.out.createDirPath(b.io, "ocr-build");
    const plain = "bin/Klyp.exe";
    const app = try b.out.readFileAlloc(b.io, plain, b.arena, .limited(max_archive));
    if (app.len > budget) std.log.warn("Klyp.exe exceeds the size target ({d} > {d} bytes)", .{ app.len, budget });
    try b.installer(nsis, plain);
    try b.out.createDirPath(b.io, "packages");
    try b.out.copyFile(plain, b.out, "packages/Klyp.exe", b.io, .{});
    // The existing OCR portable updater requests this filename.
    try b.out.copyFile(plain, b.out, "packages/Klyp-ocr.exe", b.io, .{});
    const setup = "Klyp_win_setup_amd64.exe";
    try b.out.rename("ocr-build/" ++ setup, b.out, "packages/" ++ setup, b.io);
}

fn installer(b: Build, nsis: []const u8, app: []const u8) !void {
    const console = try b.path("ocr-build/sniplite.com");
    const object = try b.path("ocr-build/console.obj");
    // The C compiler needs the Windows SDK headers. Omit the CRT at link time only.
    // zig fmt: off
    try b.run(&.{
        b.zig, "cc", "-target", "x86_64-windows-gnu", "-mcpu=baseline", "-Oz",
        "-c", "scripts/windows/console.c", "-o", object,
    });
    try b.run(&.{
        b.zig, "cc", "-target", "x86_64-windows-gnu", "-s", "-nostdlib",
        "-Wl,--entry,mainCRTStartup", "-Wl,--subsystem,console", object, "-lkernel32", "-o", console,
    });
    try b.run(&.{
        b.zig, "cc", "-target", "x86-windows-gnu", "-Oz", "-shared", "-s",
        "scripts/windows/setup_ui.c", "-luser32", "-lgdi32", "-lshell32", "-lole32", "-luuid",
        "-o", try b.path("ocr-build/setup-ui.dll"),
    });
    try b.run(&.{
        nsis, "/V2", "/INPUTCHARSET", "UTF8",
        try std.fmt.allocPrint(b.arena, "/DAPP={s}", .{try b.path(app)}),
        try std.fmt.allocPrint(b.arena, "/DOUT={s}", .{try b.path("ocr-build")}),
        try std.fmt.allocPrint(b.arena, "/DCONSOLE={s}", .{console}),
        "/DVERSION=1.0.1", "/DFILEVERSION=1.0.1.0", "scripts/windows/setup.nsi",
    });
    // zig fmt: on
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 4) return error.MissingBuildArguments;
    const out = try Io.Dir.cwd().createDirPathOpen(init.io, args[2], .{});
    defer out.close(init.io);
    const b = Build{
        .io = init.io,
        .arena = arena,
        .out = out,
        .root = try out.realPathFileAlloc(init.io, ".", arena),
        .zig = args[3],
    };
    if (!mem.eql(u8, args[1], "package") or args.len < 5) return error.MissingBuildArguments;
    const nsis = if (args.len > 5) args[5] else blk: {
        if (init.environ_map.get("ProgramFiles(x86)")) |base| {
            const path_name = try std.fs.path.join(arena, &.{ base, "NSIS", "makensis.exe" });
            if (Io.Dir.cwd().access(init.io, path_name, .{})) |_| break :blk path_name else |_| {}
        }
        break :blk "makensis.exe";
    };
    try b.package(try std.fmt.parseInt(usize, args[4], 10), nsis);
}
