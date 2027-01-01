#!/usr/bin/env python3
"""Interactive script to review, delete, or replace bad Crowdin translations.

Supports both:
- openfoodfacts-web HTML translations (e.g. PR #1065: l10n_main -> main)
- smooth-app mobile Flutter (.arb) and iOS (InfoPlist.strings) translations (e.g. PR #8036)

Uses Crowdin API v2 + GitHub CLI (`gh`) or local git with zero external Python dependencies.
Reads CROWDIN_PROJECT_ID (default: openfoodfacts) and CROWDIN_PERSONAL_TOKEN from the
environment or via CLI flags.

Examples:
  # Review all technical regressions for files changed in openfoodfacts-web PR #1065
  python3 scripts/cleanup_crowdin_web_translations.py --pr 1065

  # Include brand-term checks + auto-propose LLM fixes in batches
  python3 scripts/cleanup_crowdin_web_translations.py --pr 1065 --include-brands \\
    --precompute-llm /tmp/crowdin_web_plan.json --batch-size 50

  # Generate a mobile-app cleanup batch from a local smooth-app git repo (develop..l10n_develop)
  python3 scripts/cleanup_crowdin_web_translations.py --mode mobile \\
    --smooth-repo ../smooth-app \\
    --base-ref origin/develop --head-ref origin/l10n_develop \\
    --include-brands --include-app-technical \\
    --precompute-llm /tmp/crowdin_mobile_pr8036_plan.json

  # Apply precomputed plan interactively (Enter -> Enter), resolving Crowdin IDs lazily if needed
  python3 scripts/cleanup_crowdin_web_translations.py --apply-plan /tmp/crowdin_mobile_pr8036_plan.json

  # Filter to one language in dry-run mode
  python3 scripts/cleanup_crowdin_web_translations.py --apply-plan /tmp/crowdin_mobile_pr8036_plan.json --lang th --dry-run
"""

from __future__ import annotations

import argparse
import concurrent.futures
import getpass
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

API_BASE = "https://api.crowdin.com/api/v2"
PAGE_LIMIT = 500

BRAND_TERMS = [
    "Open Food Facts",
    "Open Beauty Facts",
    "Open Pet Food Facts",
    "Open Products Facts",
    "Open Prices",
    "Green-Score",
    "Nutri-Score",
    "Eco-Score",
    "NOVA",
]

# Mobile-specific protected terms (includes "Open Food Facts Labs" so "Labs" isn't translated)
MOBILE_BRAND_TERMS = [
    "Open Food Facts Labs",
    *BRAND_TERMS,
]

# Reverse of languages_mapping in openfoodfacts-web/crowdin.yml
WEB_LOCALE_TO_CROWDIN = {
    "pt_BR": "pt-BR",
    "pt_PT": "pt-PT",
    "zh_CN": "zh-CN",
    "zh_HK": "zh-HK",
    "zh_TW": "zh-TW",
    "en_GB": "en-GB",
    "en_AU": "en-AU",
    "nl_BE": "nl-BE",
    "nl_NL": "nl-NL",
    "sr_CS": "sr-CS",
    "sr_RS": "sr",
    "kmr_TR": "ku",
}

# Reverse of languages_mapping in smooth-app/crowdin.yml + Crowdin multi-segment IDs
MOBILE_LOCALE_TO_CROWDIN = {
    "bo": "bo-BT",
    "br": "br-FR",
    "es": "es-ES",
    "ga": "ga-IE",
    "gu": "gu-IN",
    "hy": "hy-AM",
    "la": "la-LA",
    "ml": "ml-IN",
    "ne": "ne-NP",
    "nn": "nn-NO",
    "pa": "pa-IN",
    "pt": "pt-PT",
    "pt_BR": "pt-BR",
    "rm": "rm-CH",
    "si": "si-LK",
    "sv": "sv-SE",
    "tt": "tt-RU",
    "ur": "ur-IN",
    "zh": "zh-TW",
    "zh_CN": "zh-CN",
}

# Crowdin commit-message language name -> Crowdin languageId (handles colliding locales in smooth-app/crowdin.yml)
CROWDIN_NAME_TO_ID = {
    "English, Australia": "en-AU",
    "English, United Kingdom": "en-GB",
    "English": "en",
    "Chinese Traditional, Hong Kong": "zh-HK",
    "Chinese Traditional": "zh-TW",
    "Chinese Simplified": "zh-CN",
    "Dutch, Belgium": "nl-BE",
    "Dutch": "nl",
    "Portuguese, Brazilian": "pt-BR",
    "Portuguese": "pt-PT",
    "Serbian (Cyrillic)": "sr",
    "Serbian (Latin)": "sr-CS",
    "Montenegrin (Cyrillic)": "sr",
}

# Pure URL keys in smooth-app ARB files (validate_translations.py + *_share_link)
MOBILE_PURE_URL_KEYS = {
    "donate_url",
    "tiktok_link",
    "instagram_link",
    "twitter_link",
    "mastodon_link",
    "bsky_link",
    "guide_nova_share_link",
    "guide_open_food_facts_share_link",
    "guide_open_beauty_facts_share_link",
    "guide_open_pet_food_facts_share_link",
    "guide_open_products_facts_share_link",
    "guide_open_prices_share_link",
}

# Keys verified by packages/smooth_app/test/plural_translation_test.dart to contain {count}
MOBILE_PLURAL_COUNT_KEYS = {
    "plural_ago_minutes",
    "plural_ago_hours",
    "plural_ago_days",
    "plural_ago_weeks",
    "plural_ago_months",
    "plural_compare_x_products",
    "user_list_length",
}

# Source strings consisting purely of protected brand names / grades (never translate)
MOBILE_BRAND_ONLY_SOURCES = {
    "Open Food Facts",
    "Open Food Facts Labs",
    "Green-Score A",
    "Green-Score B",
    "Green-Score C",
    "Green-Score D",
    "Green-Score E",
    "Nutri-Score A",
    "Nutri-Score B",
    "Nutri-Score C",
    "Nutri-Score D",
    "Nutri-Score E",
    "Nutri-Score, NOVA…",
    "Nutri-Score, NOVA...",
}

MOBILE_SISTER_DOMAINS = (
    "openbeautyfacts.org",
    "openpetfoodfacts.org",
    "openproductsfacts.org",
)
MOBILE_ALL_OFF_DOMAINS = ("openfoodfacts.org", *MOBILE_SISTER_DOMAINS)


class CrowdinClient:
    """Minimal Crowdin API v2 client using urllib."""

    def __init__(self, project_id: str, token: str, dry_run: bool = False) -> None:
        self.token = token
        self.dry_run = dry_run
        self._project_identifier: str | None = None if project_id.isdigit() else project_id
        self.project_id = self._resolve_project_id(project_id)
        self._target_languages: list[str] | None = None
        self._target_languages_info: list[dict[str, Any]] | None = None
        self._files_cache: list[dict[str, Any]] | None = None

    def _load_project_meta(self) -> None:
        resp = self._request("GET", f"/projects/{self.project_id}")
        data = resp.get("data", {})
        if self._project_identifier is None:
            self._project_identifier = data.get("identifier") or self.project_id
        self._target_languages = data.get("targetLanguageIds", [])
        self._target_languages_info = data.get("targetLanguages", [])

    def project_identifier(self) -> str:
        if self._project_identifier is None:
            self._load_project_meta()
        return self._project_identifier or self.project_id

    def target_languages(self) -> list[str]:
        if self._target_languages is None:
            self._load_project_meta()
        return self._target_languages or []

    def target_languages_info(self) -> list[dict[str, Any]]:
        if self._target_languages_info is None:
            self._load_project_meta()
        return self._target_languages_info or []

    def resolve_language_id(self, lang: str, lang_name: str | None = None) -> str:
        if lang_name:
            for info in self.target_languages_info():
                if (info.get("name") or "").lower() == lang_name.lower() and info.get("id"):
                    return str(info["id"])
        targets = self.target_languages()
        if lang in targets:
            return lang
        for t in targets:
            if t.lower() == lang.lower():
                return t
        prefix_matches = [t for t in targets if t.split("-")[0].lower() == lang.lower()]
        if len(prefix_matches) == 1:
            return prefix_matches[0]
        return lang

    def _resolve_project_id(self, project_id: str) -> str:
        if project_id.isdigit():
            return project_id
        for proj in self._paginate("/projects"):
            if proj.get("identifier") == project_id:
                return str(proj["id"])
        raise RuntimeError(f"Could not resolve Crowdin project identifier '{project_id}'")

    def _request(
        self,
        method: str,
        path: str,
        params: dict[str, Any] | None = None,
        body: dict[str, Any] | None = None,
    ) -> Any:
        url = f"{API_BASE}{path}"
        if params:
            query = urllib.parse.urlencode({k: v for k, v in params.items() if v is not None})
            if query:
                url = f"{url}?{query}"

        data = json.dumps(body).encode("utf-8") if body is not None else None
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Accept": "application/json",
            "User-Agent": "OpenFoodFacts-Web-Crowdin-Cleanup/1.0",
        }
        if data is not None:
            headers["Content-Type"] = "application/json"

        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                raw = resp.read().decode("utf-8")
                return json.loads(raw) if raw else None
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")
            raise RuntimeError(f"Crowdin API {method} {path} failed ({exc.code}): {err_body}") from exc

    def _paginate(self, path: str, params: dict[str, Any] | None = None) -> list[dict[str, Any]]:
        items: list[dict[str, Any]] = []
        offset = 0
        base_params = dict(params or {})
        while True:
            page_params = {**base_params, "limit": PAGE_LIMIT, "offset": offset}
            resp = self._request("GET", path, params=page_params)
            batch = [entry["data"] for entry in resp.get("data", [])]
            items.extend(batch)
            if len(batch) < PAGE_LIMIT:
                break
            offset += PAGE_LIMIT
        return items

    def list_files(self) -> list[dict[str, Any]]:
        if self._files_cache is None:
            self._files_cache = self._paginate(f"/projects/{self.project_id}/files")
        return self._files_cache

    def find_file_id(self, en_rel_path: str) -> int | None:
        """Find Crowdin fileId for a source path (openfoodfacts-web or smooth-app)."""
        norm = en_rel_path.lstrip("/")
        suffix = f"/{norm}"
        basename = os.path.basename(norm)
        is_mobile = norm.startswith("packages/smooth_app/") or basename in ("app_en.arb", "InfoPlist.strings")
        files = self.list_files()

        # 1. Exact repo-scoped suffix match
        repo_hint = "smooth-app" if is_mobile else "openfoodfacts-web"
        for f in files:
            path = f.get("path") or ""
            if repo_hint in path and path.endswith(suffix):
                return int(f["id"])

        # 2. Any suffix match
        for f in files:
            path = f.get("path") or ""
            if path.endswith(suffix):
                return int(f["id"])

        # 3. Mobile basename fallback (Crowdin may store smooth-app under /develop/packages/smooth_app/... or /smooth-app/...)
        if is_mobile:
            for f in files:
                path = f.get("path") or ""
                if (path.endswith(f"/{basename}") or f.get("name") == basename) and (
                    "smooth" in path.lower() or "l10n" in path.lower() or "runner" in path.lower()
                ):
                    return int(f["id"])
            for f in files:
                path = f.get("path") or ""
                if path.endswith(f"/{basename}") or f.get("name") == basename:
                    return int(f["id"])
        return None

    def find_web_file_id(self, en_rel_path: str) -> int | None:
        """Alias for find_file_id (backwards compatible)."""
        return self.find_file_id(en_rel_path)

    def list_strings(self, file_id: int) -> dict[int, dict[str, Any]]:
        rows = self._paginate(f"/projects/{self.project_id}/strings", params={"fileId": file_id})
        return {row["id"]: row for row in rows}

    def list_language_translations(
        self, language_id: str, file_id: int | None = None, string_ids: str | None = None
    ) -> list[dict[str, Any]]:
        params: dict[str, Any] = {}
        if file_id is not None:
            params["fileId"] = file_id
        if string_ids:
            params["stringIds"] = string_ids
        return self._paginate(
            f"/projects/{self.project_id}/languages/{language_id}/translations",
            params=params or None,
        )

    def add_translation(self, string_id: int, language_id: str, text: str) -> dict[str, Any] | None:
        if self.dry_run:
            print(f"  [dry-run] Would POST translation for stringId={string_id} ({language_id})")
            return None
        resp = self._request(
            "POST",
            f"/projects/{self.project_id}/translations",
            body={"stringId": string_id, "languageId": language_id, "text": text},
        )
        return resp.get("data") if resp else None

    def delete_translation(self, translation_id: int) -> None:
        if self.dry_run:
            print(f"  [dry-run] Would DELETE translationId={translation_id}")
            return
        self._request("DELETE", f"/projects/{self.project_id}/translations/{translation_id}")


def validate_web_string(
    source_text: str,
    translated_text: str,
    lang: str,
    include_brands: bool = False,
) -> list[str]:
    """Check an openfoodfacts-web HTML segment translation against AGENTS.md quality rules."""
    issues: list[str] = []
    if not translated_text:
        return issues

    # 1. Template variables & <<site_name>> brackets
    site_re = re.compile(r"<<<+site_name>>>+|<<site_name>>|<site_name>")
    if sorted(site_re.findall(source_text)) != sorted(site_re.findall(translated_text)):
        issues.append(
            f"Site variable mismatch: expected {site_re.findall(source_text)}, found {site_re.findall(translated_text)}"
        )

    var_re = re.compile(r"\{[^}]+\}|%\([^)]+\)s|<NAME>|<USERID>|<tag>|<SITE>")
    if sorted(var_re.findall(source_text)) != sorted(var_re.findall(translated_text)):
        issues.append(
            f"Template variable mismatch: expected {var_re.findall(source_text)}, found {var_re.findall(translated_text)}"
        )

    # 2. HTML tag parity & nesting
    clean_src = site_re.sub("", var_re.sub("", source_text))
    clean_tr = site_re.sub("", var_re.sub("", translated_text))

    malformed = re.findall(r"</\s+[a-zA-Z0-9]+[^>]*>", clean_tr)
    if malformed:
        issues.append(f"Malformed HTML closing tag: {malformed}")

    def parse_tags(text: str) -> list[tuple[str, str]]:
        tags: list[tuple[str, str]] = []
        for m in re.finditer(r"</?([a-zA-Z][a-zA-Z0-9]*)\b[^>]*>", text):
            full = m.group(0)
            name = m.group(1).lower()
            if name in ("br", "hr", "img") or full.rstrip().endswith("/>"):
                tags.append(("void", name))
            elif full.startswith("</"):
                tags.append(("close", name))
            else:
                tags.append(("open", name))
        return tags

    src_tags = parse_tags(clean_src)
    tr_tags = parse_tags(clean_tr)

    stack: list[str] = []
    for kind, name in tr_tags:
        if kind == "void":
            continue
        if kind == "open":
            stack.append(name)
        elif not stack:
            issues.append(f"Stray closing </{name}> with no matching open tag")
            break
        elif stack[-1] == name:
            stack.pop()
        else:
            issues.append(f"Mismatched HTML nesting: expected </{stack[-1]}>, found </{name}>")
            break
    else:
        if stack:
            issues.append(f"Unclosed HTML tags: {stack}")

    src_core = sorted(n for k, n in src_tags if k != "void")
    tr_core = sorted(n for k, n in tr_tags if k != "void")
    if src_core != tr_core:
        issues.append(f"HTML tag mismatch: expected {src_core}, found {tr_core}")

    # 3. Unlocalized world.openfoodfacts.org URLs
    url_locale = "zh" if lang.lower() in ("zh-hk", "zh-tw") else lang.split("-")[0].lower()
    src_urls = re.findall(r'https?://[^\s\"\'>]+', source_text)
    if any((urllib.parse.urlparse(u).hostname or "").lower() == "world.openfoodfacts.org" for u in src_urls):
        tr_urls = re.findall(r'https?://[^\s\"\'>]+', translated_text)
        if any((urllib.parse.urlparse(u).hostname or "").lower() == "world.openfoodfacts.org" for u in tr_urls):
            issues.append(f"URL not localized (expected {url_locale}.openfoodfacts.org)")

    # 4. Brand terms
    if include_brands:
        for brand in BRAND_TERMS:
            if brand in source_text and brand not in translated_text:
                issues.append(f"Brand term '{brand}' should not be translated")

    return issues


def propose_fix(reasons: list[str], source_text: str, current_text: str, lang: str) -> str | None:
    candidate = current_text
    url_locale = "zh" if lang.lower() in ("zh-hk", "zh-tw") else lang.split("-")[0].lower()

    candidate = re.sub(r"<<<+site_name>>>+", "<<site_name>>", candidate)
    if "<<site_name>>" not in source_text and "<site_name>" not in source_text:
        candidate = candidate.replace("<<site_name>>", "Open Food Facts").replace("<site_name>", "Open Food Facts")
    elif "<<site_name>>" in source_text:
        candidate = re.sub(r"(?<!<)<site_name>(?!>)", "<<site_name>>", candidate)

    candidate = re.sub(r"</\s+([a-zA-Z0-9]+)>", r"</\1>", candidate)
    candidate = candidate.replace("</а>", "</a>")

    if any("URL not localized" in r for r in reasons):
        candidate = candidate.replace("world.openfoodfacts.org", f"{url_locale}.openfoodfacts.org")

    return candidate if candidate != current_text else None


def _norm_ws(text: str) -> str:
    """Normalize whitespace (including NBSP / U+202F) to single ASCII spaces."""
    return re.sub(r"\s+", " ", text).strip()


def mobile_url_locale(lang: str) -> str:
    """Return lowercase 2/3-letter subdomain prefix for smooth-app URLs (e.g. pt_BR -> pt, zh-CN -> zh)."""
    base = re.split(r"[-_]", lang.strip())[0].lower()
    return base


def extract_arb_placeholders(text: str) -> set[str]:
    """Extract real placeholder variable names from a Flutter ARB string (simple & ICU plural/select)."""
    phs: set[str] = set()
    depth = 0
    i = 0
    n = len(text)
    icu_kw_re = re.compile(r"(?:zero|one|two|few|many|other|=\d+)\s*$")
    while i < n:
        ch = text[i]
        if ch == "{":
            if depth == 0:
                m = re.match(r"\{([a-zA-Z_][a-zA-Z0-9_]*)\s*([,}])", text[i:])
                if m:
                    phs.add(m.group(1))
            else:
                m = re.match(r"\{([a-zA-Z_][a-zA-Z0-9_]*)\}", text[i:])
                if m:
                    before = text[:i].rstrip()
                    if not icu_kw_re.search(before):
                        phs.add(m.group(1))
            depth += 1
        elif ch == "}":
            depth = max(0, depth - 1)
        i += 1
    return phs


def validate_mobile_string(
    key: str,
    source_text: str,
    translated_text: str,
    lang: str,
    en_meta: dict[str, Any] | None = None,
    prev_text: str | None = None,
    include_brands: bool = True,
) -> list[str]:
    """Validate a smooth-app (.arb / InfoPlist.strings) translation against AGENTS.md & CI tests."""
    issues: list[str] = []
    base_lang = mobile_url_locale(lang)
    is_english = base_lang == "en"
    norm_src = _norm_ws(source_text)
    norm_tr = _norm_ws(translated_text)

    # 1. Empty translation for non-empty source
    if not translated_text.strip() and source_text.strip():
        issues.append("Empty translation for non-empty source string")
        return issues

    # 2. Leaked MT / API error strings
    low_tr = translated_text.lower()
    if "incorrect api key" in low_tr or "platform.openai.com" in low_tr:
        issues.append("Leaked API/MT error string in translation")

    # 3. app_name must always be 'Open Food Facts' (validate_translations.py)
    if key == "app_name" and norm_tr != "Open Food Facts":
        issues.append(f"app_name must not be translated (expected 'Open Food Facts', found '{translated_text}')")

    # 4. Stray HTML / tag parity (catches Crowdin UI </span> leak in app_en.arb / en-AU)
    src_tags = re.findall(r"</?[a-zA-Z][a-zA-Z0-9]*\b[^>]*>", source_text)
    tr_tags = re.findall(r"</?[a-zA-Z][a-zA-Z0-9]*\b[^>]*>", translated_text)
    if sorted(src_tags) != sorted(tr_tags):
        issues.append(f"HTML tag mismatch: expected {src_tags}, found {tr_tags}")

    # 5. Balanced braces & empty one {} plural branch (translation-plural-check.yml)
    if translated_text.count("{") != translated_text.count("}"):
        issues.append(
            f"Unbalanced braces: {translated_text.count('{')} '{{' vs {translated_text.count('}')} '}}'"
        )
    if re.search(r"\bone\s*\{\s*\}", translated_text):
        issues.append("Empty 'one {}' plural branch (breaks translation-plural-check.yml)")

    # 6. Broken English plural 'one {plural}' branch injected in Crowdin (e.g. en-AU)
    if (
        is_english
        and ",plural," in source_text.replace(" ", "")
        and re.search(r"\bone\s*\{", translated_text)
        and not re.search(r"\bone\s*\{", source_text)
    ):
        issues.append("Spurious English 'one {...}' plural branch injected in Crowdin")

    # 7. ARB placeholder parity (advanced_translation_check.py + check_localization_signatures.dart)
    src_phs = extract_arb_placeholders(source_text)
    if isinstance(en_meta, dict) and isinstance(en_meta.get("placeholders"), dict):
        src_phs |= set(en_meta["placeholders"].keys())
    tr_phs = extract_arb_placeholders(translated_text)
    missing_phs = sorted(src_phs - tr_phs)
    extra_phs = sorted(tr_phs - src_phs)
    if missing_phs or extra_phs:
        parts = []
        if missing_phs:
            parts.append(f"missing {missing_phs}")
        if extra_phs:
            parts.append(f"extra/translated {extra_phs}")
        issues.append(f"Placeholder mismatch: {', '.join(parts)}")

    # 8. plural_translation_test.dart: critical plural keys must include {count} in 'other' branch
    if key in MOBILE_PLURAL_COUNT_KEYS and "other{" in source_text.replace(" ", ""):
        other_m = re.search(r"\bother\s*\{((?:[^{}]|\{[^{}]*\})*)\}", translated_text)
        if not other_m or "{count}" not in other_m.group(1):
            issues.append("Plural 'other' branch missing '{count}' placeholder (fails plural_translation_test.dart)")

    # 9. URL validation (validate_translations.py + AGENTS.md)
    url_re = re.compile(r'https?://[^\s<>"{}|\\^`\[\]]+')
    if key in MOBILE_PURE_URL_KEYS or (source_text.startswith(("http://", "https://")) and " " not in source_text):
        if not re.match(r"^https?://[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}(?:/[^\s]*)?$", translated_text.strip()):
            issues.append(f"Invalid or corrupted URL in URL key '{key}'")

    for src_u in url_re.findall(source_text):
        src_u_clean = re.sub(r"[.,;!?]+$", "", src_u)
        src_parsed = urllib.parse.urlparse(src_u_clean)
        src_host = (src_parsed.hostname or "").lower()
        src_path = src_parsed.path or ""

        if "prices.openfoodfacts.org" in src_host:
            if src_u_clean not in translated_text:
                issues.append(f"Open Prices URL must never be translated (expected '{src_u_clean}')")
        elif any(src_host.endswith(d) for d in MOBILE_ALL_OFF_DOMAINS):
            if src_host.startswith(("world.", "world-en.")):
                base_dom = src_host.split(".", 1)[1]
                expected_host = f"world-{base_lang}.{base_dom}" if not is_english else src_host
                tr_urls = url_re.findall(translated_text)
                if not tr_urls:
                    issues.append(f"Missing localized URL (expected https://{expected_host}{src_path})")
                else:
                    tr_u_clean = re.sub(r"[.,;!?]+$", "", tr_urls[0])
                    tr_parsed = urllib.parse.urlparse(tr_u_clean)
                    tr_host = (tr_parsed.hostname or "").lower()
                    if not is_english and tr_host != expected_host:
                        issues.append(f"URL host mismatch (expected '{expected_host}', found '{tr_host}')")
                    if base_dom in MOBILE_SISTER_DOMAINS and src_path and tr_parsed.path != src_path:
                        issues.append(
                            f"Translated sister-site URL path may 404 (expected '{src_path}', found '{tr_parsed.path}')"
                        )

    # 10. Brand-term preservation (AGENTS.md + validate_translations.py across ALL keys)
    if include_brands and not source_text.startswith("{"):
        matched_longer: list[str] = []
        for brand in MOBILE_BRAND_TERMS:
            if brand in norm_src and brand not in norm_tr:
                # Avoid double-reporting 'Open Food Facts' when 'Open Food Facts Labs' already flagged
                if any(brand in longer for longer in matched_longer):
                    continue
                issues.append(f"Brand term '{brand}' should not be translated")
                matched_longer.append(brand)

    # 11. Reverted-to-English regression compared to base branch (e.g. develop -> l10n_develop)
    if (
        prev_text is not None
        and not is_english
        and prev_text.strip()
        and prev_text != source_text
        and translated_text == source_text
        and norm_src not in MOBILE_BRAND_ONLY_SOURCES
        and key != "app_name"
        and key not in MOBILE_PURE_URL_KEYS
    ):
        prev_issues = validate_mobile_string(
            key, source_text, prev_text, lang, en_meta=en_meta, prev_text=None, include_brands=include_brands
        )
        if not prev_issues:
            issues.append("Reverted to English (was translated on base branch)")

    return issues


def propose_mobile_fix(
    key: str,
    reasons: list[str],
    source_text: str,
    current_text: str,
    lang: str,
    en_meta: dict[str, Any] | None = None,
    prev_text: str | None = None,
    include_brands: bool = True,
) -> str | None:
    """Propose a deterministic fix for mobile (.arb / InfoPlist.strings) regressions."""
    base_lang = mobile_url_locale(lang)
    norm_src = _norm_ws(source_text)

    # 1. If base branch had a valid, clean native translation (or English source for English/brand-only) that fixes the issue, restore it!
    if (
        prev_text
        and prev_text != current_text
        and (prev_text != source_text or base_lang == "en" or norm_src in MOBILE_BRAND_ONLY_SOURCES)
    ):
        prev_issues = validate_mobile_string(
            key, source_text, prev_text, lang, en_meta=en_meta, prev_text=None, include_brands=include_brands
        )
        if not prev_issues:
            return prev_text

    # 2. app_name is always 'Open Food Facts'
    if key == "app_name":
        return "Open Food Facts"

    # 3. Pure brand-only labels (Green-Score A..E, Nutri-Score A..E, Open Food Facts Labs, Nutri-Score, NOVA…)
    if norm_src in MOBILE_BRAND_ONLY_SOURCES:
        return source_text

    # 4. Stray </span> or broken English plural in en-AU
    if base_lang == "en" and ("</span>" in current_text or any("plural 'one'" in r for r in reasons)):
        return source_text

    # 5. Pure URL keys (deterministic localized URL or exact Open Prices URL)
    if key in MOBILE_PURE_URL_KEYS or (source_text.startswith(("http://", "https://")) and " " not in source_text):
        if "prices.openfoodfacts.org" in source_text:
            return source_text
        m = re.match(r"^(https?://)(world(?:-en)?\.)([a-z]+facts\.org)(/.*)?$", source_text.strip())
        if m:
            scheme, _, dom, path = m.groups()
            host = f"world-{base_lang}.{dom}" if base_lang != "en" else f"world.{dom}"
            return f"{scheme}{host}{path or ''}"

    # 6. Simple spacing/concatenation typo for OpenFoodFacts -> Open Food Facts
    candidate = current_text
    if "Open Food Facts" in norm_src and "OpenFoodFacts" in candidate:
        candidate = candidate.replace("OpenFoodFacts", "Open Food Facts")
    if "</span>" in candidate and "</span>" not in source_text:
        candidate = candidate.replace("</span>", "")

    if candidate != current_text:
        cand_issues = validate_mobile_string(
            key, source_text, candidate, lang, en_meta=en_meta, prev_text=None, include_brands=include_brands
        )
        if not cand_issues:
            return candidate

    return None


def _call_llm_raw(prompt: str, llm_cmd: str | None = None, timeout: int = 120) -> str | None:
    if llm_cmd:
        res = subprocess.run(llm_cmd, input=prompt, text=True, shell=True, capture_output=True)
        if res.returncode == 0 and res.stdout.strip():
            return res.stdout.strip()
        return None

    gemini_key = os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")
    if gemini_key:
        url = (
            "https://generativelanguage.googleapis.com/v1beta/models/"
            f"gemini-2.5-flash:generateContent?key={urllib.parse.quote(gemini_key)}"
        )
        body = json.dumps({"contents": [{"parts": [{"text": prompt}]}]}).encode("utf-8")
        req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"}, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                return data["candidates"][0]["content"]["parts"][0]["text"].strip()
        except Exception as exc:  # noqa: BLE001
            print(f"  Gemini API error: {exc}", file=sys.stderr)
            return None

    agy_bin = shutil.which("agy")
    if agy_bin:
        try:
            res = subprocess.run(
                [
                    agy_bin,
                    "--output-format",
                    "text",
                    "--disable-slash-commands",
                    "--effort",
                    "low",
                    "--print-timeout",
                    f"{timeout}s",
                    f"--print={prompt}",
                ],
                stdin=subprocess.DEVNULL,
                text=True,
                capture_output=True,
                timeout=timeout + 10,
            )
            if res.returncode == 0 and res.stdout.strip():
                return res.stdout.strip()
        except subprocess.TimeoutExpired:
            print(f"  agy CLI timed out after {timeout + 10}s.", file=sys.stderr)

    gemini_bin = shutil.which("gemini")
    if gemini_bin:
        try:
            res = subprocess.run(
                [gemini_bin, "-p", prompt, "-o", "text"],
                stdin=subprocess.DEVNULL,
                text=True,
                capture_output=True,
                timeout=timeout + 10,
            )
            if res.returncode == 0 and res.stdout.strip():
                return res.stdout.strip()
        except subprocess.TimeoutExpired:
            print(f"  gemini CLI timed out after {timeout + 10}s.", file=sys.stderr)
    return None


def _is_mobile_item(item_or_path: dict[str, Any] | str) -> bool:
    path = item_or_path.get("file_path", "") if isinstance(item_or_path, dict) else item_or_path
    return path.endswith((".arb", ".strings")) or "packages/smooth_app/" in path


def ask_llm_fix(
    language_id: str,
    src_text: str,
    current_text: str,
    reasons: list[str] | None = None,
    llm_cmd: str | None = None,
    is_mobile: bool = False,
) -> str | None:
    issues_block = "\n".join(f"- {r}" for r in (reasons or ["Fix translation"]))
    base_lang = mobile_url_locale(language_id)
    if is_mobile:
        prompt = (
            f"You are an i18n QA expert for the Open Food Facts Flutter mobile app (smooth-app).\n"
            f"Fix the following '{language_id}' ARB translation while keeping the existing "
            f"target-language wording and grammar natural (do NOT revert to English).\n\n"
            f"Rules (from packages/smooth_app/lib/l10n/AGENTS.md):\n"
            f"- Never translate brand names: Open Food Facts, Open Food Facts Labs, Open Beauty Facts, "
            f"Open Pet Food Facts, Open Products Facts, Open Prices, Green-Score, Nutri-Score, Eco-Score, NOVA.\n"
            f"- Keep exact parity with Source for all Flutter ARB placeholders ({{count}}, {{email}}, {{user}}, ICU plural/select syntax) and Markdown (**bold**).\n"
            f"- Never include stray HTML tags like </span>.\n"
            f"- Localize world.openfoodfacts.org / world-en.open*facts.org to world-{base_lang}.open*facts.org (never translate sister-site paths like /discover).\n"
            f"- Never translate or modify prices.openfoodfacts.org URLs.\n"
            f"- Return ONLY the fixed translation string, with no quotes or commentary.\n\n"
            f"Issues:\n{issues_block}\n\nSource (en):\n{src_text}\n\nCurrent ({language_id}):\n{current_text}\n"
        )
    else:
        prompt = (
            f"You are an i18n QA expert for Open Food Facts.\n"
            f"Fix the following '{language_id}' HTML translation while keeping the existing "
            f"target-language wording and grammar natural (do NOT revert to English).\n\n"
            f"Rules:\n"
            f"- Never translate brand names: Open Food Facts, Open Beauty Facts, "
            f"Open Pet Food Facts, Open Products Facts, Open Prices, Green-Score, Nutri-Score, Eco-Score, NOVA.\n"
            f"- Keep exact parity with Source for all HTML tags and placeholders.\n"
            f"- Localize world.openfoodfacts.org to {base_lang}.openfoodfacts.org.\n"
            f"- Return ONLY the fixed translation string.\n\n"
            f"Issues:\n{issues_block}\n\nSource (en):\n{src_text}\n\nCurrent ({language_id}):\n{current_text}\n"
        )
    raw = _call_llm_raw(prompt, llm_cmd=llm_cmd, timeout=30)
    return raw.splitlines()[-1].strip() if raw else None


def ask_llm_batch(batch: list[tuple[int, dict[str, Any]]], llm_cmd: str | None = None) -> dict[int, str]:
    is_mobile = any(_is_mobile_item(item) for _, item in batch)
    payload = [
        {
            "id": idx,
            "lang": item["crowdin_lang"],
            **({"key": item["identifier"]} if item.get("identifier") else {}),
            "issues": item["reasons"],
            "source": item["source"],
            "current": item["current"],
        }
        for idx, item in batch
    ]
    if is_mobile:
        prompt = (
            "You are an i18n QA expert for the Open Food Facts Flutter mobile app (smooth-app).\n"
            "Fix every item in the JSON array below while keeping each target language's "
            "existing wording and grammar natural (do NOT revert to English).\n"
            "Rules (packages/smooth_app/lib/l10n/AGENTS.md): preserve brand names "
            "(Open Food Facts, Open Food Facts Labs, Open Beauty Facts, Open Pet Food Facts, "
            "Open Products Facts, Open Prices, Green-Score, Nutri-Score, Eco-Score, NOVA), "
            "preserve exact ARB/ICU placeholders ({count}, {email}, {user}, etc.), remove stray HTML like </span>, "
            "localize world-en.open*facts.org to world-<lang>.open*facts.org without translating /discover, "
            "and keep prices.openfoodfacts.org URLs unchanged.\n"
            "Return ONLY a valid JSON object mapping stringified id -> fixed translation string.\n\n"
            f"{json.dumps(payload, ensure_ascii=False)}"
        )
    else:
        prompt = (
            "You are an i18n QA expert for Open Food Facts.\n"
            "Fix every item in the JSON array below while keeping each target language's "
            "existing wording and grammar natural (do NOT revert to English).\n"
            "Rules: preserve brand names (Open Food Facts, Open Beauty Facts, Open Pet Food Facts, "
            "Open Products Facts, Open Prices, Green-Score, Nutri-Score, Eco-Score, NOVA), "
            "preserve HTML tags/placeholders, localize world.openfoodfacts.org to <lang>.openfoodfacts.org.\n"
            "Return ONLY a valid JSON object mapping stringified id -> fixed translation string.\n\n"
            f"{json.dumps(payload, ensure_ascii=False)}"
        )
    raw = _call_llm_raw(prompt, llm_cmd=llm_cmd, timeout=180)
    if not raw:
        return {}
    cleaned = re.sub(r"^```(?:json)?\s*|\s*```$", "", raw.strip(), flags=re.DOTALL)
    m = re.search(r"\{.*\}", cleaned, flags=re.DOTALL)
    if not m:
        return {}
    try:
        parsed = json.loads(m.group(0))
        return {int(k): str(v) for k, v in parsed.items() if isinstance(v, str) and v.strip()}
    except (json.JSONDecodeError, ValueError):
        return {}


def get_pr_changed_files(repo: str, pr_number: int, mode: str = "auto") -> list[str]:
    """Fetch changed l10n files from a GitHub PR using gh CLI."""
    gh_bin = shutil.which("gh")
    if not gh_bin:
        raise RuntimeError("GitHub CLI ('gh') is required for --pr mode.")
    res = subprocess.run(
        [gh_bin, "pr", "view", str(pr_number), "--repo", repo, "--json", "files"],
        text=True,
        capture_output=True,
        check=True,
    )
    data = json.loads(res.stdout)
    paths = [f["path"] for f in data.get("files", [])]
    if mode == "mobile" or (mode == "auto" and "smooth-app" in repo):
        return [
            p for p in paths
            if p.startswith("packages/smooth_app/lib/l10n/app_") and p.endswith(".arb")
            or p.startswith("packages/smooth_app/ios/Runner/") and p.endswith("InfoPlist.strings")
        ]
    return [p for p in paths if p.startswith("lang/")]


def load_state(state_path: Path) -> dict[str, str]:
    if not state_path.exists():
        return {}
    try:
        with open(state_path, encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def save_state(state_path: Path, state: dict[str, str]) -> None:
    state_path.parent.mkdir(parents=True, exist_ok=True)
    with open(state_path, "w", encoding="utf-8") as f:
        json.dump(state, f, ensure_ascii=False, indent=2)


def print_diff_box(before: str, after: str) -> None:
    print("\n  --- Before / After ---")
    print(f"  BEFORE: {before}")
    print(f"  AFTER : {after}")
    print("  ----------------------")


def interactive_item(
    client: CrowdinClient,
    idx: int,
    total: int,
    language_id: str,
    string_id: int,
    tr_id: int | None,
    username: str,
    file_path: str,
    file_id: int | None,
    src_text: str,
    current_text: str,
    proposed_text: str | None,
    reasons: list[str],
    identifier: str | None = None,
    llm_cmd: str | None = None,
    auto_yes: bool = False,
) -> str:
    slug = client.project_identifier()
    is_mobile = _is_mobile_item(file_path)
    print("=" * 72)
    print(f"[{idx}/{total}] lang={language_id} | file={file_path} | stringId={string_id} | translationId={tr_id} | user={username}")
    if identifier:
        print(f"Key   : {identifier}")
    if file_id is not None:
        print(f"URL   : https://translate.openfoodfacts.org/editor/{slug}/{file_id}/en-{language_id.lower()}#{string_id}")
    for r in reasons:
        print(f"Issue : {r}")
    print(f"Source: {src_text}")
    print(f"Before: {current_text}")
    if proposed_text is not None:
        print(f"After : {proposed_text}  (proposed)")

    if auto_yes:
        if proposed_text is None:
            print("  [auto-yes] No proposed fix — skipping.")
            return "skipped"
        new_text = proposed_text
        print_diff_box(current_text, new_text)
        try:
            print(f"  -> Adding new translation to Crowdin ({language_id}, stringId={string_id})...", flush=True)
            try:
                created = client.add_translation(string_id, language_id, new_text)
                if created and created.get("id"):
                    print(f"  -> Created translationId={created['id']}", flush=True)
            except RuntimeError as exc:
                if "Duplicate translation" in str(exc):
                    print("  -> Target translation already exists in Crowdin; removing the bad one.", flush=True)
                else:
                    raise
            if tr_id is not None:
                print(f"  -> Deleting old translationId={tr_id}...", flush=True)
                client.delete_translation(tr_id)
                print(f"  -> Deleted translationId={tr_id}", flush=True)
            print("  Replaced.", flush=True)
            return "replaced"
        except RuntimeError as exc:
            print(f"  Error: {exc}", file=sys.stderr)
            return "skipped"

    while True:
        if proposed_text is not None:
            prompt = "\nAction: [A]ccept proposed, [l]lm fix, [e]dit manually, [d]elete, [s]kip, [q]uit > "
        else:
            prompt = "\nAction: [l]lm fix, [r]eplace, [d]elete, [S]kip, [q]uit > "

        choice = input(prompt).strip().lower()
        if choice in ("q", "quit"):
            return "quit"
        if choice in ("s", "skip") or (choice == "" and proposed_text is None):
            return "skipped"

        if choice in ("l", "llm"):
            print("  -> Asking LLM for fix...", flush=True)
            llm_suggestion = ask_llm_fix(
                language_id, src_text, current_text, reasons, llm_cmd=llm_cmd, is_mobile=is_mobile
            )
            if llm_suggestion:
                proposed_text = llm_suggestion
                print(f"  After : {proposed_text}  (LLM)")
            continue

        if choice in ("d", "delete"):
            if tr_id is None:
                print("  No existing translationId in Crowdin to delete.")
                continue
            confirm = input("  Confirm DELETE (no replacement)? [y/N] > ").strip().lower()
            if confirm == "y":
                try:
                    client.delete_translation(tr_id)
                    print("  Deleted.")
                    return "deleted"
                except RuntimeError as exc:
                    print(f"  Error: {exc}", file=sys.stderr)
                    return "skipped"
            continue

        if choice in ("a", "accept", "") and proposed_text is not None:
            new_text = proposed_text
        elif (choice in ("e", "edit") and proposed_text is not None) or (
            choice in ("r", "replace") and proposed_text is None
        ):
            new_text = input("  Enter new translation (empty to cancel) > ")
            if not new_text:
                print("  Cancelled.")
                continue
        else:
            print("  Invalid choice.")
            continue

        print_diff_box(current_text, new_text)
        confirm = input("  Apply this replacement? [Y/a/n] > ").strip().lower()
        if confirm not in ("", "y", "yes", "a"):
            print("  Cancelled.")
            continue

        try:
            print(f"  -> Adding new translation to Crowdin ({language_id}, stringId={string_id})...", flush=True)
            try:
                created = client.add_translation(string_id, language_id, new_text)
                if created and created.get("id"):
                    print(f"  -> Created translationId={created['id']}", flush=True)
            except RuntimeError as exc:
                if "Duplicate translation" in str(exc):
                    print("  -> Target translation already exists in Crowdin; removing the bad one.", flush=True)
                else:
                    raise
            if tr_id is not None:
                print(f"  -> Deleting old translationId={tr_id}...", flush=True)
                client.delete_translation(tr_id)
                print(f"  -> Deleted translationId={tr_id}", flush=True)
            print("  Replaced.", flush=True)
            return "replaced"
        except RuntimeError as exc:
            print(f"  Error: {exc}", file=sys.stderr)
            return "skipped"


def _detect_git_crowdin_lang_name(repo_path: Path, base_ref: str, head_ref: str, rel_path: str) -> str | None:
    """Read Crowdin bot's latest commit message for rel_path to get the exact Crowdin language name."""
    res = subprocess.run(
        ["git", "-C", str(repo_path), "log", "-n", "1", "--format=%s", f"{base_ref}..{head_ref}", "--", rel_path],
        text=True,
        capture_output=True,
    )
    if res.returncode != 0 or not res.stdout.strip():
        return None
    m = re.match(r"New translations .+ \((.+)\)$", res.stdout.strip())
    return m.group(1) if m else None


def _parse_infoplist_strings(text: str) -> dict[str, str]:
    """Parse key = "value"; lines from an iOS InfoPlist.strings file."""
    entries: dict[str, str] = {}
    for m in re.finditer(r'^\s*"?([A-Za-z0-9_.-]+)"?\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', text, flags=re.MULTILINE):
        entries[m.group(1)] = m.group(2).replace('\\"', '"').replace("\\n", "\n")
    return entries


def collect_mobile_git_findings(
    repo_path: Path,
    base_ref: str = "origin/develop",
    head_ref: str = "origin/l10n_develop",
    include_brands: bool = True,
    include_app_technical: bool = False,
    filter_lang: str | None = None,
) -> list[dict[str, Any]]:
    """Collect smooth-app regressions from git refs (base_ref -> head_ref) without modifying working tree."""
    findings: list[dict[str, Any]] = []
    seen: set[tuple[str, str, str]] = set()
    en_arb_rel = "packages/smooth_app/lib/l10n/app_en.arb"
    en_plist_rel = "packages/smooth_app/ios/Runner/en.lproj/InfoPlist.strings"

    with tempfile.TemporaryDirectory(prefix="smooth_l10n_") as tmp:
        base_dir = Path(tmp) / "base"
        head_dir = Path(tmp) / "head"
        base_dir.mkdir()
        head_dir.mkdir()
        paths_to_extract = ["packages/smooth_app/lib/l10n", "packages/smooth_app/ios/Runner"]
        for ref, dest in ((base_ref, base_dir), (head_ref, head_dir)):
            arch = subprocess.run(
                ["git", "-C", str(repo_path), "archive", ref, *paths_to_extract],
                check=True,
                stdout=subprocess.PIPE,
            )
            subprocess.run(["tar", "-x", "-C", str(dest)], input=arch.stdout, check=True)

        base_l10n = base_dir / "packages/smooth_app/lib/l10n"
        head_l10n = head_dir / "packages/smooth_app/lib/l10n"
        en_base: dict[str, Any] = json.loads((base_l10n / "app_en.arb").read_text(encoding="utf-8"))

        # 1. Check all ARB files changed in base_ref..head_ref (+ optional app-wide technical checks)
        for head_file in sorted(head_l10n.glob("app_*.arb")):
            rel_path = f"packages/smooth_app/lib/l10n/{head_file.name}"
            locale = head_file.stem.replace("app_", "")
            head_data: dict[str, Any] = json.loads(head_file.read_text(encoding="utf-8"))
            base_file = base_l10n / head_file.name
            base_data: dict[str, Any] = json.loads(base_file.read_text(encoding="utf-8")) if base_file.exists() else {}

            lang_name = _detect_git_crowdin_lang_name(repo_path, base_ref, head_ref, rel_path)
            if lang_name and lang_name in CROWDIN_NAME_TO_ID:
                crowdin_lang = CROWDIN_NAME_TO_ID[lang_name]
            else:
                crowdin_lang = MOBILE_LOCALE_TO_CROWDIN.get(locale, locale)

            if filter_lang and crowdin_lang.lower() != filter_lang.lower() and locale.lower() != filter_lang.lower():
                continue

            for key, new_val in head_data.items():
                if key.startswith("@") or not isinstance(new_val, str):
                    continue
                src_val = en_base.get(key)
                if not isinstance(src_val, str):
                    continue
                en_meta = en_base.get(f"@{key}") if isinstance(en_base.get(f"@{key}"), dict) else None
                old_val = base_data.get(key) if isinstance(base_data.get(key), str) else None
                is_pr_change = old_val != new_val

                if not is_pr_change and not include_app_technical:
                    continue
                if head_file.name == "app_en.arb" and not is_pr_change:
                    continue

                check_brands = include_brands if is_pr_change else False
                reasons = validate_mobile_string(
                    key=key,
                    source_text=src_val,
                    translated_text=new_val,
                    lang=crowdin_lang,
                    en_meta=en_meta,
                    prev_text=old_val if is_pr_change else None,
                    include_brands=check_brands,
                )
                if not reasons:
                    continue

                dedup_key = (en_arb_rel, crowdin_lang, key)
                if dedup_key in seen:
                    continue
                seen.add(dedup_key)

                proposed = propose_mobile_fix(
                    key=key,
                    reasons=reasons,
                    source_text=src_val,
                    current_text=new_val,
                    lang=crowdin_lang,
                    en_meta=en_meta,
                    prev_text=old_val if is_pr_change else None,
                    include_brands=check_brands,
                )
                entry: dict[str, Any] = {
                    "file_path": rel_path,
                    "en_rel": en_arb_rel,
                    "identifier": key,
                    "file_id": None,
                    "crowdin_lang": crowdin_lang,
                    "string_id": None,
                    "translation_id": None,
                    "username": "unknown",
                    "source": src_val,
                    "current": new_val,
                    "reasons": reasons,
                    "scope": "pr_regression" if is_pr_change else "app_technical",
                }
                if lang_name:
                    entry["crowdin_lang_name"] = lang_name
                if proposed is not None:
                    entry["proposed"] = proposed
                findings.append(entry)

        # 2. Check iOS InfoPlist.strings changes in base_ref..head_ref
        base_ios = base_dir / "packages/smooth_app/ios/Runner"
        head_ios = head_dir / "packages/smooth_app/ios/Runner"
        en_plist_file = base_ios / "en.lproj/InfoPlist.strings"
        if en_plist_file.exists():
            en_plist = _parse_infoplist_strings(en_plist_file.read_text(encoding="utf-8"))
            for head_plist in sorted(head_ios.glob("*.lproj/InfoPlist.strings")):
                lproj = head_plist.parent.name
                if lproj in ("en.lproj", "Base.lproj"):
                    continue
                rel_path = f"packages/smooth_app/ios/Runner/{lproj}/InfoPlist.strings"
                locale = lproj.removesuffix(".lproj")
                head_entries = _parse_infoplist_strings(head_plist.read_text(encoding="utf-8"))
                base_plist = base_ios / lproj / "InfoPlist.strings"
                base_entries = _parse_infoplist_strings(base_plist.read_text(encoding="utf-8")) if base_plist.exists() else {}

                lang_name = _detect_git_crowdin_lang_name(repo_path, base_ref, head_ref, rel_path)
                if lang_name and lang_name in CROWDIN_NAME_TO_ID:
                    crowdin_lang = CROWDIN_NAME_TO_ID[lang_name]
                else:
                    crowdin_lang = MOBILE_LOCALE_TO_CROWDIN.get(locale, locale)

                if filter_lang and crowdin_lang.lower() != filter_lang.lower() and locale.lower() != filter_lang.lower():
                    continue

                for key, new_val in head_entries.items():
                    src_val = en_plist.get(key)
                    if not src_val:
                        continue
                    old_val = base_entries.get(key)
                    if old_val == new_val:
                        continue
                    reasons = validate_mobile_string(
                        key=key,
                        source_text=src_val,
                        translated_text=new_val,
                        lang=crowdin_lang,
                        prev_text=old_val,
                        include_brands=include_brands,
                    )
                    if not reasons:
                        continue
                    proposed = propose_mobile_fix(
                        key=key,
                        reasons=reasons,
                        source_text=src_val,
                        current_text=new_val,
                        lang=crowdin_lang,
                        prev_text=old_val,
                        include_brands=include_brands,
                    )
                    entry = {
                        "file_path": rel_path,
                        "en_rel": en_plist_rel,
                        "identifier": key,
                        "file_id": None,
                        "crowdin_lang": crowdin_lang,
                        "string_id": None,
                        "translation_id": None,
                        "username": "unknown",
                        "source": src_val,
                        "current": new_val,
                        "reasons": reasons,
                        "scope": "pr_regression",
                    }
                    if lang_name:
                        entry["crowdin_lang_name"] = lang_name
                    if proposed is not None:
                        entry["proposed"] = proposed
                    findings.append(entry)

    return findings


def resolve_plan_items(client: CrowdinClient, items: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Lazily resolve Crowdin file_id, string_id, translation_id, and live current text for key-addressed plan items."""
    needs_resolution = any(item.get("string_id") is None or item.get("file_id") is None for item in items)
    if not needs_resolution:
        return items

    print(f"Resolving Crowdin IDs for {len(items)} plan item(s)...")
    file_id_cache: dict[str, int | None] = {}
    strings_by_file: dict[int, dict[int, dict[str, Any]]] = {}
    ident_map_by_file: dict[int, dict[str, int]] = {}
    text_map_by_file: dict[int, dict[str, int]] = {}

    preliminary: list[dict[str, Any]] = []
    # Group string IDs per (crowdin_lang, file_id) for targeted translation fetches
    needed_trs: dict[tuple[str, int], list[int]] = {}
    targets = set(client.target_languages())

    for item in items:
        entry = dict(item)
        lang = client.resolve_language_id(entry["crowdin_lang"], lang_name=entry.get("crowdin_lang_name"))
        if lang not in targets:
            print(f"  Skipping ({entry['crowdin_lang']} / {entry.get('identifier')}): language '{lang}' not in Crowdin project.", file=sys.stderr)
            continue
        entry["crowdin_lang"] = lang

        fid = entry.get("file_id")
        if fid is None:
            en_rel = entry.get("en_rel") or ""
            if en_rel not in file_id_cache:
                file_id_cache[en_rel] = client.find_file_id(en_rel)
            fid = file_id_cache[en_rel]
            if fid is None:
                print(f"  Skipping ({lang} / {entry.get('identifier')}): file '{en_rel}' not found in Crowdin.", file=sys.stderr)
                continue
            entry["file_id"] = fid

        sid = entry.get("string_id")
        if sid is None:
            if fid not in strings_by_file:
                print(f"  Fetching source strings for Crowdin fileId={fid} ({entry.get('en_rel')})...")
                smap = client.list_strings(fid)
                strings_by_file[fid] = smap
                imap: dict[str, int] = {}
                tmap: dict[str, int] = {}
                for k_sid, sdata in smap.items():
                    if sdata.get("identifier"):
                        imap[str(sdata["identifier"])] = k_sid
                    if isinstance(sdata.get("text"), str):
                        tmap[sdata["text"]] = k_sid
                ident_map_by_file[fid] = imap
                text_map_by_file[fid] = tmap
            ident = entry.get("identifier")
            if ident and ident in ident_map_by_file[fid]:
                sid = ident_map_by_file[fid][ident]
            elif entry.get("source") in text_map_by_file[fid]:
                sid = text_map_by_file[fid][entry["source"]]
            if sid is None:
                print(f"  Skipping ({lang} / {ident}): stringId not found in Crowdin fileId={fid}.", file=sys.stderr)
                continue
            entry["string_id"] = sid

        if entry.get("translation_id") is None:
            needed_trs.setdefault((lang, fid), []).append(sid)
        preliminary.append(entry)

    # Fetch live translations per (lang, file_id) in chunks of 100 stringIds
    live_tr_map: dict[tuple[str, int], dict[str, Any]] = {}
    if needed_trs:
        print(f"  Fetching live Crowdin translations across {len(needed_trs)} (language, file) group(s)...")
        for (lang, fid), sids in needed_trs.items():
            uniq_sids = sorted(set(sids))
            for i in range(0, len(uniq_sids), 100):
                chunk = uniq_sids[i : i + 100]
                try:
                    trs = client.list_language_translations(
                        lang, file_id=fid, string_ids=",".join(str(s) for s in chunk)
                    )
                    for tr in trs:
                        live_tr_map[(lang, tr["stringId"])] = tr
                except RuntimeError as exc:
                    print(f"  Warning: could not fetch translations for {lang} (fileId={fid}): {exc}", file=sys.stderr)

    resolved: list[dict[str, Any]] = []
    already_fixed = 0
    for entry in preliminary:
        key = (entry["crowdin_lang"], entry["string_id"])
        if key in live_tr_map:
            tr = live_tr_map[key]
            live_text = tr.get("text")
            if isinstance(live_text, str):
                if entry.get("proposed") is not None and live_text == entry["proposed"]:
                    already_fixed += 1
                    continue
                entry["current"] = live_text
            entry["translation_id"] = tr.get("translationId") or tr.get("id")
            entry["username"] = (tr.get("user") or {}).get("username", "unknown")
        elif entry.get("translation_id") is None:
            entry["username"] = "(untranslated in Crowdin)"
        resolved.append(entry)

    if already_fixed:
        print(f"  Skipped {already_fixed} item(s) already fixed on Crowdin.")
    return resolved


def collect_web_findings(
    client: CrowdinClient,
    changed_paths: list[str],
    include_brands: bool = False,
    filter_lang: str | None = None,
) -> list[dict[str, Any]]:
    """Query Crowdin for each changed (file, lang) in openfoodfacts-web and validate segments."""
    targets = set(client.target_languages())
    # Group by (en_rel_path, crowdin_lang)
    pairs: list[tuple[str, str, str]] = []
    for path in changed_paths:
        parts = path.split("/", 2)
        if len(parts) < 3 or parts[0] != "lang":
            continue
        raw_locale, rel_subpath = parts[1], parts[2]
        if raw_locale == "en":
            continue
        mapped = WEB_LOCALE_TO_CROWDIN.get(raw_locale, raw_locale)
        lang = client.resolve_language_id(mapped)
        if filter_lang and lang.lower() != client.resolve_language_id(filter_lang).lower():
            continue
        if lang not in targets:
            continue
        en_rel = f"lang/en/{rel_subpath}"
        pairs.append((path, en_rel, lang))

    file_id_cache: dict[str, int | None] = {}
    strings_cache: dict[int, dict[int, dict[str, Any]]] = {}
    findings: list[dict[str, Any]] = []

    print(f"Checking {len(pairs)} changed (file, language) pair(s) against Crowdin...")
    for path, en_rel, lang in pairs:
        if en_rel not in file_id_cache:
            file_id_cache[en_rel] = client.find_web_file_id(en_rel)
        fid = file_id_cache[en_rel]
        if fid is None:
            print(f"  Skipping {path}: '{en_rel}' not found in Crowdin.", file=sys.stderr)
            continue

        if fid not in strings_cache:
            strings_cache[fid] = client.list_strings(fid)
        strings_by_id = strings_cache[fid]

        try:
            trs = client.list_language_translations(lang, file_id=fid)
        except RuntimeError as exc:
            print(f"  Skipping {path} ({lang}): {exc}", file=sys.stderr)
            continue

        for tr in trs:
            sid = tr["stringId"]
            current_text = tr.get("text")
            if not isinstance(current_text, str):
                continue
            src = strings_by_id.get(sid, {})
            src_text = src.get("text")
            if not isinstance(src_text, str):
                continue
            reasons = validate_web_string(src_text, current_text, lang, include_brands=include_brands)
            if reasons:
                findings.append({
                    "file_path": path,
                    "en_rel": en_rel,
                    "file_id": fid,
                    "crowdin_lang": lang,
                    "string_id": sid,
                    "translation_id": tr.get("translationId") or tr.get("id"),
                    "username": (tr.get("user") or {}).get("username", "unknown"),
                    "source": src_text,
                    "current": current_text,
                    "reasons": reasons,
                })
    return findings


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Interactively clean up Crowdin translations for openfoodfacts-web and smooth-app."
    )
    parser.add_argument(
        "--mode",
        choices=("auto", "web", "mobile"),
        default="auto",
        help="Validation mode: web (HTML), mobile (smooth-app ARB/InfoPlist), or auto (default).",
    )
    parser.add_argument("--pr", type=int, default=1065, help="PR number (default: 1065 for web, e.g. 8036 for smooth-app).")
    parser.add_argument("--repo", default="openfoodfacts/openfoodfacts-web", help="GitHub repo (default: openfoodfacts/openfoodfacts-web).")
    parser.add_argument(
        "--smooth-repo",
        help="Local path to smooth-app git clone for offline PR diff analysis (e.g. ../smooth-app).",
    )
    parser.add_argument("--base-ref", default="origin/develop", help="Base git ref for --smooth-repo mode (default: origin/develop).")
    parser.add_argument("--head-ref", default="origin/l10n_develop", help="Head git ref for --smooth-repo mode (default: origin/l10n_develop).")
    parser.add_argument(
        "--include-app-technical",
        action="store_true",
        help="In --mode mobile --smooth-repo, also include app-wide technical bugs (broken URLs, empty strings, placeholder bugs).",
    )
    parser.add_argument("--lang", help="Filter to a single Crowdin language ID (e.g. fr, es-ES, ar, th, zh-HK).")
    parser.add_argument("--include-brands", action="store_true", help="Also check brand-term preservation.")
    parser.add_argument("--project-id", default=os.environ.get("CROWDIN_PROJECT_ID", "openfoodfacts"))
    parser.add_argument("--token", default=os.environ.get("CROWDIN_PERSONAL_TOKEN"))
    parser.add_argument("--apply-plan", help="Apply a precomputed JSON plan interactively.")
    parser.add_argument("--precompute-llm", metavar="PLAN_JSON", help="Bulk precompute fixes into a JSON plan.")
    parser.add_argument("--no-llm", action="store_true", help="Skip LLM calls during --precompute-llm (deterministic fixes only).")
    parser.add_argument("--batch-size", type=int, default=50, help="Items per LLM prompt (default: 50; 0=all).")
    parser.add_argument("--workers", type=int, default=4, help="Parallel workers for --precompute-llm.")
    parser.add_argument("--llm", action="store_true", help="Auto-query LLM when no deterministic fix exists.")
    parser.add_argument("--llm-cmd", help="Custom LLM shell command reading prompt on stdin.")
    parser.add_argument("--dry-run", action="store_true", help="Preview without modifying Crowdin.")
    parser.add_argument("-y", "--yes", action="store_true", help="Fast-track: auto-accept and apply every item with a proposed fix.")
    parser.add_argument("--state-file", default=os.path.expanduser("~/.crowdin_web_cleanup_state.json"))
    parser.add_argument("--reset-state", action="store_true")
    parser.add_argument("--include-skipped", action="store_true")
    return parser.parse_args()


def _state_key(item: dict[str, Any]) -> str:
    if item.get("string_id") is not None:
        return f"{item['crowdin_lang']}:{item['string_id']}"
    return f"{item['crowdin_lang']}:{item.get('identifier') or item.get('source', '')}"


def main() -> int:
    args = parse_args()
    effective_mode = args.mode
    if effective_mode == "auto":
        if args.smooth_repo or "smooth-app" in args.repo:
            effective_mode = "mobile"
        else:
            effective_mode = "web"

    state_path = Path(args.state_file)
    if args.reset_state and state_path.exists():
        state_path.unlink()
    state = load_state(state_path)

    # Offline --precompute-llm in mobile --smooth-repo mode does not require a Crowdin token
    offline_mobile_precompute = bool(args.precompute_llm and effective_mode == "mobile" and args.smooth_repo)
    client: CrowdinClient | None = None
    if not offline_mobile_precompute:
        token = args.token or getpass.getpass("Crowdin Personal Token: ").strip()
        if not token:
            print("Error: CROWDIN_PERSONAL_TOKEN is required.", file=sys.stderr)
            return 1
        client = CrowdinClient(project_id=args.project_id, token=token, dry_run=args.dry_run)

    if args.apply_plan:
        assert client is not None
        with open(args.apply_plan, encoding="utf-8") as f:
            findings = json.load(f)
        if args.lang:
            target = client.resolve_language_id(args.lang).lower()
            findings = [
                x for x in findings
                if x["crowdin_lang"].lower() in (target, args.lang.lower())
            ]
        findings = resolve_plan_items(client, findings)
    elif effective_mode == "mobile" and args.smooth_repo:
        findings = collect_mobile_git_findings(
            repo_path=Path(args.smooth_repo),
            base_ref=args.base_ref,
            head_ref=args.head_ref,
            include_brands=args.include_brands,
            include_app_technical=args.include_app_technical,
            filter_lang=args.lang,
        )
        print(f"Collected {len(findings)} mobile regression(s) from {args.base_ref}..{args.head_ref}.")
        if client is not None and not args.precompute_llm:
            findings = resolve_plan_items(client, findings)
    else:
        assert client is not None
        changed = get_pr_changed_files(args.repo, args.pr, mode=effective_mode)
        print(f"Found {len(changed)} changed l10n file(s) in {args.repo}#{args.pr}.")
        findings = collect_web_findings(
            client,
            changed,
            include_brands=args.include_brands,
            filter_lang=args.lang,
        )

    pending = [
        item for item in findings
        if state.get(_state_key(item)) not in ("replaced", "deleted")
        and not (state.get(_state_key(item)) == "skipped" and not args.include_skipped)
    ]

    if args.precompute_llm:
        out = Path(args.precompute_llm)
        results: list[dict[str, Any] | None] = [None] * len(pending)
        llm_needed: list[tuple[int, dict[str, Any]]] = []
        for idx, item in enumerate(pending):
            prop = item.get("proposed")
            if prop is None:
                if _is_mobile_item(item):
                    prop = propose_mobile_fix(
                        key=item.get("identifier", ""),
                        reasons=item["reasons"],
                        source_text=item["source"],
                        current_text=item["current"],
                        lang=item["crowdin_lang"],
                        include_brands=args.include_brands,
                    )
                else:
                    prop = propose_fix(item["reasons"], item["source"], item["current"], item["crowdin_lang"])
            if prop is not None:
                results[idx] = {**item, "proposed": prop}
            else:
                llm_needed.append((idx, item))
        print(
            f"Precomputing {len(pending)} item(s): {len(pending) - len(llm_needed)} deterministic, "
            f"{len(llm_needed)} needing LLM..."
        )
        if llm_needed and not args.no_llm:
            chunk_len = len(llm_needed) if args.batch_size <= 0 else args.batch_size
            chunks = [llm_needed[i : i + chunk_len] for i in range(0, len(llm_needed), chunk_len)]
            with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
                for fut in concurrent.futures.as_completed([pool.submit(ask_llm_batch, ch, args.llm_cmd) for ch in chunks]):
                    fixes = fut.result()
                    for idx, item in llm_needed:
                        if idx in fixes:
                            results[idx] = {**item, "proposed": fixes[idx]}
        for idx, item in llm_needed:
            if results[idx] is None:
                results[idx] = {**item, "proposed": None}
        out.parent.mkdir(parents=True, exist_ok=True)
        with open(out, "w", encoding="utf-8") as f:
            json.dump([r for r in results if r is not None], f, ensure_ascii=False, indent=2)
        print(f"Saved plan to {out}. Apply with: python3 {sys.argv[0]} --apply-plan {out}")
        return 0

    assert client is not None
    if not pending:
        print("No remaining issues to review!")
        return 0

    print(f"\nFound {len(pending)} issue(s) to review.\n")
    stats = {"replaced": 0, "deleted": 0, "skipped": 0}
    for idx, item in enumerate(pending, start=1):
        is_mobile = _is_mobile_item(item)
        proposed = item.get("proposed")
        if proposed is None:
            if is_mobile:
                proposed = propose_mobile_fix(
                    key=item.get("identifier", ""),
                    reasons=item["reasons"],
                    source_text=item["source"],
                    current_text=item["current"],
                    lang=item["crowdin_lang"],
                    include_brands=args.include_brands,
                )
            else:
                proposed = propose_fix(item["reasons"], item["source"], item["current"], item["crowdin_lang"])
        if proposed is None and args.llm:
            print(f"[{idx}/{len(pending)}] Asking LLM for '{item['crowdin_lang']}' fix...", flush=True)
            proposed = ask_llm_fix(
                item["crowdin_lang"],
                item["source"],
                item["current"],
                item["reasons"],
                args.llm_cmd,
                is_mobile=is_mobile,
            )

        outcome = interactive_item(
            client=client,
            idx=idx,
            total=len(pending),
            language_id=item["crowdin_lang"],
            string_id=item["string_id"],
            tr_id=item.get("translation_id"),
            username=item.get("username", "unknown"),
            file_path=item["file_path"],
            file_id=item.get("file_id"),
            src_text=item["source"],
            current_text=item["current"],
            proposed_text=proposed,
            reasons=item["reasons"],
            identifier=item.get("identifier"),
            llm_cmd=args.llm_cmd,
            auto_yes=args.yes,
        )
        if outcome == "quit":
            break
        stats[outcome] += 1
        if not client.dry_run:
            state[_state_key(item)] = outcome
            save_state(state_path, state)

    print(f"\nSummary: {stats['replaced']} replaced, {stats['deleted']} deleted, {stats['skipped']} skipped.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
