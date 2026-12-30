pub const RecFormat = enum(i32) {
    mp4 = 0,
    gif = 1,
    wmv = 2,

    // Stable INI and host IDs. The toolbar cycles through video formats
    // before GIF even though the Preferences list follows the ID order.
    pub const count = if (@import("builtin").os.tag == .windows) 3 else 2;
    pub const names = [_][]const u8{ @tagName(RecFormat.mp4), @tagName(RecFormat.gif), @tagName(RecFormat.wmv) };

    pub fn from_index(index: usize) ?RecFormat {
        return if (index < count) @fromBackingInt(@as(i32, @intCast(index))) else null;
    }

    pub fn available(self: RecFormat) bool {
        return @backingInt(self) < count;
    }

    pub fn next(self: RecFormat) RecFormat {
        return switch (self) {
            .mp4 => if (RecFormat.wmv.available()) .wmv else .gif,
            .wmv => .gif,
            .gif => .mp4,
        };
    }

    pub fn rates(self: RecFormat) []const i32 {
        return RECORD_FPS[0..if (self == .gif) gif_rates else RECORD_FPS.len];
    }

    pub fn rate_index(self: RecFormat, index: usize) usize {
        return @min(index, self.rates().len - 1);
    }
};

pub const RecQuality = enum(i32) {
    auto = 0,
    small = 1,
    high = 2,
    custom = 3,
};

// Preserve the original four INI indices while listing all rates in order.
pub const RECORD_FPS = [_]i32{ 10, 15, 24, 25, 30, 50, 60 };
const gif_rates = blk: {
    for (RECORD_FPS, 0..) |fps, i| if (fps > 50) break :blk i;
    break :blk RECORD_FPS.len;
};
pub const FPS_IDS = [_]u8{ 4, 0, 1, 5, 2, 6, 3 };

// Preserve the existing calibration of each system encoder. The returned
// bit rate is fixed before the worker starts, including its audio retries.
pub const Encoder = enum { media_foundation, av_foundation };

pub fn bitrate(encoder: Encoder, width: i32, height: i32, fps: i32, quality: RecQuality, kbps: i32) u32 {
    if (quality == .custom) return @intCast(kbps * 1000);
    const pixels = @as(i64, width) * height * fps;
    if (encoder == .av_foundation) {
        const factor: f64 = switch (quality) {
            .small => 0.045,
            .high => 0.16,
            else => 0.09,
        };
        return @intFromFloat(@max(300000, @min(100000000, @as(f64, @floatFromInt(pixels)) * factor)));
    }
    const standard: u32 = @intCast(@max(1000000, @min(40000000, @divTrunc(pixels, 10))));
    return switch (quality) {
        .small => standard / 2,
        .high => standard * 2,
        else => standard,
    };
}
