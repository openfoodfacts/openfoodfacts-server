"""Unit tests for the offline JECFA additives curation tool."""

import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "taxonomies"))
import curate_jecfa_additives as curate  # noqa: E402


SAMPLE_JECFA_CITRIC_HTML = """
<div class="dynamic-content__heading"><h1>CITRIC ACID</h1></div>
<div class="detail who-team"><div class="label">CAS number</div><div class="value"><span>77-92-9 (anhydrous); 5949-29-1 (monohydrate)</span></div></div>
<div class="detail who-team"><div class="label">INS</div><div class="value"><span>330</span></div></div>
<div class="detail who-team"><div class="label">Functional Class</div><div class="value">Flavouring Agent<br/>Food Additives<br/>ACID</div></div>
<h3>Evaluations</h3>
<h4 style="margin:0;">Evaluation year: 2014</h4>
<div class="row"><div class="col-sm-2">ADI:</div><div class="col-sm-8">NOT LIMITED</div></div>
<div class="row"><div class="col-sm-2">Comments:</div><div class="col-sm-8"><div>Considered for specifications only.</div></div></div>
<div class="row"><div class="col-sm-2">Meeting:</div><div class="col-sm-8">79</div></div>
<h4 style="margin:0;">Evaluation year: 1973</h4>
<div class="row"><div class="col-sm-2">ADI:</div><div class="col-sm-8">NOT LIMITED</div></div>
<div class="row"><div class="col-sm-2">Comments:</div><div class="col-sm-8">Group ADI for citric acid and its salts</div></div>
<div class="row"><div class="col-sm-2">Tox Monograph:&nbsp;</div><div class="col-md-8"><a href="#">FAS 5/NMRS 53A-JECFA 17/170</a></div></div>
<div class="row"><div class="col-sm-2">Previous Years:</div><div class="col-sm-8">1972, old report</div></div>
"""

SAMPLE_JECFA_SPECS_ONLY_HTML = """
<div class="dynamic-content__heading"><h1>EXAMPLE ADDITIVE</h1></div>
<div class="detail who-team"><div class="label">INS</div><div class="value"><span>999</span></div></div>
<div class="detail who-team"><div class="label">Functional Class</div><div class="value">Food Additives</div></div>
<h3>Evaluations</h3>
<h4 style="margin:0;">Evaluation year: 2020</h4>
<div class="row"><div class="col-sm-2">ADI:</div><div class="col-sm-8">NOT SPECIFIED</div></div>
<div class="row"><div class="col-sm-2">Comments:</div><div class="col-sm-8">Specifications only.</div></div>
"""

SAMPLE_TAXONOMY = """# Header comment
stopwords:en: of, for

en: E100, Curcumin, Turmeric extract
xx: E100
e_number:en: 100

< en: E100
en: E100(i)
xx: E100(i)
e_number:en: 100

< en: E100
en: E100(ii)
xx: E100(ii)
e_number:en: 100

en: E172, Iron oxides and iron hydroxides
xx: E172
e_number:en: 172

< en: E172
en: E172(i), Black iron oxide
xx: E172(i)
e_number:en: 172

< en: E172
en: E172(ii), Red iron oxide
xx: E172(ii)
e_number:en: 172

en: E330, Citric acid
xx: E330
e_number:en: 330
efsa_evaluation_url:en: http://dx.doi.org/10.2903/j.efsa.2013.3152
# comment attached to vegan
vegan:en: yes
# trailing comment

en: E960, Steviol glycosides
xx: E960
e_number:en: 960

en: E960a, Steviol glycosides from Stevia
xx: E960a
e_number:en: 960a

en: E960b, Rebaudioside from Yarrowia lipolytica
xx: E960b
e_number:en: 960b

en: E15x
xx: E15x
e_number:en: 159

en: E998, Missing additive
xx: E998
e_number:en: 998

en: Unnumbered gum
xx: Unnumbered gum
"""


class TestCurateJecfaAdditives(unittest.TestCase):
    """Test JECFA HTML parsing, conservative matching, reporting, and apply safety."""

    def test_parse_jecfa_html_distinguishes_specs_only_and_handles_nested_divs(self):
        rec = curate.parse_jecfa_chemical_html(3594, SAMPLE_JECFA_CITRIC_HTML)
        self.assertEqual(rec.name, "CITRIC ACID")
        self.assertEqual(rec.ins_codes_norm, ["330"])
        self.assertEqual(rec.cas_numbers, ["77-92-9", "5949-29-1"])
        self.assertTrue(rec.is_food_additive)
        self.assertEqual(rec.latest_evaluation_year, 2014)
        self.assertEqual(rec.latest_toxicological_year, 1973)
        self.assertTrue(rec.specs_only_latest)
        self.assertTrue(rec.evaluations[0].is_specs_only)
        self.assertEqual(rec.evaluations[0].comments, "Considered for specifications only.")

        specs_rec = curate.parse_jecfa_chemical_html(9999, SAMPLE_JECFA_SPECS_ONLY_HTML)
        self.assertEqual(specs_rec.latest_evaluation_year, 2020)
        self.assertIsNone(specs_rec.latest_toxicological_year)
        self.assertTrue(specs_rec.specs_only_latest)

    def test_missing_functional_class_not_food_additive_and_invalid_ins_rejected(self):
        stub_html = """
        <div class="dynamic-content__heading"><h1>CONTAMINANT X</h1></div>
        <div class="detail who-team"><div class="label">CAS number</div><div class="value">123-45-6</div></div>
        <h3>Evaluations</h3>
        <h4 style="margin:0;">Evaluation year: 2010</h4>
        <div class="row"><div class="col-sm-2">ADI:</div><div class="col-sm-8">Evaluation is not completed</div></div>
        """
        stub = curate.parse_jecfa_chemical_html(7001, stub_html)
        self.assertFalse(stub.is_food_additive)
        self.assertIsNone(stub.latest_toxicological_year)

        from_dict_stub = curate.record_from_dict({
            "jecfa_id": 7002,
            "name": "FLAVOURING ONLY",
            "functional_classes": ["Flavouring Agent"],
        })
        self.assertFalse(from_dict_stub.is_food_additive)

        self.assertEqual(curate.normalize_ins("INS 172 (ii)"), "172ii")
        self.assertEqual(curate.normalize_ins("160a(i)"), "160ai")
        self.assertIsNone(curate.normalize_ins("1200 (note)"))
        self.assertIsNone(curate.normalize_ins("331(i)-(iii)"))

    def test_greek_and_non_english_names_handled_safely(self):
        self.assertEqual(curate.normalize_name("β-carotene"), "beta carotene")
        self.assertEqual(curate.normalize_name("d-α-tocopherol"), "d alpha tocopherol")
        self.assertNotEqual(curate.normalize_name("α-tocopherol"), curate.normalize_name("tocopherol"))
        self.assertEqual(curate.normalize_name("curcumină"), "curcumina")
        self.assertEqual(curate.normalize_name("куркумин"), "")

        taxonomy = """
en: E307, α-tocopherol
xx: E307
fr: E307, Tocophérol
e_number:en: 307

de: Quellkohlensäure
fr: Acide carbonique naturel
"""
        additives = curate.parse_additives_taxonomy(taxonomy)
        records = [
            curate.record_from_dict({
                "jecfa_id": 7100,
                "name": "TOCOPHEROL",
                "ins_raw": "307",
                "latest_evaluation_year": 1986,
                "latest_toxicological_year": 1986,
            }),
            curate.record_from_dict({
                "jecfa_id": 7101,
                "name": "QUELLKOHLENSÄURE",
                "ins_raw": None,
                "functional_classes": ["Food Additives"],
                "latest_evaluation_year": 1990,
                "latest_toxicological_year": 1990,
            }),
        ]
        mappings = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, records)}
        self.assertEqual(mappings["en:E307"]["status"], "ambiguous_name_mismatch")
        self.assertEqual(mappings["de:Quellkohlensäure"]["status"], "unmatched")

    def test_matching_handles_variants_duplicates_missing_and_ambiguous(self):
        additives = curate.parse_additives_taxonomy(SAMPLE_TAXONOMY)
        citric_rec = curate.parse_jecfa_chemical_html(3594, SAMPLE_JECFA_CITRIC_HTML)
        records = [
            curate.record_from_dict({
                "jecfa_id": 1355,
                "name": "CURCUMIN",
                "ins_raw": "100i",
                "synonyms": ["Turmeric Yellow"],
                "latest_evaluation_year": 2003,
                "latest_toxicological_year": 2003,
            }),
            curate.record_from_dict({
                "jecfa_id": 354,
                "name": "TURMERIC YELLOW",
                "ins_raw": "100i",
                "synonyms": ["Curcumin"],
                "latest_evaluation_year": 2003,
                "latest_toxicological_year": 2003,
            }),
            curate.record_from_dict({
                "jecfa_id": 3750,
                "name": "TURMERIC",
                "ins_raw": "100ii",
                "latest_evaluation_year": 1986,
                "latest_toxicological_year": 1986,
            }),
            curate.record_from_dict({
                "jecfa_id": 949,
                "name": "IRON OXIDES",
                "ins_raw": "172",
                "latest_evaluation_year": 1999,
                "latest_toxicological_year": 1999,
            }),
            curate.record_from_dict({
                "jecfa_id": 4080,
                "name": "IRON OXIDE BLACK",
                "ins_raw": "172(i)",
                "synonyms": ["C.I. Pigment Black 11"],
                "latest_evaluation_year": 1979,
                "latest_toxicological_year": 1979,
            }),
            curate.record_from_dict({
                "jecfa_id": 947,
                "name": "IRON OXIDE RED",
                "ins_raw": "172(ii)",
                "synonyms": ["C.I. Pigment Red 101 and 102"],
                "latest_evaluation_year": 1979,
                "latest_toxicological_year": 1979,
            }),
            citric_rec,
            curate.record_from_dict({
                "jecfa_id": 267,
                "name": "STEVIOL GLYCOSIDES",
                "ins_raw": "960",
                "latest_evaluation_year": 2026,
                "latest_toxicological_year": 2026,
            }),
            curate.record_from_dict({
                "jecfa_id": 8888,
                "name": "UNNUMBERED GUM",
                "ins_raw": None,
                "functional_classes": ["Food Additives"],
                "latest_evaluation_year": 2001,
                "latest_toxicological_year": 2001,
            }),
        ]

        mappings = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, records)}

        self.assertEqual(mappings["en:E100"]["status"], "ambiguous_variant")
        self.assertIsNone(mappings["en:E100"]["selected_jecfa"])
        self.assertEqual(mappings["en:E100(i)"]["status"], "ambiguous_multiple_jecfa")
        self.assertIsNone(mappings["en:E100(i)"]["selected_jecfa"])
        self.assertEqual(mappings["en:E100(ii)"]["status"], "ambiguous_uncorroborated_ins")
        self.assertIsNone(mappings["en:E100(ii)"]["selected_jecfa"])

        self.assertEqual(mappings["en:E172"]["status"], "ambiguous_variant")
        self.assertEqual(mappings["en:E172(i)"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E172(i)"]["selected_jecfa"]["jecfa_id"], 4080)
        self.assertEqual(mappings["en:E172(ii)"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E172(ii)"]["selected_jecfa"]["jecfa_id"], 947)

        self.assertEqual(mappings["en:E330"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E330"]["selected_jecfa"]["evaluation_year"], "1973")
        self.assertTrue(mappings["en:E330"]["selected_jecfa"]["specs_only_latest"])

        self.assertEqual(mappings["en:E960"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E960a"]["status"], "ambiguous_variant")
        self.assertIsNone(mappings["en:E960a"]["selected_jecfa"])
        self.assertEqual(mappings["en:E960b"]["status"], "ambiguous_variant")
        self.assertIsNone(mappings["en:E960b"]["selected_jecfa"])

        self.assertEqual(mappings["en:E15x"]["status"], "skipped_group_wildcard")
        self.assertEqual(mappings["en:E998"]["status"], "unmatched")
        self.assertEqual(mappings["en:Unnumbered gum"]["status"], "candidate_name_only")
        self.assertIsNone(mappings["en:Unnumbered gum"]["selected_jecfa"])

    def test_lettered_parent_variants_do_not_collide_across_letters(self):
        taxonomy = """
en: E160a, Carotenes
xx: E160a
e_number:en: 160a

< en: E160a
en: E160a(i), Beta-carotene
xx: E160a(i)
e_number:en: 160a

en: E160b, Annatto
xx: E160b
e_number:en: 160b

en: E160c, Paprika extract
xx: E160c
e_number:en: 160c
"""
        additives = curate.parse_additives_taxonomy(taxonomy)
        records = [
            curate.record_from_dict({
                "jecfa_id": 101,
                "name": "CAROTENES",
                "ins_raw": "160a",
                "latest_evaluation_year": 1974,
                "latest_toxicological_year": 1974,
            }),
            curate.record_from_dict({
                "jecfa_id": 102,
                "name": "BETA-CAROTENE",
                "ins_raw": "160a(i)",
                "latest_evaluation_year": 2019,
                "latest_toxicological_year": 2019,
            }),
            curate.record_from_dict({
                "jecfa_id": 103,
                "name": "ANNATTO EXTRACTS",
                "synonyms": ["Annatto"],
                "ins_raw": "160b",
                "latest_evaluation_year": 2006,
                "latest_toxicological_year": 2006,
            }),
        ]
        mappings = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, records)}

        self.assertEqual(mappings["en:E160a"]["status"], "ambiguous_variant")
        self.assertEqual(mappings["en:E160a(i)"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E160a(i)"]["selected_jecfa"]["jecfa_id"], 102)
        self.assertEqual(mappings["en:E160b"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E160b"]["selected_jecfa"]["jecfa_id"], 103)
        self.assertEqual(mappings["en:E160c"]["status"], "unmatched")
        self.assertEqual(mappings["en:E160c"]["candidates"], [])

    def test_tag_and_e_number_mismatch_and_cas_conflict_are_flagged(self):
        taxonomy = """
en: E369, Alanin
xx: E639
e_number:en: 639

en: E555, Potassium aluminium silicate
xx: E555
cas_number:en: 1327-43-1

en: E999, Example additive
xx: E999
e_number:en: 999

en: E997, Completely different chemical
xx: E997
e_number:en: 997

en: E996, Matched name but conflicting CAS
xx: E996
e_number:en: 996
cas_number:en: 111-11-1
"""
        additives = curate.parse_additives_taxonomy(taxonomy)
        records = [
            curate.record_from_dict({
                "jecfa_id": 601,
                "name": "ALUMINIUM SILICATE",
                "synonyms": ["Potassium aluminium silicate"],
                "ins_raw": "559",
                "cas_numbers": ["1327-43-1"],
                "latest_evaluation_year": 2011,
                "latest_toxicological_year": 2011,
            }),
            curate.parse_jecfa_chemical_html(9999, SAMPLE_JECFA_SPECS_ONLY_HTML),
            curate.record_from_dict({
                "jecfa_id": 9997,
                "name": "UNRELATED SUBSTANCE",
                "ins_raw": "997",
                "latest_evaluation_year": 2005,
                "latest_toxicological_year": 2005,
            }),
            curate.record_from_dict({
                "jecfa_id": 9996,
                "name": "Matched name but conflicting CAS",
                "ins_raw": "996",
                "cas_numbers": ["222-22-2"],
                "latest_evaluation_year": 2005,
                "latest_toxicological_year": 2005,
            }),
        ]
        mappings = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, records)}

        self.assertEqual(mappings["en:E369"]["status"], "ambiguous_tag_enumber_mismatch")
        self.assertIsNone(mappings["en:E369"]["selected_jecfa"])
        self.assertEqual(mappings["en:E555"]["status"], "ambiguous_cas_review")
        self.assertIsNone(mappings["en:E555"]["selected_jecfa"])
        self.assertEqual(mappings["en:E999"]["status"], "ambiguous_specs_only_no_tox")
        self.assertIsNone(mappings["en:E999"]["selected_jecfa"])
        self.assertEqual(mappings["en:E997"]["status"], "ambiguous_name_mismatch")
        self.assertIsNone(mappings["en:E997"]["selected_jecfa"])
        self.assertEqual(mappings["en:E996"]["status"], "ambiguous_cas_conflict")
        self.assertIsNone(mappings["en:E996"]["selected_jecfa"])

    def test_duplicate_candidate_claims_are_downgraded(self):
        taxonomy = """
en: E300, Ascorbic acid
xx: E300
e_number:en: 300

en: Vitamin C, Ascorbic acid duplicate
xx: Vitamin C
cas_number:en: 50-81-7
"""
        additives = curate.parse_additives_taxonomy(taxonomy)
        records = [
            curate.record_from_dict({
                "jecfa_id": 500,
                "name": "ASCORBIC ACID",
                "ins_raw": "300",
                "cas_numbers": ["50-81-7"],
                "synonyms": ["Ascorbic acid duplicate"],
                "latest_evaluation_year": 1981,
                "latest_toxicological_year": 1981,
            })
        ]
        mappings = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, records)}
        self.assertEqual(mappings["en:E300"]["status"], "ambiguous_duplicate_target")
        self.assertEqual(mappings["en:Vitamin C"]["status"], "ambiguous_duplicate_target")
        self.assertIsNone(mappings["en:E300"]["selected_jecfa"])
        self.assertIsNone(mappings["en:Vitamin C"]["selected_jecfa"])

    def test_curate_cli_is_offline_and_does_not_modify_taxonomy(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            tax_path = tmp / "additives.txt"
            tax_path.write_text(SAMPLE_TAXONOMY, encoding="utf-8", newline="\n")
            before_hash = hashlib.sha256(tax_path.read_bytes()).hexdigest()

            snap_path = tmp / "jecfa_snapshot.json"
            snap_path.write_text(json.dumps({
                "schema_version": 1,
                "records": [{
                    "jecfa_id": 3594,
                    "name": "CITRIC ACID",
                    "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594",
                    "ins_raw": "330",
                    "latest_evaluation_year": 2014,
                    "latest_toxicological_year": 1973,
                    "specs_only_latest": True,
                }],
            }), encoding="utf-8", newline="\n")

            cand_path = tmp / "candidates.json"
            report_path = tmp / "report.md"

            with mock.patch("urllib.request.urlopen", side_effect=AssertionError("Network access forbidden")):
                rc = curate.main([
                    "curate",
                    "--taxonomy", str(tax_path),
                    "--snapshot", str(snap_path),
                    "--candidates-out", str(cand_path),
                    "--report-out", str(report_path),
                ])

            self.assertEqual(rc, 0)
            after_hash = hashlib.sha256(tax_path.read_bytes()).hexdigest()
            self.assertEqual(before_hash, after_hash)

            candidates = json.loads(cand_path.read_text(encoding="utf-8"))
            self.assertEqual(candidates["summary"]["status_counts"]["exact_verified"], 1)
            report_text = report_path.read_text(encoding="utf-8")
            self.assertIn("en:E330", report_text)
            self.assertIn("Items Requiring Human Review", report_text)

    def test_apply_requires_approved_and_validates_jecfa_urls(self):
        reviewed = {
            "mappings": [
                {
                    "canon_id": "en:E330",
                    "status": "approved",
                    "selected_jecfa": {
                        "jecfa_id": 3594,
                        "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594",
                        "evaluation_year": "1973",
                    },
                },
                {
                    "canon_id": "en:E960",
                    "status": "exact_verified",
                    "selected_jecfa": {
                        "jecfa_id": 267,
                        "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/267",
                        "evaluation_year": "2026",
                    },
                },
                {
                    "canon_id": "en:E100",
                    "status": "ambiguous_variant",
                    "selected_jecfa": {
                        "jecfa_id": 1355,
                        "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1355",
                        "evaluation_year": "2003",
                    },
                },
            ]
        }

        updated, stats = curate.apply_reviewed_mappings(SAMPLE_TAXONOMY, reviewed)
        self.assertEqual(stats["applied"], 1)
        self.assertEqual(stats["skipped_unapproved"], 2)
        self.assertNotIn("\r\n", updated)
        self.assertNotIn("267", updated)
        self.assertNotIn("1355", updated)

        expected_e330 = (
            "en: E330, Citric acid\n"
            "xx: E330\n"
            "e_number:en: 330\n"
            "efsa_evaluation_url:en: http://dx.doi.org/10.2903/j.efsa.2013.3152\n"
            "jecfa_evaluation_date:en: 1973\n"
            "jecfa_evaluation_url:en: https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594\n"
            "# comment attached to vegan\n"
            "vegan:en: yes\n"
            "# trailing comment"
        )
        self.assertIn(expected_e330, updated)

        bad_cases = [
            ("non-JECFA URL", {
                "canon_id": "en:E172(i)",
                "status": "approved",
                "selected_jecfa": {"jecfa_id": 4080, "url": "https://evil.example/Chemical/4080", "evaluation_year": "1979"},
            }),
            ("HTTP non-HTTPS URL", {
                "canon_id": "en:E172(i)",
                "status": "approved",
                "selected_jecfa": {
                    "jecfa_id": 4080,
                    "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4080".replace(
                        "https://", "http" + "://"
                    ),
                    "evaluation_year": "1979",
                },
            }),
            ("mismatched jecfa_id vs URL", {
                "canon_id": "en:E172(i)",
                "status": "approved",
                "selected_jecfa": {
                    "jecfa_id": 9999,
                    "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4080",
                    "evaluation_year": "1979",
                },
            }),
            ("unknown canon_id", {
                "canon_id": "en:E9999",
                "status": "approved",
                "selected_jecfa": {
                    "jecfa_id": 4080,
                    "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4080",
                    "evaluation_year": "1979",
                },
            }),
        ]
        for label, entry in bad_cases:
            with self.subTest(case=label), self.assertRaises(ValueError):
                curate.apply_reviewed_mappings(SAMPLE_TAXONOMY, {"mappings": [entry]})

    def test_apply_rejects_duplicate_reviewed_canon_ids_and_duplicate_jecfa_targets(self):
        duplicate_reviewed = {
            "mappings": [
                {
                    "canon_id": "en:E330",
                    "status": "approved",
                    "selected_jecfa": {
                        "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594",
                        "evaluation_year": "1973",
                    },
                },
                {
                    "canon_id": "en:E330",
                    "status": "rejected",
                    "selected_jecfa": None,
                },
            ]
        }
        with self.assertRaises(ValueError):
            curate.apply_reviewed_mappings(SAMPLE_TAXONOMY, duplicate_reviewed)

        duplicate_jecfa_target = {
            "mappings": [
                {
                    "canon_id": "en:E330",
                    "status": "approved",
                    "selected_jecfa": {
                        "jecfa_id": 3594,
                        "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594",
                        "evaluation_year": "1973",
                    },
                },
                {
                    "canon_id": "en:E960",
                    "status": "approved",
                    "selected_jecfa": {
                        "jecfa_id": 3594,
                        "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594",
                        "evaluation_year": "1973",
                    },
                },
            ]
        }
        with self.assertRaises(ValueError):
            curate.apply_reviewed_mappings(SAMPLE_TAXONOMY, duplicate_jecfa_target)

    def test_apply_handles_whitespace_blank_lines_crlf_idempotency_and_cli(self):
        messy_taxonomy = (
            "en: E330, Citric acid\r\n"
            "xx: E330\r\n"
            "e_number: en: 330\r\n"
            "jecfa_evaluation_url: en: https://old.example/1\r\n"
            "\r\n \r\n"
            "en: E960c, Enzymatically produced steviol glycosides\r\n"
            "xx: E960c\r\n"
            "nl_be: E960c\r\n"
            "# trailing note\r\n"
        )
        reviewed = {
            "mappings": [
                {
                    "canon_id": "en:E330",
                    "status": "approved",
                    "selected_jecfa": {
                        "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594",
                        "evaluation_year": "1973",
                    },
                },
                {
                    "canon_id": "en:E960c",
                    "status": "approved",
                    "selected_jecfa": {
                        "url": "https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/267",
                        "evaluation_year": "2026",
                    },
                },
            ]
        }

        once, stats1 = curate.apply_reviewed_mappings(messy_taxonomy, reviewed)
        twice, stats2 = curate.apply_reviewed_mappings(once, reviewed)
        self.assertEqual(stats1["applied"], 2)
        self.assertEqual(stats2["applied"], 2)
        self.assertEqual(once, twice)
        self.assertNotIn("\r\n", once)
        self.assertNotIn("old.example", once)
        self.assertIn(
            "nl_be: E960c\n"
            "jecfa_evaluation_date:en: 2026\n"
            "jecfa_evaluation_url:en: https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/267\n"
            "# trailing note",
            once,
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            tax_path = tmp / "additives.txt"
            tax_path.write_text(SAMPLE_TAXONOMY, encoding="utf-8", newline="\n")
            before_bytes = tax_path.read_bytes()
            rev_path = tmp / "reviewed.json"
            rev_path.write_text(json.dumps({
                "mappings": [reviewed["mappings"][0]]
            }), encoding="utf-8", newline="\n")
            out_path = tmp / "out.txt"

            rc_dry = curate.main([
                "apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path), "--dry-run"
            ])
            self.assertEqual(rc_dry, 0)
            self.assertEqual(tax_path.read_bytes(), before_bytes)

            rc_out = curate.main([
                "apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path), "--output", str(out_path)
            ])
            self.assertEqual(rc_out, 0)
            self.assertEqual(tax_path.read_bytes(), before_bytes)
            self.assertIn("jecfa_evaluation_date:en: 1973", out_path.read_text(encoding="utf-8"))

    def test_excludes_withdrawals_exposure_specs_and_non_finalized_evaluations(self):
        taxonomy = """
en: E128, Red 2G
xx: E128
e_number:en: 128

en: E160e, Beta-apo-8'-carotenal
xx: E160e
e_number:en: 160e

en: E355, Adipic acid
xx: E355
e_number:en: 355

en: E556, Calcium aluminium silicate
xx: E556
e_number:en: 556

en: E422, Glycerol
xx: E422
e_number:en: 422

en: E483, Stearyl tartrate
xx: E483
e_number:en: 483

en: E339(i), Monosodium phosphate
xx: E339(i)
e_number:en: 339

en: E927a, Azodicarbonamide
xx: E927a
e_number:en: 927a
"""
        additives = curate.parse_additives_taxonomy(taxonomy)
        records = [
            # CCFA withdrawal notice ("Not re-evaluated by JECFA...") -> 1981
            curate.record_from_dict({
                "jecfa_id": 228,
                "name": "RED 2G",
                "ins_raw": "128",
                "evaluations": [
                    {"year": 2018, "comments": "Not re-evaluated by JECFA, but the provisions for Red 2G was withdrawn at CCFA50."},
                    {"year": 1981, "adi": "0-0.1 mg/kg bw", "tox_monograph": "FAS 16-JECFA 25/169"},
                ],
            }),
            # Exposure-only 2026 + "Only specifications evaluated and revised" 2011 -> 2019
            curate.record_from_dict({
                "jecfa_id": 941,
                "name": "beta-apo-8'-CAROTENAL",
                "ins_raw": "160e",
                "evaluations": [
                    {"year": 2026, "meeting": "102", "comments": "Considered for dietary exposure only."},
                    {"year": 2019, "adi": "0–0.3 mg/kg bw", "tox_monograph": "FAS 78-JECFA 87/89"},
                    {"year": 2011, "adi": "0-5 mg/kg bw", "comments": "Only specifications evaluated and revised"},
                ],
            }),
            # Exposure-only 2025 -> 1999
            curate.record_from_dict({
                "jecfa_id": 194,
                "name": "ADIPIC ACID",
                "ins_raw": "355",
                "evaluations": [
                    {"year": 2025, "meeting": "100", "tox_monograph": "FAS 91-JECFA 100/3", "comments": "Considered for exposure only."},
                    {"year": 1999, "adi": "0-5 mg/kg bw", "tox_monograph": "FAS 44-JECFA 53/229"},
                ],
            }),
            # Tentative specifications withdrawn without tox eval -> 1985
            curate.record_from_dict({
                "jecfa_id": 1347,
                "name": "CALCIUM ALUMINIUM SILICATE",
                "ins_raw": "556",
                "evaluations": [
                    {"year": 2015, "report": "TRS 995-JECFA 80/38", "comments": "The Committee did not receive any information. Consequently, the Committee decided to withdraw the tentative specifications."},
                    {"year": 1985, "adi": "NOT SPECIFIED", "tox_monograph": "FAS 5/NMRS 53A-JECFA 17/21 (1973)"},
                ],
            }),
            # Evaluation not finalized / inconclusive only -> ambiguous_specs_only_no_tox
            curate.record_from_dict({
                "jecfa_id": 1565,
                "name": "GLYCEROL",
                "ins_raw": "422",
                "evaluations": [
                    {"year": 2002, "adi": "NOT SPECIFIED (1976)", "tox_monograph": "FAS 48-JECFA 57/333 (2001)", "comments": 'Evaluation not finalized, pending definition of "flavouring agent"'},
                ],
            }),
            curate.record_from_dict({
                "jecfa_id": 5181,
                "name": "STEARYL TARTRATE",
                "ins_raw": "483",
                "evaluations": [
                    {"year": 2000, "tox_monograph": "FAS 67.29/NMRS 40A,B,C-JECFA 9/122 (1965)", "comments": "At its fifty-fifth meeting (2000), the Committee could draw no conclusions about the acceptability of uses..."},
                ],
            }),
            # Valid 2026 summary evaluation with detailed tox rationale remains 2026
            curate.record_from_dict({
                "jecfa_id": 2639,
                "name": "SODIUM DIHYDROGEN PHOSPHATE",
                "synonyms": ["Monosodium phosphate"],
                "ins_raw": "339i",
                "evaluations": [
                    {"year": 2026, "meeting": "102", "comments": "JECFA concluded that a group MTDI for phosphoric acid and phosphate salts remained appropriate (70 mg/kg bw)."},
                    {"year": 1982, "tox_monograph": "FAS 17-JECFA 26/151"},
                ],
            }),
            # CCFA53 meeting notice skipped -> falls back to 1965
            curate.record_from_dict({
                "jecfa_id": 538,
                "name": "AZODICARBONAMIDE",
                "ins_raw": "927a",
                "evaluations": [
                    {"year": 2023, "meeting": "CCFA53", "adi": "ADI NO LONGER SUPPORTED", "comments": "CCFA53 withdrew the ADI."},
                    {"year": 1965, "tox_monograph": "FAS 67.29/NMRS 40A,B,C-JECFA 9/104"},
                ],
            }),
        ]

        mappings = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, records)}
        self.assertEqual(mappings["en:E128"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E128"]["selected_jecfa"]["evaluation_year"], "1981")
        self.assertTrue(mappings["en:E128"]["selected_jecfa"]["specs_only_latest"])

        self.assertEqual(mappings["en:E160e"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E160e"]["selected_jecfa"]["evaluation_year"], "2019")
        self.assertTrue(mappings["en:E160e"]["selected_jecfa"]["specs_only_latest"])

        self.assertEqual(mappings["en:E355"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E355"]["selected_jecfa"]["evaluation_year"], "1999")

        self.assertEqual(mappings["en:E556"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E556"]["selected_jecfa"]["evaluation_year"], "1985")

        self.assertEqual(mappings["en:E422"]["status"], "ambiguous_specs_only_no_tox")
        self.assertEqual(mappings["en:E483"]["status"], "ambiguous_specs_only_no_tox")

        self.assertEqual(mappings["en:E339(i)"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E339(i)"]["selected_jecfa"]["evaluation_year"], "2026")
        self.assertFalse(mappings["en:E339(i)"]["selected_jecfa"]["specs_only_latest"])

        self.assertEqual(mappings["en:E927a"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E927a"]["selected_jecfa"]["evaluation_year"], "1965")

    def test_modified_starches_ignore_trs82_83_specs_and_downgrade_insufficient_tox(self):
        taxonomy = """
en: E1413, Phosphated distarch phosphate
xx: E1413
e_number:en: 1413

en: E1442, Hydroxypropyl distarch phosphate
xx: E1442
e_number:en: 1442
"""
        additives = curate.parse_additives_taxonomy(taxonomy)
        records = [
            curate.record_from_dict({
                "jecfa_id": 1068,
                "name": "PHOSPHATED DISTARCH PHOSPHATE",
                "ins_raw": "1413",
                "evaluations": [
                    {"year": 2018, "meeting": "86", "report": '">TRS 1014-JECFA 86/65', "comments": "Considered for specification only."},
                    {"year": 2016, "meeting": "82", "report": '">TRS 1000-JECFA 82/83', "adi": "NOT SPECIFIED", "specification": '">FAO JECFA Monographs 19/132'},
                    {"year": 1982, "meeting": "26", "report": "TRS 683-JECFA 26/29", "adi": "NOT SPECIFIED", "tox_monograph": "FAS 17-JECFA 26/135"},
                ],
            }),
            curate.record_from_dict({
                "jecfa_id": 2343,
                "name": "HYDROXYPROPYL DISTARCH PHOSPHATE",
                "ins_raw": "1442",
                "evaluations": [
                    {"year": 2018, "meeting": "86", "report": '">TRS 1014-JECFA 86/65', "comments": "Considered for specification only."},
                    {"year": 2016, "meeting": "82", "report": '">TRS 1000-JECFA 82/83', "adi": "NOT SPECIFIED", "specification": '">FAO JECFA Monographs 19/132'},
                    {"year": 1982, "meeting": "26", "report": "TRS 683-JECFA 26/29", "adi": "NOT SPECIFIED", "tox_monograph": "NOT PREPARED"},
                ],
            }),
        ]
        mappings = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, records)}
        self.assertEqual(mappings["en:E1413"]["status"], "exact_verified")
        self.assertEqual(mappings["en:E1413"]["selected_jecfa"]["evaluation_year"], "1982")
        self.assertTrue(mappings["en:E1413"]["selected_jecfa"]["specs_only_latest"])

        self.assertEqual(mappings["en:E1442"]["status"], "ambiguous_insufficient_tox_evidence")
        self.assertIsNone(mappings["en:E1442"]["selected_jecfa"])

    def test_umbrella_parent_cannot_auto_match_specific_child_substance(self):
        taxonomy = """
en: E905c, Petroleum wax
xx: E905c
e_number:en: 905c

< en: E905c
en: E905c(i), Microcrystalline wax
xx: E905c(i)

< en: E905c
en: E905c(ii), Paraffin wax
xx: E905c(ii)

en: E333, Calcium citrates, Calcium citrate
xx: E333
e_number:en: 333

< en: E333
en: E333(i), Monocalcium citrate
xx: E333(i)

< en: E333
en: E333(iii), Tricalcium citrate
xx: E333(iii)
"""
        self.assertEqual(curate.normalize_ins("905(c)"), "905c")
        additives = curate.parse_additives_taxonomy(taxonomy)

        single_child_records = [
            curate.record_from_dict({
                "jecfa_id": 282,
                "name": "MICROCRYSTALLINE WAX",
                "synonyms": ["Petroleum wax"],
                "ins_raw": "905c",
                "evaluations": [{"year": 1995, "adi": "0-20 mg/kg bw", "tox_monograph": "FAS 35-JECFA 44/193"}],
            }),
            curate.record_from_dict({
                "jecfa_id": 2938,
                "name": "CALCIUM CITRATE",
                "ins_raw": "333",
                "evaluations": [{"year": 1973, "adi": "NOT LIMITED", "tox_monograph": "FAS 5/NMRS 53A-JECFA 17/170 (1973)"}],
            }),
        ]
        mappings_single = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, single_child_records)}
        self.assertEqual(mappings_single["en:E905c"]["status"], "ambiguous_variant")
        self.assertIsNone(mappings_single["en:E905c"]["selected_jecfa"])
        # Legitimate umbrella parent E333 whose children are Monocalcium/Tricalcium citrate still matches Calcium citrate.
        self.assertEqual(mappings_single["en:E333"]["status"], "exact_verified")
        self.assertEqual(mappings_single["en:E333"]["selected_jecfa"]["evaluation_year"], "1973")

        both_records = [
            *single_child_records,
            curate.record_from_dict({
                "jecfa_id": 3021,
                "name": "PARAFFIN WAX",
                "ins_raw": "905(c)",
                "evaluations": [{"year": 1995, "adi": "WITHDRAWN", "tox_monograph": "FAS 35-JECFA 44/193"}],
            }),
        ]
        mappings_both = {m["canon_id"]: m for m in curate.match_additives_to_jecfa(additives, both_records)}
        self.assertEqual(mappings_both["en:E905c"]["status"], "ambiguous_multiple_jecfa")
        self.assertIsNone(mappings_both["en:E905c"]["selected_jecfa"])

    def test_cli_path_security_and_unsafe_overwrite_protections(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            tax_path = tmp / "additives.txt"
            tax_path.write_text(SAMPLE_TAXONOMY, encoding="utf-8", newline="\n")
            snap_path = tmp / "snapshot.json"
            snap_path.write_text(json.dumps({"schema_version": 1, "records": []}), encoding="utf-8", newline="\n")
            rev_path = tmp / "reviewed.json"
            rev_path.write_text(json.dumps({"mappings": []}), encoding="utf-8", newline="\n")
            cand_path = tmp / "candidates.json"
            rep_path = tmp / "report.md"

            outside_path = Path(curate.REPO_ROOT).parent / "outside_secret.txt"

            # Path traversal ('..') and out-of-bounds absolute paths must be rejected for all CLI commands.
            bad_invocations = [
                ("curate dotdot snapshot", ["curate", "--taxonomy", str(tax_path), "--snapshot", "../snapshot.json", "--candidates-out", str(cand_path), "--report-out", str(rep_path)]),
                ("curate dotdot output", ["curate", "--taxonomy", str(tax_path), "--snapshot", str(snap_path), "--candidates-out", str(tmp / "sub" / ".." / "c.json"), "--report-out", str(rep_path)]),
                ("curate outside absolute", ["curate", "--taxonomy", str(tax_path), "--snapshot", str(outside_path), "--candidates-out", str(cand_path), "--report-out", str(rep_path)]),
                ("curate .git metadata", ["curate", "--taxonomy", str(tax_path), "--snapshot", str(snap_path), "--candidates-out", str(curate.REPO_ROOT / ".git" / "bad.json"), "--report-out", str(rep_path)]),
                ("curate output into taxonomies", ["curate", "--taxonomy", str(tax_path), "--snapshot", str(snap_path), "--candidates-out", str(curate.REPO_ROOT / "taxonomies" / "evil.json"), "--report-out", str(rep_path)]),
                ("curate overwrite input taxonomy", ["curate", "--taxonomy", str(tax_path), "--snapshot", str(snap_path), "--candidates-out", str(tax_path), "--report-out", str(rep_path)]),
                ("apply outside output", ["apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path), "--output", str(outside_path)]),
                ("apply overwrite input taxonomy without in-place", ["apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path), "--output", str(tax_path)]),
                ("apply overwrite reviewed json", ["apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path), "--output", str(rev_path)]),
                ("apply directory as output", ["apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path), "--output", str(tmp)]),
                ("fetch-snapshot outside output", ["fetch-snapshot", "--output", str(outside_path)]),
                ("fetch-snapshot into taxonomies", ["fetch-snapshot", "--output", str(curate.REPO_ROOT / "taxonomies" / "snap.json")]),
                ("apply empty reviewed path", ["apply", "--taxonomy", str(tax_path), "--reviewed", "", "--dry-run"]),
                ("apply NUL byte path", ["apply", "--taxonomy", str(tax_path), "--reviewed", "bad\x00.json", "--dry-run"]),
            ]
            for label, argv in bad_invocations:
                with self.subTest(case=label), self.assertRaises(ValueError):
                    curate.main(argv)

            # Conflicting --in-place and --output must abort via SystemExit.
            with self.assertRaises(SystemExit):
                curate.main([
                    "apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path),
                    "--in-place", "--output", str(tmp / "out.txt"),
                ])

            # Direct fetch_jecfa_snapshot call must validate path before making any network requests.
            with mock.patch("urllib.request.urlopen", side_effect=AssertionError("Network forbidden")), \
                    self.assertRaises(ValueError):
                curate.fetch_jecfa_snapshot(outside_path)

            # Safe repository-relative path must resolve cleanly inside REPO_ROOT.
            safe_repo_tax = curate._validate_cli_path(curate.REPO_ROOT / "taxonomies" / "additives.txt", must_exist=True)
            self.assertEqual(os.path.normcase(str(safe_repo_tax)), os.path.normcase(os.path.realpath(str(curate.REPO_ROOT / "taxonomies" / "additives.txt"))))

    def test_cli_symlink_escape_rejected(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            tax_path = tmp / "additives.txt"
            tax_path.write_text(SAMPLE_TAXONOMY, encoding="utf-8", newline="\n")
            rev_path = tmp / "reviewed.json"
            rev_path.write_text(json.dumps({"mappings": []}), encoding="utf-8", newline="\n")
            outside_file = Path(curate.REPO_ROOT).parent / "nonexistent_outside_target.json"

            # Always verify symlink-escape rejection deterministically via realpath/is_symlink behavior.
            mocked_sym = tmp / "mock_sym_reviewed.json"
            mocked_sym.write_text("{}", encoding="utf-8", newline="\n")
            orig_is_symlink = Path.is_symlink
            with mock.patch.object(
                Path,
                "is_symlink",
                autospec=True,
                side_effect=lambda p: True if p.name == "mock_sym_reviewed.json" else orig_is_symlink(p),
            ), self.assertRaises(ValueError):
                curate.main(["apply", "--taxonomy", str(tax_path), "--reviewed", str(mocked_sym), "--dry-run"])

            orig_realpath = curate.os.path.realpath
            escaped_dir = tmp / "escaped_subdir"
            escaped_dir.mkdir()
            escaped_file = escaped_dir / "additives.txt"
            with mock.patch(
                "curate_jecfa_additives.os.path.realpath",
                side_effect=lambda p: (
                    str(outside_file)
                    if "escaped_subdir" in str(p)
                    else orig_realpath(p)
                ),
            ), self.assertRaises(ValueError):
                curate.main(["apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path), "--output", str(escaped_file)])

            # On POSIX (e.g., Linux CI) or symlink-enabled hosts, also test real OS symlinks.
            sym_file = tmp / "sym_reviewed.json"
            sym_dir = tmp / "sym_tax_dir"
            can_symlink = True
            try:
                os.symlink(outside_file, sym_file)
                os.symlink(curate.REPO_ROOT / "taxonomies", sym_dir, target_is_directory=True)
            except (OSError, NotImplementedError):
                can_symlink = False

            if can_symlink:
                with self.assertRaises(ValueError):
                    curate.main(["apply", "--taxonomy", str(tax_path), "--reviewed", str(sym_file), "--dry-run"])
                with self.assertRaises(ValueError):
                    curate.main(["apply", "--taxonomy", str(tax_path), "--reviewed", str(rev_path), "--output", str(sym_dir / "additives.txt")])


if __name__ == "__main__":
    unittest.main()
