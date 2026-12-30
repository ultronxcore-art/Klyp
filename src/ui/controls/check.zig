const std = @import("std");
const draw = @import("../../graphics/draw.zig");
const types = @import("../../platform/platform.zig");

const Rect = types.Rect;
const tone_rgb = @import("../theme.zig").tone_rgb;
// Point-to-segment distance squared helper for supersampled checkbox tick mark.
inline fn inside_check_segment(x: f32, y: f32, ax: f32, ay: f32, bx: f32, by: f32) bool {
    const dx = bx - ax;
    const dy = by - ay;
    const t = std.math.clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0.0, 1.0);
    const rx = x - (ax + t * dx);
    const ry = y - (ay + t * dy);
    return rx * rx + ry * ry <= 0.85 * 0.85;
}

// Draw the original 4x4 supersampled monochrome checkbox or radio mark (preferences_style.inc).
pub fn draw_selection_mark(
    surf: *const draw.Surface,
    box: Rect,
    is_radio: bool,
    checked: bool,
    fg_rgb: u32,
    muted_rgb: u32,
    tick_bg_rgb: u32,
) void {
    const clipped = box.intersect(surf.clip);
    if (clipped.is_empty()) return;
    const side_f: f32 = @floatFromInt(@max(box.width(), 1));
    const stroke_rgb = if (checked) fg_rgb else muted_rgb;

    var y: i32 = clipped.top;
    while (y < clipped.bottom) : (y += 1) {
        const ly: f32 = @floatFromInt(y - box.top);
        const row = surf.pixel_ptr(clipped.left, y);
        var x: i32 = clipped.left;
        while (x < clipped.right) : (x += 1) {
            const lx: f32 = @floatFromInt(x - box.left);
            var edge_hits: u32 = 0;
            var tick_hits: u32 = 0;

            for (0..4) |j| {
                const sy = (4.0 * ly + @as(f32, @floatFromInt(j)) + 0.5) * 4.0 / side_f;
                for (0..4) |i| {
                    const sx = (4.0 * lx + @as(f32, @floatFromInt(i)) + 0.5) * 4.0 / side_f;
                    const dx0 = @abs(sx - 8.0);
                    const dy0 = @abs(sy - 8.0);
                    if (is_radio) {
                        const r2 = dx0 * dx0 + dy0 * dy0;
                        const ring = (r2 <= 7.5 * 7.5 and r2 > 6.2 * 6.2);
                        if (checked) {
                            if (ring or r2 <= 3.65 * 3.65) edge_hits += 1;
                        } else {
                            if (ring) edge_hits += 1;
                        }
                    } else {
                        const dx = @max(dx0 - 4.4, 0.0);
                        const dy = @max(dy0 - 4.4, 0.0);
                        const corner = dx * dx + dy * dy;
                        const square = (corner <= 3.1 * 3.1);
                        if (checked) {
                            if (square) edge_hits += 1;
                            if (inside_check_segment(sx, sy, 4.1, 8.1, 6.9, 10.8) or
                                inside_check_segment(sx, sy, 6.9, 10.8, 12.1, 5.2))
                            {
                                tick_hits += 1;
                            }
                        } else {
                            if (square and corner > 1.85 * 1.85) edge_hits += 1;
                        }
                    }
                }
            }

            if (edge_hits > 0) {
                const idx: usize = @intCast(x - clipped.left);
                const ea: u32 = (edge_hits * 255 + 8) / 16;
                const ta: u32 = (tick_hits * 255 + 8) / 16;
                const under = row[idx] & 0x00FFFFFF;
                var c = tone_rgb(under, stroke_rgb, ea);
                if (ta > 0) c = tone_rgb(c, tick_bg_rgb, ta);
                row[idx] = 0xFF000000 | c;
            }
        }
    }
}
