#!/usr/bin/env python3
"""Offline curation tool for matching OpenFoodFacts additives to WHO JECFA records.

This tool reads ``taxonomies/additives.txt`` and a local JSON snapshot of WHO JECFA
chemical evaluation records, matches additives deterministically using INS numbers,
chemical names/synonyms, CAS numbers, and JECFA metadata, and emits:
1. A machine-readable JSON candidate file.
2. A human-review Markdown report highlighting exact, ambiguous, specs-only,
   duplicate-target, and unmatched cases.

Runtime and curation commands never perform network requests and never modify
``taxonomies/additives.txt`` automatically. Applying updates requires an explicit
reviewed mapping file via the ``apply`` subcommand.
"""

from __future__ import annotations

import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from functools import cmp_to_key
import gzip
import html as htmllib
import http.client
from html.parser import HTMLParser
import json
import os
from pathlib import Path
import re
import socket
import ssl
import sys
import tempfile
import threading
import time
import unicodedata
import urllib.request

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TAXONOMY_PATH = REPO_ROOT / "taxonomies" / "additives.txt"

JECFA_BASE_URL = "https://apps.who.int/food-additives-contaminants-jecfa-database"
JECFA_FUN_ALL_URL = f"{JECFA_BASE_URL}/api/ChemicalData/GetBy/fun/-1"
JECFA_RECORD_URL_RE = re.compile(
    r"^https://apps\.who\.int/food-additives-contaminants-jecfa-database/Home/Chemical/(\d+)$"
)

GREEK_TRANSLIT = {
    "α": " alpha ",
    "β": " beta ",
    "γ": " gamma ",
    "δ": " delta ",
    "ε": " epsilon ",
    "ζ": " zeta ",
    "η": " eta ",
    "θ": " theta ",
    "ι": " iota ",
    "κ": " kappa ",
    "λ": " lambda ",
    "μ": " mu ",
    "ν": " nu ",
    "ξ": " xi ",
    "ο": " omicron ",
    "π": " pi ",
    "ρ": " rho ",
    "σ": " sigma ",
    "ς": " sigma ",
    "τ": " tau ",
    "υ": " upsilon ",
    "φ": " phi ",
    "χ": " chi ",
    "ψ": " psi ",
    "ω": " omega ",
}

LANG_PREFIX_PATTERN = r"([a-zA-Z]{2,3}(?:[-_][a-zA-Z]{2,4})?)"
WILDCARD_CODE_RE = re.compile(r"^e?\d+[a-wyz]*x+$", re.IGNORECASE)
TAG_E_CODE_RE = re.compile(r"^e(\d{3,4}[a-z]?(?:\([ivx]+\))?)$", re.IGNORECASE)
LETTER_VARIANT_RE = re.compile(r"^(\d{3,4})([a-z])$", re.IGNORECASE)
PROP_LINE_RE = re.compile(rf"^([\w.-]+):\s*{LANG_PREFIX_PATTERN}:(.*)$")
SYN_LINE_RE = re.compile(rf"^{LANG_PREFIX_PATTERN}:(.*)$")

SPECS_ONLY_RE = re.compile(
    r"\b(?:(?:considered|evaluated|revised)\s+for\s+|for\s+)?specifications?\s+only\b"
    r"|\bonly\s+specifications?\s+(?:evaluated|revised)\b",
    re.IGNORECASE,
)
EXPOSURE_ONLY_RE = re.compile(
    r"\bconsidered\s+for\s+(?:dietary\s+)?exposure\s+only\b"
    r"|\bevaluated\s+dietary\s+exposure\b",
    re.IGNORECASE,
)
CCFA_MEETING_RE = re.compile(r"^CCFA\d+\b", re.IGNORECASE)
CCFA_NOTICE_RE = re.compile(
    r"\bnot\s+re-evaluated\s+by\s+jecfa\b"
    r"|\bwithdrawn\s+at\s+ccfa\d+\b"
    r"|\bccfa\d+\s+withdrew\b",
    re.IGNORECASE,
)
TENTATIVE_SPECS_WITHDRAWN_RE = re.compile(
    r"\bwithdraw\s+(?:the\s+)?tentative\s+specifications\b",
    re.IGNORECASE,
)
SPECS_ONLY_REPORT_RE = re.compile(
    r"\bTRS\s*(?:990-JECFA\s*79/5[67]|995-JECFA\s*80/3[6-9]|1000-JECFA\s*82/8[1-4]|1007-JECFA\s*84/6[6-9])\b",
    re.IGNORECASE,
)
NON_TOX_ADI_RE = re.compile(
    r"\bevaluation\s+is\s+not\s+completed\b|\bnot\s+considered\b|\bnot\s+evaluated\b|\bno\s+evaluation\b|\bdecision\s+postponed\b",
    re.IGNORECASE,
)
NON_TOX_COMMENT_RE = re.compile(
    r"\bevaluation\s+not\s+finalized\b"
    r"|\bcould\s+draw\s+no\s+conclusions\b"
    r"|\bcould\s+not\s+carry\s+out\b"
    r"|\bdid\s+not\s+evaluate\b"
    r"|\b(?:was|were)\s+unable\s+to\s+complete\s+the\s+evaluation\b"
    r"|\bno\s+longer\s+supported\b"
    r"|\bdeferred\s+further\s+evaluation\b"
    r"|\bdid\s+not\s+adequately\s+address\b",
    re.IGNORECASE,
)

APPLICABLE_STATUSES = frozenset({"approved"})


@dataclass
class AdditiveEntry:
    """Parsed additive block from ``taxonomies/additives.txt``."""

    canon_id: str
    primary_lc: str
    primary_name: str
    parents: list[str]
    en_names: list[str]
    e_number: str | None
    cas_numbers: list[str]
    exact_ins_raw: str | None
    exact_ins_norm: str | None
    parent_ins_norm: str | None
    numeric_base_ins_norm: str | None
    is_wildcard: bool
    tag_e_number_mismatch: bool = False
    has_taxonomy_children: bool = False
    existing_efsa_url: str | None = None
    existing_jecfa_url: str | None = None
    existing_jecfa_date: str | None = None


@dataclass
class JecfaEvaluation:
    """Single evaluation entry extracted from a WHO JECFA chemical record page."""

    year: int
    adi: str | None = None
    comments: str | None = None
    intake: str | None = None
    meeting: str | None = None
    specs_code: str | None = None
    report: str | None = None
    tox_monograph: str | None = None
    specification: str | None = None
    is_specs_only: bool = False


@dataclass
class JecfaRecord:
    """Normalized WHO JECFA chemical record."""

    jecfa_id: int
    name: str
    url: str
    ins_raw: str | None = None
    ins_codes_norm: list[str] = field(default_factory=list)
    cas_numbers: list[str] = field(default_factory=list)
    chemical_names: str | None = None
    synonyms: list[str] = field(default_factory=list)
    functional_classes: list[str] = field(default_factory=list)
    is_food_additive: bool = True
    evaluations: list[JecfaEvaluation] = field(default_factory=list)
    latest_evaluation_year: int | None = None
    latest_toxicological_year: int | None = None
    specs_only_latest: bool = False


def normalize_ins(value: str | None) -> str | None:
    """Normalize an INS or E-number code for comparison (e.g. ``E172(i)`` -> ``172i``, ``905(c)`` -> ``905c``)."""
    if not value:
        return None
    cleaned = re.sub(r"^\s*(?:INS|E)\s*[-:]?\s*", "", value.strip(), flags=re.IGNORECASE)
    cleaned = re.sub(r"\s+", "", cleaned).lower()
    if not re.match(r"^\d{3,4}(?:[a-z]|\([a-z]\))?(?:\([ivx]+\)|[ivx]+)?$", cleaned):
        return None
    return re.sub(r"[()]", "", cleaned)


def parent_ins(norm_ins: str | None) -> str | None:
    """Return the immediate parent INS preserving any letter suffix (e.g. ``160ai`` -> ``160a``)."""
    if not norm_ins:
        return None
    m = re.match(r"^(\d{3,4}[a-z]?)", norm_ins)
    return m.group(1) if m else None


def numeric_base_ins(norm_ins: str | None) -> str | None:
    """Return the numeric-only INS base (e.g. ``160ai`` -> ``160``, ``960a`` -> ``960``)."""
    if not norm_ins:
        return None
    m = re.match(r"^(\d{3,4})", norm_ins)
    return m.group(1) if m else None


def normalize_name(name: str) -> str:
    """Normalize an English additive/chemical name, transliterating Greek letters safely."""
    text = name.lower().strip()
    text = re.sub(r"^\s*e\s*\d{3,4}[a-z]?(?:\([ivx]+\))?\s*$", "", text)
    for greek_char, latin_word in GREEK_TRANSLIT.items():
        if greek_char in text:
            text = text.replace(greek_char, latin_word)
    text = unicodedata.normalize("NFKD", text)
    text = "".join(ch for ch in text if unicodedata.category(ch) != "Mn")
    text = re.sub(r"[^a-z0-9]+", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def normalize_cas(cas_text: str | None) -> list[str]:
    """Extract CAS registry numbers (``digits-digits-digit``) from a raw CAS string."""
    if not cas_text:
        return []
    return list(dict.fromkeys(re.findall(r"\b\d{2,7}-\d{2}-\d\b", cas_text)))


def _strip_html(fragment: str) -> str:
    """Convert an HTML fragment into clean single-line plain text."""
    text = re.sub(r"<br\s*/?>", "\n", fragment, flags=re.IGNORECASE)
    text = re.sub(r"<[^>]+>", " ", text)
    text = htmllib.unescape(text)
    lines = [re.sub(r"\s+", " ", line).strip() for line in text.splitlines()]
    return "\n".join(line for line in lines if line)


def _split_ins_values(raw_ins: str | None) -> list[str]:
    """Split an INS field string into normalized INS codes while preserving order."""
    if not raw_ins:
        return []
    parts = re.split(r"[,;/]+", raw_ins)
    result: list[str] = []
    for part in parts:
        norm = normalize_ins(part)
        if norm and norm not in result:
            result.append(norm)
    return result


class _JecfaDivRowParser(HTMLParser):
    """Extract top-level ``row`` column pairs from a JECFA evaluation section without truncating nested divs."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.rows: list[list[str]] = []
        self._div_depth = 0
        self._row_depth: int | None = None
        self._col_depth: int | None = None
        self._current_row: list[str] = []
        self._current_col_parts: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        tag_l = tag.lower()
        if tag_l == "div":
            self._div_depth += 1
            cls = dict(attrs).get("class") or ""
            if self._row_depth is None and re.search(r"\brow\b", cls):
                self._row_depth = self._div_depth
                self._current_row = []
            elif self._row_depth is not None and self._col_depth is None and re.search(r"\bcol-(?:sm|md)-\d+\b", cls):
                self._col_depth = self._div_depth
                self._current_col_parts = []
        elif tag_l == "br" and self._col_depth is not None:
            self._current_col_parts.append("\n")

    def handle_endtag(self, tag: str) -> None:
        if tag.lower() != "div" or self._div_depth == 0:
            return
        if self._col_depth is not None and self._div_depth == self._col_depth:
            col_text = "\n".join(
                re.sub(r"\s+", " ", ln).strip()
                for ln in "".join(self._current_col_parts).splitlines()
                if ln.strip()
            )
            self._current_row.append(col_text)
            self._col_depth = None
            self._current_col_parts = []
        if self._row_depth is not None and self._div_depth == self._row_depth:
            if len(self._current_row) >= 2:
                self.rows.append(self._current_row)
            self._row_depth = None
            self._current_row = []
        self._div_depth -= 1

    def handle_data(self, data: str) -> None:
        if self._col_depth is not None:
            self._current_col_parts.append(data)


def _extract_row_pairs(section_html: str) -> dict[str, str]:
    """Parse ``<div class="row">`` key/value column pairs safely across nested divs."""
    parser = _JecfaDivRowParser()
    parser.feed(section_html)
    parser.close()
    fields: dict[str, str] = {}
    for cols in parser.rows:
        key = cols[0].rstrip(":").strip().lower()
        val = cols[1].strip()
        if key and val:
            fields[key] = val
    return fields


def _comments_indicate_non_tox(comments: str, adi: str, tox_is_missing_or_spec: bool) -> bool:
    """Return True when JECFA evaluation comments describe a non-toxicological notice or unfinalized review."""
    if not comments:
        return False
    if CCFA_NOTICE_RE.search(comments) or SPECS_ONLY_RE.search(comments) or EXPOSURE_ONLY_RE.search(comments):
        return True
    if tox_is_missing_or_spec and not adi and TENTATIVE_SPECS_WITHDRAWN_RE.search(comments):
        return True
    inconclusive_phrases = (
        "evaluation not finalized",
        "could draw no conclusions",
        "could not carry out",
        "did not evaluate",
    )
    comments_lower = comments.lower()
    return bool(
        NON_TOX_COMMENT_RE.search(comments)
        and (tox_is_missing_or_spec or not adi or any(phrase in comments_lower for phrase in inconclusive_phrases))
    )


def _is_non_toxicological_evaluation(ev: JecfaEvaluation) -> bool:
    """Return True when a JECFA evaluation row is specs-only, exposure-only, CCFA notice, or non-toxicological."""
    adi = (ev.adi or "").strip()
    comments = (ev.comments or "").strip()
    meeting = (ev.meeting or "").strip()
    report = (ev.report or "").strip()
    tox = (ev.tox_monograph or "").strip()

    tox_is_missing_or_spec = (
        not tox
        or tox.upper() in ("NOT PREPARED", "NO MONOGRAPH")
        or tox.lower().startswith("fao ")
    )

    if CCFA_MEETING_RE.search(meeting) or _comments_indicate_non_tox(comments, adi, tox_is_missing_or_spec):
        return True
    if adi and NON_TOX_ADI_RE.search(adi) and (tox_is_missing_or_spec or "decision postponed" in adi.lower()):
        return True
    if tox_is_missing_or_spec and report and SPECS_ONLY_REPORT_RE.search(report):
        return True
    return bool(
        tox_is_missing_or_spec
        and not adi
        and not comments
        and (not report or report.lower().startswith("see trs "))
    )


def _summarize_evaluations(evaluations: list[JecfaEvaluation]) -> tuple[int | None, int | None, bool]:
    """Recompute per-row non-tox flags and return ``(latest_eval_year, latest_tox_year, specs_only_latest)``."""
    for ev in evaluations:
        ev.is_specs_only = _is_non_toxicological_evaluation(ev)
    latest_eval_year = max((ev.year for ev in evaluations), default=None)
    tox_years = [ev.year for ev in evaluations if not ev.is_specs_only]
    latest_tox_year = max(tox_years, default=None)
    specs_only_latest = (
        latest_eval_year is not None
        and (latest_tox_year is None or latest_eval_year != latest_tox_year)
    )
    return latest_eval_year, latest_tox_year, specs_only_latest


def _latest_toxicological_evaluation(record: JecfaRecord) -> JecfaEvaluation | None:
    """Return the evaluation row corresponding to ``record.latest_toxicological_year``, if present."""
    if record.latest_toxicological_year is None:
        return None
    for ev in record.evaluations:
        if ev.year == record.latest_toxicological_year and not ev.is_specs_only:
            return ev
    return None


def _has_insufficient_tox_evidence(ev: JecfaEvaluation) -> bool:
    """Return True when a fallback/evaluation lacks both a tox monograph and any explanatory safety rationale."""
    tox = (ev.tox_monograph or "").strip()
    comm = (ev.comments or "").strip()
    if tox.upper() in ("NOT PREPARED", "NO MONOGRAPH"):
        if not comm or "caution:" in comm.lower():
            return True
    return False


class _JecfaHeadingParser(HTMLParser):
    """Extract the ``<h1>`` text (preferring ``div.dynamic-content__heading``) in linear time."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self._heading_div_depth: int | None = None
        self._div_depth = 0
        self._in_h1 = False
        self._current_h1_parts: list[str] = []
        self.preferred_heading: str | None = None
        self.fallback_heading: str | None = None

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        tag_l = tag.lower()
        if tag_l == "div":
            self._div_depth += 1
            cls = dict(attrs).get("class") or ""
            if self._heading_div_depth is None and "dynamic-content__heading" in cls.split():
                self._heading_div_depth = self._div_depth
        elif tag_l == "h1" and not self._in_h1:
            self._in_h1 = True
            self._current_h1_parts = []

    def handle_endtag(self, tag: str) -> None:
        tag_l = tag.lower()
        if tag_l == "h1" and self._in_h1:
            text = re.sub(r"\s+", " ", "".join(self._current_h1_parts)).strip()
            if text:
                if self._heading_div_depth is not None and self.preferred_heading is None:
                    self.preferred_heading = text
                elif self.fallback_heading is None:
                    self.fallback_heading = text
            self._in_h1 = False
            self._current_h1_parts = []
        elif tag_l == "div" and self._div_depth > 0:
            if self._heading_div_depth == self._div_depth:
                self._heading_div_depth = None
            self._div_depth -= 1

    def handle_data(self, data: str) -> None:
        if self._in_h1:
            self._current_h1_parts.append(data)


def _extract_jecfa_heading(html_text: str, jecfa_id: int) -> str:
    """Return the main chemical heading from a WHO JECFA HTML page."""
    parser = _JecfaHeadingParser()
    parser.feed(html_text)
    parser.close()
    return parser.preferred_heading or parser.fallback_heading or f"Chemical {jecfa_id}"


def parse_jecfa_chemical_html(jecfa_id: int, html_text: str, url: str | None = None) -> JecfaRecord:
    """Parse a WHO JECFA ``Home/Chemical/<id>`` HTML page into a ``JecfaRecord``."""
    page_url = url or f"{JECFA_BASE_URL}/Home/Chemical/{jecfa_id}"
    name = _extract_jecfa_heading(html_text, jecfa_id)

    # Extract Overview label/value pairs.
    details: dict[str, str] = {}
    detail_pattern = re.compile(
        r'<div[^>]+class="[^"]*detail\s+who-team[^"]*"[^>]*>\s*'
        r'<div[^>]+class="[^"]*label[^"]*"[^>]*>(.*?)</div>\s*'
        r'<div[^>]+class="[^"]*value[^"]*"[^>]*>(.*?)</div>',
        re.S | re.IGNORECASE,
    )
    for match in detail_pattern.finditer(html_text):
        label = _strip_html(match.group(1)).strip().lower()
        value = _strip_html(match.group(2)).strip()
        if label and value:
            details[label] = value

    ins_raw = details.get("ins") or details.get("ins matches")
    ins_codes = _split_ins_values(details.get("ins"))
    for extra in _split_ins_values(details.get("ins matches")):
        if extra not in ins_codes:
            ins_codes.append(extra)

    synonyms = [
        item.strip()
        for item in re.split(r"[;\n]+", details.get("synonyms", ""))
        if item.strip()
    ]
    cas_numbers = normalize_cas(details.get("cas number"))
    functional_classes = [
        item.strip()
        for item in details.get("functional class", "").splitlines()
        if item.strip()
    ]
    fc_joined = " ".join(functional_classes).lower()
    is_food_additive = (
        "food additive" in fc_joined
        or "food_additive" in fc_joined
        or bool(ins_codes)
    )

    # Extract Evaluations sections.
    evaluations: list[JecfaEvaluation] = []
    eval_headers = list(re.finditer(r"<h4[^>]*>\s*Evaluation year:\s*(\d{4})\s*</h4>", html_text, re.IGNORECASE))
    for idx, header in enumerate(eval_headers):
        year = int(header.group(1))
        start = header.end()
        end = eval_headers[idx + 1].start() if idx + 1 < len(eval_headers) else len(html_text)
        section = html_text[start:end]
        # Stop before Previous Years or footer if this is the last block.
        prev_match = re.search(r">\s*Previous Years:\s*<", section, re.IGNORECASE)
        if prev_match:
            section = section[:prev_match.start()]

        fields = _extract_row_pairs(section)
        comments = fields.get("comments")
        tox_monograph = fields.get("tox monograph")
        adi = fields.get("adi")
        evaluations.append(
            JecfaEvaluation(
                year=year,
                adi=adi,
                comments=comments,
                intake=fields.get("intake"),
                meeting=fields.get("meeting"),
                specs_code=fields.get("specs code"),
                report=fields.get("report"),
                tox_monograph=tox_monograph,
                specification=fields.get("specification"),
                is_specs_only=False,
            )
        )

    latest_eval_year, latest_tox_year, specs_only_latest = _summarize_evaluations(evaluations)

    return JecfaRecord(
        jecfa_id=jecfa_id,
        name=name,
        url=page_url,
        ins_raw=ins_raw,
        ins_codes_norm=ins_codes,
        cas_numbers=cas_numbers,
        chemical_names=details.get("chemical names"),
        synonyms=synonyms,
        functional_classes=functional_classes,
        is_food_additive=is_food_additive,
        evaluations=evaluations,
        latest_evaluation_year=latest_eval_year,
        latest_toxicological_year=latest_tox_year,
        specs_only_latest=specs_only_latest,
    )


def record_from_dict(data: dict) -> JecfaRecord:
    """Deserialize a ``JecfaRecord`` from snapshot JSON data."""
    evaluations = [JecfaEvaluation(**ev) for ev in data.get("evaluations", [])]
    ins_codes = _split_ins_values(data.get("ins_raw")) or list(data.get("ins_codes_norm") or [])
    functional_classes = list(data.get("functional_classes") or [])
    fc_joined = " ".join(functional_classes).lower()
    if "is_food_additive" in data:
        is_food_additive = bool(data["is_food_additive"])
    else:
        is_food_additive = (
            "food additive" in fc_joined
            or "food_additive" in fc_joined
            or bool(ins_codes)
        )

    if evaluations:
        latest_eval, latest_tox, specs_only_latest = _summarize_evaluations(evaluations)
    else:
        latest_eval = data.get("latest_evaluation_year")
        latest_tox = data.get("latest_toxicological_year")
        specs_only_latest = data.get("specs_only_latest")
        if specs_only_latest is None:
            specs_only_latest = (
                latest_eval is not None and (latest_tox is None or latest_eval != latest_tox)
            )
    return JecfaRecord(
        jecfa_id=int(data["jecfa_id"]),
        name=data["name"],
        url=data.get("url") or f"{JECFA_BASE_URL}/Home/Chemical/{int(data['jecfa_id'])}",
        ins_raw=data.get("ins_raw"),
        ins_codes_norm=ins_codes,
        cas_numbers=list(data.get("cas_numbers") or []),
        chemical_names=data.get("chemical_names"),
        synonyms=list(data.get("synonyms") or []),
        functional_classes=functional_classes,
        is_food_additive=is_food_additive,
        evaluations=evaluations,
        latest_evaluation_year=latest_eval,
        latest_toxicological_year=latest_tox,
        specs_only_latest=bool(specs_only_latest),
    )


def parse_additives_taxonomy(text: str) -> list[AdditiveEntry]:
    """Parse additive blocks from ``taxonomies/additives.txt``."""
    entries: list[AdditiveEntry] = []
    parent_ids_with_children: set[str] = set()

    normalized_text = text.replace("\r\n", "\n")
    blocks = re.split(r"\n(?:[ \t]*\n)+", normalized_text.strip())
    for block in blocks:
        active_lines = [
            line for line in block.splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        ]
        if not active_lines:
            continue
        if active_lines[0].lower().startswith(("synonyms:", "stopwords:")):
            continue

        parents: list[str] = []
        non_parent_lines: list[str] = []
        for line in active_lines:
            if line.startswith("<"):
                parents.append(line[1:].strip())
            else:
                non_parent_lines.append(line)

        if not non_parent_lines:
            continue

        first_match = SYN_LINE_RE.match(non_parent_lines[0])
        if not first_match:
            continue

        primary_lc = first_match.group(1).lower()
        primary_name = first_match.group(2).split(",", 1)[0].strip()
        canon_id = f"{primary_lc}:{primary_name}"

        en_names: list[str] = []
        e_number: str | None = None
        cas_numbers: list[str] = []
        existing_efsa_url: str | None = None
        existing_jecfa_url: str | None = None
        existing_jecfa_date: str | None = None

        for line in non_parent_lines:
            pm = PROP_LINE_RE.match(line)
            if pm:
                prop_name = pm.group(1).lower()
                prop_lc = pm.group(2).lower()
                prop_val = pm.group(3).strip()
                if prop_name == "e_number" and prop_lc == "en" and prop_val:
                    e_number = prop_val
                elif prop_name in ("cas", "cas_number") and prop_lc == "en":
                    cas_numbers.extend(normalize_cas(prop_val))
                elif prop_name == "efsa_evaluation_url" and prop_lc == "en" and prop_val:
                    existing_efsa_url = prop_val
                elif prop_name == "jecfa_evaluation_url" and prop_lc == "en" and prop_val:
                    existing_jecfa_url = prop_val
                elif prop_name == "jecfa_evaluation_date" and prop_lc == "en" and prop_val:
                    existing_jecfa_date = prop_val
                continue

            sm = SYN_LINE_RE.match(line)
            if sm and sm.group(1).lower() == "en":
                for syn in sm.group(2).split(","):
                    cleaned_syn = syn.strip()
                    if cleaned_syn and cleaned_syn not in en_names:
                        en_names.append(cleaned_syn)

        is_wildcard = bool(WILDCARD_CODE_RE.match(primary_name))
        tag_code_match = TAG_E_CODE_RE.match(primary_name)
        exact_ins_raw: str | None = None
        exact_ins_norm: str | None = None
        tag_e_number_mismatch = False

        if not is_wildcard:
            if tag_code_match:
                exact_ins_raw = tag_code_match.group(1)
                exact_ins_norm = normalize_ins(exact_ins_raw)
                if e_number and not WILDCARD_CODE_RE.match(e_number):
                    enum_norm = normalize_ins(e_number)
                    if enum_norm and exact_ins_norm:
                        tag_num = numeric_base_ins(exact_ins_norm)
                        enum_num = numeric_base_ins(enum_norm)
                        enum_has_letter = bool(re.match(r"^\d{3,4}[a-z]", enum_norm))
                        if tag_num != enum_num or (
                            enum_has_letter and parent_ins(exact_ins_norm) != parent_ins(enum_norm)
                        ):
                            tag_e_number_mismatch = True
            elif e_number and not WILDCARD_CODE_RE.match(e_number):
                exact_ins_raw = e_number
                exact_ins_norm = normalize_ins(e_number)

        p_norm = parent_ins(exact_ins_norm or normalize_ins(e_number))
        num_base = numeric_base_ins(exact_ins_norm or normalize_ins(e_number))

        for parent in parents:
            parent_norm = re.sub(r"\s+", " ", parent)
            parent_ids_with_children.add(parent_norm.lower())

        entries.append(
            AdditiveEntry(
                canon_id=canon_id,
                primary_lc=primary_lc,
                primary_name=primary_name,
                parents=parents,
                en_names=en_names,
                e_number=e_number,
                cas_numbers=list(dict.fromkeys(cas_numbers)),
                exact_ins_raw=exact_ins_raw,
                exact_ins_norm=exact_ins_norm,
                parent_ins_norm=p_norm,
                numeric_base_ins_norm=num_base,
                is_wildcard=is_wildcard,
                tag_e_number_mismatch=tag_e_number_mismatch,
                existing_efsa_url=existing_efsa_url,
                existing_jecfa_url=existing_jecfa_url,
                existing_jecfa_date=existing_jecfa_date,
            )
        )

    for entry in entries:
        lookup_key = f"{entry.primary_lc}: {entry.primary_name}".lower()
        alt_key = f"{entry.primary_lc}:{entry.primary_name}".lower()
        if lookup_key in parent_ids_with_children or alt_key in parent_ids_with_children:
            entry.has_taxonomy_children = True

    return entries


def _record_names_set(record: JecfaRecord) -> set[str]:
    """Return all normalized English chemical names and synonyms for a JECFA record."""
    names: set[str] = set()
    for raw in [record.name, *record.synonyms]:
        norm = normalize_name(raw)
        if norm:
            names.add(norm)
    return names


def _additive_names_set(additive: AdditiveEntry) -> set[str]:
    """Return normalized non-code English names for an additive entry."""
    names: set[str] = set()
    for raw in additive.en_names:
        norm = normalize_name(raw)
        if norm:
            names.add(norm)
    return names


def _has_name_overlap(additive: AdditiveEntry, record: JecfaRecord) -> bool:
    """Check whether additive names and JECFA record names share an exact normalized match."""
    add_names = _additive_names_set(additive)
    rec_names = _record_names_set(record)
    if not add_names or not rec_names:
        return False
    if add_names & rec_names:
        return True
    # Allow exact token-multiset match (e.g. "Black iron oxide" vs "IRON OXIDE BLACK")
    # or simple trailing-s plural difference on long names.
    for a_name in add_names:
        a_tokens = sorted(a_name.split())
        for r_name in rec_names:
            if len(a_tokens) >= 2 and a_tokens == sorted(r_name.split()):
                return True
            if len(a_name) >= 5 and len(r_name) >= 5 and (a_name == r_name or a_name + "s" == r_name or r_name + "s" == a_name):
                return True
    return False


def _candidate_summary(record: JecfaRecord, reason: str) -> dict:
    """Build a compact serializable summary of a candidate JECFA record."""
    return {
        "jecfa_id": record.jecfa_id,
        "name": record.name,
        "url": record.url,
        "ins_raw": record.ins_raw,
        "ins_codes_norm": record.ins_codes_norm,
        "cas_numbers": record.cas_numbers,
        "latest_evaluation_year": record.latest_evaluation_year,
        "latest_toxicological_year": record.latest_toxicological_year,
        "specs_only_latest": record.specs_only_latest,
        "match_reason": reason,
    }


def _parent_conflicts_with_child_substance(
    add: AdditiveEntry,
    rec: JecfaRecord,
    children: list[AdditiveEntry],
) -> bool:
    """Return True when a taxonomy parent has distinct child entries and JECFA names one child rather than the parent."""
    if not children:
        return False
    rec_primary = normalize_name(rec.name)
    if not rec_primary:
        return False
    add_names = _additive_names_set(add)
    matching_children: list[AdditiveEntry] = []
    non_matching_children: list[AdditiveEntry] = []
    for child in children:
        child_names = _additive_names_set(child)
        if not child_names:
            continue
        if rec_primary in child_names or any(
            sorted(cn.split()) == sorted(rec_primary.split())
            for cn in child_names
            if len(cn.split()) >= 2
        ):
            matching_children.append(child)
        else:
            non_matching_children.append(child)
    if not matching_children:
        return False
    if rec_primary not in add_names:
        return True
    return bool(non_matching_children)


def match_additives_to_jecfa(
    additives: list[AdditiveEntry],
    records: list[JecfaRecord],
) -> list[dict]:
    """Match additive taxonomy entries against WHO JECFA records conservatively."""
    food_records = [rec for rec in records if rec.is_food_additive]

    by_exact_ins: dict[str, list[JecfaRecord]] = defaultdict(list)
    by_parent_ins: dict[str, list[JecfaRecord]] = defaultdict(list)
    by_numeric_base: dict[str, list[JecfaRecord]] = defaultdict(list)
    by_cas: dict[str, list[JecfaRecord]] = defaultdict(list)
    by_name: dict[str, list[JecfaRecord]] = defaultdict(list)

    for rec in food_records:
        for ins in rec.ins_codes_norm:
            if rec not in by_exact_ins[ins]:
                by_exact_ins[ins].append(rec)
            p_ins = parent_ins(ins)
            if p_ins and rec not in by_parent_ins[p_ins]:
                by_parent_ins[p_ins].append(rec)
            num_ins = numeric_base_ins(ins)
            if num_ins and rec not in by_numeric_base[num_ins]:
                by_numeric_base[num_ins].append(rec)
        for cas in rec.cas_numbers:
            if rec not in by_cas[cas]:
                by_cas[cas].append(rec)
        for nm in _record_names_set(rec):
            if rec not in by_name[nm]:
                by_name[nm].append(rec)

    # Track lettered/roman taxonomy siblings sharing a numeric base (e.g. E960 -> E960a..d),
    # as well as direct taxonomy parent -> children relationships (e.g. E905c -> E905c(i), E905c(ii)).
    taxonomy_bases: dict[str, set[str]] = defaultdict(set)
    children_by_parent: dict[str, list[AdditiveEntry]] = defaultdict(list)
    for add in additives:
        if add.numeric_base_ins_norm and add.exact_ins_norm:
            taxonomy_bases[add.numeric_base_ins_norm].add(add.exact_ins_norm)
        for parent_ref in add.parents:
            norm_parent = re.sub(
                r"^([a-z]{2})\s*:\s*",
                r"\1:",
                parent_ref.strip(),
                flags=re.IGNORECASE,
            ).lower()
            children_by_parent[norm_parent].append(add)

    results: list[dict] = []

    for add in additives:
        if add.is_wildcard:
            results.append({
                "canon_id": add.canon_id,
                "primary_name": add.primary_name,
                "exact_ins_norm": add.exact_ins_norm,
                "status": "skipped_group_wildcard",
                "match_reasons": ["wildcard_group_entry"],
                "selected_jecfa": None,
                "candidates": [],
                "notes": ["Group/wildcard entry is intentionally skipped."],
            })
            continue

        if add.tag_e_number_mismatch:
            results.append({
                "canon_id": add.canon_id,
                "primary_name": add.primary_name,
                "exact_ins_norm": add.exact_ins_norm,
                "status": "ambiguous_tag_enumber_mismatch",
                "match_reasons": ["tag_enumber_mismatch"],
                "selected_jecfa": None,
                "candidates": [],
                "notes": [
                    f"Canonical tag '{add.primary_name}' disagrees with e_number:en '{add.e_number}'; manual review required."
                ],
            })
            continue

        exact_ins_hits = list(by_exact_ins.get(add.exact_ins_norm, [])) if add.exact_ins_norm else []
        cas_hits: list[JecfaRecord] = []
        for cas in add.cas_numbers:
            for rec in by_cas.get(cas, []):
                if rec not in cas_hits:
                    cas_hits.append(rec)

        name_hits: list[JecfaRecord] = []
        for nm in _additive_names_set(add):
            for rec in by_name.get(nm, []):
                if rec not in name_hits:
                    name_hits.append(rec)

        # Collect related JECFA records without cross-contaminating distinct letter suffixes (e.g. 160a vs 160b):
        # 1. Sub-INS children under the exact parent (e.g. 160a -> 160ai; 100 -> 100i, 100ii; 160 -> 160a, 160b).
        # 2. Parent JECFA record if this entry is a lettered/roman variant without its own INS (e.g. 960a -> 960).
        related_ins_hits: list[JecfaRecord] = []
        if add.exact_ins_norm:
            child_pool = (
                by_numeric_base.get(add.exact_ins_norm, [])
                if add.exact_ins_norm == add.numeric_base_ins_norm
                else by_parent_ins.get(add.exact_ins_norm, [])
            )
            for rec in child_pool:
                if rec not in exact_ins_hits and rec not in related_ins_hits:
                    related_ins_hits.append(rec)
            if not exact_ins_hits:
                for parent_code in (add.parent_ins_norm, add.numeric_base_ins_norm):
                    if parent_code and parent_code != add.exact_ins_norm:
                        for rec in by_exact_ins.get(parent_code, []):
                            if rec not in related_ins_hits:
                                related_ins_hits.append(rec)

        notes: list[str] = []
        reasons: list[str] = []
        selected: dict | None = None
        status: str

        if len(exact_ins_hits) == 1:
            rec = exact_ins_hits[0]
            reasons.append("exact_ins")
            if rec in cas_hits:
                reasons.append("cas_match")
            name_ok = _has_name_overlap(add, rec)
            if name_ok:
                reasons.append("name_match")

            add_names = _additive_names_set(add)
            cas_conflict = bool(
                add.cas_numbers
                and rec.cas_numbers
                and not (set(add.cas_numbers) & set(rec.cas_numbers))
            )
            sibling_ins = taxonomy_bases.get(add.numeric_base_ins_norm or "", set())
            has_lettered_siblings = any(
                s != add.exact_ins_norm and LETTER_VARIANT_RE.match(s)
                for s in sibling_ins
            )
            if has_lettered_siblings and add.exact_ins_norm == add.numeric_base_ins_norm:
                notes.append("Taxonomy has lettered variants sharing this numeric code; verify parent mapping.")

            tax_children = children_by_parent.get(add.canon_id.lower(), [])
            child_conflict = _parent_conflicts_with_child_substance(add, rec, tax_children)
            tox_eval = _latest_toxicological_evaluation(rec)

            if add.has_taxonomy_children and (related_ins_hits or child_conflict):
                status = "ambiguous_variant"
                if child_conflict:
                    notes.append(
                        f"Taxonomy parent '{add.canon_id}' has distinct child entries and JECFA '{rec.name}' "
                        f"matches a specific child substance rather than the umbrella parent."
                    )
                else:
                    notes.append(
                        "Taxonomy parent has child sub-entries and JECFA has additional sub-INS records under this base."
                    )
            elif cas_conflict:
                status = "ambiguous_cas_conflict"
                notes.append(
                    f"Exact INS {add.exact_ins_norm} matched JECFA '{rec.name}', "
                    f"but taxonomy CAS {add.cas_numbers} conflicts with JECFA CAS {rec.cas_numbers}."
                )
            elif add_names and not name_ok and rec not in cas_hits:
                status = "ambiguous_name_mismatch"
                notes.append(
                    f"Exact INS {add.exact_ins_norm} matched JECFA '{rec.name}', "
                    f"but English taxonomy names {sorted(add_names)} did not match."
                )
            elif rec.latest_toxicological_year is None:
                status = "ambiguous_specs_only_no_tox"
                notes.append("Matched JECFA record only has non-toxicological/specs-only evaluations; manual review required.")
            elif tox_eval is not None and _has_insufficient_tox_evidence(tox_eval):
                status = "ambiguous_insufficient_tox_evidence"
                notes.append(
                    f"Latest candidate evaluation year ({rec.latest_toxicological_year}) has tox monograph "
                    f"'{tox_eval.tox_monograph}' without an explanatory toxicological/group rationale; manual review required."
                )
            elif not add_names and rec not in cas_hits:
                status = "ambiguous_uncorroborated_ins"
                notes.append(
                    "Taxonomy entry has no English chemical name or CAS to corroborate the INS-only match."
                )
            else:
                status = "exact_verified"
                if rec.specs_only_latest:
                    notes.append(
                        f"Latest JECFA meeting ({rec.latest_evaluation_year}) was non-toxicological/specs-only; "
                        f"using latest toxicological evaluation year ({rec.latest_toxicological_year})."
                    )
                selected = {
                    "jecfa_id": rec.jecfa_id,
                    "name": rec.name,
                    "url": rec.url,
                    "evaluation_year": str(rec.latest_toxicological_year),
                    "latest_meeting_year": str(rec.latest_evaluation_year) if rec.latest_evaluation_year else None,
                    "specs_only_latest": rec.specs_only_latest,
                }
        elif len(exact_ins_hits) > 1:
            status = "ambiguous_multiple_jecfa"
            reasons.append("multiple_exact_ins")
            notes.append(
                f"Multiple JECFA records ({len(exact_ins_hits)}) share INS {add.exact_ins_norm}; manual disambiguation required."
            )
        else:
            # No exact INS match; check variant/parent INS or CAS/name candidates.
            variant_candidates = list(related_ins_hits)
            for rec in name_hits:
                if rec not in variant_candidates and rec.ins_codes_norm and add.parent_ins_norm:
                    if any(parent_ins(c) == add.parent_ins_norm for c in rec.ins_codes_norm):
                        variant_candidates.append(rec)

            if variant_candidates:
                status = "ambiguous_variant"
                reasons.append("base_ins_or_variant")
                notes.append(
                    f"No exact JECFA INS match for '{add.exact_ins_norm or add.primary_name}'; "
                    f"found {len(variant_candidates)} variant/parent candidate(s) under INS {add.parent_ins_norm or add.numeric_base_ins_norm}."
                )
            elif cas_hits and len(cas_hits) == 1:
                rec = cas_hits[0]
                ins_conflict = bool(
                    add.exact_ins_norm
                    and rec.ins_codes_norm
                    and add.exact_ins_norm not in rec.ins_codes_norm
                )
                tax_children = children_by_parent.get(add.canon_id.lower(), [])
                child_conflict = add.has_taxonomy_children and _parent_conflicts_with_child_substance(
                    add, rec, tax_children
                )
                tox_eval = _latest_toxicological_evaluation(rec)
                insufficient_tox = tox_eval is not None and _has_insufficient_tox_evidence(tox_eval)
                if (
                    not ins_conflict
                    and not child_conflict
                    and not insufficient_tox
                    and rec.latest_toxicological_year is not None
                    and _has_name_overlap(add, rec)
                ):
                    status = "exact_verified"
                    reasons.extend(["cas_match", "name_match"])
                    selected = {
                        "jecfa_id": rec.jecfa_id,
                        "name": rec.name,
                        "url": rec.url,
                        "evaluation_year": str(rec.latest_toxicological_year),
                        "latest_meeting_year": str(rec.latest_evaluation_year) if rec.latest_evaluation_year else None,
                        "specs_only_latest": rec.specs_only_latest,
                    }
                else:
                    status = "ambiguous_cas_review"
                    reasons.append("cas_match")
                    if ins_conflict:
                        notes.append(
                            f"Matched by CAS, but additive INS '{add.exact_ins_norm}' conflicts with JECFA INS {rec.ins_codes_norm}."
                        )
                    elif child_conflict:
                        notes.append(
                            f"Matched by CAS, but taxonomy parent '{add.canon_id}' has distinct child entries."
                        )
                    elif insufficient_tox:
                        notes.append(
                            "Matched by CAS, but latest toxicological evaluation lacks an explanatory monograph/rationale."
                        )
                    else:
                        notes.append("Matched by CAS without exact INS; requires manual verification.")
            elif name_hits:
                status = "candidate_name_only"
                reasons.append("name_only")
                notes.append(
                    f"Matched by chemical name/synonym only ({len(name_hits)} candidate(s)); never auto-applied."
                )
            else:
                status = "unmatched"

        all_candidates: list[dict] = []
        seen_ids: set[int] = set()
        for group_reason, group in (
            ("exact_ins", exact_ins_hits),
            ("cas_match", cas_hits),
            ("base_ins_variant", related_ins_hits),
            ("name_match", name_hits),
        ):
            for rec in group:
                if rec.jecfa_id not in seen_ids:
                    seen_ids.add(rec.jecfa_id)
                    all_candidates.append(_candidate_summary(rec, group_reason))

        results.append({
            "canon_id": add.canon_id,
            "primary_name": add.primary_name,
            "exact_ins_norm": add.exact_ins_norm,
            "status": status,
            "match_reasons": reasons,
            "selected_jecfa": selected,
            "candidates": all_candidates,
            "notes": notes,
        })

    # Post-pass: flag when multiple distinct taxonomy entries claim the same JECFA ID.
    claims_by_jecfa_id: dict[int, list[dict]] = defaultdict(list)
    for item in results:
        if item["status"] == "exact_verified" and item["selected_jecfa"]:
            claims_by_jecfa_id[item["selected_jecfa"]["jecfa_id"]].append(item)

    for jecfa_id, claimed_items in claims_by_jecfa_id.items():
        if len(claimed_items) > 1:
            claimed_ids = [it["canon_id"] for it in claimed_items]
            for item in claimed_items:
                item["status"] = "ambiguous_duplicate_target"
                item["selected_jecfa"] = None
                item["notes"].append(
                    f"JECFA record {jecfa_id} was matched by multiple taxonomy entries: {', '.join(claimed_ids)}."
                )

    return results


def build_curation_outputs(
    additives: list[AdditiveEntry],
    records: list[JecfaRecord],
    source_url: str | None = None,
    snapshot_date: str | None = None,
) -> tuple[dict, str]:
    """Run offline matching and format both the JSON payload and Markdown review report."""
    mappings = match_additives_to_jecfa(additives, records)
    counts: dict[str, int] = defaultdict(int)
    for item in mappings:
        counts[item["status"]] += 1

    payload = {
        "schema_version": 1,
        "summary": {
            "source_url": source_url,
            "snapshot_date": snapshot_date,
            "total_additives": len(additives),
            "total_jecfa_records": len(records),
            "status_counts": dict(sorted(counts.items())),
        },
        "mappings": mappings,
    }

    lines = [
        "# JECFA Additives Curation Report",
        "",
        "## Summary",
    ]
    if source_url:
        lines.append(f"- Source URL: {source_url}")
    if snapshot_date:
        lines.append(f"- Snapshot date (UTC): {snapshot_date}")
    lines.extend([
        f"- Total additive taxonomy entries: {len(additives)}",
        f"- Total JECFA snapshot records: {len(records)}",
    ])
    for status_name, count in sorted(counts.items()):
        lines.append(f"- `{status_name}`: {count}")
    lines.append("")

    ambiguous_items = [m for m in mappings if m["status"].startswith("ambiguous_") or m["status"] == "candidate_name_only"]
    lines.append(f"## Items Requiring Human Review ({len(ambiguous_items)})")
    lines.append("")
    if not ambiguous_items:
        lines.append("None.")
    else:
        for item in ambiguous_items:
            cand_desc = ", ".join(
                f"{c['jecfa_id']} ({c['name']}, INS={c['ins_raw'] or 'none'})"
                for c in item["candidates"][:5]
            )
            lines.append(f"- **{item['canon_id']}** [`{item['status']}`]")
            if cand_desc:
                lines.append(f"  - Candidates: {cand_desc}")
            for note in item["notes"]:
                lines.append(f"  - Note: {note}")
    lines.append("")

    exact_items = [m for m in mappings if m["status"] == "exact_verified"]
    lines.append(f"## Exact Verified Matches ({len(exact_items)})")
    lines.append("")
    for item in exact_items:
        sel = item["selected_jecfa"]
        specs_note = " (latest meeting was specs-only)" if sel.get("specs_only_latest") else ""
        lines.append(
            f"- **{item['canon_id']}** -> JECFA {sel['jecfa_id']} (`{sel['name']}`, "
            f"year `{sel['evaluation_year']}`{specs_note}): {sel['url']}"
        )
    lines.append("")

    return payload, "\n".join(lines)


def _cmp_prop_key(key_a: str, key_b: str) -> int:
    """Replicate ``lint_taxonomy.pl`` property key ordering (``cmp_on_language``)."""
    def split_prop(prop_key: str) -> tuple[str, str]:
        if ":" in prop_key:
            prefix, lc = prop_key.rsplit(":", 1)
            return prefix.lower(), lc.lower()
        return prop_key.lower(), ""

    pref_a, lc_a = split_prop(key_a)
    pref_b, lc_b = split_prop(key_b)
    if pref_a != pref_b:
        return -1 if pref_a < pref_b else 1
    if lc_a == lc_b:
        return 0
    for special in ("xx", "en"):
        if lc_a == special:
            return -1
        if lc_b == special:
            return 1
    return -1 if lc_a < lc_b else 1


def _insert_properties_into_block(block_lines: list[str], new_props: dict[str, str]) -> list[str]:
    """Insert or replace JECFA properties in a taxonomy block in ``cmp_on_language`` order."""
    filtered: list[str] = []
    target_prefixes = set(new_props.keys())
    for line in block_lines:
        pm = PROP_LINE_RE.match(line)
        if pm and f"{pm.group(1)}:{pm.group(2)}".lower() in target_prefixes:
            continue
        filtered.append(line)

    # Identify trailing comments after the last non-comment line.
    last_active_idx = -1
    for idx, line in enumerate(filtered):
        if line.strip() and not line.lstrip().startswith("#"):
            last_active_idx = idx

    body = filtered[: last_active_idx + 1]
    tail = filtered[last_active_idx + 1 :]

    # Separate body into leading lines (parents + synonyms) and property lines (preserving comments attached to each prop).
    first_prop_idx = len(body)
    for idx, line in enumerate(body):
        if line.strip() and not line.lstrip().startswith("#") and PROP_LINE_RE.match(line):
            first_prop_idx = idx
            break

    head = body[:first_prop_idx]
    prop_region = body[first_prop_idx:]

    prop_entries: list[tuple[str, list[str]]] = []
    pending_comments: list[str] = []
    for line in prop_region:
        if line.lstrip().startswith("#"):
            pending_comments.append(line)
            continue
        pm = PROP_LINE_RE.match(line)
        if pm:
            key = f"{pm.group(1)}:{pm.group(2)}".lower()
            prop_entries.append((key, [*pending_comments, line]))
            pending_comments = []
        else:
            prop_entries.append(("~unknown", [*pending_comments, line]))
            pending_comments = []
    if pending_comments:
        tail = [*pending_comments, *tail]

    for prop_key in sorted(new_props, key=cmp_to_key(_cmp_prop_key)):
        prop_val = new_props[prop_key]
        new_line = f"{prop_key}: {prop_val}"
        inserted = False
        for idx, (existing_key, _) in enumerate(prop_entries):
            if existing_key != "~unknown" and _cmp_prop_key(prop_key, existing_key) < 0:
                prop_entries.insert(idx, (prop_key, [new_line]))
                inserted = True
                break
        if not inserted:
            prop_entries.append((prop_key, [new_line]))

    result = list(head)
    for _, chunk in prop_entries:
        result.extend(chunk)
    result.extend(tail)
    return result


def apply_reviewed_mappings(
    taxonomy_text: str,
    reviewed_payload: dict,
) -> tuple[str, dict[str, int]]:
    """Apply explicitly approved JECFA mappings to taxonomy text without modifying other entries."""
    approved_by_id: dict[str, dict] = {}
    seen_canon_ids: set[str] = set()
    seen_urls: dict[str, str] = {}
    seen_jecfa_ids: dict[int, str] = {}
    skipped_unapproved = 0

    for item in reviewed_payload.get("mappings", []):
        canon_id = item.get("canon_id")
        if not canon_id or not isinstance(canon_id, str) or not SYN_LINE_RE.match(canon_id):
            raise ValueError(f"Reviewed mapping entry has invalid 'canon_id': {canon_id!r}")
        if canon_id in seen_canon_ids:
            raise ValueError(f"Duplicate canon_id in reviewed mappings: {canon_id}")
        seen_canon_ids.add(canon_id)

        status = item.get("status")
        if status not in APPLICABLE_STATUSES:
            skipped_unapproved += 1
            continue

        sel = item.get("selected_jecfa")
        if not isinstance(sel, dict):
            raise ValueError(f"Approved mapping for {canon_id} is missing 'selected_jecfa'.")

        url = (sel.get("url") or "").strip()
        url_match = JECFA_RECORD_URL_RE.match(url)
        if not url_match:
            raise ValueError(f"Approved mapping for {canon_id} has invalid JECFA URL: {url!r}")

        url_jecfa_id = int(url_match.group(1))
        raw_jecfa_id = sel.get("jecfa_id")
        if raw_jecfa_id is not None and int(raw_jecfa_id) != url_jecfa_id:
            raise ValueError(
                f"Approved mapping for {canon_id} has conflicting jecfa_id {raw_jecfa_id} and URL {url}."
            )

        year = str(sel.get("evaluation_year") or "").strip()
        if not re.match(r"^\d{4}$", year):
            raise ValueError(f"Approved mapping for {canon_id} has invalid evaluation_year: {year!r}")

        if url in seen_urls:
            raise ValueError(
                f"Duplicate JECFA URL {url} assigned to multiple taxonomy entries: {seen_urls[url]}, {canon_id}"
            )
        if url_jecfa_id in seen_jecfa_ids:
            raise ValueError(
                f"Duplicate JECFA ID {url_jecfa_id} assigned to multiple taxonomy entries: "
                f"{seen_jecfa_ids[url_jecfa_id]}, {canon_id}"
            )

        seen_urls[url] = canon_id
        seen_jecfa_ids[url_jecfa_id] = canon_id
        approved_by_id[canon_id] = {"url": url, "year": year}

    normalized_text = taxonomy_text.replace("\r\n", "\n")
    parts = re.split(r"(\n(?:[ \t]*\n)+)", normalized_text)
    updated_parts: list[str] = []
    applied_ids: set[str] = set()
    taxonomy_canon_ids: set[str] = set()

    for idx, part in enumerate(parts):
        if idx % 2 == 1:
            updated_parts.append(part)
            continue

        lines = part.splitlines()
        active_lines = [ln for ln in lines if ln.strip() and not ln.lstrip().startswith("#") and not ln.startswith("<")]
        if not active_lines or active_lines[0].lower().startswith(("synonyms:", "stopwords:")):
            updated_parts.append(part)
            continue

        first_match = SYN_LINE_RE.match(active_lines[0])
        if not first_match:
            updated_parts.append(part)
            continue

        canon_id = f"{first_match.group(1).lower()}:{first_match.group(2).split(',', 1)[0].strip()}"
        if canon_id in taxonomy_canon_ids:
            raise ValueError(f"Duplicate canonical taxonomy entry in taxonomy file: {canon_id}")
        taxonomy_canon_ids.add(canon_id)

        if canon_id not in approved_by_id:
            updated_parts.append(part)
            continue

        mapping = approved_by_id[canon_id]
        new_lines = _insert_properties_into_block(
            lines,
            {
                "jecfa_evaluation_date:en": mapping["year"],
                "jecfa_evaluation_url:en": mapping["url"],
            },
        )
        updated_parts.append("\n".join(new_lines))
        applied_ids.add(canon_id)

    missing_ids = sorted(set(approved_by_id) - applied_ids)
    if missing_ids:
        raise ValueError(f"Approved canon_id(s) not found in taxonomy: {', '.join(missing_ids)}")

    output_text = "".join(updated_parts)
    if normalized_text.endswith("\n") and not output_text.endswith("\n"):
        output_text += "\n"
    return output_text, {"applied": len(applied_ids), "skipped_unapproved": skipped_unapproved}


def _open_who_connection(timeout: int = 20) -> http.client.HTTPSConnection:
    """Open an HTTPS connection to ``apps.who.int`` preferring IPv4 to avoid broken NAT64 IPv6 paths."""
    ssl_ctx = ssl.create_default_context()

    class _IPv4FirstHTTPSConnection(http.client.HTTPSConnection):
        def connect(self) -> None:
            infos = socket.getaddrinfo(self.host, self.port, socket.AF_INET, socket.SOCK_STREAM)
            if not infos:
                infos = socket.getaddrinfo(self.host, self.port, 0, socket.SOCK_STREAM)
            last_exc: Exception | None = None
            for family, socktype, proto, _, sockaddr in infos:
                sock = None
                try:
                    sock = socket.socket(family, socktype, proto)
                    sock.settimeout(self.timeout)
                    sock.connect(sockaddr)
                    self.sock = ssl_ctx.wrap_socket(sock, server_hostname=self.host)
                    return
                except Exception as exc:
                    last_exc = exc
                    if sock is not None:
                        sock.close()
            if last_exc is not None:
                raise last_exc

    return _IPv4FirstHTTPSConnection("apps.who.int", timeout=timeout)


def _get_allowed_roots() -> list[tuple[str, str]]:
    """Return ``(raw_abs_root, canonical_realpath_root)`` pairs for safe CLI file operations."""
    repo_raw = os.path.abspath(str(REPO_ROOT))
    repo_real = os.path.realpath(repo_raw)
    temp_raw = os.path.abspath(tempfile.gettempdir())
    temp_real = os.path.realpath(temp_raw)
    roots = [(repo_raw, repo_real)]
    if os.path.normcase(temp_real) != os.path.normcase(repo_real):
        roots.append((temp_raw, temp_real))
    return roots


def _check_no_symlink_components(abs_candidate: str, raw_root: str, real_root: str, raw_path: Path | str) -> None:
    """Reject any symlink directory/file component below the matching allowed root."""
    norm_abs = os.path.normcase(abs_candidate)
    for base_candidate in (raw_root, real_root):
        norm_base = os.path.normcase(base_candidate)
        base_prefix = norm_base if norm_base.endswith(os.sep) else norm_base + os.sep
        if not norm_abs.startswith(base_prefix):
            continue
        rel_under_base = Path(os.path.relpath(abs_candidate, base_candidate))
        probe = Path(base_candidate)
        for part in rel_under_base.parts:
            probe = probe / part
            if probe.is_symlink():
                raise ValueError(f"Symlink component is not allowed in path: {raw_path!r}")
        return
    raise ValueError(f"Path {raw_path!r} traversed via an unexpected symlink outside {real_root!r}.")


def _resolve_within_allowed_roots(raw_path: Path | str) -> tuple[str, str, str]:
    """Validate traversal/symlinks and resolve ``raw_path`` inside allowed repo/temp directories."""
    raw_str = os.fspath(raw_path)
    if not raw_str or "\x00" in raw_str:
        raise ValueError(f"Invalid empty or NUL-containing path: {raw_path!r}")

    candidate = Path(raw_str)
    if ".." in candidate.parts:
        raise ValueError(f"Path traversal ('..') is not allowed: {raw_path!r}")

    abs_candidate = os.path.abspath(raw_str)
    if Path(abs_candidate).is_symlink():
        raise ValueError(f"Symlink path is not allowed: {raw_path!r}")

    real_candidate = os.path.realpath(abs_candidate)
    norm_real = os.path.normcase(real_candidate)

    matched_pair: tuple[str, str] | None = None
    for raw_root, real_root in _get_allowed_roots():
        norm_root = os.path.normcase(real_root)
        prefix = norm_root if norm_root.endswith(os.sep) else norm_root + os.sep
        if norm_real.startswith(prefix):
            matched_pair = (raw_root, real_root)
            break

    if matched_pair is None:
        raise ValueError(
            f"Path {raw_path!r} (resolved to {real_candidate!r}) escapes allowed repository and temporary directories."
        )

    raw_root, real_root = matched_pair
    _check_no_symlink_components(abs_candidate, raw_root, real_root, raw_path)
    return raw_root, real_root, real_candidate


def _validate_cli_path(
    raw_path: Path | str,
    *,
    must_exist: bool = False,
    is_write: bool = False,
    forbid_taxonomies_dir: bool = False,
    protected_inputs: tuple[Path, ...] = (),
) -> Path:
    """Validate and re-anchor a CLI file path safely within allowed directories."""
    _, real_root, real_candidate = _resolve_within_allowed_roots(raw_path)

    rel_parts = Path(os.path.relpath(real_candidate, real_root)).parts
    if not rel_parts or rel_parts == (".",):
        raise ValueError(f"Path must reference a file, not a directory: {raw_path!r}")
    if ".git" in rel_parts:
        raise ValueError(f"Repository .git metadata paths are not allowed: {raw_path!r}")

    safe_path = Path(real_root).joinpath(*rel_parts)
    if safe_path.is_symlink():
        raise ValueError(f"Resolved target cannot be a symlink: {raw_path!r}")

    if forbid_taxonomies_dir:
        taxonomies_real = os.path.realpath(str(REPO_ROOT / "taxonomies"))
        tax_prefix = os.path.normcase(taxonomies_real if taxonomies_real.endswith(os.sep) else taxonomies_real + os.sep)
        if os.path.normcase(str(safe_path)).startswith(tax_prefix):
            raise ValueError(f"Refusing to write non-taxonomy output into taxonomies directory: {raw_path!r}")

    if is_write:
        norm_dest = os.path.normcase(str(safe_path))
        for inp in protected_inputs:
            if norm_dest == os.path.normcase(os.path.realpath(str(inp))):
                raise ValueError(f"Output path {raw_path!r} cannot overwrite input file {str(inp)!r}.")
        if safe_path.exists() and not safe_path.is_file():
            raise ValueError(f"Output path must not be a directory or special file: {raw_path!r}")

    if must_exist and (not safe_path.exists() or not safe_path.is_file()):
        raise ValueError(f"Input file does not exist or is not a regular file: {raw_path!r}")

    return safe_path


def _safe_read_text(safe_path: Path) -> str:
    """Read UTF-8 text from a validated path using ``O_NOFOLLOW`` when supported by the OS."""
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
    fd = os.open(safe_path, flags)
    with os.fdopen(fd, "r", encoding="utf-8") as handle:
        return handle.read()


def _safe_write_text(safe_path: Path, content: str) -> None:
    """Write UTF-8 text with LF newlines using ``O_NOFOLLOW`` when supported by the OS."""
    safe_path.parent.mkdir(parents=True, exist_ok=True)
    flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC | getattr(os, "O_NOFOLLOW", 0)
    fd = os.open(safe_path, flags, 0o644)
    with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(content)


def _decode_http_body(resp: http.client.HTTPResponse) -> bytes:
    """Read and gunzip-decode an HTTP response body when compressed."""
    raw = resp.read()
    if (resp.getheader("Content-Encoding") or "").lower() == "gzip":
        return gzip.decompress(raw)
    return raw


def _fetch_jecfa_index() -> list[dict]:
    """Fetch the full WHO JECFA chemical index list over HTTPS."""
    idx_conn = _open_who_connection(timeout=45)
    try:
        idx_conn.request(
            "GET",
            "/food-additives-contaminants-jecfa-database/api/ChemicalData/GetBy/fun/-1",
            headers={
                "User-Agent": "OpenFoodFacts-JECFA-Curator/1.0",
                "Accept-Encoding": "gzip",
            },
        )
        idx_resp = idx_conn.getresponse()
        if idx_resp.status >= 400:
            raise RuntimeError(f"HTTP {idx_resp.status} for {JECFA_FUN_ALL_URL}")
        return json.loads(_decode_http_body(idx_resp).decode("utf-8", errors="replace"))
    finally:
        idx_conn.close()


def _load_partial_snapshot(snapshot_path: Path) -> dict[int, dict]:
    """Load cached records from a previously written partial snapshot file."""
    existing_by_id: dict[int, dict] = {}
    if not snapshot_path.exists():
        return existing_by_id
    try:
        prev = json.loads(_safe_read_text(snapshot_path))
        for r in prev.get("records", []):
            existing_by_id[int(r["jecfa_id"])] = r
    except Exception:
        return {}
    return existing_by_id


def _fetch_jecfa_chemical_page(
    jecfa_id: int,
    thread_local: threading.local,
    delay_seconds: float,
) -> dict:
    """Download and parse a single WHO JECFA chemical evaluation page with retries."""
    path = f"/food-additives-contaminants-jecfa-database/Home/Chemical/{jecfa_id}"
    page_url = f"{JECFA_BASE_URL}/Home/Chemical/{jecfa_id}"
    last_err: Exception | None = None
    for attempt in range(4):
        conn = getattr(thread_local, "conn", None)
        if conn is None:
            conn = _open_who_connection(timeout=45)
            thread_local.conn = conn
        try:
            conn.request("GET", path, headers={
                "User-Agent": "OpenFoodFacts-JECFA-Curator/1.0",
                "Accept-Encoding": "gzip",
                "Connection": "keep-alive",
            })
            resp = conn.getresponse()
            body = _decode_http_body(resp)
            if resp.status >= 400:
                raise RuntimeError(f"HTTP {resp.status} for {page_url}")
            page_html = body.decode("utf-8", errors="replace")
            if delay_seconds > 0:
                time.sleep(delay_seconds)
            return asdict(parse_jecfa_chemical_html(jecfa_id, page_html, page_url))
        except Exception as exc:
            last_err = exc
            try:
                conn.close()
            except Exception:
                pass
            thread_local.conn = None
            time.sleep(0.5 * (attempt + 1))
    raise RuntimeError(f"Failed fetching {page_url}: {last_err}")


def _write_snapshot_file(safe_output_path: Path, records_by_id: dict[int, dict]) -> dict:
    """Serialize snapshot records deterministically and write them to ``safe_output_path``."""
    ordered = sorted(records_by_id.values(), key=lambda r: r["jecfa_id"])
    snap = {
        "schema_version": 1,
        "source": JECFA_FUN_ALL_URL,
        "fetched_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "records": ordered,
    }
    _safe_write_text(safe_output_path, json.dumps(snap, indent=2, ensure_ascii=False) + "\n")
    return snap


def fetch_jecfa_snapshot(
    output_path: Path,
    delay_seconds: float = 0.05,
    limit: int | None = None,
    workers: int = 8,
) -> dict:
    """Explicit offline-preparation command to download JECFA records into a JSON snapshot."""
    safe_output_path = _validate_cli_path(output_path, is_write=True, forbid_taxonomies_dir=True)
    index_items = _fetch_jecfa_index()
    if limit is not None:
        index_items = index_items[:limit]

    existing_by_id = _load_partial_snapshot(safe_output_path) if limit is None else {}
    pending_items = [item for item in index_items if int(item["Id"]) not in existing_by_id]
    total = len(index_items)
    if existing_by_id:
        print(f"Resuming with {len(existing_by_id)} cached records; {len(pending_items)} remaining...", flush=True)

    thread_local = threading.local()
    records_by_id = dict(existing_by_id)
    with ThreadPoolExecutor(max_workers=max(1, workers)) as executor:
        futures = {
            executor.submit(_fetch_jecfa_chemical_page, int(item["Id"]), thread_local, delay_seconds): int(item["Id"])
            for item in pending_items
        }
        for future in as_completed(futures):
            rec = future.result()
            records_by_id[int(rec["jecfa_id"])] = rec
            done_total = len(records_by_id)
            if done_total % 50 == 0 or done_total == total:
                print(f"Fetched {done_total}/{total} JECFA records...", flush=True)
                if limit is None:
                    _write_snapshot_file(safe_output_path, records_by_id)

    return _write_snapshot_file(safe_output_path, records_by_id)


def _build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Offline curation tool for JECFA additive evaluations.")
    subparsers = parser.add_subparsers(dest="command", required=True)

    curate_p = subparsers.add_parser("curate", help="Match taxonomy entries against a local JECFA snapshot.")
    curate_p.add_argument("--taxonomy", type=Path, default=DEFAULT_TAXONOMY_PATH)
    curate_p.add_argument("--snapshot", type=Path, required=True, help="Local JECFA JSON snapshot file.")
    curate_p.add_argument("--candidates-out", type=Path, required=True, help="Output JSON candidates path.")
    curate_p.add_argument("--report-out", type=Path, required=True, help="Output Markdown human-review report path.")

    apply_p = subparsers.add_parser("apply", help="Apply an explicitly reviewed mapping JSON to a taxonomy file.")
    apply_p.add_argument("--taxonomy", type=Path, default=DEFAULT_TAXONOMY_PATH)
    apply_p.add_argument("--reviewed", type=Path, required=True, help="Reviewed candidates JSON file.")
    apply_p.add_argument("--output", type=Path, default=None, help="Write updated taxonomy to this path.")
    apply_p.add_argument("--in-place", action="store_true", help="Overwrite --taxonomy in place.")
    apply_p.add_argument("--dry-run", action="store_true", help="Report counts without writing any file.")

    fetch_p = subparsers.add_parser("fetch-snapshot", help="Download a fresh local JECFA snapshot (curator step only).")
    fetch_p.add_argument("--output", type=Path, required=True, help="Destination JSON snapshot path.")
    fetch_p.add_argument("--delay", type=float, default=0.1, help="Delay between requests in seconds.")
    fetch_p.add_argument("--limit", type=int, default=None, help="Optional max records to fetch.")

    return parser


def _run_curate_command(args: argparse.Namespace) -> int:
    """Execute the offline ``curate`` subcommand using validated input and output paths."""
    taxonomy_path = _validate_cli_path(args.taxonomy, must_exist=True)
    snapshot_path = _validate_cli_path(args.snapshot, must_exist=True)
    candidates_out_path = _validate_cli_path(
        args.candidates_out,
        is_write=True,
        forbid_taxonomies_dir=True,
        protected_inputs=(taxonomy_path, snapshot_path),
    )
    report_out_path = _validate_cli_path(
        args.report_out,
        is_write=True,
        forbid_taxonomies_dir=True,
        protected_inputs=(taxonomy_path, snapshot_path, candidates_out_path),
    )

    taxonomy_text = _safe_read_text(taxonomy_path)
    snapshot_data = json.loads(_safe_read_text(snapshot_path))
    additives = parse_additives_taxonomy(taxonomy_text)
    records = [record_from_dict(r) for r in snapshot_data.get("records", [])]
    payload, report = build_curation_outputs(
        additives,
        records,
        source_url=snapshot_data.get("source"),
        snapshot_date=snapshot_data.get("fetched_at"),
    )

    _safe_write_text(candidates_out_path, json.dumps(payload, indent=2, ensure_ascii=False) + "\n")
    _safe_write_text(report_out_path, report)
    return 0


def _run_apply_command(args: argparse.Namespace) -> int:
    """Execute the ``apply`` subcommand with validated paths and explicit mode guards."""
    if args.in_place and args.output is not None:
        raise SystemExit("apply cannot combine --in-place and --output")
    if not args.dry_run and not args.in_place and args.output is None:
        raise SystemExit("apply requires --output <path>, --in-place, or --dry-run")

    taxonomy_path = _validate_cli_path(args.taxonomy, must_exist=True)
    reviewed_path = _validate_cli_path(args.reviewed, must_exist=True)

    dest: Path | None = None
    if not args.dry_run:
        if args.in_place:
            dest = _validate_cli_path(
                args.taxonomy,
                must_exist=True,
                is_write=True,
                protected_inputs=(reviewed_path,),
            )
        else:
            dest = _validate_cli_path(
                args.output,
                is_write=True,
                forbid_taxonomies_dir=True,
                protected_inputs=(taxonomy_path, reviewed_path),
            )
    elif args.output is not None:
        _validate_cli_path(
            args.output,
            is_write=True,
            forbid_taxonomies_dir=True,
            protected_inputs=(taxonomy_path, reviewed_path),
        )

    taxonomy_text = _safe_read_text(taxonomy_path)
    reviewed_payload = json.loads(_safe_read_text(reviewed_path))
    updated_text, stats = apply_reviewed_mappings(taxonomy_text, reviewed_payload)
    if dest is not None:
        _safe_write_text(dest, updated_text)
    print(json.dumps(stats))
    return 0


def main(argv: list[str] | None = None) -> int:
    """CLI entry point for offline JECFA curation."""
    args = _build_arg_parser().parse_args(argv)

    if args.command == "curate":
        return _run_curate_command(args)

    if args.command == "apply":
        return _run_apply_command(args)

    if args.command == "fetch-snapshot":
        safe_output = _validate_cli_path(args.output, is_write=True, forbid_taxonomies_dir=True)
        snapshot = fetch_jecfa_snapshot(safe_output, delay_seconds=args.delay, limit=args.limit)
        print(f"Fetched {len(snapshot['records'])} records to {safe_output}")
        return 0

    return 1


if __name__ == "__main__":
    sys.exit(main())
