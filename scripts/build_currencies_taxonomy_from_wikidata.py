#!/usr/bin/env python3
"""Build taxonomies/currencies.txt from countries.txt, ISO 4217 (SIX Group), and Wikidata.

Sources (in priority order):
  1. taxonomies/countries.txt (active country_codes <-> currency_codes mapping)
  2. SIX Group official ISO 4217 XML lists:
       - list-one.xml  (current currencies, funds codes, special codes, numeric codes, minor units)
       - list-three.xml (historical / withdrawn currencies, numeric codes, withdrawal dates)
  3. Wikidata (SPARQL discovery via P498 + batched wbgetentities):
       - wikidata:en: Q-id
       - multilingual labels and aliases (filtered to lint_taxonomy.pl-compatible language codes)
       - symbol:en: (P5061)
       - start_date:en: (P580) / end_date:en: (P582)
       - replaced_by:en: (P1366 -> ISO 4217 code P498)
  4. Optional smooth-app ARB files (--smooth-app-en / --smooth-app-fr) to ensure Edouard's
     curated English/French names (from openfoodfacts/smooth-app#7976) are searchable synonyms.

Every entry uses `xx: <ISO 4217 code>` as its canonical line (matching taxonomies/units.txt),
which guarantees zero collisions between historical currencies that share the same name
(e.g. ZWD/ZWN/ZWR/ZWL or BGJ/BGK/BGL/BGN).

Exact duplicate synonyms across distinct currencies in the same language are prevented so
ProductOpener::Tags::build_tags_taxonomy() does not merge distinct entries.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path
from typing import Any

USER_AGENT = "OpenFoodFacts-CurrenciesTaxonomy/1.0 (https://openfoodfacts.org; contact@openfoodfacts.org)"

SIX_LIST_ONE_URL = (
    "https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-one.xml"
)
SIX_LIST_THREE_URL = (
    "https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-three.xml"
)
WIKIDATA_SPARQL_URL = "https://query.wikidata.org/sparql"
WIKIDATA_API_URL = "https://www.wikidata.org/w/api.php"

# Matches scripts/taxonomies/lint_taxonomy.pl ($language_prefix_re) in lowercase.
LANG_PREFIX_RE = re.compile(r"^[a-z]{2,3}(?:-[a-z]{2,4})?$")
ISO_CODE_RE = re.compile(r"^[A-Z]{3}$")

# Generic Wikidata classes that must NOT be followed when enriching thin obsolete-currency stubs.
GENERIC_CURRENCY_CLASSES = {
    "Q8142",       # currency
    "Q28783456",   # obsolete currency
    "Q1368",       # money
    "Q1643989",    # fiat money
    "Q3995736",    # legal tender
    "Q11110",      # dollar sign
    "Q208568",     # dollar
    "Q191529",     # franc
    "Q219312",     # peso
    "Q188647",     # pound
    "Q16565",      # unit of account
    "Q23548",      # class
    "Q41207",      # coin
    "Q1127319",    # bullion coin
    "Q1091314",    # local currency
    "Q15916439",   # complementary currency
    "Q27119725",   # currency union
    "Q13479982",   # cryptocurrency
    "Q856091",     # reserve currency
}

# Explicit Wikidata Q-id overrides where multiple items carry the same P498 or the P498
# item is a stub / duplicate (verified manually).
WIKIDATA_OVERRIDES: dict[str, str] = {
    "INR": "Q80524",       # Indian rupee (not Q114975111 Digital Rupee)
    "ZWD": "Q182803",      # Zimbabwean dollar (primary item)
    "ZWL": "Q65067684",    # Zimbabwean dollar (2009–2024, replaced by ZWG)
    "ZWN": "Q115166465",   # second Zimbabwean dollar (2006–2008)
    "ZWR": "Q115166441",   # third Zimbabwean dollar (2008–2009)
}

# Status priority used when resolving cross-entry synonym collisions in the same language.
STATUS_PRIORITY = {
    "active": 0,
    "funds": 1,
    "special": 2,
    "historical": 3,
}

# Prefer concise, unambiguous Latin/universal symbols when Wikidata P5061 has multiple values.
SYMBOL_OVERRIDES: dict[str, str] = {
    "USD": "$",
    "EUR": "€",
    "GBP": "£",
    "JPY": "¥",
    "CNY": "¥",
    "CHF": "CHF",
    "CAD": "CA$",
    "AUD": "A$",
    "NZD": "NZ$",
    "HKD": "HK$",
    "SGD": "S$",
    "TWD": "NT$",
    "MXN": "MX$",
    "BRL": "R$",
    "INR": "₹",
    "KRW": "₩",
    "RUB": "₽",
    "TRY": "₺",
    "PLN": "zł",
    "SEK": "kr",
    "NOK": "kr",
    "DKK": "kr",
    "ISK": "kr",
    "CZK": "Kč",
    "HUF": "Ft",
    "RON": "lei",
    "BGN": "лв",
    "HRK": "kn",
    "ILS": "₪",
    "THB": "฿",
    "VND": "₫",
    "PHP": "₱",
    "IDR": "Rp",
    "MYR": "RM",
    "ZAR": "R",
    "NGN": "₦",
    "UAH": "₴",
    "KZT": "₸",
    "GEL": "₾",
    "AMD": "֏",
    "AZN": "₼",
    "BDT": "৳",
    "GHS": "₵",
    "CRC": "₡",
    "PYG": "₲",
    "MNT": "₮",
    "LAK": "₭",
    "KHR": "៛",
    "IRR": "﷼",
    "SAR": "﷼",
    "YER": "﷼",
    "AED": "د.إ",
    "QAR": "﷼",
    "OMR": "﷼",
    "PKR": "₨",
    "NPR": "₨",
    "LKR": "₨",
    "MUR": "₨",
    "SCR": "₨",
    "FRF": "F",
    "DEM": "DM",
    "ITL": "₤",
    "ESP": "₧",
    "PTE": "$",
    "GRD": "₯",
    "NLG": "ƒ",
    "AWG": "ƒ",
    "ANG": "ƒ",
    "XCG": "Cg",
    "ZWG": "ZiG",
    "BYN": "Br",
    "CVE": "Esc",
    "TMT": "m",
    "XAF": "FCFA",
    "XOF": "CFA",
    "XPF": "CFP",
    "STN": "Db",
    "SSP": "SS£",
    "SDG": "£Sd",
    "KES": "KSh",
    "UGX": "USh",
    "MKD": "ден",
    "RSD": "din.",
    "EGP": "E£",
}

# (no-op override cleanup removed)

# Additional clean English aliases / disambiguators for widely searched currencies or
# obsolete entries whose Wikidata label alone is ambiguous or oddly phrased.
MANUAL_EN_PRIMARY_OVERRIDES: dict[str, str] = {
    "ESB": "Spanish peseta (convertible account)",
    "ESA": "Spanish peseta (account A)",
    "ZWD": "Zimbabwean dollar (1980–2006)",
    "ZWN": "Zimbabwean dollar (2006–2008)",
    "ZWR": "Zimbabwean dollar (2008–2009)",
    "ZWL": "Zimbabwean dollar (2009–2024)",
    "ZWG": "Zimbabwean gold",
    "XCG": "Caribbean guilder",
    "BYR": "Belarusian ruble (2000–2016)",
    "BYB": "Belarusian ruble (1992–2000)",
    "MRO": "Mauritanian ouguiya (1973–2017)",
    "STD": "São Tomé and Príncipe dobra (1977–2017)",
    "SLL": "Sierra Leonean leone (1964–2022)",
    "VEF": "Venezuelan bolívar fuerte (2008–2018)",
    "VEB": "Venezuelan bolívar (1879–2008)",
    "ZMK": "Zambian kwacha (1968–2012)",
    "AOK": "Angolan kwanza (1977–1990)",
    "AON": "Angolan new kwanza (1990–1995)",
    "AOR": "Angolan kwanza reajustado (1995–1999)",
    "TRL": "Turkish lira (1923–2005)",
    "ROL": "Romanian leu (1952–2005)",
    "ROK": "Romanian leu (1947–1952)",
    "BGL": "Bulgarian lev (1962–1999)",
    "BGK": "Bulgarian lev (1952–1962)",
    "BGJ": "Bulgarian lev (1881–1952)",
    "BGN": "Bulgarian lev (1999–2025)",
    "AZM": "Azerbaijani manat (1992–2006)",
    "AYM": "Azerbaijani manat (1992–2005)",
    "GHC": "Ghanaian cedi (1967–2007)",
    "GHP": "Ghanaian cedi (1965–1967)",
    "MZM": "Mozambican metical (1980–2006)",
    "SDP": "Sudanese pound (1956–1992)",
    "CSD": "Serbian dinar (2003–2006)",
    "UGS": "Ugandan shilling (1966–1987)",
    "UGW": "Ugandan shilling (1966–1987 old)",
    "YUD": "Yugoslav dinar (1966–1989)",
    "YUN": "Yugoslav dinar (1990–1992)",
    "YUM": "Yugoslav dinar (1994–2003)",
    "MXP": "Mexican peso (1863–1992)",
    "UYP": "Uruguayan peso (1896–1975)",
    "UYN": "Uruguayan new peso (1975–1993)",
    "ARP": "Argentine peso argentino (1983–1985)",
    "ARY": "Argentine peso (1970–1983)",
    "PEH": "Peruvian sol (1863–1985)",
    "PEI": "Peruvian inti (1985–1991)",
    "CSJ": "Czechoslovak koruna (1919–1953)",
    "CSK": "Czechoslovak koruna (1953–1993)",
    "ISJ": "Icelandic króna (1918–1981)",
    "VNC": "Vietnamese old đồng (1978–1985)",
    "XPD": "palladium (ISO 4217)",
    "XPT": "platinum (ISO 4217)",
    "XAU": "gold (ISO 4217)",
    "XAG": "silver (ISO 4217)",
    "XTS": "ISO 4217 testing code",
    "XXX": "no currency",
    "BOV": "Bolivian Mvdol",
    "CHE": "WIR euro",
    "CHW": "WIR franc",
    "CLF": "Chilean Unidad de Fomento",
    "COU": "Colombian Unidad de Valor Real",
    "MXV": "Mexican Unidad de Inversion",
    "UYI": "Uruguay Peso en Unidades Indexadas",
    "UYW": "Unidad Previsional",
    "XAD": "Arab Accounting Dinar",
    "XBA": "European Composite Unit (EURCO)",
    "XBB": "European Monetary Unit (E.M.U.-6)",
    "XBC": "European Unit of Account 9 (E.U.A.-9)",
    "XBD": "European Unit of Account 17 (E.U.A.-17)",
    "XDR": "Special Drawing Rights",
    "XSU": "SUCRE",
    "XUA": "ADB Unit of Account",
    "CHC": "WIR franc (electronic)",
    "LUC": "Luxembourg convertible franc",
    "LUL": "Luxembourg financial franc",
    "BEC": "Belgian convertible franc",
    "BEL": "Belgian financial franc",
    "RHD": "Rhodesian dollar",
    "ZWC": "Rhodesian dollar (ZWC)",
    "GNE": "Guinean syli (GNE)",
    "LSM": "Lesotho maloti (LSM)",
    "SML": "Sammarinese lira",
    "VAL": "Vatican lira",
    "LTT": "Lithuanian talonas",
    "LVR": "Latvian rublis",
    "ALK": "Albanian old lek (1946–1965)",
    "BUK": "Burmese kyat (1952–1989)",
    "DDM": "East German mark",
    "LAJ": "Pathet Lao kip",
    "MVQ": "Maldivian rupee (1947–1981)",
    "TPE": "Timorese escudo",
    "YDD": "South Yemeni dinar",
    "GEK": "Georgian kuponi",
    "BRB": "Brazilian cruzeiro (1970–1986)",
    "BRC": "Brazilian cruzado (1986–1989)",
    "BRN": "Brazilian cruzado novo (1989–1990)",
    "BRE": "Brazilian cruzeiro (1990–1993)",
    "BRR": "Brazilian cruzeiro real (1993–1994)",
    "BOP": "Bolivian peso (1963–1986)",
    "ILP": "Israeli pound (1952–1980)",
    "ILR": "Israeli old shekel (1980–1985)",
    "MGF": "Malagasy franc",
    "MLF": "Malian franc",
    "GWP": "Guinea-Bissau peso",
    "GWE": "Portuguese Guinea escudo",
    "GQE": "Equatorial Guinean ekwele",
    "MZE": "Mozambican escudo",
    "MTP": "Maltese pound",
    "SDD": "Sudanese dinar (1992–2007)",
    "SRG": "Surinamese guilder",
    "TJR": "Tajikistani ruble (1995–2000)",
    "TMM": "Turkmenistani manat (1993–2009)",
    "UAK": "Ukrainian karbovanets",
    "ZRN": "Zairean new zaire (1993–1997)",
    "ZRZ": "Zairean zaire (1967–1993)",
    "XRE": "RINET funds code",
    "USS": "US dollar (same day)",
    "USN": "US dollar (next day)",
    "VED": "Venezuelan digital bolívar",
    "SVC": "Salvadoran colón",
    "EUR": "euro",
    "USD": "United States dollar",
    "GBP": "pound sterling",
    "ARS": "Argentine peso",
    "KRW": "South Korean won",
    "MXN": "Mexican peso",
    "ETB": "Ethiopian birr",
    "PEN": "Peruvian sol",
    "VUV": "Vanuatu vatu",
    "VES": "Venezuelan sovereign bolívar",
    "CNY": "Chinese yuan",
    "XPF": "CFP franc",
    "ZMW": "Zambian kwacha",
    "AFA": "Afghan afghani (1927–2002)",
    "ADP": "Andorran peseta",
    "GNS": "Guinean syli (1971–1985)",
    "PES": "Peruvian sol (1985–1986)",
    "PEH": "Peruvian sol (1863–1985)",
    "PLZ": "Polish złoty (1950–1995)",
    "RUR": "Russian ruble (1992–1998)",
    "NIC": "Nicaraguan córdoba (1912–1988)",
    "LSM": "Lesotho loti (1980–1985)",
}

# Known bogus/vandalism or misplaced Wikidata aliases to skip during generation.
BLOCKED_ALIASES: dict[str, set[str]] = {
    "NIO": {"mariana montserrat"},
    "LUC": {"luxembourg financial franc"},
}

# Known replacements missing from Wikidata P1366 for recent/notable ISO 4217 transitions.
REPLACED_BY_OVERRIDES: dict[str, str] = {
    "BGN": "EUR",
    "HRK": "EUR",
    "ANG": "XCG",
    "ZWL": "ZWG",
    "SLL": "SLE",
    "MRO": "MRU",
    "STD": "STN",
    "VEF": "VES",
    "ZMK": "ZMW",
    "BYR": "BYN",
    "CUC": "CUP",
    "TRL": "TRY",
    "ROL": "RON",
    "AZM": "AZN",
    "MZM": "MZN",
    "GHC": "GHS",
    "TMM": "TMT",
    "SRG": "SRD",
    "SDD": "SDG",
    "SDP": "SDD",
    "LTL": "EUR",
    "LVL": "EUR",
    "EEK": "EUR",
    "SKK": "EUR",
    "CYP": "EUR",
    "MTL": "EUR",
    "SIT": "EUR",
    "FRF": "EUR",
    "DEM": "EUR",
    "ITL": "EUR",
    "ESP": "EUR",
    "PTE": "EUR",
    "NLG": "EUR",
    "BEF": "EUR",
    "LUF": "EUR",
    "ATS": "EUR",
    "FIM": "EUR",
    "IEP": "EUR",
    "GRD": "EUR",
    "ADP": "EUR",
    "XEU": "EUR",
}

# Currencies missing P498 on Wikidata or pointing to wrong item (fallback Q-ids).
EXTRA_WIKIDATA_QIDS: dict[str, str] = {
    "AFA": "Q199471",   # Wait: AFA is old Afghan afghani; check carefully below via script output if needed
    "NIC": "Q207312",   # Nicaraguan córdoba
    "RUR": "Q41044",    # Russian ruble
    "SLL": "Q4587",     # Sierra Leonean leone
    "STD": "Q193712",   # São Tomé and Príncipe dobra
    "XFO": "Q261830",   # Gold franc
    "GNE": "Q193524",   # Guinean syli
    "LSM": "Q181907",   # Lesotho loti
    "SML": "Q1062052",  # Sammarinese lira
    "VAL": "Q1054284",  # Vatican lira
    "ZWC": "Q654649",   # Rhodesian dollar
    "UYN": "Q209272",   # Uruguayan peso
}

# Never borrow labels when a historical code falls back to its successor active currency's Q-id.
NO_LABEL_BORROW_CODES = {"AFA", "NIC", "RUR", "SLL", "STD", "LSM", "UYN"}

# Bare generic terms that must never be attached as standalone synonyms on a single currency.
BLOCKED_SINGLE_WORD_SYNONYMS = {
    "dollar", "dollars", "peso", "pesos", "franc", "francs", "pound", "pounds",
    "rupee", "rupees", "dinar", "dinars", "dirham", "dirhams", "rial", "rials",
    "riyal", "riyals", "krone", "krona", "króna", "koruna", "shilling", "shillings",
    "lira", "mark", "leu", "lev", "manat", "ruble", "rouble", "rubles", "roubles",
    "won", "sol", "escudo", "guilder", "florin", "kwacha", "cedi", "kwanza", "colón",
    "colon", "lek", "birr", "dobra", "ouguiya", "leone", "metical", "som", "tala",
    "currency", "money", "gold", "silver", "platinum", "palladium", "test", "none",
}

# Allow-list where a bare word uniquely identifies one active global currency.
ALLOWED_UNIQUE_SHORT = {"euro", "euros", "yen", "renminbi", "rmb", "sterling"}


def fetch_url(url: str, cache_path: Path | None = None, offline: bool = False) -> bytes:
    """Fetch a URL with optional disk cache and polite retry handling."""
    if cache_path and cache_path.exists():
        return cache_path.read_bytes()
    if offline:
        raise FileNotFoundError(f"Offline mode and cache missing: {cache_path}")

    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    last_err: Exception | None = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                data = resp.read()
            if cache_path:
                cache_path.parent.mkdir(parents=True, exist_ok=True)
                cache_path.write_bytes(data)
            return data
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError) as err:
            last_err = err
            wait = 2 * (attempt + 1)
            print(f"  retry {attempt + 1}/3 for {url} after {err} (sleep {wait}s)", file=sys.stderr)
            time.sleep(wait)
    raise RuntimeError(f"Failed to fetch {url}: {last_err}")


def parse_countries_txt(path: Path) -> dict[str, list[str]]:
    """Return mapping of ISO 4217 code -> sorted list of ISO 3166-1 alpha-2 country codes."""
    currency_to_countries: dict[str, set[str]] = defaultdict(set)
    current_cc2: str | None = None

    with path.open(encoding="utf-8") as fh:
        for raw_line in fh:
            line = raw_line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("en:"):
                current_cc2 = None
            elif line.startswith("country_code_2:en:"):
                current_cc2 = line.split(":", 2)[2].strip().upper()
            elif line.startswith("currency_codes:en:"):
                if not current_cc2:
                    continue
                codes_part = line.split(":", 2)[2]
                for code in codes_part.split(","):
                    code = code.strip().upper()
                    if ISO_CODE_RE.match(code):
                        currency_to_countries[code].add(current_cc2)

    return {code: sorted(cc2s) for code, cc2s in sorted(currency_to_countries.items())}


def parse_iso4217_lists(cache_dir: Path, offline: bool) -> tuple[dict[str, dict[str, Any]], str, str]:
    """Parse SIX Group ISO 4217 list-one.xml (active/funds/special) and list-three.xml (historical)."""
    l1_bytes = fetch_url(SIX_LIST_ONE_URL, cache_dir / "iso4217_list-one.xml", offline)
    l3_bytes = fetch_url(SIX_LIST_THREE_URL, cache_dir / "iso4217_list-three.xml", offline)

    r1 = ET.fromstring(l1_bytes)
    r3 = ET.fromstring(l3_bytes)
    l1_published = r1.attrib.get("Pblshd", "")
    l3_published = r3.attrib.get("Pblshd", "")

    info: dict[str, dict[str, Any]] = {}

    for el in r1.findall(".//CcyNtry"):
        code = (el.findtext("Ccy") or "").strip().upper()
        if not ISO_CODE_RE.match(code):
            continue
        nm_el = el.find("CcyNm")
        name = clean_text(nm_el.text if nm_el is not None else "")
        is_fund = nm_el is not None and nm_el.attrib.get("IsFund") == "true"
        nbr = (el.findtext("CcyNbr") or "").strip()
        mnr = (el.findtext("CcyMnrUnts") or "").strip()

        entry = info.setdefault(
            code,
            {
                "in_list_one": True,
                "in_list_three": False,
                "iso_name": name,
                "numeric_code": nbr,
                "minor_units": mnr if mnr.isdigit() else None,
                "is_fund": is_fund,
                "withdrawal_date": None,
            },
        )
        if not entry["numeric_code"] and nbr:
            entry["numeric_code"] = nbr
        if entry["minor_units"] is None and mnr.isdigit():
            entry["minor_units"] = mnr
        if is_fund:
            entry["is_fund"] = True

    for el in r3.findall(".//HstrcCcyNtry"):
        code = (el.findtext("Ccy") or "").strip().upper()
        if not ISO_CODE_RE.match(code):
            continue
        name = clean_text(el.findtext("CcyNm") or "")
        nbr = (el.findtext("CcyNbr") or "").strip()
        wdt = (el.findtext("WthdrwlDt") or "").strip()

        if code not in info:
            info[code] = {
                "in_list_one": False,
                "in_list_three": True,
                "iso_name": name,
                "numeric_code": nbr,
                "minor_units": None,
                "is_fund": False,
                "withdrawal_date": wdt or None,
            }
        else:
            entry = info[code]
            entry["in_list_three"] = True
            # Keep the most recent withdrawal date for historical-only codes.
            if not entry["in_list_one"] and wdt:
                if not entry["withdrawal_date"] or wdt > entry["withdrawal_date"]:
                    entry["withdrawal_date"] = wdt
            if not entry["numeric_code"] and nbr:
                entry["numeric_code"] = nbr

    return info, l1_published, l3_published


def fetch_wikidata_p498_map(cache_dir: Path, offline: bool) -> dict[str, list[dict[str, Any]]]:
    """Query Wikidata SPARQL for all entities with ISO 4217 code (P498)."""
    query = """
SELECT ?currency ?currencyLabel ?code ?nlabels ?endDate ?replacedByCode
WHERE {
  ?currency wdt:P498 ?code .
  OPTIONAL { ?currency wdt:P582 ?endDate . }
  OPTIONAL {
    ?currency wdt:P1366 ?replacedBy .
    ?replacedBy wdt:P498 ?replacedByCode .
  }
  {
    SELECT ?currency (COUNT(DISTINCT ?l) AS ?nlabels) WHERE {
      ?currency wdt:P498 ?c .
      OPTIONAL { ?currency rdfs:label ?l . }
    } GROUP BY ?currency
  }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en". }
}
ORDER BY ?code DESC(?nlabels)
"""
    url = WIKIDATA_SPARQL_URL + "?" + urllib.parse.urlencode({"query": query, "format": "json"})
    raw = fetch_url(url, cache_dir / "wikidata_p498.json", offline)
    data = json.loads(raw.decode("utf-8"))

    by_code: dict[str, dict[str, dict[str, Any]]] = defaultdict(dict)
    for row in data["results"]["bindings"]:
        code = row["code"]["value"].strip().upper()
        if not ISO_CODE_RE.match(code):
            continue
        qid = row["currency"]["value"].rsplit("/", 1)[-1]
        entry = by_code[code].setdefault(
            qid,
            {
                "qid": qid,
                "label_en": row.get("currencyLabel", {}).get("value", ""),
                "nlabels": int(row["nlabels"]["value"]),
                "end_date": "",
                "replaced_by": set(),
            },
        )
        end = row.get("endDate", {}).get("value", "")[:10]
        if end and (not entry["end_date"] or end > entry["end_date"]):
            entry["end_date"] = end
        rb = row.get("replacedByCode", {}).get("value", "").strip().upper()
        if ISO_CODE_RE.match(rb):
            entry["replaced_by"].add(rb)

    result: dict[str, list[dict[str, Any]]] = {}
    for code, qmap in by_code.items():
        result[code] = sorted(qmap.values(), key=lambda item: (-item["nlabels"], item["qid"]))
    return result


def fetch_wikidata_entities(qids: list[str], cache_dir: Path, offline: bool) -> dict[str, dict[str, Any]]:
    """Fetch full Wikidata entities in batches of 50 via wbgetentities."""
    unique_qids = sorted(set(q for q in qids if q and q.startswith("Q")))
    entities: dict[str, dict[str, Any]] = {}
    batch_dir = cache_dir / "entities"

    for start in range(0, len(unique_qids), 50):
        batch = unique_qids[start : start + 50]
        cache_file = batch_dir / f"batch_{start:04d}_{len(batch)}.json"
        params = {
            "action": "wbgetentities",
            "ids": "|".join(batch),
            "props": "labels|aliases|claims",
            "format": "json",
        }
        url = WIKIDATA_API_URL + "?" + urllib.parse.urlencode(params)
        raw = fetch_url(url, cache_file, offline)
        data = json.loads(raw.decode("utf-8"))
        for qid, ent in data.get("entities", {}).items():
            if "missing" not in ent:
                entities[qid] = ent
        if not cache_file.exists() and not offline:
            time.sleep(0.2)

    return entities


def clean_text(text: str) -> str:
    """Normalize whitespace and strip stray control chars in taxonomy text."""
    text = text.replace("\xa0", " ").replace("\u200e", "").replace("\u200f", "")
    text = text.replace("\r", " ").replace("\n", " ").replace("\t", " ")
    text = re.sub(r"\s+", " ", text).strip()
    return text


def normalize_for_dedup(text: str) -> str:
    """Case-insensitive canonical form used to avoid duplicate/colliding synonyms."""
    s = clean_text(text).lower()
    # Match ProductOpener::Tags basic hyphen/space/punctuation folding closely.
    s = re.sub(r"[-_.\u2019'`\"]+", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    return s


def extract_wikidata_time(claims: dict[str, Any], prop: str) -> str | None:
    """Extract earliest (P580) or latest (P582) ISO date string from Wikidata time claims."""
    values: list[str] = []
    for stmt in claims.get(prop, []):
        if stmt.get("rank") == "deprecated":
            continue
        dv = stmt.get("mainsnak", {}).get("datavalue", {}).get("value")
        if not isinstance(dv, dict):
            continue
        raw = dv.get("time", "")
        prec = dv.get("precision", 0)
        # Format: +2002-01-01T00:00:00Z
        m = re.match(r"^\+(\d{4})-(\d{2})-(\d{2})", raw)
        if not m:
            continue
        year, month, day = m.groups()
        if prec >= 11 and month != "00" and day != "00":
            values.append(f"{year}-{month}-{day}")
        elif prec == 10 and month != "00":
            values.append(f"{year}-{month}")
        elif prec >= 9:
            values.append(year)
    if not values:
        return None
    return min(values) if prop == "P580" else max(values)


def extract_wikidata_symbol(code: str, claims: dict[str, Any]) -> str | None:
    """Pick the cleanest currency symbol from Wikidata P5061 (or manual override)."""
    if code in SYMBOL_OVERRIDES:
        return SYMBOL_OVERRIDES[code]

    candidates: list[tuple[int, str]] = []
    for stmt in claims.get("P5061", []):
        if stmt.get("rank") == "deprecated":
            continue
        dv = stmt.get("mainsnak", {}).get("datavalue", {}).get("value")
        if not isinstance(dv, dict):
            continue
        lang = dv.get("language", "")
        text = clean_text(dv.get("text", ""))
        if not text or "," in text:
            continue
        # Skip bare ISO code repeats (already in xx: and currency_code:en:).
        if text.upper() == code:
            continue
        rank_bonus = 0 if stmt.get("rank") == "preferred" else 1
        lang_bonus = 0 if lang == "mul" else (1 if lang == "en" else 2)
        candidates.append((rank_bonus * 10 + lang_bonus, text))

    if not candidates:
        return None
    candidates.sort(key=lambda item: (item[0], len(item[1]), item[1]))
    return candidates[0][1]


def extract_related_currency_qids(entity: dict[str, Any]) -> list[str]:
    """Find candidate main currency Q-ids referenced by a thin obsolete-currency stub."""
    claims = entity.get("claims", {})
    related: list[str] = []
    for prop in ("P31", "P361", "P460"):
        for stmt in claims.get(prop, []):
            if stmt.get("rank") == "deprecated":
                continue
            dv = stmt.get("mainsnak", {}).get("datavalue", {}).get("value")
            if isinstance(dv, dict):
                qid = dv.get("id", "")
                if qid.startswith("Q") and qid not in GENERIC_CURRENCY_CLASSES:
                    related.append(qid)
    return related


def choose_primary_qid(
    code: str,
    p498_candidates: list[dict[str, Any]],
) -> str | None:
    """Choose the best Wikidata Q-id for an ISO 4217 currency code."""
    if code in WIKIDATA_OVERRIDES:
        return WIKIDATA_OVERRIDES[code]
    if p498_candidates:
        return p498_candidates[0]["qid"]
    return EXTRA_WIKIDATA_QIDS.get(code)


def classify_status(code: str, country_codes: list[str], iso_info: dict[str, Any]) -> str:
    """Classify a currency into active, funds, special, or historical."""
    if country_codes:
        return "active"
    if not iso_info["in_list_one"]:
        return "historical"
    if iso_info["is_fund"] and code != "XAD":
        return "funds"
    if code.startswith("X"):
        return "special"
    # Official legal tender in list-one.xml not currently mapped in countries.txt (e.g. SVC, VED).
    return "special"


def load_smooth_app_arb(path: str | None) -> dict[str, str]:
    """Load currency_name_<code> entries from a smooth-app ARB file if provided."""
    if not path:
        return {}
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    result: dict[str, str] = {}
    for key, val in data.items():
        if key.startswith("currency_name_") and isinstance(val, str):
            code = key.removeprefix("currency_name_").upper()
            result[code] = clean_text(val)
    return result


def collect_lang_terms(
    code: str,
    entity: dict[str, Any] | None,
    iso_name: str,
    allow_labels: bool,
    all_iso_codes: set[str],
    smooth_en: dict[str, str],
    smooth_fr: dict[str, str],
) -> dict[str, list[str]]:
    """Collect ordered, cleaned, lint-compatible labels and aliases per language for one currency."""
    by_lang: dict[str, list[str]] = defaultdict(list)

    def add_term(lang: str, raw: str, front: bool = False) -> None:
        lang = lang.lower()
        if not LANG_PREFIX_RE.match(lang) or lang in ("mul", "xx", "und", "zxx", "mis"):
            return
        text = clean_text(raw)
        if not text:
            return
        # Skip values containing commas (taxonomy synonym separator), any ISO 4217 code,
        # or known bogus Wikidata aliases.
        if "," in text:
            return
        if text.upper() in all_iso_codes:
            return
        if text.lower() in BLOCKED_ALIASES.get(code, set()):
            return
        # Skip pure symbol strings (no letters) from display/synonym lines; symbols live in symbol:en:.
        if not any(ch.isalpha() for ch in text):
            return
        norm = normalize_for_dedup(text)
        if not norm:
            return
        # Drop overly generic bare words (e.g. "dollar", "franc", "peso") that would collide or mislead.
        if norm in BLOCKED_SINGLE_WORD_SYNONYMS and norm not in ALLOWED_UNIQUE_SHORT:
            return
        # Deduplicate within this currency+language (case-insensitive).
        existing_norms = {normalize_for_dedup(t) for t in by_lang[lang]}
        if norm in existing_norms:
            return
        if front:
            by_lang[lang].insert(0, text)
        else:
            by_lang[lang].append(text)

    if entity and allow_labels:
        labels = entity.get("labels", {})
        for lang, item in labels.items():
            add_term(lang, item.get("value", ""))
        aliases = entity.get("aliases", {})
        for lang, items in aliases.items():
            for item in items:
                val = item.get("value", "")
                # Skip very short 1-2 char abbreviations/symbols in aliases.
                if len(clean_text(val)) <= 2 and val.isascii():
                    continue
                add_term(lang, val)

    # Ensure smooth-app EN/FR names (from PR #7976) are included as searchable terms.
    if code in smooth_en:
        add_term("en", smooth_en[code])
    if code in smooth_fr:
        add_term("fr", smooth_fr[code])

    # Apply explicit disambiguated primary English names (especially for historical collisions).
    if code in MANUAL_EN_PRIMARY_OVERRIDES:
        override = MANUAL_EN_PRIMARY_OVERRIDES[code]
        # Remove any existing matching term before inserting first.
        ov_norm = normalize_for_dedup(override)
        by_lang["en"] = [t for t in by_lang["en"] if normalize_for_dedup(t) != ov_norm]
        by_lang["en"].insert(0, override)
    elif not by_lang.get("en") and iso_name:
        add_term("en", iso_name, front=True)

    return dict(by_lang)


def resolve_cross_entry_collisions(entries: list[dict[str, Any]]) -> tuple[int, list[str]]:
    """Ensure no exact synonym appears on two distinct currencies in the same language.

    Pass 0 reserves every entry's primary English label first so an alias on another
    currency can never steal a primary display name (e.g. ADP alias vs ESP label).
    Pass 1 allocates all remaining synonyms in priority order
    (active > funds > special > historical, then most Wikidata labels, then ISO code).
    """
    ordered = sorted(
        entries,
        key=lambda e: (STATUS_PRIORITY[e["status"]], -e["wd_nlabels"], e["code"]),
    )
    seen: dict[tuple[str, str], str] = {}
    removed_count = 0
    en_collisions: list[str] = []

    # Pass 0: reserve primary en labels.
    for entry in ordered:
        en_terms = entry["terms"].get("en")
        if en_terms:
            key = ("en", normalize_for_dedup(en_terms[0]))
            if key not in seen:
                seen[key] = entry["code"]

    # Pass 1: allocate remaining terms across all languages.
    for entry in ordered:
        new_terms: dict[str, list[str]] = {}
        for lang in sorted(entry["terms"].keys()):
            kept: list[str] = []
            for idx, term in enumerate(entry["terms"][lang]):
                key = (lang, normalize_for_dedup(term))
                owner = seen.get(key)
                if owner is not None and owner != entry["code"]:
                    removed_count += 1
                    if lang == "en":
                        en_collisions.append(f"{entry['code']} dropped '{term}' (kept on {owner})")
                    continue
                seen[key] = entry["code"]
                kept.append(term)
            if kept:
                new_terms[lang] = kept
        entry["terms"] = new_terms

    return removed_count, en_collisions


def format_taxonomy(
    entries: list[dict[str, Any]],
    l1_published: str,
    l3_published: str,
) -> str:
    """Format currencies.txt in lint_taxonomy.pl-clean canonical order."""
    lines: list[str] = [
        "# Currencies taxonomy (ISO 4217)",
        "#",
        "# Generated by scripts/build_currencies_taxonomy_from_wikidata.py from:",
        "#   - taxonomies/countries.txt (active country_codes <-> currency_codes mapping)",
        f"#   - SIX Group ISO 4217 list-one.xml (published {l1_published})",
        f"#   - SIX Group ISO 4217 list-three.xml (published {l3_published})",
        "#   - Wikidata (labels, aliases, symbols, dates, replaced_by, Q-ids)",
        "#",
        "# The xx: entry uses the canonical ISO 4217 3-letter code (matching taxonomies/units.txt),",
        "# preventing collisions between historical currencies that share the same name.",
        "#",
        "# Properties:",
        "#   country_codes:en:  ISO 3166-1 alpha-2 country codes from taxonomies/countries.txt",
        "#   currency_code:en:  ISO 4217 3-letter alphabetic code",
        "#   end_date:en:       date the currency was withdrawn (ISO 4217 list-three or Wikidata P582)",
        "#   minor_units:en:    number of decimal places for active ISO 4217 currencies (0, 2, 3, or 4)",
        "#   numeric_code:en:   ISO 4217 3-digit numeric code",
        "#   replaced_by:en:    successor ISO 4217 currency code when superseded",
        "#   start_date:en:     date the currency was introduced (Wikidata P580)",
        "#   status:en:         active | funds | special | historical",
        "#   symbol:en:         common currency symbol (e.g. $, €, £, ¥)",
        "#   wikidata:en:       Wikidata Q-id",
        "",
    ]

    # Sort: active first, then funds, then special, then historical — alphabetical by ISO code inside each group.
    sorted_entries = sorted(entries, key=lambda e: (STATUS_PRIORITY[e["status"]], e["code"]))

    current_section: str | None = None
    section_titles = {
        "active": "Active currencies (referenced in taxonomies/countries.txt)",
        "funds": "ISO 4217 funds codes",
        "special": "ISO 4217 special, non-country, and reserve/digital codes",
        "historical": "Historical / discontinued ISO 4217 currencies",
    }

    for entry in sorted_entries:
        if entry["status"] != current_section:
            current_section = entry["status"]
            lines.append(f"# === {section_titles[current_section]} ===")
            lines.append("")

        lines.append(f"xx: {entry['code']}")
        terms = entry["terms"]
        if "en" in terms:
            lines.append("en: " + ", ".join(terms["en"]))
        for lang in sorted(k for k in terms if k != "en"):
            lines.append(f"{lang}: " + ", ".join(terms[lang]))

        # Properties sorted alphabetically by property name (required by lint_taxonomy.pl).
        for prop_name in sorted(entry["props"].keys()):
            val = entry["props"][prop_name]
            if val is not None and val != "":
                lines.append(f"{prop_name}:en: {val}")
        lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate taxonomies/currencies.txt from countries.txt, ISO 4217, and Wikidata.")
    parser.add_argument("--countries", default="taxonomies/countries.txt", help="Path to countries.txt")
    parser.add_argument("--output", default="taxonomies/currencies.txt", help="Output taxonomy path")
    parser.add_argument("--cache-dir", default="/tmp/off_currencies_cache", help="Directory for caching HTTP downloads")
    parser.add_argument("--smooth-app-en", default=None, help="Optional path to smooth-app app_en.arb")
    parser.add_argument("--smooth-app-fr", default=None, help="Optional path to smooth-app app_fr.arb")
    parser.add_argument("--offline", action="store_true", help="Use only cached downloads")
    args = parser.parse_args()

    cache_dir = Path(args.cache_dir)
    countries_path = Path(args.countries)
    output_path = Path(args.output)

    print("1. Parsing active currencies from", countries_path)
    currency_to_countries = parse_countries_txt(countries_path)
    print(f"   Found {len(currency_to_countries)} active currency codes across countries.txt")

    print("2. Loading official ISO 4217 lists (SIX Group)")
    iso_info_map, l1_published, l3_published = parse_iso4217_lists(cache_dir, args.offline)
    print(f"   list-one ({l1_published}) + list-three ({l3_published}): {len(iso_info_map)} unique ISO 4217 codes")

    # Sanity check: every active code in countries.txt must exist in ISO 4217 list-one.
    missing_from_iso = sorted(set(currency_to_countries) - set(iso_info_map))
    if missing_from_iso:
        print(f"   WARNING: codes in countries.txt missing from ISO 4217: {missing_from_iso}", file=sys.stderr)

    print("3. Fetching Wikidata P498 index")
    p498_map = fetch_wikidata_p498_map(cache_dir, args.offline)
    print(f"   Found {len(p498_map)} unique ISO 4217 codes on Wikidata")

    all_codes = sorted(set(iso_info_map.keys()) | set(currency_to_countries.keys()))
    code_to_qid: dict[str, str | None] = {}
    for code in all_codes:
        code_to_qid[code] = choose_primary_qid(code, p498_map.get(code, []))

    initial_qids = [q for q in code_to_qid.values() if q]
    print(f"4. Fetching {len(set(initial_qids))} Wikidata entities via batched wbgetentities")
    entities = fetch_wikidata_entities(initial_qids, cache_dir, args.offline)

    # Check if any thin obsolete-currency stub references a richer main currency item.
    extra_qids_to_fetch: list[str] = []
    stub_related: dict[str, list[str]] = {}
    for code, qid in code_to_qid.items():
        if not qid or qid not in entities:
            continue
        ent = entities[qid]
        p31_qids = {
            s.get("mainsnak", {}).get("datavalue", {}).get("value", {}).get("id", "")
            for s in ent.get("claims", {}).get("P31", [])
            if isinstance(s.get("mainsnak", {}).get("datavalue", {}).get("value"), dict)
        }
        if len(ent.get("labels", {})) < 10 and "Q28783456" in p31_qids:
            rel = extract_related_currency_qids(ent)
            if rel:
                stub_related[code] = rel
                for rq in rel:
                    if rq not in entities:
                        extra_qids_to_fetch.append(rq)

    if extra_qids_to_fetch:
        print(f"   Fetching {len(set(extra_qids_to_fetch))} related currency items for thin stubs")
        entities.update(fetch_wikidata_entities(extra_qids_to_fetch, cache_dir, args.offline))

    all_codes_set = set(all_codes)
    smooth_en = load_smooth_app_arb(args.smooth_app_en)
    smooth_fr = load_smooth_app_arb(args.smooth_app_fr)

    entries: list[dict[str, Any]] = []
    status_counts: dict[str, int] = defaultdict(int)
    missing_en: list[str] = []
    active_missing_symbol: list[str] = []
    missing_wikidata: list[str] = []

    for code in all_codes:
        iso_info = iso_info_map.get(
            code,
            {
                "in_list_one": True,
                "in_list_three": False,
                "iso_name": code,
                "numeric_code": "",
                "minor_units": None,
                "is_fund": False,
                "withdrawal_date": None,
            },
        )
        country_codes = currency_to_countries.get(code, [])
        status = classify_status(code, country_codes, iso_info)
        status_counts[status] += 1

        qid = code_to_qid.get(code)
        ent = entities.get(qid) if qid else None
        allow_labels = code not in NO_LABEL_BORROW_CODES

        # For thin obsolete stubs (< 10 labels), borrow labels only if the related item is NOT
        # an active currency with a different ISO code and has more labels.
        label_ent = ent
        if status == "historical" and ent and len(ent.get("labels", {})) < 10 and code in stub_related:
            for rq in stub_related[code]:
                rent = entities.get(rq)
                if not rent:
                    continue
                # Do not steal labels from a different active ISO code's primary item.
                r_p498 = {
                    s.get("mainsnak", {}).get("datavalue", {}).get("value")
                    for s in rent.get("claims", {}).get("P498", [])
                    if isinstance(s.get("mainsnak", {}).get("datavalue", {}).get("value"), str)
                }
                if r_p498 and code not in r_p498:
                    continue
                if len(rent.get("labels", {})) > len(label_ent.get("labels", {})):
                    label_ent = rent

        terms = collect_lang_terms(
            code=code,
            entity=label_ent,
            iso_name=iso_info["iso_name"],
            allow_labels=allow_labels,
            all_iso_codes=all_codes_set,
            smooth_en=smooth_en,
            smooth_fr=smooth_fr,
        )

        # If a historical currency ended up with no labels other than en, ensure fallback iso_name is present.
        if "en" not in terms and iso_info["iso_name"]:
            terms["en"] = [iso_info["iso_name"]]
        if "en" not in terms:
            missing_en.append(code)

        claims = ent.get("claims", {}) if ent else {}
        label_claims = label_ent.get("claims", {}) if label_ent else {}
        symbol = extract_wikidata_symbol(code, claims) or extract_wikidata_symbol(code, label_claims)
        start_date = extract_wikidata_time(claims, "P580") if ent and allow_labels else None
        end_date = iso_info["withdrawal_date"] or (extract_wikidata_time(claims, "P582") if ent and allow_labels else None)

        replaced_by = REPLACED_BY_OVERRIDES.get(code)
        if not replaced_by and p498_map.get(code):
            for cand in p498_map[code]:
                if cand["qid"] == qid and cand["replaced_by"]:
                    # Pick successor that is not itself.
                    others = sorted(r for r in cand["replaced_by"] if r != code)
                    if others:
                        replaced_by = others[0]
                    break

        props: dict[str, str] = {
            "currency_code": code,
            "status": status,
        }
        if country_codes:
            props["country_codes"] = ",".join(country_codes)
        if iso_info["numeric_code"]:
            props["numeric_code"] = iso_info["numeric_code"]
        if iso_info["minor_units"] is not None:
            props["minor_units"] = str(iso_info["minor_units"])
        if symbol:
            props["symbol"] = symbol
        elif status == "active":
            active_missing_symbol.append(code)
        if start_date:
            props["start_date"] = start_date
        if status == "historical" and end_date:
            props["end_date"] = end_date
        if status == "historical" and replaced_by:
            props["replaced_by"] = replaced_by
        if qid and code not in NO_LABEL_BORROW_CODES:
            props["wikidata"] = qid
        else:
            missing_wikidata.append(code)

        wd_nlabels = len(label_ent.get("labels", {})) if (label_ent and allow_labels) else 0
        entries.append(
            {
                "code": code,
                "status": status,
                "terms": terms,
                "props": props,
                "wd_nlabels": wd_nlabels,
            }
        )

    removed_dups, en_collisions = resolve_cross_entry_collisions(entries)
    content = format_taxonomy(entries, l1_published, l3_published)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(content, encoding="utf-8")

    # Summary stats
    total_langs = set()
    active_langs_counts = []
    for e in entries:
        total_langs.update(e["terms"].keys())
        if e["status"] == "active":
            active_langs_counts.append(len(e["terms"]))

    print(f"\n5. Wrote {output_path} ({len(entries)} currencies, {len(content.splitlines())} lines)")
    print(f"   Status breakdown: {dict(sorted(status_counts.items()))}")
    print(f"   Distinct languages used: {len(total_langs)}")
    if active_langs_counts:
        avg_active = sum(active_langs_counts) / len(active_langs_counts)
        print(
            f"   Active currencies language coverage: min={min(active_langs_counts)}, "
            f"avg={avg_active:.1f}, max={max(active_langs_counts)}"
        )
    print(f"   Cross-entry duplicate synonyms removed: {removed_dups}")
    if en_collisions:
        print(f"   English collisions resolved ({len(en_collisions)}):")
        for msg in en_collisions[:20]:
            print(f"     - {msg}")
        if len(en_collisions) > 20:
            print(f"     ... and {len(en_collisions) - 20} more")
    if missing_en:
        print(f"   Missing en: {missing_en}")
    if active_missing_symbol:
        print(f"   Active currencies missing symbol ({len(active_missing_symbol)}): {active_missing_symbol}")
    if missing_wikidata:
        print(f"   Currencies without distinct Wikidata Q-id ({len(missing_wikidata)}): {missing_wikidata}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
