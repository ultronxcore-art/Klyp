const types = @import("../platform/platform.zig");

// All 12 annotation tools from the original implementation (T_RECT .. T_STAR).
pub const ToolKind = enum(u8) {
    none = 0,
    rect = 1,
    ellipse = 2,
    line = 3,
    arrow = 4,
    pen = 5,
    marker = 6,
    mosaic = 7,
    text = 8,
    number = 9,
    spot = 10,
    lens = 11,
    star = 12,
};

// Fill mode for closed shapes (Rect, Ellipse, Star).
pub const FillStyle = enum(u8) {
    outline = 0,
    solid = 1,
    bordered = 2,
};

// Stroke pattern for Line tool.
pub const LineStyle = enum(u8) {
    solid = 0,
    dashed = 1,
    dotted = 2,
};

// Text style bitflags matching the original implementation TEXT_BOLD / ITALIC / SHADOW.
pub const TEXT_BOLD: u8 = 1 << 0;
pub const TEXT_ITALIC: u8 = 1 << 1;
pub const TEXT_SHADOW: u8 = 1 << 2;
pub const TEXT_OUTLINE: u8 = 1 << 3;

pub const DEFAULT_PALETTE = [types.PALETTE_SIZE]u32{
    0xE53935, // Red
    0xFB8C00, // Orange
    0xFDD835, // Yellow
    0x43A047, // Green
    0x1E88E5, // Blue
    0x8E24AA, // Purple
    0x000000, // Black
    0xFFFFFF, // White
};

pub const STROKE_SIZES = [3]f32{ 2.0, 4.0, 8.0 };
pub const MARKER_SIZES = [3]f32{ 10.0, 16.0, 26.0 };
pub const MOSAIC_BLOCKS = [3]i32{ 6, 10, 16 };
pub const FONT_SIZES = [3]f32{ 16.0, 24.0, 36.0 };
pub const NUMBER_RADII = [3]f32{ 10.0, 13.0, 18.0 };

// Grabbed endpoint identifier for picked line/arrow annotations.
pub const GrabPart = enum(u8) {
    body = 0,
    start_point = 1,
    end_point = 2,
};
