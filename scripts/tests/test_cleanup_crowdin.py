"""Unit tests for Crowdin translation cleanup scripts (server, web, and smooth-app mobile)."""

from pathlib import Path
import re
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import cleanup_crowdin_translations as po_mod
import cleanup_crowdin_web_translations as web_mod


class FakeCrowdinClient:
    """In-memory CrowdinClient stub for offline tests."""

    def __init__(self, dry_run: bool = False) -> None:
        self.dry_run = dry_run
        self._targets = ["fr", "th", "zh-HK", "en-AU", "sr-Cyrl-ME", "uk", "es-ES", "pt-BR"]
        self._targets_info = [
            {"id": "fr", "name": "French"},
            {"id": "th", "name": "Thai"},
            {"id": "zh-HK", "name": "Chinese Traditional, Hong Kong"},
            {"id": "en-AU", "name": "English, Australia"},
            {"id": "sr-Cyrl-ME", "name": "Montenegrin (Cyrillic)"},
            {"id": "uk", "name": "Ukrainian"},
            {"id": "es-ES", "name": "Spanish"},
            {"id": "pt-BR", "name": "Portuguese, Brazilian"},
        ]
        self.added: list[tuple[int, str, str]] = []
        self.deleted: list[int] = []

    def project_identifier(self) -> str:
        return "openfoodfacts"

    def target_languages(self) -> list[str]:
        return self._targets

    def resolve_language_id(self, lang: str, lang_name: str | None = None) -> str:
        if lang_name:
            for info in self._targets_info:
                if info["name"].lower() == lang_name.lower():
                    return info["id"]
        if lang in self._targets:
            return lang
        for target in self._targets:
            if target.lower() == lang.lower():
                return target
        return lang

    def find_file_id(self, en_rel_path: str) -> int | None:
        if en_rel_path.endswith("app_en.arb"):
            return 2977
        return None

    def list_strings(self, file_id: int) -> dict[int, dict]:
        assert file_id == 2977
        return {
            1001: {"id": 1001, "identifier": "environmental_score_a_new", "text": "Green-Score A"},
            1002: {"id": 1002, "identifier": "exit_label", "text": "Exit"},
            1003: {"id": 1003, "identifier": "environmental_score_c_new", "text": "Green-Score C"},
            1004: {"id": 1004, "identifier": "search_proof_title", "text": 'Proof from "{user}"'},
        }

    def list_language_translations(
        self, language_id: str, file_id: int | None = None, string_ids: str | None = None
    ) -> list[dict]:
        sids = {int(s) for s in string_ids.split(",")} if string_ids else set()
        data = {
            ("fr", 1001): {
                "stringId": 1001,
                "translationId": 9001,
                "text": "Green-Score A",
                "user": {"username": "alice"},
            },
            ("sr-Cyrl-ME", 1003): {
                "stringId": 1003,
                "translationId": 9003,
                "text": "Зелена оцена C",
                "user": {"username": "bob"},
            },
            ("uk", 1004): {
                "stringId": 1004,
                "translationId": 9004,
                "text": "",
                "user": {"username": "carol"},
            },
        }
        return [v for (lang, sid), v in data.items() if lang == language_id and (not sids or sid in sids)]

    def add_translation(self, string_id: int, language_id: str, text: str) -> dict | None:
        if self.dry_run:
            return None
        self.added.append((string_id, language_id, text))
        return {"id": 99000 + len(self.added)}

    def delete_translation(self, translation_id: int) -> None:
        if self.dry_run:
            return
        self.deleted.append(translation_id)


class TestCleanupCrowdinWebAndMobile(unittest.TestCase):
    def test_extract_arb_placeholders_ignores_icu_plural_bodies(self) -> None:
        self.assertEqual(
            web_mod.extract_arb_placeholders(
                "Refreshing {count,plural,  =0{product} =1{product} other{products}} in your history"
            ),
            {"count"},
        )
        self.assertEqual(
            web_mod.extract_arb_placeholders(
                "{count,plural, =1{1 price} other{{count} prices}} for {product}"
            ),
            {"count", "product"},
        )
        self.assertEqual(web_mod.extract_arb_placeholders('Proof from "{user}"'), {"user"})

    def test_validate_mobile_string_catches_regressions(self) -> None:
        # Stray </span> and spurious English one {...} branch in en-AU
        issues = web_mod.validate_mobile_string(
            "plural_ago_days",
            "{count,plural,  =1{one day ago} other{{count} days ago}}",
            "{count,plural,  one {{count}</span> days ago}  =1{one day ago} other{{count}</span> days ago}}",
            "en-AU",
        )
        self.assertTrue(any("HTML tag mismatch" in i for i in issues))
        self.assertTrue(any("Spurious English" in i for i in issues))

        # Empty one {} plural branch
        issues = web_mod.validate_mobile_string(
            "plural_ago_days",
            "{count,plural, =1{one day ago} other{{count} days ago}}",
            "{count,plural, one {} other{{count} days ago}}",
            "fr",
        )
        self.assertTrue(any("one {}" in i for i in issues))

        # Missing {count} in plural other branch (plural_translation_test.dart)
        issues = web_mod.validate_mobile_string(
            "plural_ago_days",
            "{count,plural, =1{one day ago} other{{count} days ago}}",
            "{count,plural, =1{il y a un jour} other{il y a des jours}}",
            "fr",
        )
        self.assertTrue(any("plural_translation_test.dart" in i for i in issues))

        # Valid plural with {count} in other branch passes cleanly
        self.assertEqual(
            web_mod.validate_mobile_string(
                "plural_ago_days",
                "{count,plural, =1{one day ago} other{{count} days ago}}",
                "{count,plural, =1{il y a un jour} other{il y a {count} jours}}",
                "fr",
            ),
            [],
        )

        # Narrow non-breaking space in source brand term
        src = "Check out Open\u202fFood\u202fFacts today"
        self.assertEqual(
            web_mod.validate_mobile_string("k", src, "Découvrez Open Food Facts aujourd'hui", "fr"),
            [],
        )
        self.assertTrue(
            web_mod.validate_mobile_string("k", src, "Découvrez Faits Alimentaires aujourd'hui", "fr")
        )

        # Open Food Facts Labs must preserve Labs
        self.assertEqual(
            web_mod.validate_mobile_string(
                "preferences_page_open_food_facts_labs_title",
                "Open Food Facts Labs",
                "Лабораторії Open Food Facts",
                "uk",
            ),
            ["Brand term 'Open Food Facts Labs' should not be translated"],
        )

        # Reverted-to-English regression compared to base branch
        issues = web_mod.validate_mobile_string(
            "exit_label",
            "Exit",
            "Exit",
            "th",
            prev_text="ออก",
        )
        self.assertEqual(issues, ["Reverted to English (was translated on base branch)"])

    def test_propose_mobile_fix_urls_brands_and_rollbacks(self) -> None:
        # Corrupted Open Prices URL with trailing word
        issues = web_mod.validate_mobile_string(
            "guide_open_prices_share_link",
            "https://prices.openfoodfacts.org/about",
            "https://prices.openfoodfacts.org/about ಬಗ್ಗೆ",
            "kn",
        )
        self.assertTrue(issues)
        self.assertEqual(
            web_mod.propose_mobile_fix(
                "guide_open_prices_share_link",
                issues,
                "https://prices.openfoodfacts.org/about",
                "https://prices.openfoodfacts.org/about ಬಗ್ಗೆ",
                "kn",
            ),
            "https://prices.openfoodfacts.org/about",
        )

        # pt-BR world-en URL -> world-pt (lowercase base code)
        issues = web_mod.validate_mobile_string(
            "guide_open_beauty_facts_share_link",
            "https://world-en.openbeautyfacts.org/discover",
            "https://world-en.openbeautyfacts.org/discover",
            "pt-BR",
        )
        self.assertTrue(any("world-pt.openbeautyfacts.org" in i for i in issues))
        self.assertEqual(
            web_mod.propose_mobile_fix(
                "guide_open_beauty_facts_share_link",
                issues,
                "https://world-en.openbeautyfacts.org/discover",
                "https://world-en.openbeautyfacts.org/discover",
                "pt-BR",
            ),
            "https://world-pt.openbeautyfacts.org/discover",
        )

        # OpenFoodFacts spacing fix preserves target-language wording (does not revert to English)
        issues = web_mod.validate_mobile_string(
            "user_profile_title_id_email",
            "Open Food Facts login: {email}",
            "OpenFoodFacts masuk: {email}",
            "id",
            prev_text="Open Food Facts login: {email}",
        )
        self.assertEqual(
            web_mod.propose_mobile_fix(
                "user_profile_title_id_email",
                issues,
                "Open Food Facts login: {email}",
                "OpenFoodFacts masuk: {email}",
                "id",
                prev_text="Open Food Facts login: {email}",
            ),
            "Open Food Facts masuk: {email}",
        )

        # Reverted-to-English restores base-branch translation
        self.assertEqual(
            web_mod.propose_mobile_fix(
                "exit_label",
                ["Reverted to English (was translated on base branch)"],
                "Exit",
                "Exit",
                "th",
                prev_text="ออก",
            ),
            "ออก",
        )

    def test_validate_and_fix_web_html_strings(self) -> None:
        issues = web_mod.validate_web_string(
            'Visit <a href="https://world.openfoodfacts.org/data">Open Food Facts</a>',
            'Visiter <a href="https://world.openfoodfacts.org/data">Faits Alimentaires</ a>',
            "fr",
            include_brands=True,
        )
        self.assertTrue(any("Malformed HTML closing tag" in i for i in issues))
        self.assertTrue(any("URL not localized" in i for i in issues))
        self.assertTrue(any("Open Food Facts" in i for i in issues))

        fixed = web_mod.propose_fix(
            issues,
            'Visit <a href="https://world.openfoodfacts.org/data">Open Food Facts</a>',
            'Visiter <a href="https://world.openfoodfacts.org/data">Open Food Facts</ a>',
            "fr",
        )
        self.assertEqual(
            fixed,
            'Visiter <a href="https://fr.openfoodfacts.org/data">Open Food Facts</a>',
        )

    def test_resolve_plan_items_lazy_resolution_and_skip_already_fixed(self) -> None:
        client = FakeCrowdinClient()
        items = [
            {
                "file_path": "packages/smooth_app/lib/l10n/app_fr.arb",
                "en_rel": "packages/smooth_app/lib/l10n/app_en.arb",
                "identifier": "environmental_score_a_new",
                "file_id": None,
                "crowdin_lang": "fr",
                "string_id": None,
                "translation_id": None,
                "source": "Green-Score A",
                "current": "Score Vert A",
                "proposed": "Green-Score A",
                "reasons": ["Brand term 'Green-Score' should not be translated"],
            },
            {
                "file_path": "packages/smooth_app/lib/l10n/app_sr.arb",
                "en_rel": "packages/smooth_app/lib/l10n/app_en.arb",
                "identifier": "environmental_score_c_new",
                "file_id": None,
                "crowdin_lang": "sr",
                "crowdin_lang_name": "Montenegrin (Cyrillic)",
                "string_id": None,
                "translation_id": None,
                "source": "Green-Score C",
                "current": "Зелена оцена C",
                "proposed": "Green-Score C",
                "reasons": ["Brand term 'Green-Score' should not be translated"],
            },
            {
                "file_path": "packages/smooth_app/lib/l10n/app_th.arb",
                "en_rel": "packages/smooth_app/lib/l10n/app_en.arb",
                "identifier": "exit_label",
                "file_id": None,
                "crowdin_lang": "th",
                "string_id": None,
                "translation_id": None,
                "source": "Exit",
                "current": "Exit",
                "proposed": "ออก",
                "reasons": ["Reverted to English"],
            },
        ]
        resolved = web_mod.resolve_plan_items(client, items)
        self.assertEqual(len(resolved), 2)
        self.assertEqual(resolved[0]["crowdin_lang"], "sr-Cyrl-ME")
        self.assertEqual(resolved[0]["file_id"], 2977)
        self.assertEqual(resolved[0]["string_id"], 1003)
        self.assertEqual(resolved[0]["translation_id"], 9003)
        self.assertEqual(resolved[0]["username"], "bob")

        self.assertEqual(resolved[1]["crowdin_lang"], "th")
        self.assertEqual(resolved[1]["string_id"], 1002)
        self.assertIsNone(resolved[1]["translation_id"])
        self.assertEqual(resolved[1]["username"], "(untranslated in Crowdin)")

    def test_interactive_item_auto_yes_replaces_and_deletes(self) -> None:
        client = FakeCrowdinClient()
        outcome = web_mod.interactive_item(
            client=client,
            idx=1,
            total=1,
            language_id="sr-Cyrl-ME",
            string_id=1003,
            tr_id=9003,
            username="bob",
            file_path="packages/smooth_app/lib/l10n/app_sr.arb",
            file_id=2977,
            src_text="Green-Score C",
            current_text="Зелена оцена C",
            proposed_text="Green-Score C",
            reasons=["Brand term 'Green-Score' should not be translated"],
            identifier="environmental_score_c_new",
            auto_yes=True,
        )
        self.assertEqual(outcome, "replaced")
        self.assertEqual(client.added, [(1003, "sr-Cyrl-ME", "Green-Score C")])
        self.assertEqual(client.deleted, [9003])

        # Skipping when proposed_text is None
        outcome_skip = web_mod.interactive_item(
            client=client,
            idx=1,
            total=1,
            language_id="fr",
            string_id=1001,
            tr_id=9001,
            username="alice",
            file_path="packages/smooth_app/lib/l10n/app_fr.arb",
            file_id=2977,
            src_text="Green-Score A",
            current_text="Score Vert A",
            proposed_text=None,
            reasons=["Needs review"],
            auto_yes=True,
        )
        self.assertEqual(outcome_skip, "skipped")


class TestCleanupCrowdinServerPo(unittest.TestCase):
    def test_po_helpers_and_review_state_persistence(self) -> None:
        self.assertEqual(po_mod.po_locale_to_crowdin("po/common/pt_BR.po"), "pt-BR")
        self.assertEqual(po_mod.po_locale_to_crowdin("po/common/nl_NL.po"), "nl")
        self.assertEqual(po_mod.unescape_po_text('a\\nb\\"c'), 'a\nb"c')

        client = FakeCrowdinClient()
        strings_by_id = {
            42: {"id": 42, "identifier": "site_msg", "text": "Welcome to <site_name>", "fileId": 100}
        }
        translations = [
            {
                "stringId": 42,
                "translationId": 500,
                "text": "Bienvenue sur <<site_name>>",
                "user": {"username": "tester"},
            }
        ]
        with tempfile.TemporaryDirectory() as tmpdir:
            state_path = Path(tmpdir) / "state.json"
            po_mod.review_translations(
                client=client,
                language_id="fr",
                translations=translations,
                strings_by_id=strings_by_id,
                sub_pattern=(re.compile(r"<<site_name>>"), "<site_name>"),
                state_path=state_path,
                auto_yes=True,
            )
            self.assertEqual(client.added, [(42, "fr", "Bienvenue sur <site_name>")])
            self.assertEqual(client.deleted, [500])
            self.assertEqual(po_mod.load_state(state_path), {"fr:42": "replaced"})


if __name__ == "__main__":
    unittest.main()
