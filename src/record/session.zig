// Shared recording policy. Native hosts own device and encoder resources.
const std = @import("std");
const PointerKind = @import("../platform/platform.zig").PointerKind;
const settings = @import("settings.zig");
const config = @import("../core/config.zig");
const events = @import("../core/events.zig");
pub const Control = enum(i32) { format = 1, fps, audio, cursor, click, timer, start, cancel, mute, pause, discard, stop };
const mac = @import("builtin").os.tag == .macos;

pub fn init(bar: *Bar, cfg: *const config.Config, as_gif: bool, click_effects: bool) void {
    bar.* = std.mem.zeroes(Bar);
    bar.format = if (as_gif) .gif else if (cfg.rec_format.available()) cfg.rec_format else .mp4;
    const video_fps = config.RECORD_FPS[cfg.rec_fps_index];
    const gif_fps = config.RECORD_FPS[config.RecFormat.gif.rate_index(cfg.rec_fps_index)];
    bar.fps = if (bar.format == .gif) gif_fps else video_fps;
    bar.other_fps = if (bar.format == .gif) video_fps else gif_fps;
    bar.quality = cfg.rec_quality;
    bar.kbps = cfg.rec_kbps;
    bar.audio = cfg.rec_audio & 3;
    bar.cursor = cfg.rec_cursor;
    bar.clicks = click_effects and cfg.rec_click_fx;
    bar.countdown = cfg.rec_countdown;
    bar.saved_countdown = cfg.rec_countdown;
}

// Only a deliberate format change replaces the preferred container. A dedicated
// GIF capture must not silently downgrade the next 60 fps video.
pub fn remember(cfg: *config.Config, bar: *const Bar, click_effects: bool) bool {
    const format = if (bar.format_changed) bar.format else cfg.rec_format;
    const audio = if (bar.format == .mp4) bar.audio else cfg.rec_audio;
    const clicks = if (click_effects) bar.clicks else cfg.rec_click_fx;
    var index = cfg.rec_fps_index;
    if (bar.format != .gif or bar.fps != config.RECORD_FPS[bar.format.rate_index(cfg.rec_fps_index)]) {
        for (config.RECORD_FPS, 0..) |fps, i| {
            if (fps == bar.fps) index = i;
        }
    }
    if (cfg.rec_format == format and cfg.rec_fps_index == index and cfg.rec_countdown == bar.countdown and
        cfg.rec_cursor == bar.cursor and cfg.rec_click_fx == clicks and cfg.rec_audio == audio) return false;
    cfg.rec_format = format;
    cfg.rec_fps_index = index;
    cfg.rec_countdown = bar.countdown;
    cfg.rec_cursor = bar.cursor;
    cfg.rec_click_fx = clicks;
    cfg.rec_audio = audio;
    return true;
}

pub fn visible(bar: *const Bar, id: Control, click_effects: bool) bool {
    return switch (id) {
        .click => click_effects,
        .audio => bar.format == .mp4,
        .mute => bar.audio != 0,
        else => true,
    };
}

// A host waiting for permission keeps the setup bar and its Cancel button.
// A live bar can already discard the file, but cannot pause before frame one.
pub fn disabled(bar: *const Bar, id: Control) bool {
    if (bar.phase == .finalizing) return true;
    if (bar.phase == .recovering) return id != .stop and id != .discard;
    if (bar.pending and id == .pause) return true;
    if (bar.phase == .preparing) return if (bar.live) id == .pause else id != .cancel;
    return id == .click and !bar.cursor;
}

// The host receives the work to perform, never a raw button to interpret.
pub const Effect = enum(i32) {
    ignore,
    redraw,
    layout,
    cursor,
    mute,
    countdown,
    start,
    start_counted,
    pause_stream,
    resume_stream,
    discard,
    save,
};

fn enabled(bar: *const Bar, control: i32, click_effects: bool) ?Control {
    if (control < @backingInt(Control.format) or control > @backingInt(Control.stop)) return null;
    const id: Control = @fromBackingInt(control);
    if (bar.phase == .countdown and id != .cancel and id != .start) return null;
    if (id != .cursor and bar.live != (control >= @backingInt(Control.mute))) return null;
    if (!visible(bar, id, click_effects) or disabled(bar, id)) return null;
    return id;
}

pub const PointerResult = extern struct {
    action: i32 = 0,
    hint: bool = false,
    redraw: bool = false,
};

// Only a press that began on an enabled control can arm a release.
// Hosts send an empty release when capture is interrupted.
pub fn pointer(bar: *Bar, kind: PointerKind, hit: i32, click_effects: bool) PointerResult {
    const target = if (enabled(bar, hit, click_effects) != null) hit else 0;
    const before = bar.pressed;
    const changed = bar.hover != target;
    var action: i32 = 0;
    switch (kind) {
        .move => {},
        .down => bar.pressed = target,
        .up => {
            if (before == target) action = target;
            bar.pressed = 0;
        },
        else => return .{},
    }
    bar.hover = target;
    return .{ .action = action, .hint = changed, .redraw = changed or bar.pressed != before };
}

pub fn dispatch(bar: *Bar, control: i32, now: u64, click_effects: bool, stream: *events.Stream) Effect {
    const id = enabled(bar, control, click_effects) orelse return .ignore;
    const counting = bar.phase == .countdown;
    if (id == .pause) {
        const effect: Effect = switch (status(bar)) {
            .can_pause => .pause_stream,
            .can_resume => .resume_stream,
            else => return .ignore,
        };
        // A shortcut must not turn a held Pause into a click on Resume.
        if (bar.pressed == control) bar.pressed = 0;
        bar.pending = true;
        return effect;
    }

    // Completing or skipping the countdown is still the same start.
    if (!counting or id != .start) stream.push(.{ .kind = .record, .detail = @intCast(control) });
    switch (id) {
        .format => {
            // MP4 and WMV share the video rate. GIF keeps its own capped rate.
            const was_gif = bar.format == .gif;
            bar.format = bar.format.next();
            if (was_gif != (bar.format == .gif)) std.mem.swap(i32, &bar.fps, &bar.other_fps);
            bar.format_changed = true;
            bar.hover = 0;
            return .layout;
        },
        .fps => {
            bar.fps = for (bar.format.rates()) |rate| {
                if (rate > bar.fps) break rate;
            } else config.RECORD_FPS[0];
        },
        .audio => bar.audio = (bar.audio + 1) & 3,
        .cursor => {
            bar.cursor = !bar.cursor;
            return .cursor;
        },
        .click => bar.clicks = !bar.clicks,
        .timer => bar.countdown = if (bar.countdown != 0) 0 else if (bar.saved_countdown != 0) bar.saved_countdown else 3,
        .mute => {
            bar.muted = !bar.muted;
            return .mute;
        },
        .pause => unreachable,
        .start => {
            // Keep the audio preference, but a silent container never opens a device.
            if (bar.format != .mp4) bar.audio = 0;
            if (!counting and bar.countdown != 0) {
                bar.phase = .countdown;
                bar.clock.begin(now, bar.countdown);
                return .countdown;
            }
            bar.phase = .preparing;
            bar.pressed = 0;
            bar.hover = 0;
            return if (counting) .start_counted else .start;
        },
        .cancel, .discard => return .discard,
        .stop => return .save,
    }
    return .redraw;
}

// Only the UI thread mutates a session. "live" selects the active controls:
// Windows can offer Discard during encoder startup, before the first sample.
const Timeline = @import("timeline.zig").Timeline;
pub const Phase = enum(u8) { idle, countdown, preparing, recording, paused, finalizing, recovering };

pub const Bar = extern struct {
    width: i32,
    height: i32,
    format: config.RecFormat,
    fps: i32,
    audio: i32,
    seconds: i32,
    countdown: i32,
    hover: i32,
    cursor: bool,
    clicks: bool,
    live: bool,
    phase: Phase,
    muted: bool,
    pending: bool,
    dim_dot: bool,
    audio_lost: bool,
    pressed: i32,
    missing_audio: i32,
    file_bytes: u64,
    other_fps: i32 = 0,
    saved_countdown: i32 = 0,
    format_changed: bool = false,
    quality: settings.RecQuality,
    kbps: i32,
    clock: Timeline,
};

// Positive values expose Stop in the tray. Preserve the active and paused
// codes used by the command line. Zero means there is no session.
pub const Status = enum(i32) { busy = -1, can_pause = 1, can_resume = 2, stop_only = 3 };

pub fn status(b: *const Bar) Status {
    return switch (b.phase) {
        .recording => .can_pause,
        .paused => .can_resume,
        .recovering => .stop_only,
        else => .busy,
    };
}

pub fn bitrate(b: *const Bar) u32 {
    return settings.bitrate(if (mac) .av_foundation else .media_foundation, b.width, b.height, b.fps, b.quality, b.kbps);
}

// Device recovery never supersedes a pause, stop or newer session. The
// encoder keeps its last frame and audio clock until a fresh frame arrives.
pub fn recovering(b: *Bar, lost: bool) bool {
    if (b.pending or b.phase != (if (lost) Phase.recording else Phase.recovering)) return false;
    b.phase = if (lost) .recovering else .recording;
    if (lost and enabled(b, b.pressed, true) == null) b.pressed = 0;
    return true;
}

pub fn started(b: *Bar, now: u64) bool {
    if (b.phase != .preparing) return false;
    b.clock.origin = now;
    // Hosts already showing live controls keep a held Stop or Discard.
    if (!b.live) {
        b.hover = 0;
        b.pressed = 0;
        b.live = true;
    }
    b.phase = .recording;
    return true;
}

pub fn finish(b: *Bar) bool {
    if (b.phase == .finalizing) return false;
    b.pending = false;
    b.phase = .finalizing;
    return true;
}

// A pause request has no visible effect until the worker accepts it.
// Finishing invalidates any outstanding reply.
pub fn acknowledge(b: *Bar, ok: bool, now: u64, stream: *events.Stream) bool {
    if (!b.pending) return false;
    b.pending = false;
    if (!ok) return false;
    switch (b.phase) {
        .recording => {
            b.clock.paused_at = now;
            b.phase = .paused;
        },
        .paused => {
            b.clock.resume_clock(now);
            b.phase = .recording;
        },
        else => return false,
    }
    stream.push(.{ .kind = .record, .detail = @backingInt(Control.pause) });
    return true;
}

// Startup failures describe unavailable devices. Only audio that actually
// started can later be reported as interrupted, including transient gaps.
pub fn audio_changed(b: *Bar, active: i32, interrupted: i32) bool {
    if (b.phase == .finalizing) return false;
    const available = active & b.audio;
    const gap = interrupted & b.audio;
    const missing = if (gap != 0) gap else b.audio & ~available;
    if (available == b.audio and (missing == 0 or (b.audio_lost and missing & ~b.missing_audio == 0))) return false;
    if (gap != 0 and !b.audio_lost) b.missing_audio = 0;
    b.missing_audio |= missing;
    b.audio_lost = b.audio_lost or gap != 0;
    b.audio = available;
    b.pressed = 0;
    return true;
}

pub const Tick = enum(i32) { idle, redraw, measure, begin };

pub fn tick(b: *Bar, now: u64) Tick {
    if (b.phase == .countdown) {
        if (!b.clock.countdown(now)) return .idle;
        return if (b.clock.remaining == 0) .begin else .redraw;
    }
    if (b.phase != .recording and b.phase != .recovering) return .idle;
    const elapsed = now -| b.clock.origin;
    const seconds: i32 = @intCast(elapsed / 1000);
    const dim = elapsed % 1000 >= 500;
    const measure = b.seconds != seconds;
    if (!measure and b.dim_dot == dim) return .idle;
    b.seconds = seconds;
    b.dim_dot = dim;
    return if (measure) .measure else .redraw;
}

fn apply(bar: *Bar, control: i32, now: u64, click_effects: bool, stream: *events.Stream) bool {
    return dispatch(bar, control, now, click_effects, stream) != .ignore;
}
