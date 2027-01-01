#!/usr/bin/env python3
"""Interactive script to review, delete, or replace bad translations on Crowdin.

Uses Crowdin API v2 with zero external dependencies (Python 3 stdlib only).
Reads CROWDIN_PROJECT_ID and CROWDIN_PERSONAL_TOKEN from the environment
(matching crowdin.yml) or via CLI flags.

Examples:
  # Auto-find technical regressions on l10n_main (placeholders, HTML, URLs, images, badges)
  python3 scripts/cleanup_crowdin_translations.py --validate-branch l10n_main

  # Same, but also include brand-term issues and filter to one language
  python3 scripts/cleanup_crowdin_translations.py --validate-branch l10n_main --include-brands --lang fr

  # Review all translations in Acholi (ach)
  python3 scripts/cleanup_crowdin_translations.py --lang ach

  # Find translations matching a pattern and propose a regex replacement
  python3 scripts/cleanup_crowdin_translations.py --lang fr \\
    --search "<<site_name>>" --sub "<<site_name>>" "<site_name>"

  # Dry-run mode (no changes sent to Crowdin)
  python3 scripts/cleanup_crowdin_translations.py --validate-branch l10n_main --dry-run
"""

from __future__ import annotations

import argparse
import concurrent.futures
import getpass
import glob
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

# Reverse of languages_mapping in crowdin.yml: .po filename stem -> Crowdin languageId
PO_LOCALE_TO_CROWDIN = {
    "pt_BR": "pt-BR",
    "pt_PT": "pt-PT",
    "zh_CN": "zh-CN",
    "zh_HK": "zh-HK",
    "zh_TW": "zh-TW",
    "en_GB": "en-GB",
    "en_AU": "en-AU",
    "en_US": "en-US",
    "nl_BE": "nl-BE",
    "nl_NL": "nl",
    "sr_CS": "sr-CS",
    "sr_RS": "sr",
    "kmr_TR": "ku",
}


class CrowdinClient:
    """Minimal Crowdin API v2 client using urllib."""

    def __init__(self, project_id: str, token: str, dry_run: bool = False) -> None:
        self.token = token
        self.dry_run = dry_run
        self._project_identifier: str | None = None if project_id.isdigit() else project_id
        self.project_id = self._resolve_project_id(project_id)
        self._target_languages: list[str] | None = None

    def project_identifier(self) -> str:
        """Return the project's URL slug (e.g. 'openfoodfacts')."""
        if self._project_identifier is None:
            resp = self._request("GET", f"/projects/{self.project_id}")
            data = resp.get("data", {})
            self._project_identifier = data.get("identifier") or self.project_id
            if self._target_languages is None:
                self._target_languages = data.get("targetLanguageIds", [])
        return self._project_identifier

    def target_languages(self) -> list[str]:
        """Fetch and cache the project's targetLanguageIds."""
        if self._target_languages is None:
            resp = self._request("GET", f"/projects/{self.project_id}")
            self._target_languages = resp.get("data", {}).get("targetLanguageIds", [])
        return self._target_languages

    def resolve_language_id(self, lang: str) -> str:
        """Resolve a language code (e.g. 'es') to the project's Crowdin languageId (e.g. 'es-ES')."""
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
        """Resolve a slug identifier (e.g. 'openfoodfacts') to its numeric Crowdin ID."""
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
            query = urllib.parse.urlencode(
                {k: v for k, v in params.items() if v is not None}
            )
            if query:
                url = f"{url}?{query}"

        data = json.dumps(body).encode("utf-8") if body is not None else None
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Accept": "application/json",
            "User-Agent": "OpenFoodFacts-Crowdin-Cleanup/1.0",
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
            raise RuntimeError(
                f"Crowdin API {method} {path} failed ({exc.code}): {err_body}"
            ) from exc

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

    def find_file_id(self, name_suffix: str) -> int | None:
        """Find the Crowdin fileId whose path ends with name_suffix (e.g. 'common.pot')."""
        for f in self._paginate(f"/projects/{self.project_id}/files"):
            path = f.get("path") or f.get("name") or ""
            if path.endswith(name_suffix) and "openfoodfacts-server" in path:
                return int(f["id"])
        for f in self._paginate(f"/projects/{self.project_id}/files"):
            path = f.get("path") or f.get("name") or ""
            if path.endswith(name_suffix):
                return int(f["id"])
        return None

    def list_strings(self, file_id: int | None = None) -> dict[int, dict[str, Any]]:
        """Return a mapping of stringId -> source string metadata."""
        params = {"fileId": file_id} if file_id is not None else None
        rows = self._paginate(f"/projects/{self.project_id}/strings", params=params)
        return {row["id"]: row for row in rows}

    def list_language_translations(
        self, language_id: str, croql: str | None = None, string_ids: str | None = None
    ) -> list[dict[str, Any]]:
        """Return translations for the given language."""
        params: dict[str, Any] = {}
        if croql:
            params["croql"] = croql
        if string_ids:
            params["stringIds"] = string_ids
        return self._paginate(
            f"/projects/{self.project_id}/languages/{language_id}/translations",
            params=params or None,
        )

    def add_translation(
        self, string_id: int, language_id: str, text: str
    ) -> dict[str, Any] | None:
        """Add a new translation for a string and language."""
        if self.dry_run:
            print(f"  [dry-run] Would POST translation for stringId={string_id} ({language_id})")
            return None
        resp = self._request(
            "POST",
            f"/projects/{self.project_id}/translations",
            body={
                "stringId": string_id,
                "languageId": language_id,
                "text": text,
            },
        )
        return resp.get("data") if resp else None

    def delete_translation(self, translation_id: int) -> None:
        """Delete a translation by its translationId."""
        if self.dry_run:
            print(f"  [dry-run] Would DELETE translationId={translation_id}")
            return
        self._request(
            "DELETE",
            f"/projects/{self.project_id}/translations/{translation_id}",
        )


def format_source_text(text: Any) -> str:
    """Format plain or plural source text for display."""
    if isinstance(text, dict):
        return json.dumps(text, ensure_ascii=False)
    return str(text)


def print_diff_box(before: str, after: str) -> None:
    """Print a clear Before / After comparison."""
    print("\n  --- Before / After ---")
    print(f"  BEFORE: {before}")
    print(f"  AFTER : {after}")
    print("  ----------------------")


def unescape_po_text(text: str) -> str:
    """Convert .po escaped sequences (\\n, \\") to actual characters."""
    return text.replace('\\n', '\n').replace('\\"', '"')


def po_locale_to_crowdin(po_file: str) -> str:
    """Map a .po file path like po/common/nl_NL.po to Crowdin languageId."""
    stem = os.path.basename(po_file).replace(".po", "")
    return PO_LOCALE_TO_CROWDIN.get(stem, stem)


def propose_fix(issue_reasons: list[str], msgid: str, msgstr: str, po_file: str) -> str | None:
    """Suggest an automatic fix for common mechanical regressions."""
    candidate = msgstr
    locale = os.path.basename(po_file).replace(".po", "")
    url_locale = "zh" if locale.lower() in ("zh_hk", "zh_tw") else locale.split("_")[0].lower()

    # Common tag/variable typos
    candidate = candidate.replace("<<site_name>>", "<site_name>")
    candidate = re.sub(r"</\s+([a-zA-Z0-9]+)>", r"</\1>", candidate)
    candidate = candidate.replace("</e>", "</sup>")
    candidate = candidate.replace("</а>", "</a>")  # Cyrillic 'а'
    candidate = candidate.replace("/bildoj/", "/images/")

    # Unlocalized world.openfoodfacts.org URL
    if any("URL not localized" in r for r in issue_reasons):
        candidate = candidate.replace("world.openfoodfacts.org", f"{url_locale}.openfoodfacts.org")

    # Unlocalized mobile app badges
    repo_root = Path(__file__).resolve().parent.parent
    sys.path.insert(0, str(repo_root / ".github" / "scripts"))
    import validate_translations as vt  # noqa: PLC0415

    loc_key = locale.lower()
    if any("Apple App Store badge" in r for r in issue_reasons):
        expected = vt.APPSTORE_LOCALES.get(loc_key) or vt.APPSTORE_LOCALES.get(loc_key.split("_")[0])
        if expected:
            candidate = f"/images/misc/appstore/black/{expected}"
    elif any("F-Droid badge" in r for r in issue_reasons):
        expected = vt.FDROID_LOCALES.get(loc_key) or vt.FDROID_LOCALES.get(loc_key.split("_")[0])
        if expected:
            candidate = f"/images/misc/f-droid/svg/{expected}"
    elif any("Google Play badge" in r for r in issue_reasons):
        expected = vt.PLAYSTORE_LOCALES.get(loc_key) or vt.PLAYSTORE_LOCALES.get(loc_key.split("_")[0])
        if expected:
            candidate = f"/images/misc/playstore/img/latest/GetItOnGooglePlay_Badge_Web_color_{expected}.svg"

    return candidate if candidate != msgstr else None


def collect_validation_issues(
    target_dir: Path,
    include_brands: bool = False,
    filter_lang: str | None = None,
) -> list[dict[str, Any]]:
    """Run validate_translations.py checks on target_dir and return structured findings."""
    repo_root = Path(__file__).resolve().parent.parent
    sys.path.insert(0, str(repo_root / ".github" / "scripts"))
    import validate_translations as vt  # noqa: PLC0415

    cwd = os.getcwd()
    findings: list[dict[str, Any]] = []
    try:
        os.chdir(target_dir)
        po_files = sorted(glob.glob("po/common/*.po"))
        for po_file in po_files:
            if po_file.endswith("en.po"):
                continue
            crowdin_lang = po_locale_to_crowdin(po_file)
            if filter_lang and crowdin_lang.lower() != filter_lang.lower():
                continue

            locale = os.path.basename(po_file).replace(".po", "")
            loc_key = locale.lower()
            url_locale = "zh" if loc_key in ("zh_hk", "zh_tw") else loc_key.split("_")[0]

            for msgctxt, msgid, msgstr in vt.parse_po(po_file):
                reasons: list[str] = []

                if msgctxt == "android_app_icon_url":
                    badge_val = msgstr or msgid
                    expected_lang = vt.PLAYSTORE_LOCALES.get(loc_key) or vt.PLAYSTORE_LOCALES.get(loc_key.split("_")[0])
                    if expected_lang and "English" in badge_val and not loc_key.startswith("en"):
                        reasons.append(f"Unlocalized Google Play badge (expected {expected_lang})")

                if msgctxt == "ios_app_icon_url":
                    badge_val = msgstr or msgid
                    expected_badge = vt.APPSTORE_LOCALES.get(loc_key) or vt.APPSTORE_LOCALES.get(loc_key.split("_")[0])
                    if expected_badge and os.path.basename(badge_val) != expected_badge and not (loc_key == "en" and expected_badge == "appstore_US.svg"):
                        reasons.append(f"Unlocalized Apple App Store badge (expected {expected_badge})")

                if msgctxt == "f_droid_app_icon_url":
                    badge_val = msgstr or msgid
                    expected_badge = vt.FDROID_LOCALES.get(loc_key) or vt.FDROID_LOCALES.get(loc_key.split("_")[0])
                    if expected_badge and os.path.basename(badge_val) != expected_badge and not (loc_key == "en" and expected_badge == "get-it-on-en.svg"):
                        reasons.append(f"Unlocalized F-Droid badge (expected {expected_badge})")

                if msgstr:
                    ph_issues = vt.validate_placeholders_and_html(po_file, msgid, msgstr)
                    for issue in ph_issues:
                        reasons.append(issue.lstrip("- "))

                    site_var_re = re.compile(r"<<<+site_name>>>+|<<site_name>>|<site_name>")
                    if sorted(site_var_re.findall(msgid)) != sorted(site_var_re.findall(msgstr)):
                        msg = (
                            f"Malformed <<site_name>> placeholder in `{po_file}`: "
                            f"expected {site_var_re.findall(msgid)}, found {site_var_re.findall(msgstr)}"
                        )
                        if msg not in reasons:
                            reasons.append(msg)

                    msgid_urls = re.findall(r'https?://[^\s\"\'>\\]+', msgid.replace('\\"', '"'))
                    if any((urllib.parse.urlparse(u).hostname or "").lower() == "world.openfoodfacts.org" for u in msgid_urls):
                        msgstr_urls = re.findall(r'https?://[^\s\"\'>\\]+', msgstr.replace('\\"', '"'))
                        if any((urllib.parse.urlparse(u).hostname or "").lower() == "world.openfoodfacts.org" for u in msgstr_urls):
                            reasons.append(f"URL not localized (expected {url_locale}.openfoodfacts.org)")

                    img_urls = re.findall(r'(https?://static\.openfoodfacts\.org/[^\s\"\'>]+(?:svg|png|jpg))', msgstr)
                    for img in img_urls:
                        if not vt.check_image_exists(img):
                            reasons.append(f"Image does not resolve: {img}")

                    is_image_entry = (
                        msgctxt in ("android_app_icon_url", "app_store_app_icon_url", "fdroid_app_icon_url")
                        or any(msgid.endswith(ext) for ext in (".svg", ".png", ".jpg", ".jpeg", ".webp", ".gif"))
                    )
                    if is_image_entry and not msgstr.startswith(("http://", "https://", "//")):
                        if not vt.check_image_exists(msgstr):
                            reasons.append(f"Image does not resolve: {msgstr}")
                    else:
                        clean_str = re.sub(r'https?://[^\s\"\'>]+', "", msgstr)
                        for img in re.findall(r'(/images/[^\s\"\'>]+(?:\.svg|\.png|\.jpg|\.jpeg|\.webp|\.gif))', clean_str):
                            if not vt.check_image_exists(img):
                                reasons.append(f"Local image does not resolve: {img}")

                    if include_brands:
                        for brand in vt.BRAND_TERMS:
                            if brand in msgid and brand not in msgstr:
                                reasons.append(f"Brand term '{brand}' should not be translated")

                if reasons:
                    findings.append({
                        "po_file": po_file,
                        "crowdin_lang": crowdin_lang,
                        "msgctxt": msgctxt,
                        "msgid": unescape_po_text(msgid),
                        "msgstr": unescape_po_text(msgstr),
                        "reasons": reasons,
                    })
    finally:
        os.chdir(cwd)
    return findings


def _call_llm_raw(prompt: str, llm_cmd: str | None = None, timeout: int = 120) -> str | None:
    """Send a raw prompt to the first available LLM backend and return stdout/text."""
    if llm_cmd:
        res = subprocess.run(llm_cmd, input=prompt, text=True, shell=True, capture_output=True)
        if res.returncode == 0 and res.stdout.strip():
            return res.stdout.strip()
        print(f"  LLM command failed: {res.stderr.strip()}", file=sys.stderr)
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

    openai_key = os.environ.get("OPENAI_API_KEY")
    if openai_key:
        body = json.dumps({
            "model": "gpt-4o-mini",
            "messages": [{"role": "user", "content": prompt}],
        }).encode("utf-8")
        req = urllib.request.Request(
            "https://api.openai.com/v1/chat/completions",
            data=body,
            headers={"Authorization": f"Bearer {openai_key}", "Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                return data["choices"][0]["message"]["content"].strip()
        except Exception as exc:  # noqa: BLE001
            print(f"  OpenAI API error: {exc}", file=sys.stderr)
            return None

    anthropic_key = os.environ.get("ANTHROPIC_API_KEY")
    if anthropic_key:
        body = json.dumps({
            "model": "claude-haiku-4-5",
            "max_tokens": 8192,
            "messages": [{"role": "user", "content": prompt}],
        }).encode("utf-8")
        req = urllib.request.Request(
            "https://api.anthropic.com/v1/messages",
            data=body,
            headers={
                "x-api-key": anthropic_key,
                "anthropic-version": "2023-06-01",
                "Content-Type": "application/json",
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                return data["content"][0]["text"].strip()
        except Exception as exc:  # noqa: BLE001
            print(f"  Anthropic API error: {exc}", file=sys.stderr)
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
            print(f"  agy CLI error: {res.stderr.strip()}", file=sys.stderr)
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
            print(f"  gemini CLI error: {res.stderr.strip()}", file=sys.stderr)
        except subprocess.TimeoutExpired:
            print(f"  gemini CLI timed out after {timeout + 10}s.", file=sys.stderr)

    print(
        "  No LLM configured. Set GEMINI_API_KEY, OPENAI_API_KEY, ANTHROPIC_API_KEY, "
        "install 'agy'/'gemini' CLI, or pass --llm-cmd.",
        file=sys.stderr,
    )
    return None


def ask_llm_fix(
    language_id: str,
    src_text: str,
    current_text: str,
    reasons: list[str] | None = None,
    llm_cmd: str | None = None,
) -> str | None:
    """Ask an LLM (via API key or installed CLI) to fix a single translation."""
    issues_block = "\n".join(f"- {r}" for r in (reasons or ["Improve/fix translation"]))
    prompt = (
        f"You are an i18n QA expert for Open Food Facts.\n"
        f"Fix the following '{language_id}' translation while keeping the existing "
        f"target-language wording and grammar natural (do NOT revert to English).\n\n"
        f"Rules:\n"
        f"- Never translate brand names: Open Food Facts, Open Beauty Facts, "
        f"Open Pet Food Facts, Open Prices, Green-Score, Nutri-Score, Eco-Score, NOVA.\n"
        f"- Keep exact parity with Source for all placeholders (%s, %d, %i, %1$s, <<site_name>>) and HTML tags.\n"
        f"- Localize world.openfoodfacts.org to {language_id.split('-')[0].lower()}.openfoodfacts.org.\n"
        f"- Return ONLY the fixed translation string, with no quotes, no markdown fences, and no explanation.\n\n"
        f"Issues detected:\n{issues_block}\n\n"
        f"Source (en):\n{src_text}\n\n"
        f"Current ({language_id}):\n{current_text}\n"
    )
    raw = _call_llm_raw(prompt, llm_cmd=llm_cmd, timeout=30)
    return raw.splitlines()[-1].strip() if raw else None


def ask_llm_batch(
    batch: list[tuple[int, dict[str, Any]]],
    llm_cmd: str | None = None,
) -> dict[int, str]:
    """Send a batch of translations in one prompt and parse JSON {id: fixed_text}."""
    payload = [
        {
            "id": idx,
            "lang": item["crowdin_lang"],
            "issues": item["reasons"],
            "source": item["msgid"],
            "current": item["msgstr"],
        }
        for idx, item in batch
    ]
    prompt = (
        "You are an i18n QA expert for Open Food Facts.\n"
        "Fix every item in the JSON array below while keeping each target language's "
        "existing wording and grammar natural (do NOT revert to English).\n\n"
        "Rules:\n"
        "- Never translate brand names: Open Food Facts, Open Beauty Facts, "
        "Open Pet Food Facts, Open Prices, Green-Score, Nutri-Score, Eco-Score, NOVA.\n"
        "- Keep exact parity with 'source' for all placeholders (%s, %d, %i, %1$s, <<site_name>>) and HTML tags.\n"
        "- Localize world.openfoodfacts.org to <lang>.openfoodfacts.org (e.g. nl.openfoodfacts.org).\n"
        "- Return ONLY a valid JSON object mapping stringified id -> fixed translation string, "
        "with no markdown fences or commentary.\n\n"
        f"{json.dumps(payload, ensure_ascii=False)}"
    )
    raw = _call_llm_raw(prompt, llm_cmd=llm_cmd, timeout=180)
    if not raw:
        return {}
    # Strip optional markdown code fences if the model included them
    cleaned = re.sub(r"^```(?:json)?\s*|\s*```$", "", raw.strip(), flags=re.DOTALL)
    m = re.search(r"\{.*\}", cleaned, flags=re.DOTALL)
    if not m:
        return {}
    try:
        parsed = json.loads(m.group(0))
        return {int(k): str(v) for k, v in parsed.items() if isinstance(v, str) and v.strip()}
    except (json.JSONDecodeError, ValueError):
        return {}


def interactive_item(
    client: CrowdinClient,
    idx: int,
    total: int,
    language_id: str,
    string_id: int,
    tr_id: int | None,
    username: str,
    identifier: str,
    src_text: str,
    current_text: str,
    proposed_text: str | None,
    reasons: list[str] | None = None,
    file_id: int | None = None,
    llm_cmd: str | None = None,
    auto_yes: bool = False,
) -> str:
    """Prompt the user for one translation item. Returns 'replaced', 'deleted', 'skipped', or 'quit'."""
    print("=" * 72)
    print(f"[{idx}/{total}] lang={language_id} | stringId={string_id} | translationId={tr_id} | user={username}")
    if file_id is not None:
        slug = client.project_identifier()
        print(f"URL   : https://translate.openfoodfacts.org/editor/{slug}/{file_id}/en-{language_id.lower()}#{string_id}")
    if reasons:
        for r in reasons:
            print(f"Issue : {r}")
    print(f"Key   : {identifier}")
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
                language_id=language_id,
                src_text=src_text,
                current_text=current_text,
                reasons=reasons,
                llm_cmd=llm_cmd,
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


def load_state(state_path: Path) -> dict[str, str]:
    """Load reviewed item state mapping '<lang>:<key>' -> status."""
    if not state_path.exists():
        return {}
    try:
        with open(state_path, encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def save_state(state_path: Path, state: dict[str, str]) -> None:
    """Persist reviewed item state to disk."""
    state_path.parent.mkdir(parents=True, exist_ok=True)
    with open(state_path, "w", encoding="utf-8") as f:
        json.dump(state, f, ensure_ascii=False, indent=2)


def precompute_llm_plan(
    findings: list[dict[str, Any]],
    output_path: Path,
    state_path: Path | None = None,
    include_skipped: bool = False,
    llm_cmd: str | None = None,
    workers: int = 4,
    batch_size: int = 50,
    client: CrowdinClient | None = None,
) -> None:
    """Bulk precompute deterministic + batched LLM fixes and save them as an --apply-plan JSON file."""
    state = load_state(state_path) if state_path else {}
    pending: list[dict[str, Any]] = []
    targets = set(client.target_languages()) if client else None
    for item in findings:
        lang = client.resolve_language_id(item["crowdin_lang"]) if client else item["crowdin_lang"]
        if targets is not None and lang not in targets:
            continue
        state_key = f"{lang}:{item['msgctxt'] or item['msgid']}"
        prev = state.get(state_key)
        if prev in ("replaced", "deleted") or (prev == "skipped" and not include_skipped):
            continue
        pending.append({**item, "crowdin_lang": lang})

    if not pending:
        print("No remaining items to precompute.")
        return

    existing_by_key: dict[str, dict[str, Any]] = {}
    if output_path.exists():
        try:
            with open(output_path, encoding="utf-8") as f:
                for entry in json.load(f):
                    if entry.get("proposed"):
                        k = f"{entry['crowdin_lang']}:{entry['msgctxt'] or entry['msgid']}"
                        existing_by_key[k] = entry
        except (OSError, json.JSONDecodeError):
            pass

    total = len(pending)
    results: list[dict[str, Any] | None] = [None] * total
    llm_needed: list[tuple[int, dict[str, Any]]] = []

    for idx, item in enumerate(pending):
        k = f"{item['crowdin_lang']}:{item['msgctxt'] or item['msgid']}"
        if k in existing_by_key:
            results[idx] = existing_by_key[k]
            continue
        prop = propose_fix(item["reasons"], item["msgid"], item["msgstr"], item["po_file"])
        if prop is not None:
            results[idx] = {**item, "proposed": prop}
        else:
            llm_needed.append((idx, item))

    print(
        f"Precomputing {total} item(s): {total - len(llm_needed)} deterministic/cached, "
        f"{len(llm_needed)} via LLM (batch_size={batch_size or 'all'}, workers={workers}) -> {output_path}"
    )

    if llm_needed:
        chunk_len = len(llm_needed) if batch_size <= 0 else batch_size
        chunks = [llm_needed[i : i + chunk_len] for i in range(0, len(llm_needed), chunk_len)]

        def run_chunk(chunk: list[tuple[int, dict[str, Any]]]) -> list[tuple[int, dict[str, Any]]]:
            fixes = ask_llm_batch(chunk, llm_cmd=llm_cmd)
            return [(idx, {**item, "proposed": fixes.get(idx)}) for idx, item in chunk]

        done_chunks = 0
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, workers)) as pool:
            futures = [pool.submit(run_chunk, ch) for ch in chunks]
            for fut in concurrent.futures.as_completed(futures):
                chunk_res = fut.result()
                for idx, entry in chunk_res:
                    results[idx] = entry
                done_chunks += 1
                ok_count = sum(1 for _, e in chunk_res if e.get("proposed"))
                print(f"  Batch [{done_chunks}/{len(chunks)}]: {ok_count}/{len(chunk_res)} resolved", flush=True)
                ready = [r for r in results if r is not None]
                output_path.parent.mkdir(parents=True, exist_ok=True)
                with open(output_path, "w", encoding="utf-8") as f:
                    json.dump(ready, f, ensure_ascii=False, indent=2)

    final_results = [r for r in results if r is not None]
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with open(output_path, "w", encoding="utf-8") as f:
        json.dump(final_results, f, ensure_ascii=False, indent=2)

    print(f"\nSaved {len(final_results)} precomputed item(s) to {output_path}.")
    print(f"Review & apply interactively with:\n  python3 {sys.argv[0]} --apply-plan {output_path}")


def run_validate_mode(
    client: CrowdinClient,
    strings_by_id: dict[int, dict[str, Any]],
    findings: list[dict[str, Any]],
    state_path: Path | None = None,
    include_skipped: bool = False,
    use_llm: bool = False,
    llm_cmd: str | None = None,
    auto_yes: bool = False,
) -> None:
    """Interactively fix regressions discovered by validate_translations.py."""
    state = load_state(state_path) if state_path else {}
    if state:
        before_count = len(findings)
        filtered_findings = []
        for item in findings:
            lang = client.resolve_language_id(item["crowdin_lang"])
            state_key = f"{lang}:{item['msgctxt'] or item['msgid']}"
            prev = state.get(state_key)
            if prev in ("replaced", "deleted") or (prev == "skipped" and not include_skipped):
                continue
            filtered_findings.append(item)
        skipped_from_state = before_count - len(filtered_findings)
        if skipped_from_state:
            print(f"Resuming: skipping {skipped_from_state} already-reviewed item(s) from {state_path}.")
        findings = filtered_findings

    total = len(findings)
    if total == 0:
        print("No remaining validation regressions to review!")
        return

    print(f"\nFound {total} validation regression(s) to review.\n")

    by_identifier: dict[str, int] = {}
    by_text: dict[str, int] = {}
    for sid, sdata in strings_by_id.items():
        if sdata.get("identifier"):
            by_identifier[sdata["identifier"]] = sid
        if isinstance(sdata.get("text"), str):
            by_text[sdata["text"]] = sid

    # Pre-group flagged stringIds per language so each language fetches only needed strings
    lang_sids: dict[str, list[int]] = {}
    resolved_items: list[tuple[dict[str, Any], int | None, str]] = []
    for item in findings:
        sid = by_identifier.get(item["msgctxt"]) or by_text.get(item["msgid"])
        lang = client.resolve_language_id(item["crowdin_lang"])
        resolved_items.append((item, sid, lang))
        if sid is not None:
            lang_sids.setdefault(lang, []).append(sid)

    lang_cache: dict[str, dict[int, dict[str, Any]]] = {}
    stats = {"replaced": 0, "deleted": 0, "skipped": 0}

    for idx, (item, sid, lang) in enumerate(resolved_items, start=1):
        if sid is None:
            print(f"[{idx}/{total}] Skipping ({lang} / {item['msgctxt']}): stringId not found in Crowdin.")
            stats["skipped"] += 1
            continue

        if lang not in lang_cache:
            if lang not in client.target_languages():
                print(f"Skipping '{lang}': not a target language in Crowdin project {client.project_id}.")
                lang_cache[lang] = {}
            else:
                print(f"Fetching Crowdin translations for '{lang}'...")
                sids_param = ",".join(str(s) for s in lang_sids.get(lang, []))
                try:
                    trs = client.list_language_translations(lang, string_ids=sids_param or None)
                    lang_cache[lang] = {tr["stringId"]: tr for tr in trs}
                except RuntimeError as exc:
                    print(f"Skipping '{lang}': {exc}", file=sys.stderr)
                    lang_cache[lang] = {}

        if not lang_cache[lang] and lang not in client.target_languages():
            stats["skipped"] += 1
            continue

        tr = lang_cache[lang].get(sid)
        tr_id = (tr.get("translationId") or tr.get("id")) if tr else None
        current_text = (tr.get("text") if tr else None) or item["msgstr"]
        username = ((tr or {}).get("user") or {}).get("username", "unknown")
        src = strings_by_id.get(sid, {})
        src_text = format_source_text(src.get("text", item["msgid"]))
        identifier = src.get("identifier") or item["msgctxt"] or "(no identifier)"

        proposed = item.get("proposed") or propose_fix(
            item["reasons"], item["msgid"], current_text, item["po_file"]
        )
        if proposed is None and use_llm:
            print(f"[{idx}/{total}] Asking LLM for '{lang}' fix...", flush=True)
            proposed = ask_llm_fix(
                language_id=lang,
                src_text=src_text,
                current_text=current_text,
                reasons=item["reasons"],
                llm_cmd=llm_cmd,
            )

        outcome = interactive_item(
            client=client,
            idx=idx,
            total=total,
            language_id=lang,
            string_id=sid,
            tr_id=tr_id,
            username=username,
            identifier=identifier,
            src_text=src_text,
            current_text=current_text,
            proposed_text=proposed,
            reasons=item["reasons"],
            file_id=src.get("fileId"),
            llm_cmd=llm_cmd,
            auto_yes=auto_yes,
        )
        if outcome == "quit":
            break
        stats[outcome] += 1
        if state_path and not client.dry_run:
            state_key = f"{lang}:{item['msgctxt'] or item['msgid']}"
            state[state_key] = outcome
            save_state(state_path, state)

    print(
        f"\nSummary: {stats['replaced']} replaced, {stats['deleted']} deleted, {stats['skipped']} skipped."
    )


def review_translations(
    client: CrowdinClient,
    language_id: str,
    translations: list[dict[str, Any]],
    strings_by_id: dict[int, dict[str, Any]],
    sub_pattern: tuple[re.Pattern[str], str] | None,
    state_path: Path | None = None,
    include_skipped: bool = False,
    auto_yes: bool = False,
) -> None:
    """Interactively review matching translations."""
    state = load_state(state_path) if state_path else {}
    if state:
        filtered_trs: list[dict[str, Any]] = []
        for tr in translations:
            state_key = f"{language_id}:{tr['stringId']}"
            prev = state.get(state_key)
            if prev in ("replaced", "deleted") or (prev == "skipped" and not include_skipped):
                continue
            filtered_trs.append(tr)
        translations = filtered_trs

    total = len(translations)
    if total == 0:
        print("No matching translations found.")
        return

    print(f"\nFound {total} matching translation(s) in '{language_id}'.\n")
    stats = {"replaced": 0, "deleted": 0, "skipped": 0}

    for idx, tr in enumerate(translations, start=1):
        tr_id = tr.get("translationId") or tr.get("id")
        string_id = tr["stringId"]
        current_text = tr.get("text", "")
        username = (tr.get("user") or {}).get("username", "unknown")
        src = strings_by_id.get(string_id, {})
        identifier = src.get("identifier") or "(no identifier)"
        src_text = format_source_text(src.get("text", "(unknown source)"))

        proposed_text: str | None = None
        if sub_pattern is not None:
            pattern, repl = sub_pattern
            candidate = pattern.sub(repl, current_text)
            if candidate != current_text:
                proposed_text = candidate

        outcome = interactive_item(
            client=client,
            idx=idx,
            total=total,
            language_id=language_id,
            string_id=string_id,
            tr_id=tr_id,
            username=username,
            identifier=identifier,
            src_text=src_text,
            current_text=current_text,
            proposed_text=proposed_text,
            file_id=src.get("fileId"),
            auto_yes=auto_yes,
        )
        if outcome == "quit":
            break
        stats[outcome] += 1
        if state_path and not client.dry_run:
            state_key = f"{language_id}:{string_id}"
            state[state_key] = outcome
            save_state(state_path, state)

    print(
        f"\nSummary: {stats['replaced']} replaced, {stats['deleted']} deleted, {stats['skipped']} skipped."
    )


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Interactively clean up or replace bad translations on Crowdin."
    )
    parser.add_argument(
        "--lang",
        help="Crowdin language ID (e.g. fr, ach, es, pt-BR). Required unless --validate-branch is used.",
    )
    parser.add_argument(
        "--validate-branch",
        help="Run validate_translations.py on a git branch (e.g. l10n_main) and fix findings interactively.",
    )
    parser.add_argument(
        "--apply-plan",
        help="Path to a JSON plan file with precomputed 'proposed' fixes to review interactively.",
    )
    parser.add_argument(
        "--include-brands",
        action="store_true",
        help="In --validate-branch mode, also include brand-term translation issues.",
    )
    parser.add_argument(
        "--project-id",
        default=os.environ.get("CROWDIN_PROJECT_ID"),
        help="Crowdin project ID (defaults to $CROWDIN_PROJECT_ID).",
    )
    parser.add_argument(
        "--token",
        default=os.environ.get("CROWDIN_PERSONAL_TOKEN"),
        help="Crowdin personal access token (defaults to $CROWDIN_PERSONAL_TOKEN).",
    )
    parser.add_argument(
        "--search",
        help="Regex to filter translation text (case-insensitive).",
    )
    parser.add_argument(
        "--source-search",
        help="Regex to filter source text or string identifier (case-insensitive).",
    )
    parser.add_argument(
        "--user",
        help="Filter translations by Crowdin username.",
    )
    parser.add_argument(
        "--croql",
        help="Optional Crowdin Query Language (CroQL) filter passed to the API.",
    )
    parser.add_argument(
        "--sub",
        nargs=2,
        metavar=("PATTERN", "REPLACEMENT"),
        help="Propose an automatic regex replacement (re.sub) for review.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Preview actions without modifying anything on Crowdin.",
    )
    parser.add_argument(
        "-y",
        "--yes",
        action="store_true",
        help="Fast-track: auto-accept and apply every item that has a proposed fix without prompting.",
    )
    parser.add_argument(
        "--state-file",
        default=os.path.expanduser("~/.crowdin_cleanup_state.json"),
        help="Path to save reviewed/skipped items for resuming (default: ~/.crowdin_cleanup_state.json).",
    )
    parser.add_argument(
        "--reset-state",
        action="store_true",
        help="Clear the state file before starting.",
    )
    parser.add_argument(
        "--include-skipped",
        action="store_true",
        help="Re-review items previously marked as skipped in the state file.",
    )
    parser.add_argument(
        "--llm",
        action="store_true",
        help="Automatically ask an LLM for a fix when no deterministic fix exists (or press 'l' interactively).",
    )
    parser.add_argument(
        "--llm-cmd",
        help="Custom shell command reading prompt on stdin and printing fixed translation on stdout.",
    )
    parser.add_argument(
        "--precompute-llm",
        metavar="PLAN_JSON",
        help="Bulk precompute fixes (deterministic + LLM) into a JSON file for fast --apply-plan review.",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=4,
        help="Number of parallel workers for --precompute-llm (default: 4).",
    )
    parser.add_argument(
        "--batch-size",
        type=int,
        default=50,
        help="Items per LLM prompt in --precompute-llm; 0 sends all in one prompt (default: 50).",
    )
    args = parser.parse_args()
    if not args.validate_branch and not args.apply_plan and not args.lang:
        parser.error("either --lang, --validate-branch, or --apply-plan is required")
    return args


def main() -> int:
    args = parse_args()

    findings: list[dict[str, Any]] | None = None
    if args.apply_plan:
        with open(args.apply_plan, encoding="utf-8") as f:
            findings = json.load(f)
        if args.lang:
            findings = [
                item for item in findings
                if item.get("crowdin_lang", "").lower() == args.lang.lower()
            ]
        print(f"Loaded {len(findings)} item(s) from plan '{args.apply_plan}'.")
        if not findings:
            return 0
    elif args.validate_branch:
        with tempfile.TemporaryDirectory() as tmpdir:
            print(f"Extracting po/ and html/ from branch '{args.validate_branch}'...")
            archive = subprocess.run(
                ["git", "archive", args.validate_branch, "po", "html"],
                check=True,
                stdout=subprocess.PIPE,
            )
            subprocess.run(
                ["tar", "-x", "-C", tmpdir],
                input=archive.stdout,
                check=True,
            )
            findings = collect_validation_issues(
                Path(tmpdir),
                include_brands=args.include_brands,
                filter_lang=args.lang,
            )
        print(f"Collected {len(findings)} regression(s) from '{args.validate_branch}'.")
        if not findings:
            return 0

    if args.precompute_llm:
        if findings is None:
            print("Error: --precompute-llm requires --validate-branch.", file=sys.stderr)
            return 1
        state_path = Path(args.state_file)
        client_for_langs = None
        if args.project_id and args.token:
            client_for_langs = CrowdinClient(args.project_id, args.token, dry_run=True)
        precompute_llm_plan(
            findings=findings,
            output_path=Path(args.precompute_llm),
            state_path=state_path,
            include_skipped=args.include_skipped,
            llm_cmd=args.llm_cmd,
            workers=args.workers,
            batch_size=args.batch_size,
            client=client_for_langs,
        )
        return 0

    project_id = args.project_id or input("Crowdin Project ID: ").strip()
    token = args.token or getpass.getpass("Crowdin Personal Token: ").strip()

    if not project_id or not token:
        print("Error: CROWDIN_PROJECT_ID and CROWDIN_PERSONAL_TOKEN are required.", file=sys.stderr)
        return 1

    client = CrowdinClient(project_id=project_id, token=token, dry_run=args.dry_run)

    file_id = None
    if findings is not None:
        file_id = client.find_file_id("common.pot")
        if file_id is not None:
            print(f"Resolved common.pot fileId={file_id}.")

    print(f"Fetching source strings for project {project_id}...")
    strings_by_id = client.list_strings(file_id=file_id)
    print(f"Loaded {len(strings_by_id)} source strings.")

    if findings is not None:
        state_path = Path(args.state_file)
        if args.reset_state and state_path.exists():
            state_path.unlink()
            print(f"Cleared state file '{state_path}'.")
        run_validate_mode(
            client,
            strings_by_id,
            findings,
            state_path=state_path,
            include_skipped=args.include_skipped,
            use_llm=args.llm,
            llm_cmd=args.llm_cmd,
            auto_yes=args.yes,
        )
        return 0

    resolved_lang = client.resolve_language_id(args.lang)
    print(f"Fetching '{resolved_lang}' translations...")
    translations = client.list_language_translations(resolved_lang, croql=args.croql)
    print(f"Loaded {len(translations)} translations.")

    search_re = re.compile(args.search, re.IGNORECASE) if args.search else None
    source_re = re.compile(args.source_search, re.IGNORECASE) if args.source_search else None
    sub_pattern = (re.compile(args.sub[0]), args.sub[1]) if args.sub else None

    filtered: list[dict[str, Any]] = []
    for tr in translations:
        text = tr.get("text")
        if not isinstance(text, str):
            continue
        if args.user:
            username = (tr.get("user") or {}).get("username", "")
            if username.lower() != args.user.lower():
                continue
        if search_re and not search_re.search(text):
            continue
        if source_re:
            src = strings_by_id.get(tr["stringId"], {})
            haystack = f"{src.get('identifier', '')}\n{format_source_text(src.get('text', ''))}"
            if not source_re.search(haystack):
                continue
        filtered.append(tr)

    state_path = Path(args.state_file)
    if args.reset_state and state_path.exists():
        state_path.unlink()
        print(f"Cleared state file '{state_path}'.")

    review_translations(
        client=client,
        language_id=resolved_lang,
        translations=filtered,
        strings_by_id=strings_by_id,
        sub_pattern=sub_pattern,
        state_path=state_path,
        include_skipped=args.include_skipped,
        auto_yes=args.yes,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
