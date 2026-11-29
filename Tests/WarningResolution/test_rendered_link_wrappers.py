"""Check exact link wrapper output in both attributed text renderers."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class RenderedLinkWrapperTests(unittest.TestCase):
    def test_link_and_plain_output(self):
        methods = []
        for name, path in (
            ("aml", ROOT / "Extensions/NSAttributedStringAdditions.m"),
            ("html", ROOT / "Log System/RDHTMLLog.m"),
        ):
            block = re.search(
                r'^            if \(link\) \{\n[^\n]*stringWithFormat:@"<(?:link |a href=)[^\n]*\n            }',
                path.read_text(),
                re.M,
            )[0]
            methods.append(f'''
static void {name}(NSString *link) {{
    NSMutableString *textblock = [@"猫 &amp; &lt;" mutableCopy];
    {block}
    puts(textblock.UTF8String);
    [textblock release];
}}
''')
        with tempfile.TemporaryDirectory(prefix="atlantis-link-wrappers.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(
                "#import <Foundation/Foundation.h>\n" + "".join(methods) +
                'int main(void) { @autoreleasepool { aml(nil); aml(@"https://example.org");'
                ' html(nil); html(@"https://example.org"); } }'
            )
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary]).decode("utf-8").splitlines()
        self.assertEqual(lines, [
            "猫 &amp; &lt;",
            "<link https://example.org>猫 &amp; &lt;</link>",
            "猫 &amp; &lt;",
            '<a href="https://example.org">猫 &amp; &lt;</a>',
        ])


if __name__ == "__main__":
    unittest.main()
