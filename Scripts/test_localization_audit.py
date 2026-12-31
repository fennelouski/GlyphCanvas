"""Offline regression cases. Mutations only touch temporary copies of store files."""

import json
from pathlib import Path
import shutil
import tempfile
import unittest

from localization_audit import REPO, check_translation, format_signature, read_strings
from localization_coverage import APP, STORE, check_examples, check_store, check_text, exact, read


class LocalizationTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)

    def copy(self, name):
        end = self.root / name
        end.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(REPO / name, end)
        return end

    def test_store_coverage_and_limits(self):
        self.copy("Localization/ExcludedTerms.json")
        file = self.copy("Localization/AppStore.json")
        self.assertEqual(set(check_store(self.root)), set(STORE))
        cases = [
            ("missing locale", lambda d: d["localizations"].pop("sl-SI")),
            ("missing platform", lambda d: d["platforms"].remove("visionOS")),
            ("over byte limit", lambda d: d["localizations"]["ja"].update(keywords="画" * 34)),
            ("excluded term", lambda d: d["localizations"]["es-ES"]["captions"].update(detail="Ajustes")),
            ("subtitle length", lambda d: d["localizations"]["de-DE"].update(subtitle="x" * 31)),
            ("promo length", lambda d: d["localizations"]["en-GB"].update(promotionalText="x" * 171)),
            ("English fallback", lambda d: d["localizations"]["zh-Hant"].update(
                description=d["localizations"]["en-US"]["description"])),
        ]
        for name, change in cases:
            with self.subTest(name=name):
                data = read(REPO / "Localization/AppStore.json")
                change(data)
                file.write_text(json.dumps(data))
                with self.assertRaises(ValueError):
                    check_store(self.root)

    def test_missing_example_cannot_fall_back_to_english(self):
        file = self.copy("GlyphCanvas/StarterPrints/StarterPrints.json")
        self.copy("Website/examples/manifest.json")
        self.assertGreater(check_examples(self.root), 0)
        data = read(file)
        data["examples"][0]["localizedTitles"].pop("pt-PT")
        file.write_text(json.dumps(data))
        with self.assertRaisesRegex(ValueError, "pt-PT"):
            check_examples(self.root)

    def test_missing_app_only_variant(self):
        with self.assertRaisesRegex(ValueError, "en-ZA"):
            exact(APP - {"en-ZA"}, APP, "app resources")

    def test_duplicate_string_declarations(self):
        table = self.root / "Sample.strings"
        table.write_text('"a" = "1";\n"a" = "2";\n')
        with self.assertRaisesRegex(ValueError, "duplicate"):
            read_strings(table)

    def test_formats(self):
        self.assertEqual(format_signature("%lld %@ %%"), format_signature("%2$@ %1$lld %%"))
        self.assertNotEqual(format_signature("%lld %@"), format_signature("%@ %lld"))
        self.assertNotEqual(format_signature("%lld%%"), format_signature("%lld"))
        with self.assertRaises(ValueError):
            format_signature("%lld%")
        with self.assertRaises(ValueError):
            format_signature("%0$@")

    def test_translation_guards(self):
        for key, translation in [("Export GIF", "Exporter PNG"), ("Pause playback", "Pause playback"),
                                 ("Estimated size: %@", "Taille estimée"), ("Export", "")]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                check_translation("fr", "Localizable", key, key, translation)
        check_translation("fr", "Localizable", "GitHub README", "GitHub README", "GitHub README")
        with self.assertRaises(ValueError):
            format_signature("%2$@ %lld")

    def test_corruption(self):
        for region, text in [("or", "ତଥ୍ୟName"), ("kk", "тек тек тек тек"), ("zh-Hans", "准备 ⁇"),
                             ("pa", "ਚਿੱਤਰ保存"), ("ar", "\u2066%d"), ("de", " ")]:
            with self.subTest(region=region, text=text):
                with self.assertRaises(ValueError):
                    check_text(region, text, "test")
        check_text("ja", "タイムラインを再生", "katakana")
        check_text("ar", "\u2066%lld × %lld\u2069 بكسل", "dimensions")


if __name__ == "__main__":
    unittest.main()
