#!/usr/bin/env python3
from collections import Counter
import os
import re
import sys
import glob
import io
import subprocess
import urllib.request
import urllib.parse

BRAND_TERMS = [
    "Open Food Facts",
    "Open Beauty Facts",
    "Open Pet Food Facts",
    "Open Prices",
    "Green-Score",
    "Nutri-Score",
    "Eco-Score",
    "NOVA"
]

PLAYSTORE_LOCALES = {
    "af": "Afrikaans", "sq": "Albanian", "ar": "Arabic-Saudi-Arabia", "hy": "Armenian",
    "az": "Azerbaijani", "bn": "Bangla", "eu": "Basque", "be": "Belarusian",
    "bs": "Bosnian", "bg": "Bulgarian", "my": "Burmese", "ca": "Catalan",
    "zh": "Chinese-China", "zh_cn": "Chinese-China", "zh_hans": "Chinese-China",
    "zh_hk": "Chinese-Hong-Kong", "zh_tw": "Chinese-Taiwan", "zh_hant": "Chinese-Taiwan",
    "hr": "Croatian", "cs": "Czech", "da": "Danish", "nl": "Dutch", "nl_be": "Dutch",
    "nl_nl": "Dutch", "et": "Estonian", "fil": "Filipino", "tl": "Filipino", "fi": "Finnish",
    "fr_ca": "French-CA", "fr": "French", "gl": "Galician", "ka": "Georgian",
    "de": "German", "el": "Greek", "gu": "Gujarati", "he": "Hebrew", "iw": "Hebrew",
    "hi": "Hindi", "hu": "Hungarian", "is": "Icelandic", "id": "Indonesian",
    "ga": "Irish", "it": "Italian", "ja": "Japanese", "kn": "Kannada", "kk": "Kazakh",
    "km": "Khmer", "ko": "Korean", "ky": "Kyrgyz", "lo": "Lao", "lv": "Latvian",
    "lt": "Lithuanian", "mk": "Macedonian", "ml": "Malayalam", "ms": "Malaysian",
    "mr": "Marathi", "mn": "Mongolian", "ne": "Nepali", "no": "Norwegian",
    "nb": "Norwegian", "nn": "Norwegian", "fa": "Persian", "pl": "Polish",
    "pt_br": "Portuguese-Brazil", "pt": "Portuguese-Portugal", "pt_pt": "Portuguese-Portugal",
    "pa": "Punjabi", "ro": "Romanian", "ru": "Russian", "sr": "Serbian",
    "sr_cs": "Serbian", "sr_rs": "Serbian", "si": "Sinhalese", "sk": "Slovak",
    "sl": "Slovenian", "es": "Spanish", "es_419": "Spanish-LATAM", "sw": "Swahili",
    "sv": "Swedish", "ta": "Tamil", "te": "Telugu", "th": "Thai", "tr": "Turkish",
    "uk": "Ukranian", "ur": "Urdu", "uz": "Uzbek", "vi": "Vietnamese", "zu": "Zulu"
}

APPSTORE_LOCALES = {
    "ar": "appstore_AR.svg",
    "az": "appstore_AZ.svg",
    "bg": "appstore_BG.svg",
    "zh": "appstore_CN_SC.svg",
    "zh_cn": "appstore_CN_SC.svg",
    "zh_hans": "appstore_CN_SC.svg",
    "zh_tw": "appstore_CN_TC.svg",
    "zh_hk": "appstore_CN_TC.svg",
    "zh_hant": "appstore_CN_TC.svg",
    "cs": "appstore_CZ.svg",
    "de": "appstore_DE.svg",
    "de_at": "appstore_DE.svg",
    "de_ch": "appstore_DE.svg",
    "da": "appstore_DK.svg",
    "et": "appstore_EE.svg",
    "es": "appstore_ES.svg",
    "fi": "appstore_FI.svg",
    "fr": "appstore_FR.svg",
    "fr_be": "appstore_FR.svg",
    "fr_ch": "appstore_FR.svg",
    "fr_ca": "appstore_FR_CA.svg",
    "el": "appstore_GR.svg",
    "he": "appstore_HB.svg",
    "iw": "appstore_HB.svg",
    "hu": "appstore_HU.svg",
    "id": "appstore_ID.svg",
    "it": "appstore_IT.svg",
    "ja": "appstore_JP.svg",
    "ko": "appstore_KR.svg",
    "lt": "appstore_LT.svg",
    "lv": "appstore_LV.svg",
    "mt": "appstore_MT.svg",
    "ms": "appstore_MY.svg",
    "nl": "appstore_NL.svg",
    "nl_be": "appstore_NL.svg",
    "nl_nl": "appstore_NL.svg",
    "no": "appstore_NO.svg",
    "nb": "appstore_NO.svg",
    "nn": "appstore_NO.svg",
    "fil": "appstore_PH.svg",
    "tl": "appstore_PH.svg",
    "pl": "appstore_PL.svg",
    "pt_br": "appstore_PT_BR.svg",
    "pt": "appstore_PT_PT.svg",
    "pt_pt": "appstore_PT_PT.svg",
    "ro": "appstore_RO.svg",
    "ru": "appstore_RU.svg",
    "sv": "appstore_SE.svg",
    "sl": "appstore_SI.svg",
    "sk": "appstore_SK.svg",
    "th": "appstore_TH.svg",
    "tr": "appstore_TR.svg",
    "en_gb": "appstore_UK.svg",
    "vi": "appstore_VN.svg",
}

FDROID_LOCALES = {
    "af": "get-it-on-af.svg", "am": "get-it-on-am.svg", "ar": "get-it-on-ar.svg", "az": "get-it-on-az.svg",
    "be": "get-it-on-be.svg", "bg": "get-it-on-bg.svg", "bn": "get-it-on-bn.svg", "bs": "get-it-on-bs.svg",
    "ca": "get-it-on-ca.svg", "cs": "get-it-on-cs.svg", "cy": "get-it-on-cy.svg", "da": "get-it-on-da.svg",
    "de": "get-it-on-de.svg", "el": "get-it-on-el.svg", "en_au": "get-it-on-en-au.svg", "en_ca": "get-it-on-en-ca.svg",
    "en_gb": "get-it-on-en-gb.svg", "en_us": "get-it-on-en-us.svg", "eo": "get-it-on-eo.svg",
    "es": "get-it-on-es.svg", "es_419": "get-it-on-es-419.svg", "et": "get-it-on-et.svg", "eu": "get-it-on-eu.svg",
    "fa": "get-it-on-fa.svg", "fi": "get-it-on-fi.svg", "fil": "get-it-on-fil.svg", "tl": "get-it-on-fil.svg",
    "fr_ca": "get-it-on-fr-ca.svg", "fr": "get-it-on-fr.svg", "fy": "get-it-on-fy.svg", "ga": "get-it-on-ga.svg",
    "gd": "get-it-on-gd.svg", "gl": "get-it-on-gl.svg", "gu": "get-it-on-gu.svg", "he": "get-it-on-he.svg",
    "iw": "get-it-on-he.svg", "hi": "get-it-on-hi.svg", "hr": "get-it-on-hr.svg", "hu": "get-it-on-hu.svg",
    "hy": "get-it-on-hy.svg", "id": "get-it-on-id.svg", "is": "get-it-on-is.svg", "it": "get-it-on-it.svg",
    "ja": "get-it-on-ja.svg", "ka": "get-it-on-ka.svg", "kk": "get-it-on-kk.svg", "km": "get-it-on-km.svg",
    "kn": "get-it-on-kn.svg", "ko": "get-it-on-ko.svg", "ky": "get-it-on-ky.svg", "lb": "get-it-on-lb.svg",
    "lo": "get-it-on-lo.svg", "lt": "get-it-on-lt.svg", "lv": "get-it-on-lv.svg", "mk": "get-it-on-mk.svg",
    "ml": "get-it-on-ml.svg", "mn": "get-it-on-mn.svg", "mr": "get-it-on-mr.svg", "ms": "get-it-on-ms.svg",
    "my": "get-it-on-my.svg", "ne": "get-it-on-ne.svg", "nl": "get-it-on-nl.svg", "nl_be": "get-it-on-nl.svg",
    "nl_nl": "get-it-on-nl.svg", "nn": "get-it-on-nn.svg", "no": "get-it-on-no.svg", "nb": "get-it-on-no.svg",
    "pa": "get-it-on-pa.svg", "pl": "get-it-on-pl.svg", "pt_br": "get-it-on-pt-br.svg", "pt": "get-it-on-pt.svg",
    "pt_pt": "get-it-on-pt.svg", "ro": "get-it-on-ro.svg", "ru": "get-it-on-ru.svg", "si": "get-it-on-si.svg",
    "sk": "get-it-on-sk.svg", "sl": "get-it-on-sl.svg", "sq": "get-it-on-sq.svg", "sr": "get-it-on-sr.svg",
    "sr_cs": "get-it-on-sr.svg", "sr_rs": "get-it-on-sr.svg", "sv": "get-it-on-sv.svg", "sw": "get-it-on-sw.svg",
    "ta": "get-it-on-ta.svg", "te": "get-it-on-te.svg", "th": "get-it-on-th.svg", "tr": "get-it-on-tr.svg",
    "uk": "get-it-on-ua.svg", "ur": "get-it-on-ur.svg", "uz": "get-it-on-uz.svg", "vi": "get-it-on-vi.svg",
    "zh": "get-it-on-zh-cn.svg", "zh_cn": "get-it-on-zh-cn.svg", "zh_hans": "get-it-on-zh-hans.svg",
    "zh_hant": "get-it-on-zh-hant.svg", "zh_hk": "get-it-on-zh-hk.svg", "zh_tw": "get-it-on-zh-tw.svg",
    "zu": "get-it-on-zu.svg"
}

def parse_po(file_path, lines=None):
    if lines is None:
        with open(file_path, "r", encoding="utf-8") as f:
            lines = f.readlines()
        
    entries = []
    current_msgctxt = ""
    current_msgid = ""
    current_msgstr = ""
    state = None
    
    for line in lines:
        if line.startswith("msgctxt "):
            if state == "msgstr" and current_msgid != "":
                entries.append((current_msgctxt, current_msgid, current_msgstr))
                current_msgctxt = ""
                current_msgid = ""
                current_msgstr = ""
            state = "msgctxt"
            current_msgctxt = line[len("msgctxt "):].strip(' "\n')
        elif line.startswith("msgid "):
            if state == "msgstr" and current_msgid != "":
                entries.append((current_msgctxt, current_msgid, current_msgstr))
                current_msgctxt = ""
                current_msgid = ""
                current_msgstr = ""
            state = "msgid"
            current_msgid = line[len("msgid "):].strip(' "\n')
        elif line.startswith("msgstr "):
            state = "msgstr"
            current_msgstr = line[len("msgstr "):].strip(' "\n')
        elif line.startswith('"') and state == "msgctxt":
            current_msgctxt += line.strip(' "\n')
        elif line.startswith('"') and state == "msgid":
            current_msgid += line.strip(' "\n')
        elif line.startswith('"') and state == "msgstr":
            current_msgstr += line.strip(' "\n')
        elif line.strip() == "" and state == "msgstr":
            if current_msgid != "":
                entries.append((current_msgctxt, current_msgid, current_msgstr))
            current_msgctxt = ""
            current_msgid = ""
            current_msgstr = ""
            state = None
    
    if state == "msgstr" and current_msgid != "":
        entries.append((current_msgctxt, current_msgid, current_msgstr))
        
    return entries

def check_url_exists(url):
    try:
        req = urllib.request.Request(url, method='HEAD')
        req.add_header('User-Agent', 'Mozilla/5.0 (compatible; TranslationValidator/1.0)')
        with urllib.request.urlopen(req, timeout=2) as response:
            return response.status < 400
    except:
        return False

def check_image_exists(img_ref):
    rel = img_ref
    parsed = urllib.parse.urlparse(img_ref)
    if parsed.netloc == "static.openfoodfacts.org" and parsed.scheme in ("http", "https", ""):
        rel = parsed.path

    if rel.startswith("/"):
        rel = rel.lstrip("/")

    local_path = os.path.join("html", rel)
    if os.path.exists(local_path):
        return True

    # If it's an external remote URL, check via network
    if img_ref.startswith("http://") or img_ref.startswith("https://"):
        return check_url_exists(img_ref)

    return False

def validate_placeholders_and_html(po_file, msgid, msgstr):
    issues = []

    # 1. Check printf specifiers, e.g. %s, %d, %i, %u, %f, and positional %1$s, %2$d, etc.
    # Supports width/precision/length (e.g. %02d, %.2f, %ld) but deliberately NOT
    # printf flags (-, +, space, #, 0, ') to avoid matching literal percentages
    # in prose such as "5% of members" or "100% free" ("% o", "% f").
    # %% is an escaped percent, not a placeholder.
    PRINTF_RE = re.compile(
        r"%%|%((?:[0-9]+\$)?)(?:\*|[0-9]+)?(?:\.(?:\*|[0-9]+))?"
        r"(?:hh|h|l|ll|j|z|t|L)?([diuoxXfFeEgGaAcCs])"
    )

    def extract_printf(text):
        found = []
        for m in PRINTF_RE.finditer(text):
            if m.group(0) == "%%":
                continue
            found.append(m.group(0))
        return found

    def parse_pf(f):
        m = PRINTF_RE.fullmatch(f)
        t = m.group(2).lower()
        if t == "i":
            t = "d"
        pos = int(m.group(1)[:-1]) if m.group(1) else None
        return pos, t

    id_pf_raw = extract_printf(msgid)
    str_pf_raw = extract_printf(msgstr)

    if id_pf_raw or str_pf_raw:
        id_pf = [parse_pf(f) for f in id_pf_raw]
        str_pf = [parse_pf(f) for f in str_pf_raw]

        if any(pos is not None for pos, t in str_pf):
            valid = True
            for pos, t in str_pf:
                if pos is None or pos < 1 or pos > len(id_pf):
                    valid = False
                    break
                if t != id_pf[pos - 1][1]:
                    valid = False
                    break
            if not valid or sorted(p for p, _ in str_pf) != list(range(1, len(id_pf) + 1)):
                issues.append(f"- **Printf placeholder mismatch** in `{po_file}`: Expected `{id_pf_raw}`, found `{str_pf_raw}` in `{msgstr}`")
        else:
            if sorted([t for _, t in id_pf]) != sorted([t for _, t in str_pf]):
                issues.append(f"- **Printf placeholder mismatch** in `{po_file}`: Expected `{id_pf_raw}`, found `{str_pf_raw}` in `{msgstr}`")

    # 2. Check template variables and brackets (<<site_name>>, {count}, %(name)s, <NAME>, ...)
    # Match double-angle identifier placeholders (<<...>>) before single-angle
    # tokens so nested placeholders like <<producers_platform_url>> are parsed
    # as one token, single-bracket corruptions like <site_name> do not satisfy
    # <<site_name>>, and ordinary prose like "<<Bonjour le monde>>" or "{1, 2}"
    # is not confused with placeholders.
    var_pattern = (
        r"<<[A-Za-z_][A-Za-z0-9_]*>>"
        r"|\{[A-Za-z_][A-Za-z0-9_]*\}"
        r"|%\([A-Za-z_][A-Za-z0-9_]*\)s"
        r"|<NAME>|<USERID>|<tag>|<SITE>|<RESET_URL>|<nb_products>|<producers_platform_url>"
    )
    id_vars = re.findall(var_pattern, msgid)
    str_vars = re.findall(var_pattern, msgstr)
    id_counts = Counter(id_vars)
    str_counts = Counter(str_vars)
    if id_counts != str_counts:
        missing_counts = id_counts - str_counts
        unexpected_counts = str_counts - id_counts
        for var in sorted(missing_counts):
            if id_counts[var] > 1:
                issues.append(
                    f"- **Template variable mismatch** in `{po_file}`: Missing `{var}` "
                    f"(expected {id_counts[var]}, found {str_counts[var]}) in `{msgstr}`"
                )
            else:
                issues.append(
                    f"- **Template variable mismatch** in `{po_file}`: Missing `{var}` in `{msgstr}`"
                )
        for var in sorted(unexpected_counts):
            if str_counts[var] > 1 or id_counts[var] > 0:
                issues.append(
                    f"- **Template variable mismatch** in `{po_file}`: Unexpected `{var}` "
                    f"(expected {id_counts[var]}, found {str_counts[var]}) in `{msgstr}`"
                )
            else:
                issues.append(
                    f"- **Template variable mismatch** in `{po_file}`: Unexpected `{var}` in `{msgstr}`"
                )

    # 3. Check HTML tags
    clean_id = re.sub(var_pattern, "", msgid)
    clean_str = re.sub(var_pattern, "", msgstr)

    malformed = re.findall(r"</\s+[a-zA-Z0-9]+[^>]*>", clean_str)
    if malformed:
        issues.append(f"- **Malformed HTML closing tag** in `{po_file}`: found `{malformed}` in `{msgstr}`")

    def parse_tags(text):
        tags = []
        for m in re.finditer(r"(?<!<)</?([a-zA-Z][a-zA-Z0-9]*)\b[^>]*>(?!>)", text):
            full = m.group(0)
            name = m.group(1).lower()
            if name in ("br", "hr", "img") or full.rstrip().endswith("/>"):
                tags.append(("void", name))
            elif full.startswith("</"):
                tags.append(("close", name))
            else:
                tags.append(("open", name))
        return tags

    def check_nesting(tags):
        stack = []
        for kind, name in tags:
            if kind == "void":
                continue
            if kind == "open":
                stack.append(name)
            elif not stack:
                return f"stray closing `</{name}>` with no matching open tag"
            elif stack[-1] == name:
                stack.pop()
            else:
                return f"expected `</{stack[-1]}>` but found `</{name}>` (mismatched nesting, open stack `{stack}`)"
        if stack:
            return f"unclosed tags `{stack}`"
        return None

    id_tags = parse_tags(clean_id)
    str_tags = parse_tags(clean_str)

    # Stack-based nesting validation on the translation (catches <p><b></p></b> etc.)
    nesting_error = check_nesting(str_tags)
    if nesting_error:
        str_opens = sorted([name for kind, name in str_tags if kind == "open"])
        str_closes = sorted([name for kind, name in str_tags if kind == "close"])
        if str_opens != str_closes:
            issues.append(f"- **Unclosed HTML tag** in `{po_file}`: opened `{str_opens}`, closed `{str_closes}` in `{msgstr}`")
        else:
            issues.append(f"- **Mismatched HTML nesting** in `{po_file}`: {nesting_error} in `{msgstr}`")

    # Check structural tags. Core layout/link tags require parity; sub/sup only
    # flag DROPPED tags (translations may legitimately upgrade plain "CO2" to
    # "CO<sub>2</sub>"). English ordinal suffixes (5<sup>th</sup>) are exempt:
    # languages may drop or rewrite them (5., 5e, ...).
    structural_tags = {"a", "p", "b", "i", "strong", "em", "div", "span",
                       "table", "tr", "td", "th", "ul", "ol", "li", "sub", "sup"}
    core_tags = structural_tags - {"sub", "sup"}
    id_struct = sorted([name for kind, name in id_tags if name in structural_tags])
    str_struct = sorted([name for kind, name in str_tags if name in structural_tags])
    if re.search(r"<sup>\s*(?:th|st|nd|rd)\s*</sup>", clean_id, flags=re.IGNORECASE):
        id_struct = [n for n in id_struct if n != "sup"]
        str_struct = [n for n in str_struct if n != "sup"]
    id_core = sorted([n for n in id_struct if n in core_tags])
    str_core = sorted([n for n in str_struct if n in core_tags])
    if id_core != str_core:
        issues.append(f"- **Structural HTML tag mismatch** in `{po_file}`: Expected `{id_core}`, found `{str_core}` in `{msgstr}`")
    else:
        missing = list((Counter(n for n in id_struct if n in ("sub", "sup")) - Counter(n for n in str_struct if n in ("sub", "sup"))).elements())
        if missing:
            issues.append(f"- **Structural HTML tag mismatch** in `{po_file}`: Missing `{sorted(missing)}` (expected `{sorted(id_struct)}`, found `{sorted(str_struct)}`) in `{msgstr}`")

    # Check void tags (br, hr, img): flag dropped tags; extra tags are harmless.
    for void_name in ("br", "hr", "img"):
        id_count = sum(1 for kind, name in id_tags if name == void_name)
        str_count = sum(1 for kind, name in str_tags if name == void_name)
        if str_count < id_count:
            issues.append(f"- **Void tag (<{void_name}>) mismatch** in `{po_file}`: Expected `{id_count}` <{void_name}>, found `{str_count}` in `{msgstr}`")

    return issues

def check_po_files(po_files=None):
    brand_issues = []
    url_issues = []
    image_issues = []
    placeholder_issues = []
    badge_issues = []
    
    if po_files is None:
        target_files = [f for f in sys.argv[1:] if f.endswith('.po') and not f.endswith('en.po')]
        if target_files:
            po_files = target_files
        else:
            po_files = glob.glob("po/**/*.po", recursive=True)

    for po_file in po_files:
        if 'en.po' in po_file: continue
        locale = os.path.basename(po_file).replace(".po", "")
        url_locale = locale.split("_")[0].lower()
        if locale.lower() in ['zh_hk', 'zh_tw']:
            url_locale = 'zh'
        
        loc_key = locale.lower()
        has_playstore = False
        has_appstore = False
        has_fdroid = False

        entries = parse_po(po_file)
        for msgctxt, msgid, msgstr in entries:
            # Check Google Play badge localization (even if untranslated / msgstr is empty)
            if msgctxt == "android_app_icon_url":
                has_playstore = True
                badge_val = msgstr if msgstr else msgid
                expected_lang = PLAYSTORE_LOCALES.get(loc_key) or PLAYSTORE_LOCALES.get(loc_key.split("_")[0])
                if expected_lang and "English" in badge_val and not loc_key.startswith("en"):
                    badge_issues.append(
                        f"- **Unlocalized Google Play badge** in `{po_file}`: uses English badge (`{badge_val}`) but localized badge exists for `{expected_lang}`."
                    )

            # Check Apple App Store badge localization
            if msgctxt == "ios_app_icon_url":
                has_appstore = True
                badge_val = msgstr if msgstr else msgid
                expected_badge = APPSTORE_LOCALES.get(loc_key) or APPSTORE_LOCALES.get(loc_key.split("_")[0])
                if expected_badge and os.path.basename(badge_val) != expected_badge and not (loc_key == "en" and expected_badge == "appstore_US.svg"):
                    badge_issues.append(
                        f"- **Unlocalized Apple App Store badge** in `{po_file}`: uses `{os.path.basename(badge_val)}` but localized badge `{expected_badge}` exists."
                    )

            # Check F-Droid badge localization
            if msgctxt == "f_droid_app_icon_url":
                has_fdroid = True
                badge_val = msgstr if msgstr else msgid
                expected_badge = FDROID_LOCALES.get(loc_key) or FDROID_LOCALES.get(loc_key.split("_")[0])
                if expected_badge and os.path.basename(badge_val) != expected_badge and not (loc_key == "en" and expected_badge == "get-it-on-en.svg"):
                    badge_issues.append(
                        f"- **Unlocalized F-Droid badge** in `{po_file}`: uses `{os.path.basename(badge_val)}` but localized badge `{expected_badge}` exists."
                    )

            if not msgstr: continue
            
            # Check brands
            for brand in BRAND_TERMS:
                if brand in msgid and brand not in msgstr:
                    if len(msgstr) > 0:
                        brand_issues.append(f"- **{brand}** in `{po_file}`: translated as `{msgstr}` (should not be translated)")
            
            # Check placeholders and HTML tags
            placeholder_issues.extend(validate_placeholders_and_html(po_file, msgid, msgstr))
            
            # Check URL consistency
            msgid_urls = re.findall(r'https?://[^\s\"\'>]+', msgid)
            if any((urllib.parse.urlparse(u).hostname or "").lower() == "world.openfoodfacts.org" for u in msgid_urls):
                msgstr_urls = re.findall(r'https?://[^\s\"\'>]+', msgstr)
                if any((urllib.parse.urlparse(u).hostname or "").lower() == "world.openfoodfacts.org" for u in msgstr_urls):
                    url_issues.append(f"- **URL not localized** in `{po_file}`: expected `{url_locale}.openfoodfacts.org` or `world-{url_locale}.openfoodfacts.org`, but found `world.openfoodfacts.org`")
            
            # Check images resolve (both static.openfoodfacts.org URLs and local relative paths)
            img_urls = re.findall(r'(https?://static\.openfoodfacts\.org/[^\s\"\'>]+(?:svg|png|jpg))', msgstr)
            for img in img_urls:
                if not check_image_exists(img):
                    image_issues.append(f"- **Image does not resolve** in `{po_file}`: `{img}` returns 404.")
            
            # Check relative image paths in msgstr or image entries
            is_image_entry = (
                msgctxt in ("android_app_icon_url", "app_store_app_icon_url", "fdroid_app_icon_url") or
                any(msgid.endswith(ext) for ext in ('.svg', '.png', '.jpg', '.jpeg', '.webp', '.gif'))
            )
            if is_image_entry and not msgstr.startswith(('http://', 'https://', '//')):
                if not check_image_exists(msgstr):
                    image_issues.append(f"- **Image does not resolve** in `{po_file}`: `{msgstr}` not found.")
            else:
                clean_str = re.sub(r'https?://[^\s\"\'>]+', '', msgstr)
                rel_imgs = re.findall(r'(/images/[^\s\"\'>]+(?:\.svg|\.png|\.jpg|\.jpeg|\.webp|\.gif))', clean_str)
                for img in rel_imgs:
                    if not check_image_exists(img):
                        image_issues.append(f"- **Local image does not resolve** in `{po_file}`: `{img}` not found.")
                
        if not loc_key.startswith("en") and "common" in po_file:
            expected_play = PLAYSTORE_LOCALES.get(loc_key) or PLAYSTORE_LOCALES.get(loc_key.split("_")[0])
            if expected_play and not has_playstore:
                badge_issues.append(f"- **Missing Google Play badge** in `{po_file}`: localized badge exists for `{expected_play}`.")
            expected_app = APPSTORE_LOCALES.get(loc_key) or APPSTORE_LOCALES.get(loc_key.split("_")[0])
            if expected_app and not has_appstore:
                badge_issues.append(f"- **Missing Apple App Store badge** in `{po_file}`: localized badge `{expected_app}` exists.")
            expected_fdr = FDROID_LOCALES.get(loc_key) or FDROID_LOCALES.get(loc_key.split("_")[0])
            if expected_fdr and not has_fdroid:
                badge_issues.append(f"- **Missing F-Droid badge** in `{po_file}`: localized badge `{expected_fdr}` exists.")

    return brand_issues, url_issues, image_issues, placeholder_issues, badge_issues

def check_html_files():
    brand_issues = []
    placeholder_issues = []
    asset_issues = []

    for html_file in glob.glob("html/donate/*.html"):
        if 'en.html' in html_file: continue
        
        with open(html_file, "r", encoding="utf-8") as f:
            content = f.read()
            
        if "Open Food Facts" not in content:
            brand_issues.append(f"- **Open Food Facts** in `{html_file}`: Brand name seems to be missing or translated entirely.")

    for html_file in glob.glob("html/donate/thanks/*.html"):
        with open(html_file, "r", encoding="utf-8") as f:
            content = f.read()

        if "Open Food Facts" not in content:
            brand_issues.append(f"- **Open Food Facts** in `{html_file}`: Brand name seems to be missing or translated entirely.")

        # Check required placeholders for Donorbox personalizations
        for ph in ("{name}", "{amount}", "{lookups}"):
            if ph not in content:
                placeholder_issues.append(f"- **Missing placeholder `{ph}`** in `{html_file}`: dynamic thank-you personalization broken.")

        # Check factorized CSS/JS and no inline styles
        if '<style' in content:
            asset_issues.append(f"- **Inline `<style>` found** in `{html_file}`: styles should be factorized in `/css/donate-thanks.css`.")

        if '/css/donate-thanks.css' not in content:
            asset_issues.append(f"- **Missing stylesheet link** `/css/donate-thanks.css` in `{html_file}`.")

        if '/js/donate-thanks.js' not in content:
            asset_issues.append(f"- **Missing script link** `/js/donate-thanks.js` in `{html_file}`.")
            
    return brand_issues, placeholder_issues, asset_issues

def check_tags_facets():
    issues = []
    for tags_file in glob.glob("po/tags/*.po"):
        with open(tags_file, "r", encoding="utf-8") as f:
            content = f.read()
        
        blocks = content.split('\n\n')
        for block in blocks:
            if "part of an url" in block:
                msgstr_match = re.search(r'msgstr\s+"([^"]+)"', block)
                if msgstr_match:
                    msgstr = msgstr_match.group(1)
                    if not msgstr: continue
                    
                    if any(c.isupper() for c in msgstr) or ' ' in msgstr:
                        locale = os.path.basename(tags_file)
                        issues.append(f"- **Invalid URL Facet** in `{tags_file}`: `{msgstr}` contains spaces or capitals. It must use hyphens and be lowercase.")
    return issues

def check_po_consistency():
    issues = []
    # Simplified consistency check logic that could be added in the future
    return issues

def ends_with_po_newline(text):
    """Return True if a raw PO string literal ends with an unescaped \\n."""
    if not text.endswith(r"\n"):
        return False
    backslashes = 0
    idx = len(text) - 2
    while idx >= 0 and text[idx] == "\\":
        backslashes += 1
        idx -= 1
    return (backslashes % 2) == 1

def route_translation_ids(root="."):
    with open(os.path.join(root, "lib", "ProductOpener", "Texts.pm"), encoding="utf-8") as f:
        block = f.read().split("%texts_text_id_to_translation_id = (", 1)[1].split(");", 1)[0]
    return dict(re.findall(r"'([^']+)'\s*=>\s*'([^']+)'", block))

def check_server_breaking_issues(root="."):
    issues = []
    common = os.path.join(root, "po", "common")
    en = {msgctxt: msgstr for msgctxt, msgid, msgstr in parse_po(os.path.join(common, "en.po"))}
    issues += [f"- **Empty English string** `{key}` in `po/common/en.po`: the server fails to build its translations"
               for key, value in en.items() if not value and "__" not in key]

    route_ids = route_translation_ids(root)
    route_owner = {}
    for po_file in sorted(glob.glob(os.path.join(common, "*.po"))):
        rel = os.path.relpath(po_file, root)
        translations = {msgctxt: msgstr for msgctxt, msgid, msgstr in parse_po(po_file)}
        for text_id, translation_id in sorted(route_ids.items()):
            route = re.sub(r"^/", "", translations.get(translation_id) or en.get(translation_id) or "")
            if not route:
                continue
            if not re.search(r"[A-Za-z-]", route):
                issues.append(f"- **Route is not a slug** in `{rel}`: `{translation_id}` is `/{route}`, it must use Latin letters and hyphens")
            elif route_owner.setdefault(route, text_id) != text_id:
                issues.append(f"- **Route used twice** in `{rel}`: `{translation_id}` is `/{route}`, already the route of `{route_owner[route]}`")

    for po_file in sorted(glob.glob(os.path.join(root, "po", "**", "*.po"), recursive=True)):
        rel = os.path.relpath(po_file, root)
        is_english = os.path.basename(po_file) == "en.po"
        for msgctxt, msgid, msgstr in parse_po(po_file):
            if not msgstr:
                continue
            if not is_english:
                lost = set(re.findall(r"<<\w+>>", msgid)) - set(re.findall(r"<<\w+>>", msgstr))
                if lost:
                    issues.append(f"- **Lost placeholder** in `{rel}`: `{msgctxt}` has no `{' '.join(sorted(lost))}`")
            src_nl = ends_with_po_newline(msgid)
            dst_nl = ends_with_po_newline(msgstr)
            if src_nl and not dst_nl:
                issues.append(f"- **Missing trailing newline** in `{rel}`: `{msgctxt}` must end with `\\n` to match the source string")
            elif not src_nl and dst_nl:
                issues.append(f"- **Unexpected trailing newline** in `{rel}`: `{msgctxt}` ends with `\\n` while the source string does not")
    return issues

def git_show(ref, path, root="."):
    result = subprocess.run(["git", "-C", root, "show", f"{ref}:{path}"], capture_output=True)
    return result.stdout.decode("utf-8") if result.returncode == 0 else None

def check_translation_regressions(base_ref, root="."):
    issues = []
    for po_file in sorted(glob.glob(os.path.join(root, "po", "**", "*.po"), recursive=True)):
        rel = os.path.relpath(po_file, root).replace(os.sep, "/")
        before = git_show(base_ref, rel, root)
        if os.path.basename(po_file) == "en.po" or before is None:
            continue
        base = {msgctxt: (msgid, msgstr) for msgctxt, msgid, msgstr in parse_po(rel, io.StringIO(before).readlines())}
        lost = [msgctxt for msgctxt, msgid, msgstr in parse_po(po_file)
                if msgstr in ("", msgid) and base.get(msgctxt, (None, ""))[0] == msgid
                and base[msgctxt][1] not in ("", msgid)]
        if lost:
            issues.append(f"- **Lost translations** in `{rel}`: {len(lost)} strings translated on the base branch are empty or English here: `{'`, `'.join(lost[:10])}`")

    for folder in ("html/donate", "html/donate/thanks"):
        en = git_show(base_ref, f"{folder}/en.html", root)
        if en is None:
            continue
        found = re.findall(r'>([^<>]{4,})<|(?:alt|placeholder|aria-label|title)="([^"]{4,})"', en)
        english_texts = {text.strip() for a, b in found for text in [a or b]
                         if re.search("[a-z]{3}", text) and text.strip() not in BRAND_TERMS}
        for html_file in sorted(glob.glob(os.path.join(root, folder, "*.html"))):
            name = os.path.basename(html_file)
            before = git_show(base_ref, f"{folder}/{name}", root)
            if name == "en.html" or before is None or os.path.islink(html_file):
                continue
            with open(html_file, encoding="utf-8") as f:
                after = f.read()
            count_before = sum(text in before for text in english_texts)
            count_after = sum(text in after for text in english_texts)
            if count_after > count_before:
                issues.append(f"- **More English text** in `{folder}/{name}`: {count_after} English source texts, {count_before} on the base branch. A translation may have been overwritten")
    return issues

def main():
    print("## 🔍 Translation Validation Report")
    print("")
    print("This is an automated check of translation quality based on `AGENTS.md` guidelines.")
    print("")
    
    server_issues = check_server_breaking_issues()
    base_ref = os.environ.get("TRANSLATIONS_BASE_REF")
    regression_issues = check_translation_regressions(base_ref) if base_ref else []
    brand_issues, url_issues, image_issues, placeholder_issues, badge_issues = check_po_files()
    html_brand_issues, html_placeholder_issues, html_asset_issues = check_html_files()
    facet_issues = check_tags_facets()
    
    brand_issues.extend(html_brand_issues)
    placeholder_issues.extend(html_placeholder_issues)
    
    total_issues = (
        len(brand_issues) + len(url_issues) + len(image_issues) +
        len(placeholder_issues) + len(facet_issues) + len(badge_issues) +
        len(html_asset_issues) + len(server_issues) + len(regression_issues)
    )
    
    if total_issues == 0:
        print("### ✅ No Issues Found")
        print("All translations look good!")
        sys.exit(0)
        
    if server_issues:
        print("### ❌ Errors That Break the Server or a Page")
        print(f"Found {len(server_issues)} errors. Fix them in Crowdin, the next sync brings the fix here:")
        for issue in server_issues: print(issue)
        print("")

    if regression_issues:
        print("### ⚠️ Translations Lost Since the Base Branch")
        print(f"Found {len(regression_issues)} issues:")
        for issue in regression_issues[:50]: print(issue)
        if len(regression_issues) > 50: print(f"...and {len(regression_issues) - 50} more issues.\n")

    if html_asset_issues:
        print("### ⚠️ CSS / JS Asset Factorization Issues")
        print(f"Found {len(html_asset_issues)} issues:")
        for issue in html_asset_issues[:50]: print(issue)
        if len(html_asset_issues) > 50: print(f"...and {len(html_asset_issues) - 50} more issues.\n")

    if facet_issues:
        print("### ⚠️ Invalid Facet URLs")
        print(f"Found {len(facet_issues)} issues:")
        for issue in facet_issues[:50]: print(issue)
        if len(facet_issues) > 50: print(f"...and {len(facet_issues) - 50} more issues.\n")
        
    if placeholder_issues:
        print("### ⚠️ Placeholder & Syntax Parity")
        print(f"Found {len(placeholder_issues)} issues:")
        for issue in placeholder_issues[:50]: print(issue)
        if len(placeholder_issues) > 50: print(f"...and {len(placeholder_issues) - 50} more issues.\n")
        
    if brand_issues:
        print("### ⚠️ Brand Term Should Be Preserved")
        print(f"Found {len(brand_issues)} issues:")
        for issue in brand_issues[:50]: print(issue)
        if len(brand_issues) > 50: print(f"...and {len(brand_issues) - 50} more issues.\n")
        
    if url_issues:
        print("### ⚠️ URLs Should Be Localized")
        print(f"Found {len(url_issues)} issues:")
        for issue in url_issues[:50]: print(issue)
        if len(url_issues) > 50: print(f"...and {len(url_issues) - 50} more issues.\n")
        
    if image_issues:
        print("### ⚠️ Images Must Resolve")
        print(f"Found {len(image_issues)} issues:")
        for issue in image_issues[:50]: print(issue)
        if len(image_issues) > 50: print(f"...and {len(image_issues) - 50} more issues.\n")

    if badge_issues:
        print("### ⚠️ Mobile App Badges Should Be Localized")
        print(f"Found {len(badge_issues)} issues:")
        for issue in badge_issues[:50]: print(issue)
        if len(badge_issues) > 50: print(f"...and {len(badge_issues) - 50} more issues.\n")
        
    sys.exit(1 if server_issues else 0)

if __name__ == '__main__':
    main()
