"""Verify XIB deployment target updates without changing the loaded nibs.

Each migrated XIB must compile with the build's ibtool flags and report no
warnings. Its runtime nib must also match the nib that macOS 13.5 loaded
before the migration. The original nib is rebuilt from the current XIB by
restoring the original deployment version and any recorded edits. Before
the migration, ibtool wrote a nib package with a legacy keyedobjects.nib
and versioned variants such as keyedobjects-101300.nib. AppKit loads the
newest variant the running system supports, so on the 13.5 minimum the
newest variant up to 13.5 is the one compared. Nibs that are not
byte-identical must give the same view tree and rendered pixels after
hosted layout at their original size and at a larger size.
"""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
MINIMUM_VERSION = 130500  # macOS 13.5, in ibtool's variant encoding.
IBTOOL_FLAGS = [
    "--errors", "--warnings", "--notices", "--module", "Atlantis",
    "--auto-activate-custom-fonts", "--target-device", "mac",
    "--minimum-deployment-target", "13.5", "--output-format", "human-readable-text",
]

# Migrated XIBs, with the deployment version each had before the
# migration. "edits" lists other changes as (current, original) text pairs.
# "normalize" lists (pattern, replacement) pairs applied to both hosted
# dumps, for intended differences in AppKit's private view structure.
MIGRATED = {
    # Batch 178, event action configuration views.
    "Event System/Actions/ActionConf_ClearSpawn.xib": {"deployment": "1070"},
    "Event System/Actions/ActionConf_FocusSpawn.xib": {"deployment": "1070"},
    "Event System/Actions/ActionConf_HighlightText.xib": {"deployment": "1070"},
    "Event System/Actions/ActionConf_LogOpen.xib": {"deployment": "1070"},
    "Event System/Actions/ActionConf_Notification.xib": {"deployment": "1070"},
    "Event System/Actions/ActionConf_SendStatus.xib": {"deployment": "1070"},
    "Event System/Actions/ActionConf_SendText.xib": {"deployment": "1080"},
    "Event System/Actions/ActionConf_SpawnPrefix.xib": {"deployment": "1070"},
    "Event System/Actions/ActionConf_TextSpawn.xib": {"deployment": "1070"},
    # Batch 179, event condition configuration views.
    "Event System/Conditions/CondConf_Collection.xib": {"deployment": "1070"},
    "Event System/Conditions/CondConf_LineClass.xib": {"deployment": "1070"},
    "Event System/Conditions/CondConf_Negate.xib": {"deployment": "1070"},
    "Event System/Conditions/CondConf_StringMatch.xib": {"deployment": "1070"},
    "Event System/Conditions/CondConf_Timer.xib": {"deployment": "1070"},
    "Event System/Conditions/CondConf_VariableMatch.xib": {"deployment": "1070"},
    "Event System/Conditions/CondConf_ViewName.xib": {"deployment": "1070"},
    # Batch 180, log save options and formatted log options.
    "English.lproj/LogOptionPanel.xib": {"deployment": "1070"},
    "Log System/LogConf_Formatted.xib": {"deployment": "1070"},
    # Batch 181, world preference panes. Highlights, Spawns and UserConf
    # compile to nibs that differ from their old variants only in the
    # initial frame of a private table header view, so they are compared
    # after hosted layout.
    "Preferences/World/WorldConf_Formatting.xib": {"deployment": "1070"},
    "Preferences/World/WorldConf_Highlights.xib": {"deployment": "1070"},
    "Preferences/World/WorldConf_Main.xib": {"deployment": "1070"},
    "Preferences/World/WorldConf_Spawns.xib": {"deployment": "1070"},
    "Preferences/World/WorldConf_UserConf.xib": {"deployment": "1070"},
    # Batch 182, the event editor. The 13.0 target deprecates its
    # borderless, untitled old-style box, which only groups the event
    # buttons and the condition and action tabs. A borderless custom box
    # replaces it. The box type changes and
    # AppKit adds a private drawing view inside it, but frames, key view
    # links and rendered pixels must match.
    "Event Configuration Kit/EventEditor.xib": {
        "deployment": "1070",
        "edits": [('boxType="custom" borderType="none"', 'boxType="oldStyle" borderType="none"')],
        "normalize": [(r"^ *_NSBoxCustomView .*\n", ""), (r" boxType=\d+", "")],
    },
    # Batch 183, the remaining windows and the main menu.
    "English.lproj/MainMenu.xib": {"deployment": "1070"},
    "MCP System/MCPLocalEditor.xib": {"deployment": "1070"},
    "Misc/AboutBox.xib": {"deployment": "1070"},
    "Misc/MUSHTextEditor.xib": {"deployment": "101000"},
    "Misc/RenameWindowPicker.xib": {"deployment": "1070"},
    "Worlds/AddressBook.xib": {"deployment": "1070"},
}

PROBE = r'''
#import <AppKit/AppKit.h>
#import <CommonCrypto/CommonDigest.h>

static NSString *describe(id object)
{
    NSMutableString *s = [NSMutableString stringWithString:NSStringFromClass([object class])];
    if ([object isKindOfClass:[NSView class]]) {
        NSView *v = object;
        [s appendFormat:@" frame=%@ mask=%lu hidden=%d", NSStringFromRect(v.frame),
            (unsigned long)v.autoresizingMask, v.isHidden];
    }
    if ([object isKindOfClass:[NSTableView class]]) {
        NSTableView *t = object;
        [s appendFormat:@" rowHeight=%g style=%ld spacing=%@ header=%@",
            t.rowHeight, (long)t.style, NSStringFromSize(t.intercellSpacing),
            t.headerView ? NSStringFromRect(t.headerView.frame) : @"none"];
        for (NSTableColumn *c in t.tableColumns)
            [s appendFormat:@" column=%@/%g/%g/%g", c.identifier, c.width, c.minWidth, c.maxWidth];
    }
    if ([object isKindOfClass:[NSControl class]]) {
        NSControl *c = object;
        [s appendFormat:@" size=%ld font=%@/%g enabled=%d", (long)c.controlSize,
            c.font.fontName, c.font.pointSize, c.isEnabled];
        if ([object isKindOfClass:[NSTextField class]])
            [s appendFormat:@" text=%@", [(NSTextField *)object stringValue]];
        if ([object isKindOfClass:[NSButton class]])
            [s appendFormat:@" title=%@ imagePosition=%lu", [(NSButton *)object title],
                (unsigned long)[(NSButton *)object imagePosition]];
    }
    if ([object isKindOfClass:[NSBox class]])
        [s appendFormat:@" boxType=%ld title=%@", (long)[(NSBox *)object boxType], [(NSBox *)object title]];
    if ([object isKindOfClass:[NSWindow class]]) {
        NSWindow *w = object;
        [s appendFormat:@" frame=%@ min=%@ max=%@ style=%lu title=%@", NSStringFromRect(w.frame),
            NSStringFromSize(w.minSize), NSStringFromSize(w.maxSize), (unsigned long)w.styleMask, w.title];
    }
    return s;
}

static void dumpView(NSView *view, NSString *indent, NSMutableString *out)
{
    [out appendFormat:@"%@%@\n", indent, describe(view)];
    if (view.nextKeyView)
        [out appendFormat:@"%@  next key view %@\n", indent, NSStringFromClass([view.nextKeyView class])];
    if (![view isKindOfClass:[NSControl class]] || [view isKindOfClass:[NSTableView class]]) {
        for (NSView *sub in view.subviews)
            dumpView(sub, [indent stringByAppendingString:@"  "], out);
    }
}

static NSString *pixelDigest(NSView *view)
{
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:(NSInteger)view.bounds.size.width pixelsHigh:(NSInteger)view.bounds.size.height
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
        colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:rep];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(rep.bitmapData, (CC_LONG)(rep.bytesPerRow * rep.pixelsHigh), digest);
    NSMutableString *hex = [NSMutableString string];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++)
        [hex appendFormat:@"%02x", digest[i]];
    return hex;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSNib *nib = [[NSNib alloc] initWithNibData:[NSData dataWithContentsOfFile:@(argv[1])] bundle:nil];
        NSArray *objects = nil;
        if (![nib instantiateWithOwner:nil topLevelObjects:&objects])
            return 1;
        objects = [objects sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a, id b) {
            return [NSStringFromClass([a class]) compare:NSStringFromClass([b class])];
        }];

        // Host each top-level view in a window, grow every window by the
        // requested amount, and lay it out before dumping.
        CGFloat grow = atof(argv[2]);
        NSMutableArray *windows = [NSMutableArray array];
        for (id object in objects) {
            NSWindow *window = nil;
            if ([object isKindOfClass:[NSWindow class]]) {
                window = object;
            } else if ([object isKindOfClass:[NSView class]] && ![object superview]) {
                NSView *view = object;
                window = [[NSWindow alloc] initWithContentRect:view.frame
                    styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable
                    backing:NSBackingStoreBuffered defer:NO];
                window.releasedWhenClosed = NO;
                NSView *container = [[NSView alloc] initWithFrame:(NSRect){NSZeroPoint, view.frame.size}];
                view.frame = container.bounds;
                view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
                [container addSubview:view];
                window.contentView = container;
            }
            if (window)
                [windows addObject:window];
        }

        NSMutableString *out = [NSMutableString string];
        for (NSWindow *window in windows) {
            if (grow) {
                NSRect frame = window.frame;
                frame.size.width += grow;
                frame.size.height += grow;
                [window setFrame:frame display:NO];
            }
            [window.contentView layoutSubtreeIfNeeded];
            [out appendFormat:@"%@\n", describe(window)];
            dumpView(window.contentView, @"  ", out);
            [out appendFormat:@"  pixels %@\n", pixelDigest(window.contentView)];
        }
        for (id object in objects) {
            if (![object isKindOfClass:[NSView class]] && ![object isKindOfClass:[NSWindow class]])
                [out appendFormat:@"%@\n", describe(object)];
        }
        fputs(out.UTF8String, stdout);
    }
    return 0;
}
'''


def compile_xib(text, directory, name):
    source = directory / f"{name}.xib"
    output = directory / f"{name}.nib"
    source.write_text(text)
    result = subprocess.run(["xcrun", "ibtool", *IBTOOL_FLAGS, "--compile", str(output), str(source)],
                            capture_output=True, text=True)
    if result.returncode:
        raise AssertionError(f"ibtool failed for {name}: {result.stdout}{result.stderr}")
    warnings = [line for line in result.stdout.splitlines() if ": warning:" in line]
    return output, warnings


def runtime_nib(path):
    """Return the nib file that AppKit loads on the minimum deployment target."""
    if not path.is_dir():
        return path
    variants = {0: path / "keyedobjects.nib"}
    for variant in path.glob("keyedobjects-*.nib"):
        version = int(re.fullmatch(r"keyedobjects-(\d+)\.nib", variant.name)[1])
        if version <= MINIMUM_VERSION:
            variants[version] = variant
    return variants[max(variants)]


def original_text(path, entry):
    text = (ROOT / path).read_text()
    current = re.findall(r'<deployment version="(\d+)" identifier="macosx"/>', text)
    if len(current) != 1:
        raise AssertionError(f"Expected one macOS deployment version in {path}")
    text = text.replace(f'<deployment version="{current[0]}" identifier="macosx"/>',
                        f'<deployment version="{entry["deployment"]}" identifier="macosx"/>')
    for new, old in entry.get("edits", ()):
        if text.count(new) != 1:
            raise AssertionError(f"Expected one {new!r} in {path}")
        text = text.replace(new, old)
    return text


class XibDeploymentTargetTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temporary = tempfile.TemporaryDirectory(prefix="atlantis-xib-targets.")
        cls.addClassCleanup(temporary.cleanup)
        cls.directory = Path(temporary.name)
        source = cls.directory / "probe.m"
        source.write_text(PROBE)
        cls.probe = cls.directory / "probe"
        subprocess.run(["xcrun", "clang", "-fobjc-arc", "-framework", "AppKit",
                        str(source), "-o", str(cls.probe)], check=True)
        cls.compiled = {}
        for index, (path, entry) in enumerate(sorted(MIGRATED.items())):
            work = cls.directory / str(index)
            work.mkdir()
            current, warnings = compile_xib((ROOT / path).read_text(), work, "current")
            original, _ = compile_xib(original_text(path, entry), work, "original")
            cls.compiled[path] = (current, warnings, runtime_nib(original))

    def hosted(self, nib, grow):
        result = subprocess.run([self.probe, nib, str(grow)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def test_migrated_xibs_compile_without_warnings(self):
        for path, (_, warnings, _) in self.compiled.items():
            with self.subTest(path=path):
                self.assertEqual(warnings, [])

    def test_migrated_nibs_match_what_macos_13_loaded(self):
        for path, (current, _, original) in self.compiled.items():
            with self.subTest(path=path):
                self.assertFalse(current.is_dir(), "expected a single nib for the 13.0 target")
                if current.read_bytes() == original.read_bytes():
                    continue
                normalize = MIGRATED[path].get("normalize", ())
                for grow in (0, 150):
                    before, after = (self.hosted(nib, grow) for nib in (original, current))
                    for pattern, replacement in normalize:
                        before = re.sub(pattern, replacement, before, flags=re.M)
                        after = re.sub(pattern, replacement, after, flags=re.M)
                    self.assertEqual(after, before, f"layout differs after growing by {grow}")


if __name__ == "__main__":
    unittest.main()
