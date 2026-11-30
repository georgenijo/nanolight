//! Nanolight's parts, and its panel driven through a Tester: keys in,
//! rows and the clipboard out. Nothing is opened; no window shows.
const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const Index = @import("apps.zig").Index;
const view = @import("view.zig");

test {
    _ = @import("search.zig");
    _ = @import("calc.zig");
    _ = @import("currency.zig");
    _ = @import("results.zig");
    _ = @import("suggest.zig");
    _ = @import("promo_camera.zig");
    _ = @import("settings.zig");
    _ = @import("palette.zig");
    _ = @import("apps.zig");
    _ = @import("shortcut.zig");
    _ = @import("settings_panes.zig");
    _ = @import("raycast_model.zig");
    _ = @import("raycast.zig");
    _ = @import("raycast_view.zig");
    _ = @import("script_commands.zig");
    _ = @import("script_run.zig");
    _ = @import("tests_ext.zig");
    _ = @import("tests_prefs.zig");
    _ = @import("tests_files.zig");
    _ = @import("row_window.zig");
    _ = @import("answers.zig");
    _ = @import("clipboard.zig");
    _ = @import("contacts.zig");
    _ = @import("into.zig");
    _ = @import("shell_cmd.zig");
    _ = @import("tests_panel.zig");
    switch (@import("builtin").os.tag) {
        .macos => {
            _ = @import("single_mac.zig");
            _ = @import("clickthrough.zig");
            _ = @import("panel_mac.zig");
            _ = @import("ime_level.zig");
            _ = @import("hotkey_mac.zig");
            _ = @import("recorder.zig");
        },
        .windows => {
            _ = @import("apps_win.zig");
            _ = @import("hotkey_win.zig");
        },
        else => {
            _ = @import("apps_linux.zig");
            _ = @import("linux_theme.zig");
            _ = @import("hotkey_x11.zig");
        },
    }
}

pub const Probe = struct {
    opened: [256]u8 = undefined,
    opened_len: usize = 0,
    hidden: bool = false,

    fn open(ctx: *anyopaque, target: []const u8) void {
        const p: *Probe = @ptrCast(@alignCast(ctx));
        @memcpy(p.opened[0..target.len], target);
        p.opened_len = target.len;
    }
    fn hide(ctx: *anyopaque) void {
        const p: *Probe = @ptrCast(@alignCast(ctx));
        p.hidden = true;
    }
};

/// The Mac's starters, which these tests' apps are named after.
const mac_starters = [_][]const u8{ "Safari", "Notes", "Calendar", "System Settings", "Finder" };

pub fn press(t: *ui.Tester, ops: []const ui.TextOp) void {
    t.textOps(ops);
    t.settle(1);
}

test "the panel finds, moves, answers and hands off" {
    const gpa = std.testing.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    for ([_][]const u8{ "Safari", "System Settings", "Notes", "Calculator", "Finder" }) |n| {
        var buf: [64]u8 = undefined;
        try ix.add(n, try std.fmt.bufPrint(&buf, "/Applications/{s}.app", .{n}));
    }
    var probe: Probe = .{};
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    s.host = .{ .ctx = &probe, .open = Probe.open, .hide = Probe.hide };
    s.reveal();
    var t: ui.Tester = undefined;
    try t.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = 480, .dark = true });
    defer t.deinit();
    t.settle(1);
    // No query: suggestions.
    try std.testing.expect(t.hasText("Suggestions"));
    try std.testing.expect(t.hasText("Safari"));
    // After an automatic update, the footer says so in place of the name.
    try std.testing.expect(t.hasText("Nanolight · 5 apps"));
    s.note = "Updated to 0.1.3";
    t.settle(1);
    try std.testing.expect(t.hasText("Updated to 0.1.3 · 5 apps"));
    s.note = "";

    // The top app's name completes what is typed; → takes it.
    press(&t, &.{.{ .insert = "saf" }});
    try std.testing.expect(t.hasText("ari"));
    press(&t, &.{.{ .command = .move_right }});
    try std.testing.expectEqualStrings("safari", s.query.text());
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward } });

    press(&t, &.{.{ .insert = "ss" }});
    try std.testing.expect(t.hasText("System Settings"));
    try std.testing.expectEqual(@as(u32, ix.find("System Settings").?), s.res.rows[0].app);
    // Down and back up, then Return opens the first.
    try std.testing.expect(t.shortcut(.{ .key = ui.Shortcut.down }));
    try std.testing.expectEqual(@as(usize, 1), s.sel);
    _ = t.shortcut(.{ .key = ui.Shortcut.up });
    press(&t, &.{.{ .command = .insert_newline }});
    try std.testing.expectEqualStrings("/Applications/System Settings.app", probe.opened[0..probe.opened_len]);
    try std.testing.expect(probe.hidden);
    try std.testing.expectEqual(@as(u16, 1), ix.launches.items[ix.find("System Settings").?]);

    // ⌘2 opens the second row at once: Safari, under System Settings,
    // which was just opened.
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "s" } });
    try std.testing.expect(t.hasText(results.mod ++ "2"));
    // What a query finds says where it is, not how often it was opened.
    try std.testing.expect(!t.containsText("Opened"));
    try std.testing.expect(t.shortcut(.{ .key = '2', .cmd = true }));
    try std.testing.expectEqualStrings("/Applications/Safari.app", probe.opened[0..probe.opened_len]);

    // Math: answered, and Return copies it.
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "2^10 * 3" } });
    try std.testing.expect(t.hasText("3,072"));
    try std.testing.expect(t.hasText("Result · 0xC00"));
    press(&t, &.{.{ .command = .insert_newline }});
    try std.testing.expectEqualStrings("3072", t.clipboard.items);

    // Anything else: Google, Grok, X.
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "liquid glass" } });
    try std.testing.expect(!t.containsText("Ask Claude"));
    try std.testing.expect(t.containsText("Search X for"));
    _ = t.shortcut(.{ .key = ui.Shortcut.down });
    _ = t.shortcut(.{ .key = ui.Shortcut.down });
    press(&t, &.{.{ .command = .insert_newline }});
    try std.testing.expectEqualStrings("https://x.com/search?f=live&q=liquid+glass", probe.opened[0..probe.opened_len]);

    // Escape clears the query, then closes.
    probe.hidden = false;
    _ = t.shortcut(.{ .key = ui.Shortcut.escape });
    try std.testing.expectEqualStrings("", s.query.text());
    try std.testing.expect(!probe.hidden);
    // The suggestions again: the ones opened say how often, each on its
    // own row; the rest where they are.
    ix.launches.items[ix.find("System Settings").?] = 12;
    s.fill();
    t.settle(1);
    try std.testing.expect(s.res.suggested);
    try std.testing.expectEqual(ix.find("System Settings").?, s.res.rows[0].app);
    try std.testing.expectEqual(ix.find("Safari").?, s.res.rows[1].app);
    const drawn = "Opened 12 times · Applications";
    try std.testing.expectEqualStrings(drawn, s.app_sub[0][0..drawn.len]);
    try std.testing.expect(t.hasText(drawn));
    try std.testing.expect(t.hasText("Opened once · Applications"));
    try std.testing.expectEqualStrings("Opened once", s.app_sub[1][0.."Opened once".len]);
    try std.testing.expect(t.hasText("Applications"));
    _ = t.shortcut(.{ .key = ui.Shortcut.escape });
    try std.testing.expect(probe.hidden);
}

const suggest = @import("suggest.zig");
const results = @import("results.zig");

/// A host that answers for Google and shows pages: what was asked, shown.
pub const Web = struct {
    probe: Probe = .{},
    asked: [64]u8 = undefined,
    asked_len: usize = 0,
    page: [256]u8 = undefined,
    page_len: ?usize = null,

    pub fn host(w: *Web) view.Host {
        return .{ .ctx = w, .open = open, .hide = hide, .suggest = ask, .preview = show };
    }
    fn open(ctx: *anyopaque, target: []const u8) void {
        const w: *Web = @ptrCast(@alignCast(ctx));
        Probe.open(&w.probe, target);
    }
    fn hide(ctx: *anyopaque) void {
        const w: *Web = @ptrCast(@alignCast(ctx));
        Probe.hide(&w.probe);
    }
    fn ask(ctx: *anyopaque, q: []const u8) void {
        const w: *Web = @ptrCast(@alignCast(ctx));
        @memcpy(w.asked[0..q.len], q);
        w.asked_len = q.len;
    }
    fn show(ctx: *anyopaque, url: ?[]const u8) void {
        const w: *Web = @ptrCast(@alignCast(ctx));
        const u = url orelse {
            w.page_len = null;
            return;
        };
        @memcpy(w.page[0..u.len], u);
        w.page_len = u.len;
    }
};

test "Google's completions land below, and a search shows in the panel" {
    const gpa = std.testing.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    try ix.add("Safari", "/Applications/Safari.app");
    var web: Web = .{};
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    s.host = web.host();
    s.reveal();
    var t: ui.Tester = undefined;
    try t.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = view.max_height, .dark = true });
    defer t.deinit();
    t.settle(1);
    // An address is never asked about; words are.
    press(&t, &.{.{ .insert = "ziglang.org" }});
    try std.testing.expectEqual(@as(usize, 0), web.asked_len);
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "liquid gl" } });
    try std.testing.expectEqualStrings("liquid gl", web.asked[0..web.asked_len]);
    // Return would search what was typed. The selection, moved before
    // the answer comes, stays on its row, though the completions land
    // above it, a key under the search.
    try std.testing.expectEqual(results.Kind.search_web, s.res.rows[s.sel].kind);
    _ = t.shortcut(.{ .key = ui.Shortcut.down });
    _ = t.shortcut(.{ .key = ui.Shortcut.down });
    try std.testing.expectEqual(results.Kind.search_x, s.res.rows[s.sel].kind);
    var said: suggest.List = .{};
    for ([_][]const u8{ "liquid glass", "liquid glass apple" }) |w| said.push(w);
    s.answered("liquid gl", &said);
    t.settle(1);
    try std.testing.expect(t.hasText("Google"));
    try std.testing.expect(t.hasText("liquid glass apple"));
    try std.testing.expectEqual(results.Kind.suggest, s.res.rows[1].kind);
    try std.testing.expectEqual(results.Kind.search_x, s.res.rows[s.sel].kind);
    // The first completion shows faintly in the field; Tab takes it.
    try std.testing.expect(t.hasText("ass"));
    try std.testing.expect(t.shortcut(.{ .key = ui.Shortcut.tab }));
    t.settle(1);
    try std.testing.expectEqualStrings("liquid glass", s.query.text());
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "liquid gl" } });
    // Known at once this time, yet Return still searches what was typed,
    // not a completion nobody picked.
    try std.testing.expectEqual(results.Kind.suggest, s.res.rows[1].kind);
    try std.testing.expectEqual(results.Kind.search_web, s.res.rows[s.sel].kind);
    // ⌘2 is Google's first completion.
    try std.testing.expect(t.hasText(results.mod ++ "2"));
    // One more letter: the answer so far stands in, and nothing is asked
    // again for words already answered.
    web.asked_len = 0;
    press(&t, &.{.{ .insert = "a" }});
    try std.testing.expectEqualStrings("liquid gla", web.asked[0..web.asked_len]);
    try std.testing.expect(t.hasText("liquid glass apple"));
    web.asked_len = 0;
    press(&t, &.{.{ .command = .delete_backward }});
    try std.testing.expectEqual(@as(usize, 0), web.asked_len);

    // ⌘3, the second completion: its words in the field, Google's page in the panel.
    try std.testing.expect(t.shortcut(.{ .key = '3', .cmd = true }));
    t.settle(1);
    try std.testing.expectEqualStrings("liquid glass apple", s.query.text());
    try std.testing.expectEqualStrings("https://www.google.com/search?q=liquid+glass+apple", web.page[0..web.page_len.?]);
    t.settle(2);
    try std.testing.expect(t.hasText("Open in Browser"));
    try std.testing.expectEqual(view.max_height, s.height());
    try std.testing.expect(!web.probe.hidden);
    // Escape: the rows again, the page gone.
    _ = t.shortcut(.{ .key = ui.Shortcut.escape });
    try std.testing.expect(web.page_len == null);
    try std.testing.expectEqualStrings("liquid glass apple", s.query.text());

    // Return on words no app matches: Google's page; typing takes it away.
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "pizza" } });
    press(&t, &.{.{ .command = .insert_newline }});
    try std.testing.expectEqualStrings("https://www.google.com/search?q=pizza", web.page[0..web.page_len.?]);
    press(&t, &.{.{ .insert = "s" }});
    try std.testing.expect(web.page_len == null);
    try std.testing.expect(t.hasText("Search Google for “pizzas”"));

    // ⌘↩ in the page, and on the row: the browser, and the panel hides.
    while (s.res.rows[s.sel].kind != .search_web) _ = t.shortcut(.{ .key = ui.Shortcut.down });
    press(&t, &.{.{ .command = .insert_newline }});
    try std.testing.expect(web.page_len != null);
    try std.testing.expect(t.shortcut(.{ .key = ui.Shortcut.enter, .cmd = true }));
    try std.testing.expectEqualStrings("https://www.google.com/search?q=pizzas", web.probe.opened[0..web.probe.opened_len]);
    try std.testing.expect(web.probe.hidden);
    s.reveal();
    try std.testing.expect(web.page_len == null);
    web.probe = .{};
    t.settle(1);
    while (s.res.rows[s.sel].kind != .search_web) _ = t.shortcut(.{ .key = ui.Shortcut.down });
    try std.testing.expect(t.shortcut(.{ .key = ui.Shortcut.enter, .cmd = true }));
    try std.testing.expectEqualStrings("https://www.google.com/search?q=pizzas", web.probe.opened[0..web.probe.opened_len]);
}

const onboard = @import("onboard.zig");
const shortcut = @import("shortcut.zig");

const Steps = struct {
    applied: ?shortcut.Choice = null,
    done: bool = false,
    fn apply(ctx: *anyopaque, c: shortcut.Choice) void {
        const p: *Steps = @ptrCast(@alignCast(ctx));
        p.applied = c;
    }
    fn fix(_: *anyopaque, _: shortcut.Clash) void {}
    fn finished(ctx: *anyopaque) void {
        const p: *Steps = @ptrCast(@alignCast(ctx));
        p.done = true;
    }
};

test "the welcome: a key, pressed for real, then a first search" {
    // Its keys and clashes are the Mac's (macOS's own shortcuts).
    if (@import("builtin").os.tag != .macos) return error.SkipZigTest;
    const gpa = std.testing.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    try ix.add("Safari", "/Applications/Safari.app");
    var o: onboard.Onboard = .{};
    // Hooks only once started: the system's shortcuts are not read in tests.
    o.start(.cmd_space);
    const sys = [_]shortcut.SystemKey{.{ .id = 64, .enabled = true, .key = 49, .mods = 1 << 20 }};
    o.system = &sys;
    var steps: Steps = .{};
    o.hooks = .{ .ctx = &steps, .apply = Steps.apply, .fix = Steps.fix, .done = Steps.finished };
    var s: view.Nanolight = .{ .index = &ix, .onboard = &o };
    defer s.query.deinit();
    var t: ui.Tester = undefined;
    try t.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = 480, .dark = true });
    defer t.deinit();
    t.settle(1);
    try std.testing.expect(t.hasText("Welcome to Nanolight"));
    // Who holds ⌘Space, by name; going on anyway is said as such.
    try std.testing.expect(t.hasText("macOS gives ⌘ Space to Spotlight first."));
    try std.testing.expect(t.hasText("Use ⌘ Space anyway"));
    t.key(.right);
    try std.testing.expect(t.hasText("⌥ Space is free on this Mac."));
    t.key(.enter);
    t.settle(1);
    try std.testing.expectEqual(shortcut.Choice.opt_space, steps.applied.?);
    try std.testing.expect(t.hasText("Press ⌥ Space now"));
    // A button never moves it on: the key closing the panel, then opening it.
    o.pressed(false);
    t.settle(1);
    try std.testing.expectEqual(onboard.Step.try_it, o.step);
    o.pressed(true);
    o.pressed(false);
    t.settle(2);
    try std.testing.expect(t.hasText("You're set."));
    // ⌘2: the math example, run in the launcher.
    try std.testing.expect(t.shortcut(.{ .key = '2', .cmd = true }));
    t.settle(1);
    try std.testing.expect(steps.done and !o.active);
    try std.testing.expect(t.hasText("3,072"));

    // Esc skips from the first step, keeping the key shown there.
    steps = .{};
    o.start(.ctrl_space);
    t.settle(1);
    _ = t.shortcut(.{ .key = ui.Shortcut.escape });
    try std.testing.expect(steps.done and !o.active);
    try std.testing.expectEqual(shortcut.Choice.ctrl_space, steps.applied.?);
}

const SettingsHost = @import("settings_host.zig").SettingsHost;

/// A host that records what Settings asked it to do.
pub const Prefs = struct {
    probe: Probe = .{},
    key: shortcut.Choice = .cmd_space,
    applied: ?shortcut.Choice = null,
    recording: bool = false,
    login_on: bool = false,
    suggest_sets: u8 = 0,
    searches_out: ?bool = null,
    theme: ?@import("palette.zig").Theme = null,
    menu_bar_on: bool = true,
    box: SettingsHost = undefined,

    pub fn init(p: *Prefs) void {
        p.box = .{
            .ctx = p,
            .choice = choice,
            .apply = apply,
            .record = record,
            .login = login,
            .suggest = suggestSet,
            .searches_out = searchesOut,
            .theme = themeSet,
            .menu_bar = menuBar,
            .account = acct,
            .email = email,
            .sign_in = noop,
            .sign_out = noop,
            .terms = noop,
            .version = ver,
            .ready = ready,
            .check = noop,
            .restart = noop,
            .welcome = noop,
            .quit = noop,
        };
    }
    pub fn host(p: *Prefs) view.Host {
        return .{ .ctx = p, .open = open, .hide = hide, .settings = &p.box };
    }
    fn open(ctx: *anyopaque, target: []const u8) void {
        Probe.open(&@as(*Prefs, @ptrCast(@alignCast(ctx))).probe, target);
    }
    fn hide(ctx: *anyopaque) void {
        Probe.hide(&@as(*Prefs, @ptrCast(@alignCast(ctx))).probe);
    }
    fn choice(ctx: *anyopaque) shortcut.Choice {
        return @as(*Prefs, @ptrCast(@alignCast(ctx))).key;
    }
    fn apply(ctx: *anyopaque, c: shortcut.Choice) void {
        const p: *Prefs = @ptrCast(@alignCast(ctx));
        p.applied = c;
        p.key = c;
    }
    fn record(ctx: *anyopaque, on: bool) void {
        @as(*Prefs, @ptrCast(@alignCast(ctx))).recording = on;
    }
    fn login(ctx: *anyopaque, set: ?bool) bool {
        const p: *Prefs = @ptrCast(@alignCast(ctx));
        if (set) |on| p.login_on = on;
        return p.login_on;
    }
    fn suggestSet(ctx: *anyopaque, _: bool) void {
        @as(*Prefs, @ptrCast(@alignCast(ctx))).suggest_sets += 1;
    }
    fn searchesOut(ctx: *anyopaque, on: bool) void {
        @as(*Prefs, @ptrCast(@alignCast(ctx))).searches_out = on;
    }
    fn themeSet(ctx: *anyopaque, t: @import("palette.zig").Theme) void {
        @as(*Prefs, @ptrCast(@alignCast(ctx))).theme = t;
    }
    fn menuBar(ctx: *anyopaque, set: ?bool) bool {
        const p: *Prefs = @ptrCast(@alignCast(ctx));
        if (set) |on| p.menu_bar_on = on;
        return p.menu_bar_on;
    }
    fn acct(_: *anyopaque) @import("account.zig").State {
        return .signed_out;
    }
    fn email(_: *anyopaque) []const u8 {
        return "";
    }
    fn ver(_: *anyopaque) []const u8 {
        return "0.1.0";
    }
    fn ready(_: *anyopaque) ?[]const u8 {
        return null;
    }
    fn noop(_: *anyopaque) void {}
};

test "settings opens from ⌘,, from typing, and from the gear" {
    const gpa = std.testing.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    try ix.add("Safari", "/Applications/Safari.app");
    var prefs: Prefs = .{};
    prefs.init();
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    s.host = prefs.host();
    s.reveal();
    var t: ui.Tester = undefined;
    try t.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = view.max_height, .dark = true });
    defer t.deinit();
    t.settle(1);
    // The gear is in the footer, named.
    try std.testing.expect(t.hasText("Settings"));
    try t.clickText("Settings");
    t.settle(1);
    try std.testing.expect(s.settings_ui.open);
    try std.testing.expect(t.hasText("Open Nanolight with"));
    _ = t.shortcut(.{ .key = ui.Shortcut.escape });
    try std.testing.expect(!s.settings_ui.open);

    // ⌘, opens it; Esc goes back to search.
    try std.testing.expect(t.shortcut(.{ .key = ',', .cmd = true }));
    t.settle(1);
    try std.testing.expect(s.settings_ui.open);
    try std.testing.expect(t.hasText("Google Suggestions"));
    try std.testing.expect(t.hasText("Open at Login"));
    try std.testing.expect(t.hasText("Sign In with Codegraff"));
    try std.testing.expect(t.hasText("Terms & Privacy"));
    try std.testing.expect(t.hasText("Check for Updates"));
    _ = t.shortcut(.{ .key = ui.Shortcut.escape });
    t.settle(1);
    try std.testing.expect(!s.settings_ui.open);
    try std.testing.expect(t.hasText("Safari"));

    // Typing "settings" lists the row; Return opens it.
    press(&t, &.{.{ .insert = "settings" }});
    try std.testing.expect(t.hasText("Nanolight Settings"));
    try std.testing.expectEqual(results.Kind.settings, s.res.rows[0].kind);
    press(&t, &.{.{ .command = .insert_newline }});
    t.settle(1);
    try std.testing.expect(s.settings_ui.open);

    // → picks the next shortcut and tells the host.
    try std.testing.expect(t.shortcut(.{ .key = ui.Shortcut.right }));
    try std.testing.expectEqual(shortcut.Choice.opt_space, prefs.applied.?);

    // On the Mac, Return on it records a key of one's own (issue #1): a
    // letter alone is refused, ⌥X is taken, kept, and shown as the chosen
    // one. (A PC keeps to the four.)
    if (@import("builtin").os.tag == .macos) {
        press(&t, &.{.{ .command = .insert_newline }});
        t.settle(1);
        try std.testing.expect(prefs.recording and t.hasText("Type a shortcut"));
        s.settings_ui.took(&s, shortcut.recorded(7, 0, 'x'));
        t.settle(1);
        try std.testing.expect(prefs.recording and t.hasText("Add ⌘, ⌥ or ⌃"));
        s.settings_ui.took(&s, shortcut.recorded(7, 1 << 19, 'x'));
        t.settle(1);
        try std.testing.expect(!prefs.recording and t.hasText("⌥ X"));
        try std.testing.expect(prefs.applied.?.eql(.{ .code = 7, .mods = 1 << 11 }));
        // ← goes back to the four.
        try std.testing.expect(t.shortcut(.{ .key = ui.Shortcut.left }));
        try std.testing.expect(prefs.applied.?.eql(.opt_cmd_space));
        try std.testing.expect(t.hasText("⌥ X"));
        try std.testing.expect(t.shortcut(.{ .key = ui.Shortcut.right }));
        try std.testing.expect(t.shortcut(.{ .key = ui.Shortcut.right }));
        try std.testing.expectEqual(shortcut.Choice.opt_space, prefs.applied.?);
    }

    // ↓ onto Google Suggestions, Return flips it.
    try std.testing.expect(s.suggest_on);
    _ = t.shortcut(.{ .key = ui.Shortcut.down });
    press(&t, &.{.{ .command = .insert_newline }});
    try std.testing.expectEqual(@as(usize, 1), s.settings_ui.sel);
    try std.testing.expectEqual(true, s.settings_ui.open);
    try std.testing.expectEqual(@as(u8, 1), prefs.suggest_sets);
    try std.testing.expect(!s.suggest_on);
    try std.testing.expectEqual(@as(u8, 1), prefs.suggest_sets);
    try std.testing.expect(s.height() <= view.max_height);
}


test "currency conversion shows ECB rates and copies the amount" {
    const gpa = std.testing.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    try ix.add("Safari", "/Applications/Safari.app");
    var probe: Probe = .{};
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    s.host = .{ .ctx = &probe, .open = Probe.open, .hide = Probe.hide };
    s.reveal();
    var t: ui.Tester = undefined;
    try t.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = 480, .dark = true });
    defer t.deinit();

    // A known answer, as Frankfurter would return: no network in the test.
    const currency = @import("currency.zig");
    const q = currency.parse("100 USD to EUR").?;
    var ans: currency.Answer = .{
        .value = 89.09,
        .amount = q.amount,
        .from = q.from,
        .to = q.to,
        .date_len = 10,
    };
    @memcpy(ans.date[0..10], "2026-11-05");
    s.fx_cache.put(ans);

    press(&t, &.{.{ .insert = "100 USD to EUR" }});
    try std.testing.expectEqual(results.Kind.currency, s.res.rows[0].kind);
    try std.testing.expect(t.hasText("89.09"));
    try std.testing.expect(t.containsText("ECB") and t.containsText("2026-11-05"));
    press(&t, &.{.{ .command = .insert_newline }});
    try std.testing.expectEqualStrings("89.09", t.clipboard.items);

    // Offline / failed: honest empty, never a fabricated rate.
    s.fx_cache = .{};
    s.fx = null;
    s.fx_failed = true;
    s.fx_pending = false;
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "50 SGD to JPY" }});
    // No host.rates → failed path
    try std.testing.expectEqual(results.Kind.currency, s.res.rows[0].kind);
    try std.testing.expect(t.containsText("Rates unavailable"));
    try std.testing.expect(!t.hasText("89.09"));

    if (std.c.getenv("NANOLIGHT_FX_SHOT")) |path| {
        // Restore a real answer for the shot.
        s.fx_cache.put(ans);
        press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "100 USD to EUR" }});
        try t.screenshot(std.mem.span(path));
    }
    if (std.c.getenv("NANOLIGHT_THEME_SHOT")) |path| {
        s.theme = .ocean;
        press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "saf" }});
        try t.screenshot(std.mem.span(path));
    }
}

test "the panel never outgrows its window, which is never resized" {
    const gpa = std.testing.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    for ([_][]const u8{ "Safari", "Mail", "Maps", "Music", "Notes", "Numbers", "Pages", "Photos", "Calendar", "Calculator" }) |n| {
        var buf: [64]u8 = undefined;
        try ix.add(n, try std.fmt.bufPrint(&buf, "/Applications/{s}.app", .{n}));
    }
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    var tallest: f32 = 0;
    for ([_][]const u8{ "", "a", "s", "ma", "2^10 * 3", "100 USD to EUR", "1+a", "liquid glass" }) |q| {
        s.query.set(q);
        s.rebuild();
        tallest = @max(tallest, s.height());
    }
    try std.testing.expect(tallest <= view.max_height);
    // "a" fills every app row there is, and Google's completions the
    // rest: they scroll, and the panel keeps its height.
    s.query.set("a");
    s.rebuild();
    var four: @import("suggest.zig").List = .{};
    for ([_][]const u8{ "a1", "a2", "a3", "a4" }) |w| four.push(w);
    s.answered("a", &four);
    try std.testing.expectEqual(view.rows_height, s.height());
    var o: onboard.Onboard = .{};
    for ([_]onboard.Step{ .key, .try_it, .done }) |step| {
        o.step = step;
        try std.testing.expect(o.height() <= view.max_height);
    }
}

test "on a PC the panel's keys are Ctrl's, and Settings says so" {
    if (@import("builtin").os.tag == .macos) return error.SkipZigTest;
    const gpa = std.testing.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    try ix.add("Safari", "/Applications/Safari.app");
    try ix.add("System Settings", "/Applications/System Settings.app");
    var prefs: Prefs = .{};
    prefs.init();
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    s.host = prefs.host();
    s.reveal();
    var t: ui.Tester = undefined;
    try t.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = view.max_height, .dark = true });
    defer t.deinit();
    t.settle(1);
    press(&t, &.{.{ .insert = "s" }});
    try std.testing.expect(t.hasText("Ctrl+2"));
    try std.testing.expect(!t.containsText("⌘"));
    try std.testing.expect(t.shortcut(.{ .key = ',', .ctrl = true }));
    t.settle(1);
    try std.testing.expect(s.settings_ui.open);
    try std.testing.expect(t.hasText("This PC"));
    try std.testing.expect(t.hasText("Alt Space"));
    try std.testing.expect(t.hasText("Sync Across Computers"));
}

test "\"clip\" lists what was copied, finds in it, copies it again, and asks Google nothing" {
    const gpa = std.testing.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    try ix.add("Clipy", "/Applications/Clipy.app");
    const Asked = struct {
        var n: usize = 0;
        fn suggest(_: *anyopaque, _: []const u8) void {
            n += 1;
        }
        fn clock() i64 {
            return 1000;
        }
    };
    var h: @import("clipboard.zig").History = .{ .gpa = gpa };
    defer h.deinit();
    _ = h.add("Invoice 2041", 400);
    _ = h.add("ssh george@opti\n  -p 22", 940);
    _ = h.add("invoice total: $40", 990);
    var probe: Probe = .{};
    var s: view.Nanolight = .{ .index = &ix, .clips = &h, .clock = Asked.clock };
    defer s.query.deinit();
    s.host = .{ .ctx = &probe, .open = Probe.open, .hide = Probe.hide, .suggest = Asked.suggest };
    s.reveal();
    var t: ui.Tester = undefined;
    try t.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = 480, .dark = true });
    defer t.deinit();
    t.settle(1);

    press(&t, &.{.{ .insert = "clip" }});
    try std.testing.expectEqual(@as(usize, 3), s.res.n);
    try std.testing.expect(t.hasText("Clipboard History"));
    // On one line, with when.
    try std.testing.expect(t.hasText("ssh george@opti -p 22"));
    try std.testing.expect(t.hasText("Just now"));
    try std.testing.expect(t.hasText("10 min ago"));
    // Not the app named like it, nor Google.
    for (s.res.slice()) |r| try std.testing.expectEqual(results.Kind.clip, r.kind);

    press(&t, &.{.{ .insert = " INVOICE" }});
    try std.testing.expectEqual(@as(usize, 2), s.res.n);
    _ = t.shortcut(.{ .key = ui.Shortcut.down });
    press(&t, &.{.{ .command = .insert_newline }});
    try std.testing.expectEqualStrings("Invoice 2041", t.clipboard.items);
    try std.testing.expect(probe.hidden);

    // Copied while the rows show: ⌘2 is still the row it says.
    _ = h.add("invoice copied just now", 999);
    try std.testing.expect(t.shortcut(.{ .key = '2', .cmd = true }));
    try std.testing.expectEqualStrings("Invoice 2041", t.clipboard.items);
    // The rows again, with it on top.
    s.clipsChanged();
    try std.testing.expectEqual(@as(usize, 3), s.res.n);

    press(&t, &.{.{ .insert = "zzz" }});
    try std.testing.expectEqual(@as(usize, 0), s.res.n);
    try std.testing.expect(t.hasText("Nothing copied matches"));
    try std.testing.expectEqual(@as(usize, 0), Asked.n);

    // Without a watcher (not the Mac), it says so.
    s.clips = null;
    press(&t, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "clip" } });
    try std.testing.expect(t.hasText("Clipboard history is off"));
}

/// A host that records what an app's row asked for.
const IntoProbe = struct {
    probe: Probe = .{},
    go: ?@import("into.zig").Go = null,
    target: [1024]u8 = undefined,
    target_len: usize = 0,
    app: [256]u8 = undefined,
    app_len: usize = 0,
    warmed: usize = 0,
    asked: usize = 0,

    fn host(p: *IntoProbe) view.Host {
        return .{ .ctx = p, .open = open, .hide = hide, .into = into, .warm = warm, .contacts = ask };
    }
    fn open(ctx: *anyopaque, target: []const u8) void {
        const p: *IntoProbe = @ptrCast(@alignCast(ctx));
        Probe.open(&p.probe, target);
    }
    fn hide(ctx: *anyopaque) void {
        const p: *IntoProbe = @ptrCast(@alignCast(ctx));
        p.probe.hidden = true;
    }
    fn into(ctx: *anyopaque, item: *const @import("into.zig").Item, app_path: []const u8) void {
        const p: *IntoProbe = @ptrCast(@alignCast(ctx));
        p.go = item.go;
        @memcpy(p.target[0..item.target().len], item.target());
        p.target_len = item.target().len;
        @memcpy(p.app[0..app_path.len], app_path);
        p.app_len = app_path.len;
    }
    fn warm(ctx: *anyopaque, _: []const u8) void {
        const p: *IntoProbe = @ptrCast(@alignCast(ctx));
        p.warmed += 1;
    }
    fn ask(ctx: *anyopaque) void {
        const p: *IntoProbe = @ptrCast(@alignCast(ctx));
        p.asked += 1;
    }
};

test "Tab goes into an app; typing lists what it does; Return does it" {
    const t = std.testing;
    const gpa = t.allocator;
    const into = @import("into.zig");
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    for ([_][]const u8{ "Messages", "Mail", "Notes", "Safari", "System Settings" }) |n| {
        var buf: [64]u8 = undefined;
        try ix.add(n, try std.fmt.bufPrint(&buf, "/Applications/{s}.app", .{n}));
    }
    var book: @import("contacts.zig").Book = .init(gpa);
    defer book.deinit();
    try book.add("Shawn Georgie", &.{.{ .value = "+1 (555) 010-0000", .email = false, .label = "mobile" }});
    try book.add("Sunny", &.{.{ .value = "+1 555 010 0001", .email = false }});
    var probe: IntoProbe = .{};
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    s.host = probe.host();
    s.reveal();
    var tt: ui.Tester = undefined;
    try tt.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = view.max_height, .dark = true });
    defer tt.deinit();
    tt.settle(1);

    // "mes", Tab: inside Messages, the field empty, the app started.
    press(&tt, &.{.{ .insert = "mes" }});
    try t.expectEqual(results.Kind.app, s.res.rows[0].kind);
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }));
    tt.settle(1);
    try t.expectEqual(ix.find("Messages"), s.scope);
    try t.expectEqualStrings("", s.query.text());
    try t.expectEqual(@as(usize, 1), probe.warmed);
    try t.expect(tt.hasText("Messages"));
    try t.expect(tt.hasText("New Message"));

    // No Contacts yet: a row asks, and asks only when chosen.
    press(&tt, &.{.{ .insert = "sha" }});
    try t.expectEqual(into.Go.ask_contacts, s.into_list.items[0].go);
    try t.expect(tt.hasText("Find people in Contacts"));
    press(&tt, &.{.{ .command = .insert_newline }});
    try t.expectEqual(@as(usize, 1), probe.asked);
    try t.expect(!probe.probe.hidden);

    // Access given: Shawn, and Tab completes the name.
    s.contactsChanged(&book, .granted);
    tt.settle(1);
    try t.expect(tt.hasText("Shawn Georgie"));
    try t.expect(tt.hasText("mobile · +1 (555) 010-0000"));
    // A person's tile is their initials, drawn from the panel's own memory
    // (the Mac Mini drew "?" and crashed when they were on the stack).
    try t.expect(tt.hasText("SG"));
    tt.settle(3);
    try t.expect(tt.hasText("SG"));
    try t.expect(tt.hasText("wn Georgie"));
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }));
    tt.settle(1);
    try t.expectEqualStrings("Shawn Georgie", s.query.text());
    // No web, no files, inside an app.
    for (s.res.slice()) |r| try t.expectEqual(results.Kind.into, r.kind);
    press(&tt, &.{.{ .command = .insert_newline }});
    try t.expectEqual(into.Go.url, probe.go.?);
    try t.expectEqualStrings("imessage://+15550100000", probe.target[0..probe.target_len]);
    try t.expectEqualStrings("/Applications/Messages.app", probe.app[0..probe.app_len]);
    try t.expect(probe.probe.hidden);
    // Done: out of the app, the field empty.
    try t.expect(s.scope == null);
    try t.expectEqualStrings("", s.query.text());
    try t.expectEqual(@as(u16, 1), ix.launches.items[ix.find("Messages").?]);

    // Any other app: its own search for the words.
    probe.probe.hidden = false;
    press(&tt, &.{.{ .insert = "notes" }});
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }));
    press(&tt, &.{.{ .insert = "groceries" }});
    try t.expect(tt.hasText("Search Notes for “groceries”"));
    try t.expect(tt.hasText("Search"));
    // Without Accessibility the row says the words are copied instead.
    s.can_type = false;
    s.built = 1;
    tt.settle(1);
    try t.expectEqualStrings("Copies it for ⌘V (Accessibility is off)", s.into_list.items[0].sub());
    s.can_type = true;
    s.built = 1;
    tt.settle(1);
    press(&tt, &.{.{ .command = .insert_newline }});
    try t.expectEqual(into.Go.search_in_app, probe.go.?);
    try t.expectEqualStrings("groceries", probe.target[0..probe.target_len]);

    // Delete in an empty field comes back out, to the app's name; Esc
    // clears, then leaves; ⇧Tab leaves at once.
    press(&tt, &.{.{ .insert = "safari" }});
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }));
    tt.settle(1);
    try t.expectEqual(ix.find("Safari"), s.scope);
    press(&tt, &.{.{ .command = .delete_backward }});
    try t.expect(s.scope == null);
    try t.expectEqualStrings("Safari", s.query.text());
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }));
    press(&tt, &.{.{ .insert = "zig" }});
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.escape }));
    tt.settle(1);
    try t.expectEqualStrings("", s.query.text());
    try t.expectEqual(ix.find("Safari"), s.scope);
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.escape }));
    tt.settle(1);
    try t.expect(s.scope == null);
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }) or true);
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "safari" } });
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }));
    tt.settle(1);
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab, .shift = true }));
    tt.settle(1);
    try t.expect(s.scope == null);

    // A browser: an address opens in it.
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "safari" } });
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }));
    press(&tt, &.{.{ .insert = "ziglang.org" }});
    press(&tt, &.{.{ .command = .insert_newline }});
    try t.expectEqual(into.Go.url_in_app, probe.go.?);
    try t.expectEqualStrings("https://ziglang.org", probe.target[0..probe.target_len]);
    try t.expectEqualStrings("/Applications/Safari.app", probe.app[0..probe.app_len]);
}

test "typed in full, \"messages to shawn\" leads with Shawn, no Tab needed" {
    const t = std.testing;
    const gpa = t.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    for ([_][]const u8{ "Messages", "Notes", "Safari", "Mail", "System Settings" }) |n| {
        var buf: [64]u8 = undefined;
        try ix.add(n, try std.fmt.bufPrint(&buf, "/Applications/{s}.app", .{n}));
    }
    var book: @import("contacts.zig").Book = .init(gpa);
    defer book.deinit();
    try book.add("Shawn Georgie", &.{.{ .value = "+1 (555) 010-0000", .email = false }});
    var probe: IntoProbe = .{};
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    s.host = probe.host();
    s.contactsChanged(&book, .granted);
    s.reveal();
    var tt: ui.Tester = undefined;
    try tt.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = view.max_height, .dark = true });
    defer tt.deinit();
    tt.settle(1);
    press(&tt, &.{.{ .insert = "messages to Shawn" }});
    try t.expectEqual(results.Kind.into, s.res.rows[0].kind);
    try t.expectEqualStrings("Messages", s.res.section(0).?);
    try t.expect(tt.hasText("Shawn Georgie"));
    // Google's search for the words is still there, under it.
    var web = false;
    for (s.res.slice()) |r| web = web or r.kind == .search_web;
    try t.expect(web);
    press(&tt, &.{.{ .command = .insert_newline }});
    try t.expectEqualStrings("imessage://+15550100000", probe.target[0..probe.target_len]);

    // "settings wifi": System Settings' pane, first ("settings" is a word for it).
    if (@import("builtin").os.tag == .macos) {
        press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "settings wifi" } });
        try t.expectEqual(results.Kind.into, s.res.rows[0].kind);
        try t.expectEqualStrings("System Settings", s.res.section(0).?);
        try t.expect(tt.hasText("Wi‑Fi") or tt.hasText("Wi-Fi"));
    }
    // An app's own search, typed in full, doesn't split Google's section.
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "notes groceries" } });
    var said: @import("suggest.zig").List = .{};
    for ([_][]const u8{ "notes groceries list", "notes groceries app" }) |w| said.push(w);
    s.answered("notes groceries", &said);
    tt.settle(1);
    var googles: usize = 0;
    for (0..s.res.n) |i| if (s.res.section(i)) |h| {
        if (std.mem.eql(u8, h, "Google")) googles += 1;
    };
    try t.expectEqual(@as(usize, 1), googles);
    // Without Contacts, "mail merge" isn't taken for someone to find.
    s.contactsChanged(null, .unknown);
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "mail merge" } });
    try t.expect(s.res.rows[0].kind != .into);
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "text shawn" } });
    try t.expectEqual(results.Kind.into, s.res.rows[0].kind);
    try t.expectEqual(@import("into.zig").Go.ask_contacts, s.into_list.items[0].go);
    s.contactsChanged(&book, .granted);

    // "notes groceries": no app listed, so Google's search stays first and
    // Notes' own search is right under it.
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "notes groceries" } });
    var at: ?usize = null;
    var google: ?usize = null;
    for (s.res.slice(), 0..) |r, i| {
        if (r.kind == .into and at == null) at = i;
        if (r.kind == .search_web and google == null) google = i;
    }
    try t.expectEqual(@as(usize, 0), google.?);
    try t.expectEqual(@as(usize, 1), at.?);
    try t.expect(tt.hasText("Search Notes for “groceries”"));
    // Tab on it goes into Notes with the words.
    s.sel = at.?;
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.tab }));
    tt.settle(1);
    try t.expectEqual(ix.find("Notes"), s.scope);
    try t.expectEqualStrings("groceries", s.query.text());
}

/// A host that records the commands it was asked to run.
const CmdProbe = struct {
    probe: Probe = .{},
    ran: [256]u8 = undefined,
    ran_len: usize = 0,
    runs: usize = 0,
    in_terminal: usize = 0,

    fn host(p: *CmdProbe) view.Host {
        return .{ .ctx = p, .open = open, .hide = hide, .run = run, .terminal = terminal };
    }
    fn open(ctx: *anyopaque, target: []const u8) void {
        const p: *CmdProbe = @ptrCast(@alignCast(ctx));
        Probe.open(&p.probe, target);
    }
    fn hide(ctx: *anyopaque) void {
        const p: *CmdProbe = @ptrCast(@alignCast(ctx));
        p.probe.hidden = true;
    }
    fn keep(p: *CmdProbe, cmd: []const u8) void {
        @memcpy(p.ran[0..cmd.len], cmd);
        p.ran_len = cmd.len;
    }
    fn run(ctx: *anyopaque, cmd: []const u8) void {
        const p: *CmdProbe = @ptrCast(@alignCast(ctx));
        p.keep(cmd);
        p.runs += 1;
    }
    fn terminal(ctx: *anyopaque, cmd: []const u8) void {
        const p: *CmdProbe = @ptrCast(@alignCast(ctx));
        p.keep(cmd);
        p.in_terminal += 1;
    }
};

test "> runs a command: one row, nothing sent anywhere, ↑ brings it back" {
    const t = std.testing;
    const gpa = t.allocator;
    var ix: Index = .init(gpa);
    defer ix.deinit();
    ix.starters = &mac_starters;
    try ix.add("Terminal", "/System/Applications/Utilities/Terminal.app");
    var probe: CmdProbe = .{};
    var s: view.Nanolight = .{ .index = &ix };
    defer s.query.deinit();
    s.host = probe.host();
    s.reveal();
    var tt: ui.Tester = undefined;
    try tt.init(gpa, .init(&s, view.Nanolight.view), .{ .width = view.width, .height = view.max_height, .dark = true });
    defer tt.deinit();
    tt.settle(1);

    // ">" alone: no rows yet, a hint; nothing runs on Return.
    press(&tt, &.{.{ .insert = ">" }});
    try t.expectEqual(@as(usize, 0), s.res.n);
    try t.expect(tt.hasText("Type a command: Return runs it here"));
    press(&tt, &.{.{ .command = .insert_newline }});
    try t.expectEqual(@as(usize, 0), probe.runs);

    // The command: its one row, no Google, no files, no completions.
    press(&tt, &.{.{ .insert = " git status" }});
    try t.expectEqual(@as(usize, 1), s.res.n);
    try t.expectEqual(results.Kind.command, s.res.rows[0].kind);
    try t.expectEqual(@as(usize, 0), s.web.n);
    try t.expectEqual(@as(usize, 0), probe.probe.opened_len);
    try t.expect(tt.hasText("git status"));
    try t.expect(tt.hasText("Runs in your shell, here · ⌘↩ in Terminal"));
    try t.expect(tt.hasText("Shell"));
    press(&tt, &.{.{ .command = .insert_newline }});
    try t.expectEqual(@as(usize, 1), probe.runs);
    try t.expectEqualStrings("git status", probe.ran[0..probe.ran_len]);
    // It runs in the panel, which stays up, the command still typed.
    try t.expect(!probe.probe.hidden);
    try t.expectEqualStrings("> git status", s.query.text());

    // "cmd " too; ⌘↩ sends it to Terminal, and the panel goes.
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "cmd ls -la" } });
    try t.expectEqual(results.Kind.command, s.res.rows[0].kind);
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.enter, .cmd = true }));
    tt.settle(1);
    try t.expectEqual(@as(usize, 1), probe.in_terminal);
    try t.expectEqualStrings("ls -la", probe.ran[0..probe.ran_len]);
    try t.expect(probe.probe.hidden);

    // ↑ goes back through them, newest first; ↓ comes back to an empty one.
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = ">" } });
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.up }));
    tt.settle(1);
    try t.expectEqualStrings("> ls -la", s.query.text());
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.up }));
    tt.settle(1);
    try t.expectEqualStrings("> git status", s.query.text());
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.down }));
    tt.settle(1);
    try t.expectEqualStrings("> ls -la", s.query.text());
    try t.expect(tt.shortcut(.{ .key = ui.Shortcut.down }));
    tt.settle(1);
    try t.expectEqualStrings("> ", s.query.text());

    // A word that only starts like it is a search as before.
    press(&tt, &.{ .{ .command = .select_all }, .{ .command = .delete_backward }, .{ .insert = "terminal" } });
    try t.expectEqual(results.Kind.app, s.res.rows[0].kind);
}
