const std = @import("std");
const config = @import("../../core/config.zig");
const types = @import("../../platform/platform.zig");
const Rect = types.Rect;
const text_draw = @import("../../graphics/text.zig");
const draw = @import("../../graphics/draw.zig");
const icons = @import("../icons.zig");
const Locale = @import("../../core/i18n.zig").Locale;
const Button = @import("../controls/button.zig").Button;
const ui_style = @import("../theme.zig");
const UiPalette = ui_style.UiPalette;
const px = @import("../metrics.zig").px;
const float = @import("../metrics.zig").float;
const box = @import("../layout.zig").box;
const surface = ui_style.surface;
const icon = @import("../controls/button.zig").icon;

const session = @import("../../record/session.zig");
const Bar = session.Bar;
const Control = session.Control;
const disabled = session.disabled;
const visible = session.visible;

pub const Hint = struct {
    text: ?[*:0]const u8 = null,
    center: i32 = 0,
    shortcut: bool = false,
};

fn audio_label(l: Locale, audio: i32) []const u8 {
    return l.tr(switch (audio) {
        0 => .rec_aud_off,
        1 => .rec_aud_sys,
        2 => .rec_aud_mic,
        else => .rec_aud_both,
    });
}

fn message(buf: []u8, pattern: []const u8, first: []const u8, second: []const u8) [:0]const u8 {
    var parts = std.mem.splitSequence(u8, pattern, "%s");
    return std.fmt.bufPrintSentinel(buf, "{s}{s}{s}{s}{s}", .{
        parts.next().?, first, parts.next() orelse "", second, parts.rest(),
    }, 0) catch "";
}

// A missing device changes the recorded track. A gap names the affected
// source even if it recovered before the encoder closed.
pub fn saved(l: Locale, buf: *[256]u8, interrupted: bool, active: i32, missing: i32, lost: i32) [:0]const u8 {
    const title = l.tr(if (interrupted) .rec_interrupted else .rec_saved);
    if (lost == 0 and missing == 0) return title;
    const pattern = l.tr(if (lost != 0) .rec_saved_gap else .rec_saved_audio);
    const text = message(buf, pattern, title, audio_label(l, if (lost != 0) lost else active));
    return if (text.len == 0) title else text;
}

fn control_hint(b: *const Bar, id: Control, l: Locale, shortcut: bool) []const u8 {
    return switch (id) {
        .format => if (config.RecFormat.wmv.available()) "MP4 / WMV / GIF" else "MP4 / GIF",
        .fps => "FPS",
        .audio => audio_label(l, b.audio),
        .cursor => l.tr(.record_cursor),
        .click => l.tr(.click_highlight),
        .timer => l.tr(.countdown),
        .start => l.tr(if (shortcut) .start_enter else .start),
        .cancel => l.tr(if (shortcut) .cancel_esc_other else .ui_cancel),
        .mute => if (b.muted) l.tr(.unmute) else l.tr(.mute),
        .pause => if (!shortcut)
            l.tr(if (b.phase == .paused) .resume_recording else .pause_recording)
        else
            l.tr(if (b.phase == .paused) .rec_resume else .rec_pause),
        .discard => l.tr(.discard_recording),
        .stop => l.tr(.stop_recording),
    };
}

fn size_text(buf: []u8, bytes: u64) []const u8 {
    if (bytes < 1024) return std.fmt.bufPrint(buf, "{d} B", .{bytes}) catch "";
    if (bytes < 1024 * 1024) return std.fmt.bufPrint(buf, "{d} KB", .{(bytes + 512) >> 10}) catch "";
    const tenths = ((bytes >> 10) * 10 + 512) >> 10;
    return std.fmt.bufPrint(buf, "{d}.{d} MB", .{ tenths / 10, tenths % 10 }) catch "";
}

// Left-align a run but keep its baseline centered vertically. Reuse the
// measured width to place the following run without a second measurement.
fn label(s: *const draw.Surface, platform: *const types.Platform, scale: f32, x: i32, cy: i32, width: i32, text: []const u8, ink: u32) i32 {
    const measure = platform.text_measure orelse return x;
    var font = types.Font{ .pixel_size = 12 * scale };
    var size = measure(platform.context, &font, text.ptr, text.len);
    if (width <= 0) return x;
    if (size.width > width) {
        font.pixel_size *= float(width) / float(size.width);
        size = measure(platform.context, &font, text.ptr, text.len);
    }
    text_draw.render_styled_text(s, platform, x, cy - @divTrunc(size.height, 2), &font, size, text, ink, 255, false, .{});
    return x + size.width;
}

fn status(b: *const Bar, s: *const draw.Surface, platform: *const types.Platform, scale: f32, cy: i32, fmt: []const u8, l: Locale, pal: *const UiPalette) void {
    var buf: [128]u8 = undefined;
    if (!b.live) {
        const dims = if (b.phase == .preparing) l.tr(.rec_starting) else std.fmt.bufPrint(&buf, "{d}x{d}", .{ b.width, b.height }) catch "";
        _ = label(s, platform, scale, px(10, scale), cy, px(76, scale), dims, pal.ink);
        return;
    }
    const note: u32 = pal.record_note;
    const dot: u32 = if (b.phase == .finalizing or b.phase == .preparing) note else if (b.phase == .paused) 0xf5a623 else if (b.dim_dot) 0x6e2628 else 0xff453a;
    draw.draw_disc(s, 15 * scale, float(cy), 4 * scale, dot, 255);
    const x = px(26, scale);
    const end = px(198, scale);
    if (b.phase == .finalizing or b.phase == .preparing) {
        _ = label(s, platform, scale, x, cy, end - x, l.tr(if (b.phase == .finalizing) .rec_saving else .rec_starting), note);
        return;
    }
    const sec: u32 = @intCast(@max(0, b.seconds));
    const clock = if (sec < 3600)
        std.fmt.bufPrint(&buf, "{d:0>2}:{d:0>2}", .{ sec / 60, sec % 60 }) catch ""
    else
        std.fmt.bufPrint(&buf, "{d}:{d:0>2}:{d:0>2}", .{ sec / 3600, sec / 60 % 60, sec % 60 }) catch "";
    const sub = label(s, platform, scale, x, cy, end - x, clock, if (b.phase == .paused) dot else pal.ink) + px(7, scale);
    var bytes: [32]u8 = undefined;
    const suffix = if (b.phase == .paused) l.tr(.rec_paused) else std.fmt.bufPrint(&buf, "{s}  {s}", .{ fmt, size_text(&bytes, b.file_bytes) }) catch "";
    _ = label(s, platform, scale, sub, cy, end - sub, suffix, if (b.phase == .paused) dot else note);
}

pub fn total_height(b: *const Bar, scale: f32) i32 {
    return px(30, scale) + 2 * px(4, scale) + if (b.missing_audio != 0) px(22, scale) else @as(i32, 0);
}

pub fn layout(b: *const Bar, scale: f32, x: i32, y: i32, pixels: ?[*]u32, platform: *const types.Platform, cfg: *const config.Config, click_effects: bool, tip: ?*Hint) i32 {
    const fmt = switch (b.format) {
        .gif => "GIF",
        .wmv => "WMV",
        .mp4 => "MP4",
    };
    const ready = [_]Control{ .format, .fps, .audio, .cursor, .click, .timer, .start, .cancel };
    const live = [_]Control{ .cursor, .mute, .pause, .discard, .stop };
    const controls: []const Control = if (b.live) &live else &ready;
    const side = px(30, scale);
    const pad = px(4, scale);
    const h = side + 2 * pad;
    const caption = if (b.live) px(188, scale) else px(76, scale);
    var cells: [8]Rect = @splat(.{});
    var sep: [3]i32 = @splat(0);
    var n: usize = 0;
    const l = Locale{ .language = cfg.active_language() };
    var left = pad + px(6, scale) + caption;
    for (controls, 0..) |id, i| {
        if (!visible(b, id, click_effects)) continue;
        if (i == 0 or id == .cursor or id == .start or id == .discard) {
            sep[n] = left + px(4, scale);
            n += 1;
            left += px(9, scale);
        }
        const w = switch (id) {
            .format => px(42, scale),
            .fps => px(50, scale),
            .audio => px(76, scale),
            else => side,
        };
        cells[i] = box(left, pad, w, side);
        if (pixels == null and cells[i].contains(x, y)) return @backingInt(id);
        if (tip) |out| {
            if (b.hover == @backingInt(id) and !disabled(b, id)) {
                // Locale labels and fixed hints both use static, zero-terminated storage.
                out.* = .{ .text = @ptrCast(control_hint(b, id, l, out.shortcut).ptr), .center = left + @divTrunc(w, 2) };
                return 0;
            }
        }
        left += w;
    }
    const width = left + pad;
    const out = pixels orelse return if (x < 0 and y < 0) width else 0;
    const pal = UiPalette.from_theme(cfg.is_dark());
    const height = total_height(b, scale);
    const s = surface(out[0..@intCast(width * height)], box(0, 0, width, height), pal);
    for (sep[0..n]) |sx| draw.fill_rect(&s, box(sx, px(10, scale), 1, px(18, scale)), pal.sep);
    status(b, &s, platform, scale, @divTrunc(h, 2), fmt, l, pal);
    var buf: [256]u8 = undefined;
    if (b.missing_audio != 0) {
        const pattern = l.tr(if (!b.audio_lost) .rec_aud_missing else if (b.missing_audio & b.audio != 0) .rec_aud_gap else .rec_aud_lost);
        const msg = message(&buf, pattern, audio_label(l, b.missing_audio), audio_label(l, b.audio));
        _ = label(&s, platform, scale, pad, h + px(10, scale), width - 2 * pad, msg, pal.record_warning);
    }
    const button = Button{ .inset = px(2, scale) };
    for (controls, 0..) |id, i| {
        const r = cells[i];
        if (r.is_empty()) continue;
        const inactive = disabled(b, id);
        const on = switch (id) {
            .cursor => b.cursor,
            .click => b.clicks,
            .audio => b.audio != 0,
            .mute => !b.muted,
            .pause => b.phase == .paused,
            .timer => b.countdown > 0,
            else => false,
        };
        if (!inactive) {
            // Active recording toggles retain their fill even while pressed.
            _ = button.paint(&s, r, pal.button_bg(.{
                .hovered = b.hover == @backingInt(id),
                .selected = on,
                .pressed = !on and b.pressed == b.hover,
            }));
        }
        const ink = if (inactive) pal.disabled_ink else switch (id) {
            .start => pal.ok_green,
            .stop => pal.record_stop,
            else => pal.button_ink(false, on),
        };
        const glyph: ?icons.IconKind = switch (id) {
            .cursor => .cursor,
            .start => .play,
            .cancel => .close,
            .mute => if (b.audio == 1) (if (b.muted) .volume_off else .volume) else (if (b.muted) .mic_off else .mic),
            .pause => if (b.phase == .paused) .play else .pause,
            .discard => .trash,
            .stop => .stop,
            else => null,
        };
        if (glyph) |g| {
            icon(&s, r, 18 * scale, g, ink);
            continue;
        }
        const cx = @divTrunc(r.left + r.right, 2);
        const cy = @divTrunc(h, 2);
        if (id == .click) {
            draw.draw_disc(&s, float(cx), float(cy), 3 * scale, ink, 255);
            draw.draw_ellipse(&s, float(cx), float(cy), 7 * scale, 7 * scale, 1.5 * scale, ink, 255);
            continue;
        }
        if (id == .audio) {
            const g: icons.IconKind = switch (b.audio) {
                0 => .volume_off,
                2 => .mic,
                else => .volume,
            };
            icon(&s, box(r.left, r.top, px(25, scale), side), 15 * scale, g, ink);
            _ = label(&s, platform, scale, r.left + px(23, scale), cy, px(50, scale), audio_label(l, b.audio), ink);
            continue;
        }
        const txt: []const u8 = switch (id) {
            .format => fmt,
            .fps => std.fmt.bufPrint(&buf, "{d} fps", .{b.fps}) catch "",
            .timer => std.fmt.bufPrint(&buf, "{d}s", .{b.countdown}) catch "",
            else => unreachable,
        };
        text_draw.render_native_text(&s, platform, cx, cy, 12 * scale, false, txt, ink, 255, true);
    }
    return width;
}
