"""Run the translation checks that must catch a broken Crowdin sync on small fixtures."""

import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('validate_translations', ROOT / '.github/scripts/validate_translations.py')
validate_translations = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validate_translations)

TEXTS_PM = "%texts_text_id_to_translation_id = (\n\t'faq' => 'footer_faq_link',\n\t'press' => 'footer_press_link',\n);\n"
EN_HTML = '<h1>Support our work</h1>\n<p>Every donation counts</p>\n'
DE_HTML = '<h1>Unterstützen Sie uns</h1>\n<p>Jede Spende zählt</p>\n'


def po(faq, press, pictures, cta='Spenden'):
    return (f'msgctxt "footer_faq_link"\nmsgid "/faq"\nmsgstr "{faq}"\n\n'
            f'msgctxt "footer_press_link"\nmsgid "/press"\nmsgstr "{press}"\n\n'
            f'msgctxt "pictures"\nmsgid "Take pictures on <<site_name>>"\nmsgstr "{pictures}"\n\n'
            f'msgctxt "donation_cta"\nmsgid "Donate"\nmsgstr "{cta}"\n\n'
            f'msgctxt "__internal"\nmsgid "x"\nmsgstr ""\n')


class TestValidateTranslations(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.write('lib/ProductOpener/Texts.pm', TEXTS_PM)
        self.write('po/common/en.po', po('/faq', '/press', 'Take pictures on <<site_name>>', 'Donate'))
        self.write('po/common/de.po', po('/haeufige-fragen', '', 'Fotos auf <<site_name>>'))
        self.write('html/donate/en.html', EN_HTML)
        self.write('html/donate/de.html', DE_HTML)
        self.git('init', '-q')
        self.git('add', '.')
        self.git('-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-q', '-m', 'base')

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, path, text):
        (self.root / path).parent.mkdir(parents=True, exist_ok=True)
        (self.root / path).write_text(text, encoding='utf-8')

    def git(self, *args):
        subprocess.run(['git', '-C', str(self.root), *args], check=True)

    def server_issues(self):
        return validate_translations.check_server_breaking_issues(str(self.root))

    def regressions(self):
        return validate_translations.check_translation_regressions('HEAD', str(self.root))

    def test_clean_fixture_has_no_issues(self):
        self.assertEqual(self.server_issues(), [])
        self.assertEqual(self.regressions(), [])

    def test_route_that_is_not_a_slug(self):
        self.write('po/common/kk.po', po('/сұлулық', '', ''))
        self.assertIn('Route is not a slug', ''.join(self.server_issues()))

    def test_route_used_by_two_texts(self):
        self.write('po/common/fr.po', po('/faq', '/faq', ''))
        self.assertIn('Route used twice', ''.join(self.server_issues()))

    def test_empty_route_falls_back_to_english(self):
        self.write('po/common/aa.po', po('/press', '', ''))
        self.assertIn('Route used twice** in `po/common/aa.po`: `footer_press_link`', ''.join(self.server_issues()))

    def test_empty_english_string(self):
        self.write('po/common/en.po', po('/faq', '', 'Take pictures on <<site_name>>', 'Donate'))
        self.assertIn('Empty English string** `footer_press_link`', ''.join(self.server_issues()))

    def test_lost_placeholder(self):
        self.write('po/common/de.po', po('/faq', '', 'Fotos auf <site_name>'))
        self.assertIn('Lost placeholder', ''.join(self.server_issues()))

    def test_translation_emptied_or_back_to_english(self):
        self.write('po/common/de.po', po('/haeufige-fragen', '', 'Fotos auf <<site_name>>', 'Donate'))
        self.assertIn('`donation_cta`', ''.join(self.regressions()))
        self.write('po/common/de.po', po('/haeufige-fragen', '', 'Fotos auf <<site_name>>', ''))
        self.assertIn('`donation_cta`', ''.join(self.regressions()))

    def test_page_with_more_english_text(self):
        self.write('html/donate/de.html', DE_HTML.replace('<p>Jede Spende zählt</p>', '<p>Every donation counts</p>'))
        self.assertIn('More English text** in `html/donate/de.html`', ''.join(self.regressions()))


if __name__ == '__main__':
    unittest.main()
