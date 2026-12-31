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

    def test_trailing_newline_parity(self):
        # Missing required trailing newline is a server/msgfmt-breaking issue.
        self.write(
            'po/common/ca.po',
            'msgctxt "app_please_take_pictures"\n'
            'msgid "<p>Line 1</p>\\n"\n'
            '"<p>Line 2</p>\\n"\n'
            'msgstr "<p>Línia 1</p>\\n"\n'
            '"<p>Línia 2</p>"\n',
        )
        self.assertIn('Missing trailing newline** in `po/common/ca.po`: `app_please_take_pictures`', ''.join(self.server_issues()))

        # Preserved trailing newline passes.
        self.write(
            'po/common/ca.po',
            'msgctxt "app_please_take_pictures"\n'
            'msgid "<p>Line 1</p>\\n"\n'
            '"<p>Line 2</p>\\n"\n'
            'msgstr "<p>Línia 1</p>\\n"\n'
            '"<p>Línia 2</p>\\n"\n',
        )
        self.assertEqual(self.server_issues(), [])

        # Unexpected trailing newline is flagged.
        self.write(
            'po/common/ca.po',
            'msgctxt "simple"\n'
            'msgid "Hello"\n'
            'msgstr "Hola\\n"\n',
        )
        self.assertIn('Unexpected trailing newline** in `po/common/ca.po`: `simple`', ''.join(self.server_issues()))

        # Literal escaped backslash-n (\\n) is not treated as a trailing newline.
        self.write(
            'po/common/ca.po',
            'msgctxt "literal_escape"\n'
            'msgid "Hello\\\\n"\n'
            'msgstr "Hola"\n',
        )
        self.assertEqual(self.server_issues(), [])

    def test_multiple_locale_interactions(self):
        # Distinct valid translated routes across multiple locales pass.
        self.write('po/common/fr.po', po('/foire-aux-questions', '/presse', 'Photos sur <<site_name>>'))
        self.write('po/common/es.po', po('/preguntas-frecuentes', '/prensa', 'Fotos en <<site_name>>'))
        self.assertEqual(self.server_issues(), [])

        # Cross-locale route collision is caught even when each individual file looks valid.
        self.write('po/common/es.po', po('/presse', '/prensa', 'Fotos en <<site_name>>'))
        self.assertIn('Route used twice** in `po/common/fr.po`', ''.join(self.server_issues()))


class TestPlaceholderParityAndHTML(unittest.TestCase):
    def test_valid_translations_and_multiple_placeholders(self):
        msgid = 'Hello <NAME>, {count} items on <<site_name>> (%s) — <<site_name>>'
        msgstr = 'Bonjour <NAME>, {count} articles sur <<site_name>> (%s) — <<site_name>>'
        self.assertEqual(validate_translations.validate_placeholders_and_html('fr.po', msgid, msgstr), [])

    def test_missing_and_incorrect_placeholder_occurrence_counts(self):
        msgid = '<p>Not in <<site_name>>. Add on <a href="https://world.openfoodfacts.org"><<site_name>></a></p>'
        # Missing completely
        missing_all = '<p>Pas encore là. Ajouter sur <a href="https://world-fr.openfoodfacts.org">ici</a></p>'
        issues_all = validate_translations.validate_placeholders_and_html('fr.po', msgid, missing_all)
        self.assertTrue(any('Missing `<<site_name>>` (expected 2, found 0)' in i for i in issues_all), issues_all)

        # Single-bracket corruption leaving only 1 valid <<site_name>> out of 2 (like da.po)
        missing_one = '<p>Ikke i <<site_name>>. Tilføj på <a href="https://world.openfoodfacts.org"><site_name></a></p>'
        issues_one = validate_translations.validate_placeholders_and_html('da.po', msgid, missing_one)
        self.assertTrue(any('Missing `<<site_name>>` (expected 2, found 1)' in i for i in issues_one), issues_one)

    def test_duplicate_and_unexpected_placeholders(self):
        duplicate = validate_translations.validate_placeholders_and_html(
            'fr.po',
            'Welcome to <<site_name>>',
            'Bienvenue sur <<site_name>> (<<site_name>>)',
        )
        self.assertTrue(any('Unexpected `<<site_name>>` (expected 1, found 2)' in i for i in duplicate), duplicate)

        extra = validate_translations.validate_placeholders_and_html(
            'fr.po',
            'Welcome to <<site_name>>',
            'Bienvenue sur <<site_name>> <<extra>>',
        )
        self.assertTrue(any('Unexpected `<<extra>>`' in i for i in extra), extra)

    def test_nested_placeholders_and_html_attributes(self):
        self.assertEqual(
            validate_translations.validate_placeholders_and_html(
                'fr.po',
                'Use <a href="<producers_platform_url>">producers platform</a>',
                'Utilisez la <a href="<producers_platform_url>">plateforme producteurs</a>',
            ),
            [],
        )
        self.assertEqual(
            validate_translations.validate_placeholders_and_html(
                'fr.po',
                'Use <a href="<<producers_platform_url>>">producers platform</a>',
                'Utilisez la <a href="<<producers_platform_url>>">plateforme producteurs</a>',
            ),
            [],
        )
        downgraded = validate_translations.validate_placeholders_and_html(
            'fr.po',
            'Use <a href="<<producers_platform_url>>">producers platform</a>',
            'Utilisez la <a href="<producers_platform_url>">plateforme producteurs</a>',
        )
        self.assertTrue(any('Missing `<<producers_platform_url>>`' in i for i in downgraded), downgraded)

        # Malformed HTML around a valid placeholder is caught as an HTML error, not a placeholder error.
        malformed = validate_translations.validate_placeholders_and_html(
            'cs.po',
            'Use <a href="<producers_platform_url>">platform</a>.',
            'Použijte <a href="<producers_platform_url>platformu</a>.',
        )
        self.assertTrue(malformed)
        self.assertFalse(any('Template variable mismatch' in i for i in malformed), malformed)
        self.assertTrue(any('HTML' in i for i in malformed), malformed)

    def test_ordinary_prose_urls_and_attributes_do_not_false_positive(self):
        self.assertEqual(
            validate_translations.validate_placeholders_and_html(
                'fr.po',
                'See <a href="https://world.openfoodfacts.org/foo?a=1&b=2" target="_blank">5% of items</a> (a < b).',
                'Voir <a href="https://world-fr.openfoodfacts.org/bar?x=9" target="_blank"><<Bonjour le monde>> {1, 2} 5%</a> (a < b).',
            ),
            [],
        )


class TestFullRepoAndCrowdinWorkflows(unittest.TestCase):
    def test_full_repository_has_no_server_breaking_issues(self):
        self.assertEqual(validate_translations.check_server_breaking_issues(str(ROOT)), [])

    def test_crowdin_workflows_validate_single_snapshot_before_pr(self):
        workflows = [
            (
                ROOT / '.github/workflows/crowdin.yml',
                'branch: l10n_main',
                'title: "l10n: New Crowdin translations to review and merge"',
            ),
            (
                ROOT / '.github/workflows/crowdin-per-language.yml',
                'branch: l10n_main_${{ matrix.lc }}',
                'title: "l10n: New translations - ${{ matrix.lc }}"',
            ),
        ]
        for path, expected_branch, expected_title in workflows:
            with self.subTest(workflow=path.name):
                text = path.read_text(encoding='utf-8')
                # Exactly one Crowdin download per run, no direct Crowdin push/PR.
                self.assertEqual(text.count('uses: crowdin/github-action@'), 1)
                self.assertIn('ref: main', text)
                self.assertIn('skip_ref_checkout: true', text)
                self.assertIn('push_translations: false', text)
                self.assertIn('create_pull_request: false', text)
                # Validation runs on full repository and restores messages.mo before PR creation.
                self.assertIn('scripts/check-translations.sh', text)
                self.assertIn('git checkout -- messages.mo', text)
                self.assertIn('TRANSLATIONS_BASE_REF: HEAD', text)
                self.assertIn('run: python3 .github/scripts/validate_translations.py', text)
                self.assertNotIn('changed_po', text)
                # Same validated workspace is submitted via peter-evans/create-pull-request.
                self.assertIn('uses: peter-evans/create-pull-request@', text)
                self.assertIn(expected_branch, text)
                self.assertIn('base: main', text)
                self.assertIn(expected_title, text)
                self.assertIn('labels: translations', text)
                self.assertIn('add-paths: |\n          po\n          html', text)
                self.assertIn('https://translate.openfoodfacts.org', text)
                self.assertIn('Put extra attention on Acholi', text)
                self.assertLess(
                    text.index('run: python3 .github/scripts/validate_translations.py'),
                    text.index('uses: peter-evans/create-pull-request@'),
                )
                # Existing permissions preserved, no new secrets introduced.
                self.assertIn('contents: write', text)
                self.assertIn('pull-requests: write', text)


if __name__ == '__main__':
    unittest.main()
