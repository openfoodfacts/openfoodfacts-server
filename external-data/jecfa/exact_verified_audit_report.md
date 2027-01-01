# JECFA `exact_verified` Candidates Audit Report (Regenerated)

Re-audit of all **315** regenerated `exact_verified` candidates in `external-data/jecfa/jecfa_candidates.json` (source: `external-data/jecfa/jecfa_snapshot.json`, `777` JECFA records against `749` taxonomy blocks in `taxonomies/additives.txt`) after applying non-toxicological evaluation filtering, modified-starch fixes, and umbrella parent-child safeguards in `scripts/taxonomies/curate_jecfa_additives.py`.

## 1. Executive Summary & Before/After Audit Outcome

| Audit Disposition | Before Fixes (338) | After Fixes (315) | Share (315) | Change |
| --- | ---: | ---: | ---: | --- |
| **Suitable for approval** | 281 | **298** | 94.6% | +17 net (false dates on E128/E160*/E303/E356-357/E556/E559/E1403-1440 corrected to verified toxicological years; E551/E552/E554/E905f-g/E1206 corrected) |
| **Requires further review** | 38 | **17** | 5.4% | -21 (insufficient-evidence `NOT PREPARED` and inconclusive entries moved out of `exact_verified` into `ambiguous_*` automatically) |
| **Should be rejected (as proposed)** | 19 | **0** | 0.0% | **-19 -> 0 remaining rejections** (`E905c` moved to `ambiguous_multiple_jecfa`; all 18 wrong non-tox years resolved) |
| **Total `exact_verified` audited** | **338** | **315** | **100.0%** | 23 problematic candidates removed from auto-verification (`338 -> 315`) |

### Summary of the 23 Candidates Downgraded Out of `exact_verified`
- **`ambiguous_multiple_jecfa` (1)**: `en:E905c` (*Petroleum wax* — now matches both `282 MICROCRYSTALLINE WAX` and `3021 PARAFFIN WAX` after `normalize_ins('905(c)') -> '905c'`, plus generic parent vs specific child conflict protection).
- **`ambiguous_specs_only_no_tox` (+8 newly downgraded -> 16 total in snapshot)**: `en:E174` (`DECISION POSTPONED`), `en:E422` (`Evaluation not finalized`), `en:E483` (`could draw no conclusions`), `en:E513` (missing report/ADI/tox), `en:E939` (`See TRS 896-JECFA 53/2` specs-only), `en:E942` (`could not carry out`), `en:E1207` (`unable to complete evaluation`), `en:E1520` (`Evaluation not finalized`).
- **`ambiguous_insufficient_tox_evidence` (14 newly downgraded from `exact_verified`, plus `en:E161b(ii)` & `en:E553(iii)` = 16 total in snapshot)**: `en:E153`, `en:E290`, `en:E366`, `en:E367`, `en:E472g`, `en:E515`, `en:E521`, `en:E905b`, `en:E929`, `en:E930`, `en:E941`, `en:E944`, `en:E1104`, `en:E1442` (`tox_monograph='NOT PREPARED'` without an explanatory toxicological/group rationale).

## 2. Audit of `specs_only_latest=True` / Fallback Entries in Regenerated Pool (32)

| Canon ID | JECFA ID & Name | Skipped Latest | Selected Tox Year | Tox Reference (at Selected Year) | Disposition |
| --- | --- | ---: | ---: | --- | --- |
| `en:E128` | [`228`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/228) RED 2G | 2018 | **1981** | `FAS 16-JECFA 25/169` | **Approve** |
| `en:E160a(iii)` | [`65`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/65) beta-CAROTENE from BLAKESLEA TRISPORA | 2026 | **2019** | `FAS 78-JECFA 87/89` | **Approve** |
| `en:E160e` | [`941`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/941) beta-apo-8'-CAROTENAL | 2026 | **2019** | `FAS 78-JECFA 87/89` | **Approve** |
| `en:E228` | [`2445`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2445) POTASSIUM HYDROGEN SULFITE | 2026 | **1998** | `FAS 42-JECFA 51/95` | **Approve** |
| `en:E303` | [`3233`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3233) POTASSIUM ASCORBATE | 2015 | **1981** | `FAS 5/NMRS 53A-JECFA 17/143 (1973)` | **Approve** |
| `en:E330` | [`3594`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594) CITRIC ACID | 2014 | **1973** | `FAS 5/NMRS 53A-JECFA 17/170` | **Approve** |
| `en:E341(iii)` | [`607`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/607) TRICALCIUM PHOSPHATE | 2026 | **1982** | `FAS 17-JECFA 26/151` | **Approve** |
| `en:E353` | [`6462`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6462) METATARTARIC ACID | 2019 | **2017** | `FAS 75 JECFA 84/145` | **Approve** |
| `en:E355` | [`194`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/194) ADIPIC ACID | 2025 | **1999** | `FAS 44-JECFA 53/229` | **Further review** |
| `en:E356` | [`2972`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2972) SODIUM ADIPATE | 2015 | **1977** | `FAS 12-JECFA 21/3 (ADIPIC ACID)` | **Approve** |
| `en:E357` | [`3636`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3636) POTASSIUM ADIPATE | 2015 | **1977** | `FAS 12-JECFA 21/3 (ADIPIC ACID)` | **Approve** |
| `en:E418` | [`2056`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2056) GELLAN GUM | 2025 | **2019** | `FAS 78-JECFA 87/157` | **Approve** |
| `en:E427` | [`5876`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/5876) CASSIA GUM | 2019 | **2010** | `FAS 64-JECFA 73` | **Approve** |
| `en:E551` | [`2462`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2462) SILICON DIOXIDE, AMORPHOUS | 2017 | **1985** | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` | **Approve** |
| `en:E552` | [`1559`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1559) CALCIUM SILICATE | 2015 | **1985** | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` | **Approve** |
| `en:E554` | [`2371`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2371) SODIUM ALUMINIUM SILICATE | 2017 | **1985** | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` | **Approve** |
| `en:E556` | [`1347`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1347) CALCIUM ALUMINIUM SILICATE | 2015 | **1985** | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` | **Approve** |
| `en:E559` | [`843`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/843) ALUMINIUM SILICATE | 2015 | **1985** | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` | **Approve** |
| `en:E905f` | [`3896`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3896) MINERAL OIL (medium- and low-viscosity, Class II) | 2012 | **2009** | `FAS 62-JECFA 71` | **Approve** |
| `en:E905g` | [`3997`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3997) MINERAL OIL (medium- and low-viscosity, Class III) | 2012 | **2009** | `FAS 62-JECFA 71` | **Approve** |
| `en:E927a` | [`538`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/538) AZODICARBONAMIDE | 2023 | **1965** | `FAS 67.29/NMRS 40A,B,C-JECFA 9/104` | **Further review** |
| `en:E999(ii)` | [`4832`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4832) QUILLAIA EXTRACT (Type 2) | 2014 | **2005** | `TRS 934-JECFA 65/28` | **Approve** |
| `en:E1203` | [`4829`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4829) POLYVINYL ALCOHOL | 2020 | **2003** | `FAS 52-JECFA 61/137` | **Approve** |
| `en:E1206` | [`6472`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6472) NEUTRAL METHACRYLATE COPOLYMER | 2023 | **2018** | `FAS 77 JECFA 86/235` | **Further review** |
| `en:E1403` | [`273`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/273) BLEACHED STARCH | 2018 | **1982** | `FAS 5/NMRS 53A-JECFA 17/342 (1973)` | **Approve** |
| `en:E1410` | [`2816`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2816) MONOSTARCH PHOSPHATE | 2018 | **1982** | `FAS 5/NMRS 53A-JECFA 17/363 (1973)` | **Approve** |
| `en:E1412` | [`3281`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3281) DISTARCH PHOSPHATE | 2018 | **1982** | `FAS 5/NMRS 53A-JECFA 17/345 (1973)` | **Approve** |
| `en:E1413` | [`1068`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1068) PHOSPHATED DISTARCH PHOSPHATE | 2018 | **1982** | `FAS 17-JECFA 26/135` | **Approve** |
| `en:E1414` | [`1765`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1765) ACETYLATED DISTARCH PHOSPHATE | 2018 | **1982** | `FAS 17-JECFA 26/107` | **Approve** |
| `en:E1422` | [`78`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/78) ACETYLATED DISTARCH ADIPATE | 2018 | **1982** | `FAS 17-JECFA 26/95` | **Approve** |
| `en:E1440` | [`3694`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3694) HYDROXYPROPYL STARCH | 2018 | **1982** | `FAS 17-JECFA 26/129` | **Approve** |
| `en:E1505` | [`3286`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3286) TRIETHYL CITRATE | 2023 | **1999** | `FAS 44-JECFA 53/229` | **Approve** |

## 3. Candidates That Should Be Rejected — 0

Zero identity false positives or factually non-toxicological evaluation years remain in the regenerated `exact_verified` pool.

## 4. Candidates Requiring Further Review (Policy / Taxonomy Caveats) — 17

| Canon ID | JECFA ID & Name | Selected Year | Review Category | Evidence & Reasoning |
| --- | --- | ---: | --- | --- |
| `en:E125` | [`223`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/223) PONCEAU SX | `1980` | OFF taxonomy synonym conflation (`Scarlet GN`) | JECFA `223` (`PONCEAU SX`, INS `125`, `1980`, `NO ADI ALLOCATED`) matches INS `125`, but OFF `en:E125` lists `Scarlet GN` ahead of `Ponceau SX`. |
| `en:E164` | [`6197`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6197) GARDENIA YELLOW | `2014` | OFF taxonomy synonym conflation (`saffron`) | JECFA `6197` (`GARDENIA YELLOW`, INS `164`, `2014`, `ADI NOT ALLOCATED`) matches INS `164`, but OFF `en:E164` lists `saffron` alongside `Gardenia Yellow`. |
| `en:E225` | [`2483`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2483) POTASSIUM SULFITE | `1998` | OFF taxonomy synonym corruption | JECFA `2483` (`POTASSIUM SULFITE`, INS `225`, `1998`) is the exact match for INS `225`, **but** OFF `en:E225` erroneously lists `Calcium Disulphite`/`Calcium Pyrosulphite` ahead of `Potassium sulfite`. |
| `en:E236` | [`1561`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1561) FORMIC ACID | `1997` | Flavouring-agent evaluation (`1997`) vs general ADI (`1979`) | Latest tox eval `1997` (`FAS 40 FLAVOUR`) assessed flavouring intake while maintaining `1979` general group ADI (`0-3 mg/kg bw`). Confirm flavouring date policy. |
| `en:E260` | [`4785`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4785) ACETIC ACID | `2004` | Wash-solution / flavouring evaluation (`2004`) | `2004` (`TRS 928-JECFA 63/26`) assessed antimicrobial washing residues using `1997` flavouring monograph (`FAS 40-JECFA 49/147`). Confirm scope. |
| `en:E270` | [`3367`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3367) LACTIC ACID | `2001` | Flavouring-agent evaluation (`2001`) vs general ADI (`1973`) | `2001` (`FAS 48-JECFA 57/333`) assessed flavouring use while listing `ADI NOT LIMITED (1973)`. Confirm flavouring date policy. |
| `en:E280` | [`3438`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3438) PROPIONIC ACID | `1997` | Flavouring-agent evaluation (`1997`) vs general ADI (`1973`) | `1997` (`FAS 40-JECFA 49/147`) assessed flavouring use while maintaining `1973` group ADI. Confirm flavouring date policy. |
| `en:E297` | [`1723`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1723) FUMARIC ACID | `1999` | Flavouring-agent evaluation (`1999`) vs general ADI (`1989`) | `1999` (`FAS 44-JECFA 53/229`) assessed flavouring use while maintaining `1989` group ADI `NOT SPECIFIED`. Confirm flavouring date policy. |
| `en:E355` | [`194`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/194) ADIPIC ACID | `1999` | Flavouring/general combined (`1999`) after skipped `2025` exposure-only | `2025` (`Considered for exposure only`) is now excluded, falling back to `1999` (`FAS 44-JECFA 53/229`: general 1977 ADI + 1999 flavour use). Confirm `1999` vs `1977`. |
| `en:E472f` | [`3714`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3714) TARTARIC, ACETIC and FATTY ACID ESTERS of GLYCEROL, mixed | `2001` | Combined INS / withdrawn standalone ADI | JECFA `3714` (`2001`) has `ADI WITHDRAWN` because INS `472f` specs were combined into INS `472e` under JECFA `1126` (`INS='472e, f'`, `2003`). Confirm linking `3714` vs `1126`. |
| `en:E620` | [`668`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/668) L-GLUTAMIC ACID | `2004` | Flavouring macronutrient evaluation (`2004`) vs general ADI (`1987`) | `2004` (`FAS 54-JECFA 63/435`) assessed flavouring use while maintaining `1987` glutamate group ADI. Confirm policy. |
| `en:E636` | [`2915`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2915) MALTOL | `2018` | Flavouring evaluation (`2018`) withdrew old additive ADI | `2018` (`FAS 77 JECFA 86/429`) assessed maltol as a flavouring agent and withdrew the earlier `1981` additive ADI. |
| `en:E927a` | [`538`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/538) AZODICARBONAMIDE | `1965` | Historical JECFA date (`1965`) + skipped `CCFA53` withdrawal | CCFA53 (`2023`) withdrew ADI support without a new JECFA evaluation, so the tool recovered `1965` (`FAS 67.29/...`). Confirm whether `1965` matches project display expectations for withdrawn additives. |
| `en:E960` | [`267`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/267) STEVIOL GLYCOSIDES | `2026` | Replaced tag & sibling hierarchy | OFF `en:E960` carries `# E960 was replaced by E960a/c/d` and variants `en:E960a–d` remain in `ambiguous_variant`; `2026` confirms `0–4 mg/kg bw` for purified Reb M enzyme strains (`tox=None`). Confirm linking policy. |
| `en:E1001` | [`1951`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1951) CHOLINE salts | `1971` | Umbrella parent / no tox monograph | OFF `en:E1001` (*Choline salt*) has 6 child salt entries (`en:E1001(i)–(vi)`) in `ambiguous_variant`; JECFA `1951` (`1971`) has `tox='NOT PREPARED'` and `spec='NOT PREPARED'` with GMP note. |
| `en:E1206` | [`6472`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6472) NEUTRAL METHACRYLATE COPOLYMER | `2018` | JECFA date (`2018`) + skipped `CCFA53` withdrawal | CCFA53 (`2023`) withdrew ADI support without a new JECFA evaluation, so the tool recovered `2018` (`FAS 77 JECFA 86/235`). Confirm `2018` display alongside CCFA withdrawal. |
| `en:E1518` | [`3893`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3893) TRIACETIN | `2002` | Flavouring-agent evaluation (`2002`) vs general ADI (`1975`) | `2002` (`TRS 913-JECFA 59/112` citing `FAS 48` 2001) assessed flavouring use while listing `NOT SPECIFIED (1975)`. Confirm flavouring date policy. |

## 5. Candidates Suitable for Approval — 298

All **298** candidates below have verified INS and chemical-name alignment, zero parent/child collisions, and a verified latest JECFA toxicological evaluation year.

| # | Canon ID | INS | JECFA ID | JECFA Chemical Name | Year | ADI / Outcome | FAS / Report Reference |
| ---: | --- | --- | ---: | --- | ---: | --- | --- |
| 1 | `en:E101(i)` | `101i` | [`4091`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4091) | RIBOFLAVIN | `2021` | NOT SPECIFIED | `FAS 83-JECFA 92/85` |
| 2 | `en:E101(iii)` | `101iii` | [`4092`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4092) | RIBOFLAVIN from BACILLUS SUBTILIS | `2021` | NOT SPECIFIED | `FAS 83-JECFA 92/85` |
| 3 | `en:E102` | `102` | [`3885`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3885) | TARTRAZINE | `2016` | 0–10 mg/kg bw | `FAS 73 JECFA 82/219` |
| 4 | `en:E104` | `104` | [`3466`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3466) | QUINOLINE YELLOW | `2016` | 0–3 mg/kg bw | `FAS 73 JECFA 82/87` |
| 5 | `en:E107` | `107` | [`3225`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3225) | YELLOW 2G | `1979` | NO ADI ALLOCATED | `FAS 12-JECFA 21/113 (1977)` |
| 6 | `en:E110` | `110` | [`2703`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2703) | SUNSET YELLOW FCF | `2011` | 0–4 mg/kg bw | `TRS 966-JECFA 74/47` |
| 7 | `en:E120` | `120` | [`1079`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1079) | CARMINES | `2000` | 0-5 mg/kg bw (1982) | `FAS 17-JECFA 26/59 (1982)` |
| 8 | `en:E122` | `122` | [`1704`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1704) | AZORUBINE | `1983` | 0-4 mg/kg bw | `FAS 18-JECFA 27/15` |
| 9 | `en:E123` | `123` | [`996`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/996) | AMARANTH | `1984` | 0-0.5 mg/kg bw | `FAS 19-JECFA 28/3` |
| 10 | `en:E124` | `124` | [`4941`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4941) | PONCEAU 4R | `2011` | 0–4 mg/kg bw | `TRS 966-JECFA 74/32` |
| 11 | `en:E127` | `127` | [`3740`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3740) | ERYTHROSINE | `2018` | 0-0.1 mg/kg bw | `FAS 77 JECFA 86/49` |
| 12 | `en:E128` | `128` | [`228`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/228) | RED 2G | `1981` | 0-0.1 mg/kg bw | `FAS 16-JECFA 25/169` |
| 13 | `en:E129` | `129` | [`2361`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2361) | ALLURA RED AC | `2016` | 0–7 mg/kg bw | `FAS 73 JECFA 82/4` |
| 14 | `en:E131` | `131` | [`2513`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2513) | PATENT BLUE V | `1982` | NO ADI ALLOCATED | `FAS 6/NMRS 54A-JECFA 18/106 (1974)` |
| 15 | `en:E132` | `132` | [`2109`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2109) | INDIGOTINE | `2018` | 0-5 mg/kg bw | `FAS 77 JECFA 86/161` |
| 16 | `en:E133` | `133` | [`3309`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3309) | BRILLIANT BLUE FCF | `2017` | 0–6 mg/kg bw | `FAS 75 JECFA 84/3` |
| 17 | `en:E141(ii)` | `141ii` | [`953`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/953) | CHLOROPHYLLINS, COPPER COMPLEXES, SODIUM and POTASSIUM salts | `1978` | 0-15 mg/kg bw | `FAS 6/NMRS 54A-JECFA 18/74 (1974)` |
| 18 | `en:E142` | `142` | [`611`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/611) | GREEN S | `1974` | NO ADI ALLOCATED | `FAS 6/NMRS 54A-JECFA 18/89` |
| 19 | `en:E143` | `143` | [`1356`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1356) | FAST GREEN FCF | `2017` | 0–25 mg/kg bw | `FAS 75 JECFA 84/69` |
| 20 | `en:E150a` | `150a` | [`423`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/423) | CARAMEL COLOUR, Class I | `1985` | NOT SPECIFIED | `FAS 20-JECFA 29/99` |
| 21 | `en:E150c` | `150c` | [`498`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/498) | CARAMEL COLOUR, Class III | `1985` | 0-200 mg/kg bw | `FAS 20-JECFA 29/99` |
| 22 | `en:E150d` | `150d` | [`1668`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1668) | CARAMEL COLOUR, Class IV | `1985` | 0-200 mg/kg bw | `FAS 20-JECFA 29/99` |
| 23 | `en:E151` | `151` | [`399`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/399) | BRILLIANT BLACK PN | `2019` | 0-1 mg/kg bw | `FAS 78-JECFA 87/63` |
| 24 | `en:E154` | `154` | [`1274`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1274) | BROWN FK | `1986` | NO ADI ALLOCATED | `Brown FK` |
| 25 | `en:E155` | `155` | [`3815`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3815) | BROWN HT | `1984` | 0-1.5 mg/kg bw | `FAS 12-JECFA 21/68 (1977)` |
| 26 | `en:E160a(iii)` | `160aiii` | [`65`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/65) | beta-CAROTENE from BLAKESLEA TRISPORA | `2019` | WITHDRAWN | `FAS 78-JECFA 87/89` |
| 27 | `en:E160e` | `160e` | [`941`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/941) | beta-apo-8'-CAROTENAL | `2019` | 0–0.3 mg/kg bw | `FAS 78-JECFA 87/89` |
| 28 | `en:E161b(i)` | `161bi` | [`4904`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4904) | LUTEIN from TAGETES ERECTA | `2018` | NOT SPECIFIED (group ADI for lutein from Tage... | `FAS 77 JECFA 86/195` |
| 29 | `en:E161g` | `161g` | [`1268`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1268) | CANTHAXANTHIN | `1995` | 0-0.03 mg/kg bw | `FAS 35-JECFA 44/155` |
| 30 | `en:E162` | `162` | [`877`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/877) | BEET RED | `1987` | NOT SPECIFIED | `FAS 22-JECFA 31/61` |
| 31 | `en:E165` | `165` | [`6604`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6604) | GARDENIA (GENIPIN) BLUE | `2025` | 0–7 mg/kg bw | `FAS 91-JECFA 100/83` |
| 32 | `en:E170(i)` | `170i` | [`457`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/457) | CALCIUM CARBONATE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/152` |
| 33 | `en:E170(ii)` | `170ii` | [`1528`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1528) | CALCIUM HYDROGEN CARBONATE | `1985` | NO ADI ALLOCATED | `TRS 733-JECFA 29/25` |
| 34 | `en:E171` | `171` | [`2723`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2723) | TITANIUM DIOXIDE | `2023` | NOT LIMITED (not specified) | `FAS 88-JECFA 97/3` |
| 35 | `en:E172(i)` | `172i` | [`4080`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4080) | IRON OXIDE BLACK | `1979` | 0-0.5 mg/kg bw | `FAS 6/NMRS 54A-JECFA 18/100 (1974)` |
| 36 | `en:E172(ii)` | `172ii` | [`947`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/947) | IRON OXIDE RED | `1979` | 0-0.5 mg/kg bw | `FAS 6/NMRS 54A-JECFA 18/100 (1974)` |
| 37 | `en:E172(iii)` | `172iii` | [`948`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/948) | IRON OXIDE YELLOW | `1979` | 0-0.5 mg/kg bw | `FAS 6/NMRS 54A-JECFA 18/100 (1974)` |
| 38 | `en:E180` | `180` | [`2870`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2870) | LITHOL RUBINE BK | `1986` | NO ADI ALLOCATED | `FAS 21-JECFA 30/115` |
| 39 | `en:E200` | `200` | [`2443`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2443) | SORBIC ACID | `1973` | 0-25 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/121` |
| 40 | `en:E201` | `201` | [`4755`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4755) | SODIUM SORBATE | `1985` | 0-25 mg/kg bw | `NMRS 53A/FAS 5-JECFA 17/121 (1973)` |
| 41 | `en:E202` | `202` | [`2724`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2724) | POTASSIUM SORBATE | `1973` | 0-25 mg/kg bw | `NMRS 53A/FAS 5-JECFA 17/121` |
| 42 | `en:E203` | `203` | [`2088`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2088) | CALCIUM SORBATE | `1973` | 0-25 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/121` |
| 43 | `en:E210` | `210` | [`4530`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4530) | BENZOIC ACID | `2021` | 0–20 mg/kg bw | `FAS 83-JECFA 92/3` |
| 44 | `en:E211` | `211` | [`1098`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1098) | SODIUM BENZOATE | `2021` | 0–20 mg/kg bw | `FAS 83-JECFA 92/5` |
| 45 | `en:E212` | `212` | [`2283`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2283) | POTASSIUM BENZOATE | `2021` | 0–20 mg/kg bw | `FAS 83-JECFA 92/5` |
| 46 | `en:E213` | `213` | [`452`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/452) | CALCIUM BENZOATE | `1996` | 0-5 mg/kg bw | `TRS 909-JECFA 57/73 (2001)` |
| 47 | `en:E214` | `214` | [`2695`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2695) | ETHYL p-HYDROXYBENZOATE | `1973` | 0-10 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/81` |
| 48 | `en:E216` | `216` | [`3045`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3045) | PROPYL p-HYDROXYBENZOATE | `2006` | WITHDRAWN (2006) | `FAS 58-JECFA 67` |
| 49 | `en:E218` | `218` | [`342`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/342) | METHYL p-HYDROXYBENZOATE | `1973` | 0-10 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/81` |
| 50 | `en:E220` | `220` | [`985`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/985) | SULFUR DIOXIDE | `1998` | 0-0.7 mg/kg bw | `FAS 42-JECFA 51/95` |
| 51 | `en:E221` | `221` | [`2993`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2993) | SODIUM SULFITE | `1998` | 0-0.7 mg/kg bw | `FAS 42-JECFA 51/95` |
| 52 | `en:E223` | `223` | [`1824`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1824) | SODIUM METABISULFITE | `1998` | 0-0.7 mg/kg bw | `FAS 42-JECFA 51/95` |
| 53 | `en:E224` | `224` | [`2272`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2272) | POTASSIUM METABISULFITE | `1998` | 0-0.7 mg/kg bw | `FAS 42-JECFA 51/95` |
| 54 | `en:E227` | `227` | [`81`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/81) | CALCIUM HYDROGEN SULFITE | `1998` | 0-0.7 mg/kg bw | `FAS 42-JECFA 51/95` |
| 55 | `en:E228` | `228` | [`2445`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2445) | POTASSIUM HYDROGEN SULFITE | `1998` | 0-0.7 mg/kg bw | `FAS 42-JECFA 51/95` |
| 56 | `en:E230` | `230` | [`957`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/957) | DIPHENYL | `1964` | 0-0.05 mg/kg bw | `FAS 24.65/NMRS 38A-JECFA 8/69` |
| 57 | `en:E235` | `235` | [`3255`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3255) | NATAMYCIN | `2024` | 0–0.3 mg/kg bw | `FAS 90-JECFA 99/79` |
| 58 | `en:E239` | `239` | [`1720`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1720) | HEXAMETHYLENETETRAMINE | `1973` | 0-0.15 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/63` |
| 59 | `en:E242` | `242` | [`1032`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1032) | DIMETHYL DICARBONATE | `1990` | NOT SPECIFIED | `FAS 28-JECFA 37/231` |
| 60 | `en:E243` | `243` | [`5865`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/5865) | ETHYL LAUROYL ARGINATE | `2008` | 0-4 mg/kg bw | `FAS 60-JECFA 69/` |
| 61 | `en:E249` | `249` | [`2842`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2842) | POTASSIUM NITRITE | `2002` | 0-0.07 mg/kg bw | `FAS 50-JECFA 59/49` |
| 62 | `en:E250` | `250` | [`4792`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4792) | SODIUM NITRITE | `2002` | 0-0.07 mg/kg bw | `FAS 50-JECFA 59/49` |
| 63 | `en:E251` | `251` | [`1569`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1569) | SODIUM NITRATE | `1995` | 0-3.7 mg/kg bw | `FAS 35-JECFA 44/325` |
| 64 | `en:E252` | `252` | [`390`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/390) | POTASSIUM NITRATE | `1995` | 0-3.7 mg/kg bw | `FAS 35-JECFA 44/325` |
| 65 | `en:E262(i)` | `262i` | [`2970`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2970) | SODIUM ACETATE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/31` |
| 66 | `en:E262(ii)` | `262ii` | [`1654`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1654) | SODIUM DIACETATE | `1973` | 0-15 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/119` |
| 67 | `en:E263` | `263` | [`2804`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2804) | CALCIUM ACETATE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/415` |
| 68 | `en:E264` | `264` | [`438`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/438) | AMMONIUM ACETATE | `1982` | NOT SPECIFIED | `TRS 683-JECFA 26/30` |
| 69 | `en:E281` | `281` | [`3999`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3999) | SODIUM PROPIONATE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/110` |
| 70 | `en:E282` | `282` | [`2163`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2163) | CALCIUM PROPIONATE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/110` |
| 71 | `en:E283` | `283` | [`2401`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2401) | POTASSIUM PROPIONATE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/110` |
| 72 | `en:E300` | `300` | [`59`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/59) | ASCORBIC ACID | `1981` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/143 (1973)` |
| 73 | `en:E301` | `301` | [`2372`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2372) | SODIUM ASCORBATE | `1981` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/143 (1973)` |
| 74 | `en:E302` | `302` | [`1348`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1348) | CALCIUM ASCORBATE | `1981` | NOT SPECIFIED | `FAS 16-JECFA 25/52` |
| 75 | `en:E303` | `303` | [`3233`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3233) | POTASSIUM ASCORBATE | `1981` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/143 (1973)` |
| 76 | `en:E307c` | `307c` | [`3025`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3025) | DL-alpha-TOCOPHEROL | `1986` | 0.15-2 mg/kg bw | `FAS 21-JECFA 30/55` |
| 77 | `en:E310` | `310` | [`1272`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1272) | PROPYL GALLATE | `1996` | 0-1.4 mg/kg bw (1993) | `FAS 32/JECFA 41/3 (1993)` |
| 78 | `en:E311` | `311` | [`4118`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4118) | OCTYL GALLATE | `1996` | NO ADI ALLOCATED | `TRS 868-JECFA 46/15` |
| 79 | `en:E312` | `312` | [`1885`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1885) | DODECYL GALLATE | `1996` | NO ADI ALLOCATED | `TRS 868-JECFA 46/15` |
| 80 | `en:E314` | `314` | [`861`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/861) | GUAIAC RESIN | `1973` | 0-2.5 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/190` |
| 81 | `en:E315` | `315` | [`2602`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2602) | ERYTHORBIC ACID | `1990` | NOT SPECIFIED | `FAS 28-JECFA 37/29` |
| 82 | `en:E316` | `316` | [`2641`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2641) | SODIUM ERYTHORBATE | `1990` | NOT SPECIFIED | `FAS 28-JECFA 37/29` |
| 83 | `en:E319` | `319` | [`236`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/236) | TERTIARY BUTYLHYDROQUINONE | `1997` | 0-0.7 mg/kg bw | `FAS 40-JECFA 49/3` |
| 84 | `en:E320` | `320` | [`2140`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2140) | BUTYLATED HYDROXYANISOLE | `1988` | 0-0.5 mg/kg bw | `FAS 24-JECFA 33/3` |
| 85 | `en:E321` | `321` | [`2142`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2142) | BUTYLATED HYDROXYTOLUENE | `1995` | 0-0.3 mg/kg bw | `FAS 35-JECFA 44/3` |
| 86 | `en:E322(i)` | `322i` | [`1477`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1477) | LECITHIN | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/234` |
| 87 | `en:E323` | `323` | [`2707`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2707) | ANOXOMER | `1984` | 0-8 mg/kg bw | `FAS 17-JECFA 26/30 (1982)` |
| 88 | `en:E327` | `327` | [`88`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/88) | CALCIUM LACTATE | `1974` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/461 (1973)` |
| 89 | `en:E328` | `328` | [`136`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/136) | AMMONIUM LACTATE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/461` |
| 90 | `en:E330` | `330` | [`3594`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3594) | CITRIC ACID | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/170` |
| 91 | `en:E331(i)` | `331i` | [`2709`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2709) | SODIUM DIHYDROGEN CITRATE | `1979` | NOT LIMITED | `NOT PREPARED` |
| 92 | `en:E331(iii)` | `331iii` | [`349`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/349) | TRISODIUM CITRATE | `1973` | NOT LIMITED ("Not specified") | `FAS 5/NMRS 53A-JECFA 17/170` |
| 93 | `en:E332(i)` | `332i` | [`959`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/959) | POTASSIUM DIHYDROGEN CITRATE | `1979` | NOT LIMITED | `NOT PREPARED` |
| 94 | `en:E332(ii)` | `332ii` | [`366`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/366) | TRIPOTASSIUM CITRATE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/170` |
| 95 | `en:E333` | `333` | [`2938`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2938) | CALCIUM CITRATE | `1973` | NOT LIMITED (not specified) | `FAS 5/NMRS 53A-JECFA 17/170 (1973)` |
| 96 | `en:E334` | `334` | [`4746`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4746) | L(+)-TARTARIC ACID | `2017` | 0-30 mg/kg bw | `TRS 1007-JECFA 84/43` |
| 97 | `en:E338` | `338` | [`2530`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2530) | PHOSPHORIC ACID | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 98 | `en:E339(i)` | `339i` | [`2639`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2639) | SODIUM DIHYDROGEN PHOSPHATE | `2026` | Group MTDI (see comments) | `Summary only` |
| 99 | `en:E339(ii)` | `339ii` | [`823`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/823) | DISODIUM HYDROGEN PHOSPHATE | `2026` | Group MTDI (see comments) | `Summary only` |
| 100 | `en:E339(iii)` | `339iii` | [`2989`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2989) | TRISODIUM PHOSPHATE | `2026` | Group MTDI (see comments) | `Summary only` |
| 101 | `en:E340(i)` | `340i` | [`1532`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1532) | POTASSIUM DIHYDROGEN PHOSPHATE | `2026` | Group MTDI (see comments) | `Summary only` |
| 102 | `en:E340(ii)` | `340ii` | [`1802`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1802) | DIPOTASSIUM HYDROGEN PHOSPHATE | `2026` | Group MTDI (see comments) | `Summary only` |
| 103 | `en:E340(iii)` | `340iii` | [`2985`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2985) | TRIPOTASSIUM PHOSPHATE | `2026` | Group MTDI (see comments) | `Summary only` |
| 104 | `en:E341(i)` | `341i` | [`3792`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3792) | CALCIUM DIHYDROGEN PHOSPHATE | `1982` | — | `FAS 17-JECFA 26/151` |
| 105 | `en:E341(ii)` | `341ii` | [`80`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/80) | CALCIUM HYDROGEN PHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 106 | `en:E341(iii)` | `341iii` | [`607`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/607) | TRICALCIUM PHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 107 | `en:E342(i)` | `342i` | [`680`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/680) | AMMONIUM DIHYDROGEN PHOSPHATE | `1983` | Group MTDI (see comments) | `NOT PREPARED` |
| 108 | `en:E342(ii)` | `342ii` | [`569`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/569) | DIAMMONIUM HYDROGEN PHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 109 | `en:E343(ii)` | `343ii` | [`1541`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1541) | MAGNESIUM HYDROGEN PHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 110 | `en:E343(iii)` | `343iii` | [`333`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/333) | TRIMAGNESIUM PHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 111 | `en:E353` | `353` | [`6462`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6462) | METATARTARIC ACID | `2017` | 0-30 mg/kg bw | `FAS 75 JECFA 84/145` |
| 112 | `en:E356` | `356` | [`2972`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2972) | SODIUM ADIPATE | `1977` | 0-5 mg/kg bw | `FAS 12-JECFA 21/3 (ADIPIC ACID)` |
| 113 | `en:E357` | `357` | [`3636`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3636) | POTASSIUM ADIPATE | `1977` | 0-5 mg/kg bw | `FAS 12-JECFA 21/3 (ADIPIC ACID)` |
| 114 | `en:E359` | `359` | [`928`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/928) | AMMONIUM ADIPATE | `1977` | 0-5 mg/kg bw | `FAS 617-JECFA 21/3 (ADIPIC ACID)` |
| 115 | `en:E365` | `365` | [`2762`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2762) | SODIUM FUMARATE | `1989` | NOT SPECIFIED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/135 (1965; ...` |
| 116 | `en:E380` | `380` | [`504`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/504) | TRIAMMONIUM CITRATE | `1979` | NOT LIMITED | `NOT PREPARED` |
| 117 | `en:E381` | `381` | [`1775`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1775) | FERRIC AMMONIUM CITRATE | `1985` | Group MTDI (see comments) | `NOT PREPARED` |
| 118 | `en:E385` | `385` | [`3011`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3011) | CALCIUM DISODIUM ETHYLENEDIAMINETETRAACETATE | `1973` | 0-2.5 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/173` |
| 119 | `en:E388` | `388` | [`262`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/262) | THIODIPROPIONIC ACID | `1973` | 0-3 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/205` |
| 120 | `en:E392` | `392` | [`6311`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6311) | ROSEMARY EXTRACT | `2025` | 0–0.6 mg/kg bw (expressed as carnosic acid an... | `FAS 91-JECFA 100/167` |
| 121 | `en:E400` | `400` | [`1159`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1159) | ALGINIC ACID | `1992` | NOT SPECIFIED | `FAS 30-JECFA 39/209` |
| 122 | `en:E401` | `401` | [`1823`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1823) | SODIUM ALGINATE | `1992` | NOT SPECIFIED | `FAS 30-JECFA 39/209` |
| 123 | `en:E402` | `402` | [`3122`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3122) | POTASSIUM ALGINATE | `1992` | NOT SPECIFIED | `FAS 30-JECFA 39/209` |
| 124 | `en:E403` | `403` | [`879`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/879) | AMMONIUM ALGINATE | `1992` | NOT SPECIFIED | `FAS 30-JECFA 39/209` |
| 125 | `en:E404` | `404` | [`2806`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2806) | CALCIUM ALGINATE | `1992` | NOT SPECIFIED | `FAS 30-JECFA 39/209` |
| 126 | `en:E405` | `405` | [`585`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/585) | PROPYLENE GLYCOL ALGINATE | `1993` | 0-70 mg/kg bw | `FAS 32-JECFA 41/159` |
| 127 | `en:E406` | `406` | [`1163`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1163) | AGAR | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/379` |
| 128 | `en:E407` | `407` | [`377`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/377) | CARRAGEENAN | `2014` | NOT SPECIFIED | `TRS 990-JECFA 79/14` |
| 129 | `en:E407a` | `407a` | [`4387`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4387) | Processed EUCHEUMA SEAWEED | `2007` | NOT SPECIFIED | `FAS 59-JECFA68/` |
| 130 | `en:E410` | `410` | [`940`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/940) | CAROB BEAN GUM | `2025` | NOT SPECIFIED | `FAS 91-JECFA 100/57` |
| 131 | `en:E412` | `412` | [`863`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/863) | GUAR GUM | `1975` | NOT SPECIFIED | `FAS 8/NMRS 55A-JECFA 19/38` |
| 132 | `en:E413` | `413` | [`2211`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2211) | TRAGACANTH GUM | `1985` | NOT SPECIFIED | `FAS 20-JECFA 29/253` |
| 133 | `en:E414` | `414` | [`865`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/865) | GUM ARABIC | `1989` | NOT SPECIFIED | `FAS 26-JECFA 35/77` |
| 134 | `en:E415` | `415` | [`802`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/802) | XANTHAN GUM | `2016` | NOT SPECIFIED | `FAS 73 JECFA 82/269` |
| 135 | `en:E416` | `416` | [`1`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1) | KARAYA GUM | `1988` | NOT SPECIFIED | `FAS 24-JECFA 33/97` |
| 136 | `en:E417` | `417` | [`4115`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4115) | TARA GUM | `1986` | NOT SPECIFIED | `FAS 21-JECFA 30/143` |
| 137 | `en:E418` | `418` | [`2056`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2056) | GELLAN GUM | `2019` | NOT SPECIFIED | `FAS 78-JECFA 87/157` |
| 138 | `en:E420(i)` | `420i` | [`3018`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3018) | SORBITOL | `1982` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/498 (1973)` |
| 139 | `en:E420(ii)` | `420ii` | [`3856`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3856) | SORBITOL SYRUP | `2018` | NOT SPECIFIED | `TRS 1014-JECFA 86/54` |
| 140 | `en:E421` | `421` | [`5119`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/5119) | MANNITOL | `1986` | NOT SPECIFIED | `FAS 21-JECFA 30/123` |
| 141 | `en:E424` | `424` | [`1085`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1085) | CURDLAN | `2001` | NOT SPECIFIED | `FAS 44-JECFA 53/73 (1999)` |
| 142 | `en:E425` | `425` | [`3547`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3547) | KONJAC FLOUR | `1996` | NOT SPECIFIED | `FAS 37-JECFA 46/13` |
| 143 | `en:E427` | `427` | [`5876`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/5876) | CASSIA GUM | `2010` | NOT SPECIFIED | `FAS 64-JECFA 73` |
| 144 | `en:E430` | `430` | [`3587`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3587) | POLYOXYETHYLENE (8) STEARATE | `1973` | 0-25 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/264` |
| 145 | `en:E431` | `431` | [`2416`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2416) | POLYOXYETHYLENE (40) STEARATE | `1973` | 0-25 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/264` |
| 146 | `en:E432` | `432` | [`2878`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2878) | POLYOXYETHYLENE (20) SORBITAN MONOLAURATE | `2026` | Group ADI of 0-25 mg/kg bw as total polyoxyet... | `Summary only` |
| 147 | `en:E433` | `433` | [`2507`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2507) | POLYOXYETHYLENE (20) SORBITAN MONOOLEATE | `2026` | Group ADI of 0-25 mg/kg bw as total polyoxyet... | `Summary only` |
| 148 | `en:E434` | `434` | [`3584`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3584) | POLYOXYETHYLENE (20) SORBITAN MONOPALMITATE | `2026` | Group ADI of 0-25 mg/kg bw as total polyoxyet... | `Summary only` |
| 149 | `en:E435` | `435` | [`3585`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3585) | POLYOXYETHYLENE (20) SORBITAN MONOSTEARATE | `2026` | Group ADI of 0-25 mg/kg bw as total polyoxyet... | `Summary only` |
| 150 | `en:E436` | `436` | [`3586`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3586) | POLYOXYETHYLENE (20) SORBITAN TRISTEARATE | `2026` | Group ADI of 0-25 mg/kg bw as total polyoxyet... | `Summary only` |
| 151 | `en:E440` | `440` | [`3043`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3043) | PECTINS | `2016` | NOT SPECIFIED | `TRS 1000-JECFA 82/34` |
| 152 | `en:E442` | `442` | [`2973`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2973) | AMMONIUM salts of PHOSPHATIDIC ACID | `1974` | 0-30 mg/kg bw | `FAS 6/NMRS 54A-JECFA 18/160` |
| 153 | `en:E443` | `443` | [`2686`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2686) | BROMINATED VEGETABLE OILS | `1970` | NO ADI ALLOCATED | `FAS 70.39/NMRS 48A-JECFA 14/9` |
| 154 | `en:E444` | `444` | [`508`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/508) | SUCROSE ACETATE ISOBUTYRATE | `1996` | 0-20 mg/kg bw | `FAS 32-JECFA 41/223` |
| 155 | `en:E542` | `542` | [`1044`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1044) | BONE PHOSPHATE | `1985` | Group MTDI (see comments) | `FAS 17-JECFA 26/151 (1982)` |
| 156 | `en:E450(ii)` | `450ii` | [`3616`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3616) | TRISODIUM DIPHOSPHATE | `2001` | — | `TRS 909-JECFA 57/21` |
| 157 | `en:E450(iii)` | `450iii` | [`4482`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4482) | TETRASODIUM PYROPHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 158 | `en:E450(v)` | `450v` | [`4480`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4480) | TETRAPOTASSIUM PYROPHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 159 | `en:E450(vi)` | `450vi` | [`2171`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2171) | DICALCIUM PYROPHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 160 | `en:E450(vii)` | `450vii` | [`3791`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3791) | CALCIUM DIHYDROGEN DIPHOSPHATE | `2001` | — | `NOT PREPARED. See FAS 17-JECFA 26/151` |
| 161 | `en:E450(ix)` | `450ix` | [`6180`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6180) | MAGNESIUM DIHYDROGEN DIPHOSPHATE | `2012` | Group MTDI (see comments) | `FAS 67 JECFA 76` |
| 162 | `en:E451(ii)` | `451ii` | [`2834`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2834) | PENTAPOTASSIUM TRIPHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 163 | `en:E452(i)` | `452i` | [`4669`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4669) | SODIUM POLYPHOSPHATES, glassy | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 164 | `en:E452(ii)` | `452ii` | [`2400`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2400) | POTASSIUM POLYPHOSPHATES | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 165 | `en:E452(iii)` | `452iii` | [`984`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/984) | SODIUM CALCIUM POLYPHOSPHATE | `2001` | — | `TRS 909-JECFA 57/21` |
| 166 | `en:E452(iv)` | `452iv` | [`2162`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2162) | CALCIUM POLYPHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 167 | `en:E452(v)` | `452v` | [`2670`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2670) | AMMONIUM POLYPHOSPHATE | `1982` | Group MTDI (see comments) | `FAS 17-JECFA 26/151` |
| 168 | `en:E460(ii)` | `460ii` | [`251`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/251) | POWDERED CELLULOSE | `1976` | NOT SPECIFIED | `FAS 8/NMRS 55A-JECFA 19/47 (1975,MICROCRYS...` |
| 169 | `en:E461` | `461` | [`700`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/700) | METHYL CELLULOSE | `1989` | NOT SPECIFIED | `FAS 26-JECFA 35/93` |
| 170 | `en:E462` | `462` | [`3196`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3196) | ETHYL CELLULOSE | `1989` | NOT SPECIFIED | `FAS 26-JECFA 35/82` |
| 171 | `en:E463` | `463` | [`609`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/609) | HYDROXYPROPYL CELLULOSE | `1989` | NOT SPECIFIED | `FAS 26-JECFA 35/85` |
| 172 | `en:E465` | `465` | [`2161`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2161) | METHYL ETHYL CELLULOSE | `1989` | NOT SPECIFIED | `FAS 26-JECFA 35/103` |
| 173 | `en:E466` | `466` | [`3773`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3773) | SODIUM CARBOXYMETHYL CELLULOSE | `1989` | NOT SPECIFIED | `FAS 26-JECFA 35/104` |
| 174 | `en:E468` | `468` | [`2977`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2977) | Cross-linked SODIUM CARBOXYMETHYL CELLULOSE | `2002` | NOT SPECIFIED | `FAS 50-JECFA 59/7` |
| 175 | `en:E471` | `471` | [`917`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/917) | MONO- and DIGLYCERIDES | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/238` |
| 176 | `en:E472e` | `472e` | [`1126`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1126) | DIACETYLTARTARIC and FATTY ACID ESTERS of GLYCEROL | `2003` | 0-50 mg/kg bw | `FAS 52-JECFA 61/61` |
| 177 | `en:E473` | `473` | [`2736`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2736) | SUCROSE ESTERS of FATTY ACIDS | `2020` | — | `FAS 80-JECFA 89/187` |
| 178 | `en:E474` | `474` | [`2341`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2341) | SUCROGLYCERIDES | `1997` | 0-30 mg/kg bw | `FAS 40-JECFA 49/79` |
| 179 | `en:E475` | `475` | [`3561`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3561) | POLYGLYCEROL ESTERS of FATTY ACIDS | `2024` | 0-25 mg/kg bw | `FAS 90-JECFA 99/141` |
| 180 | `en:E482(i)` | `482i` | [`3053`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3053) | CALCIUM STEAROYL-2-LACTYLATE | `1973` | 0-20 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/505` |
| 181 | `en:E484` | `484` | [`2448`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2448) | STEARYL CITRATE | `1973` | 0-50 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/202` |
| 182 | `en:E491` | `491` | [`2271`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2271) | SORBITAN MONOSTEARATE | `2026` | Temporary group ADI of 0-25 mg/kg bw as total... | `Summary only` |
| 183 | `en:E492` | `492` | [`3983`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3983) | SORBITAN TRISTEARATE | `2026` | Temporary group ADI of 0-25 mg/kg bw as total... | `Summary only` |
| 184 | `en:E493` | `493` | [`246`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/246) | SORBITAN MONOLAURATE | `2026` | Temporary group ADI of 0-25 mg/kg bw as total... | `Summary only` |
| 185 | `en:E494` | `494` | [`3008`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3008) | SORBITAN MONOOLEATE | `2026` | Temporary group ADI of 0-25 mg/kg bw as total... | `Summary only` |
| 186 | `en:E495` | `495` | [`3009`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3009) | SORBITAN MONOPALMITATE | `2026` | Temporary group ADI of 0-25 mg/kg bw as total... | `Summary only` |
| 187 | `en:E500(i)` | `500i` | [`3252`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3252) | SODIUM CARBONATE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/154` |
| 188 | `en:E500(ii)` | `500ii` | [`1892`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1892) | SODIUM HYDROGEN CARBONATE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/155` |
| 189 | `en:E500(iii)` | `500iii` | [`4004`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4004) | SODIUM SESQUICARBONATE | `1981` | NOT SPECIFIED | `NOT PREPARED` |
| 190 | `en:E501(i)` | `501i` | [`2711`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2711) | POTASSIUM CARBONATE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/159 (1965)` |
| 191 | `en:E501(ii)` | `501ii` | [`2286`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2286) | POTASSIUM HYDROGEN CARBONATE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/155` |
| 192 | `en:E503(i)` | `503i` | [`1215`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1215) | AMMONIUM CARBONATE | `1982` | NOT SPECIFIED | `FAS 17-JECFA 26/13` |
| 193 | `en:E503(ii)` | `503ii` | [`133`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/133) | AMMONIUM HYDROGEN CARBONATE | `1982` | NOT SPECIFIED | `FAS 17-JECFA 26/13` |
| 194 | `en:E504(i)` | `504i` | [`4697`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4697) | MAGNESIUM CARBONATE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/159` |
| 195 | `en:E504(ii)` | `504ii` | [`2882`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2882) | MAGNESIUM HYDROXIDE CARBONATE | `1979` | NOT SPECIFIED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/153 (1965)` |
| 196 | `en:E507` | `507` | [`2799`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2799) | HYDROCHLORIC ACID | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/141` |
| 197 | `en:E508` | `508` | [`1874`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1874) | POTASSIUM CHLORIDE | `1979` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/141 (1965; ...` |
| 198 | `en:E509` | `509` | [`458`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/458) | CALCIUM CHLORIDE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/415` |
| 199 | `en:E510` | `510` | [`3028`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3028) | AMMONIUM CHLORIDE | `1979` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/141 (HYDROC...` |
| 200 | `en:E511` | `511` | [`3331`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3331) | MAGNESIUM CHLORIDE | `1979` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C/141 (1965; HYDROCHL...` |
| 201 | `en:E512` | `512` | [`4291`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4291) | STANNOUS CHLORIDE | `2000` | — | `FAS 24-JECFA 33/329 (1988)` |
| 202 | `en:E514(ii)` | `514ii` | [`5692`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/5692) | SODIUM HYDROGEN SULFATE | `2009` | NOT SPECIFIED | `FAS 62-JECFA 71` |
| 203 | `en:E516` | `516` | [`1360`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1360) | CALCIUM SULFATE | `1973` | NOT LIMITED | `FAS 5/NMRS 53A-JECFA 17/415` |
| 204 | `en:E518` | `518` | [`3645`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3645) | MAGNESIUM SULFATE | `2007` | NOT SPECIFIED | `FAS 59-JECFA68/` |
| 205 | `en:E523` | `523` | [`299`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/299) | ALUMINIUM AMMONIUM SULFATE | `1988` | — | `FAS 24-JECFA 33/113` |
| 206 | `en:E524` | `524` | [`3939`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3939) | SODIUM HYDROXIDE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/159` |
| 207 | `en:E525` | `525` | [`2446`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2446) | POTASSIUM HYDROXIDE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/159` |
| 208 | `en:E526` | `526` | [`82`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/82) | CALCIUM HYDROXIDE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/156` |
| 209 | `en:E527` | `527` | [`437`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/437) | AMMONIA solution | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/159` |
| 210 | `en:E528` | `528` | [`2881`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2881) | MAGNESIUM HYDROXIDE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/159` |
| 211 | `en:E529` | `529` | [`94`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/94) | CALCIUM OXIDE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/158` |
| 212 | `en:E530` | `530` | [`2376`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2376) | MAGNESIUM OXIDE | `1965` | NOT LIMITED | `FAS 67.29/NMRS 40A,B,C-JECFA 9/159` |
| 213 | `en:E535` | `535` | [`2761`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2761) | SODIUM FERROCYANIDE | `1974` | 0-0.025 mg/kg bw | `NMRS 54A/FAS 6-JECFA 18/164` |
| 214 | `en:E536` | `536` | [`3529`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3529) | POTASSIUM FERROCYANIDE | `1974` | 0-0.025 mg/kg bw | `FAS 6/NMRS 54A-JECFA 18/164` |
| 215 | `en:E538` | `538` | [`2828`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2828) | CALCIUM FERROCYANIDE | `1974` | 0-0.025 mg/kg bw | `FAS 6/NMRS 54A-JECFA 18/164` |
| 216 | `en:E539` | `539` | [`1812`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1812) | SODIUM THIOSULFATE | `1998` | 0-0.7 mg/kg bw | `FAS 42-JECFA 51/95` |
| 217 | `en:E551` | `551` | [`2462`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2462) | SILICON DIOXIDE, AMORPHOUS | `1985` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` |
| 218 | `en:E552` | `552` | [`1559`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1559) | CALCIUM SILICATE | `1985` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` |
| 219 | `en:E554` | `554` | [`2371`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2371) | SODIUM ALUMINIUM SILICATE | `1985` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` |
| 220 | `en:E556` | `556` | [`1347`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1347) | CALCIUM ALUMINIUM SILICATE | `1985` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` |
| 221 | `en:E559` | `559` | [`843`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/843) | ALUMINIUM SILICATE | `1985` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/21 (1973)` |
| 222 | `en:E575` | `575` | [`1370`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1370) | GLUCONO delta-LACTONE | `1998` | NOT SPECIFIED | `FAS 42-JECFA 51/203` |
| 223 | `en:E576` | `576` | [`2763`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2763) | SODIUM GLUCONATE | `1998` | NOT SPECIFIED | `FAS 42-JECFA 51/203` |
| 224 | `en:E577` | `577` | [`4660`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4660) | POTASSIUM GLUCONATE | `1998` | NOT SPECIFIED | `FAS 42-JECFA 51/203` |
| 225 | `en:E578` | `578` | [`2190`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2190) | CALCIUM GLUCONATE | `1998` | NOT SPECIFIED | `FAS 42-JECFA 51/203` |
| 226 | `en:E579` | `579` | [`1395`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1395) | FERROUS GLUCONATE | `1987` | Group MTDI (see comments) | `FAS 8/NMRS 55A-JECFA 19/26 (1975)` |
| 227 | `en:E580` | `580` | [`2769`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2769) | MAGNESIUM GLUCONATE | `1998` | NOT SPECIFIED | `FAS 42-JECFA 51/203` |
| 228 | `en:E585` | `585` | [`1497`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1497) | FERROUS LACTATE | `1989` | Group MTDI (see comments) | `NOT PREPARED` |
| 229 | `en:E621` | `621` | [`2257`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2257) | MONOSODIUM L-GLUTAMATE | `1987` | NOT SPECIFIED | `FAS 22-JECFA 31/97` |
| 230 | `en:E622` | `622` | [`4073`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4073) | MONOPOTASSIUM L-GLUTAMATE | `1987` | NOT SPECIFIED | `FAS 22-JECFA 31/97` |
| 231 | `en:E626` | `626` | [`862`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/862) | 5'-GUANYLIC ACID | `1985` | NOT SPECIFIED | `NOT PREPARED` |
| 232 | `en:E627` | `627` | [`822`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/822) | DISODIUM 5'-GUANYLATE | `1993` | NOT SPECIFIED | `FAS 32-JECFA 41/67` |
| 233 | `en:E628` | `628` | [`1801`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1801) | DIPOTASSIUM 5'-GUANYLATE | `1985` | NOT SPECIFIED | `NOT PREPARED` |
| 234 | `en:E629` | `629` | [`1527`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1527) | CALCIUM 5'-GUANYLATE | `1985` | NOT SPECIFIED | `FAS 6/NMRS 54A-JECFA 18/27 (1974)` |
| 235 | `en:E630` | `630` | [`566`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/566) | 5'-INOSINIC ACID | `1985` | NOT SPECIFIED | `NOT PREPARED` |
| 236 | `en:E631` | `631` | [`2512`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2512) | DISODIUM 5'-INOSINATE | `1993` | NOT SPECIFIED | `FAS 32-JECFA 41/67` |
| 237 | `en:E632` | `632` | [`1803`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1803) | DIPOTASSIUM 5'-INOSINATE | `1985` | NOT SPECIFIED | `NOT PREPARED` |
| 238 | `en:E633` | `633` | [`83`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/83) | CALCIUM 5'-INOSINATE | `1985` | NOT SPECIFIED | `FAS 6/NMRS 54A-JECFA 18/32 (1974)` |
| 239 | `en:E634` | `634` | [`2165`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2165) | CALCIUM 5'-RIBONUCLEOTIDES | `1974` | NOT SPECIFIED | `FAS 6/NMRS 54A-JECFA 18/14` |
| 240 | `en:E635` | `635` | [`4140`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4140) | DISODIUM 5'-RIBONUCLEOTIDES | `1974` | NOT SPECIFIED | `FAS 6/NMRS 54A-JECFA 18/14` |
| 241 | `en:E637` | `637` | [`4705`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4705) | ETHYL MALTOL | `2005` | 0-2 mg/kg bw (1974) | `FAS 56-JECFA 65` |
| 242 | `en:E900a` | `900a` | [`2755`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2755) | POLYDIMETHYLSILOXANE | `2011` | 0–1.5 mg/kg bw | `TRS 966-JECFA 74/27` |
| 243 | `en:E901` | `901` | [`168`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/168) | BEESWAX | `2005` | NOT SPECIFIED | `FAS 56-JECFA 65` |
| 244 | `en:E902` | `902` | [`1401`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1401) | CANDELILLA WAX | `2005` | NOT SPECIFIED | `FAS 56-JECFA 65` |
| 245 | `en:E903` | `903` | [`939`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/939) | CARNAUBA WAX | `1992` | 0-7 mg/kg bw | `FAS 30-JECFA 39/245` |
| 246 | `en:E904` | `904` | [`1749`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1749) | SHELLAC, BLEACHED | `1992` | NOT SPECIFIED | `FAS 30-JECFA 39/261` |
| 247 | `en:E905a` | `905a` | [`2803`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2803) | MINERAL OIL | `1995` | MINERAL OIL (HIGH-VISCOSITY): 0-20 mg/kg bw; ... | `FAS 35-JECFA 44/193` |
| 248 | `en:E905d` | `905d` | [`4641`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4641) | MINERAL OIL (high viscosity) | `1995` | 0-20 mg/kg bw | `FAS 35-JECFA 44/193` |
| 249 | `en:E905f` | `905f` | [`3896`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3896) | MINERAL OIL (medium- and low-viscosity, Class II) | `2009` | — | `FAS 62-JECFA 71` |
| 250 | `en:E905g` | `905g` | [`3997`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3997) | MINERAL OIL (medium- and low-viscosity, Class III) | `2009` | — | `FAS 62-JECFA 71` |
| 251 | `en:E907` | `907` | [`722`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/722) | HYDROGENATED POLY-1-DECENE | `2001` | 0-6 mg/kg bw | `FAS 48-JECFA 57/39` |
| 252 | `en:E916` | `916` | [`887`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/887) | CALCIUM IODATE | `1965` | — | `FAS 67.29/NMRS 40A,B,C-JECFA 9/112` |
| 253 | `en:E917` | `917` | [`2776`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2776) | POTASSIUM IODATE | `1965` | — | `FAS 67.29/NMRS 40A,B,C-JECFA 9/113` |
| 254 | `en:E922` | `922` | [`3683`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3683) | POTASSIUM PERSULFATE | `1965` | — | `FAS 67.29/NMRS 40A,B,C-JECFA 9/119` |
| 255 | `en:E923` | `923` | [`2150`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2150) | AMMONIUM PERSULFATE | `1965` | — | `FAS 67.29/NMRS 40A,B,C-JECFA 9/119` |
| 256 | `en:E924a` | `924a` | [`4265`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4265) | POTASSIUM BROMATE | `1995` | — | `FAS 30-JECFA 39/285 (1992)` |
| 257 | `en:E925` | `925` | [`552`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/552) | CHLORINE | `1985` | — | `FAS 20-JECFA 29/51` |
| 258 | `en:E926` | `926` | [`1422`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1422) | CHLORINE DIOXIDE | `1963` | — | `NMRS 35/TRS 281-JECFA 7/159` |
| 259 | `en:E928` | `928` | [`171`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/171) | BENZOYL PEROXIDE | `2004` | NOT SPECIFIED | `FAS 54-JECFA 63/17` |
| 260 | `en:E940` | `940` | [`647`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/647) | DICHLORODIFLUOROMETHANE | `1975` | 0-1.5 mg/kg bw | `FAS 8/NMRS 55A-JECFA 19/58` |
| 261 | `en:E950` | `950` | [`926`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/926) | ACESULFAME POTASSIUM | `1990` | 0-15 mg/kg bw | `FAS 28-JECFA 37/183` |
| 262 | `en:E951` | `951` | [`62`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/62) | ASPARTAME | `2023` | 0–40 mg/kg bw | `FAS 87-JECFA 96/1` |
| 263 | `en:E952(ii)` | `952ii` | [`837`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/837) | CALCIUM CYCLAMATE | `1982` | 0-11 mg/kg bw | `FAS 17-JECFA 26/66` |
| 264 | `en:E953` | `953` | [`1289`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1289) | ISOMALT | `1985` | NOT SPECIFIED | `FAS 20-JECFA 29/207` |
| 265 | `en:E954(ii)` | `954ii` | [`1724`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1724) | CALCIUM SACCHARIN | `1993` | 0-5 mg/kg bw | `FAS 32-JECFA 41/105` |
| 266 | `en:E954(iii)` | `954iii` | [`980`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/980) | POTASSIUM SACCHARIN | `1993` | 0-5 mg/kg bw | `FAS 32-JECFA 41/105` |
| 267 | `en:E955` | `955` | [`2340`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2340) | SUCRALOSE | `1990` | 0-15 mg/kg bw | `FAS 28-JECFA 37/219` |
| 268 | `en:E956` | `956` | [`1160`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1160) | ALITAME | `2002` | 0-1 mg/kg bw (1996) | `FAS 50-JECFA 59/1` |
| 269 | `en:E957` | `957` | [`4169`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4169) | THAUMATIN | `2025` | NOT SPECIFIED (group ADI including thaumatin ... | `Summary only` |
| 270 | `en:E959` | `959` | [`6609`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6609) | Neohesperidin Dihydrochalcone | `2026` | Temporary ADI of 0–3.8 mg/kg bw per day | `Summary only` |
| 271 | `en:E961` | `961` | [`5107`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/5107) | NEOTAME | `2003` | 0-2 mg/kg bw | `FAS 52-JECFA 61/85` |
| 272 | `en:E962` | `962` | [`1849`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1849) | ASPARTAME-ACESULFAME salt | `2000` | — | `TRS 901-JECFA 55/12` |
| 273 | `en:E965(i)` | `965i` | [`4276`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4276) | MALTITOL | `1993` | NOT SPECIFIED | `FAS 32-JECFA 41/101` |
| 274 | `en:E965(ii)` | `965ii` | [`4277`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4277) | MALTITOL SYRUP | `1997` | NOT SPECIFIED | `FAS 40-JECFA 49/103` |
| 275 | `en:E966` | `966` | [`3084`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3084) | LACTITOL | `1983` | NOT SPECIFIED | `FAS 18-JECFA 27/82` |
| 276 | `en:E967` | `967` | [`2620`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2620) | XYLITOL | `1983` | NOT SPECIFIED | `FAS 18-JECFA 27/161` |
| 277 | `en:E999(i)` | `999i` | [`4831`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4831) | QUILLAIA EXTRACT (Type 1) | `2005` | 0-1 mg quillaia saponins/kg bw | `FAS 56-JECFA 65` |
| 278 | `en:E999(ii)` | `999ii` | [`4832`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4832) | QUILLAIA EXTRACT (Type 2) | `2005` | 0-1 mg quillaia saponins/kg bw | `TRS 934-JECFA 65/28` |
| 279 | `en:E1000` | `1000` | [`1950`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1950) | CHOLIC ACID | `1973` | 0-1.25 mg/kg bw | `FAS 5/NMRS 53A-JECFA 17/217` |
| 280 | `en:E1105` | `1105` | [`3398`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3398) | LYSOZYME HYDROCHLORIDE | `1992` | NOT SPECIFIED | `FAS 30-JECFA 39/25` |
| 281 | `en:E1200` | `1200` | [`2754`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2754) | POLYDEXTROSES | `1987` | NOT SPECIFIED | `FAS 16-JECFA 25/144 (1981)` |
| 282 | `en:E1201` | `1201` | [`4938`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4938) | POLYVINYLPYRROLIDONE | `1986` | 0-50 mg/kg bw | `FAS 15-JECFA 24/127 (1980)` |
| 283 | `en:E1202` | `1202` | [`919`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/919) | Insoluble POLYVINYLPYRROLIDONE | `1983` | NOT SPECIFIED | `FAS 18-JECFA 27/95` |
| 284 | `en:E1203` | `1203` | [`4829`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4829) | POLYVINYL ALCOHOL | `2003` | 0-50 mg/kg bw | `FAS 52-JECFA 61/137` |
| 285 | `en:E1204` | `1204` | [`4523`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/4523) | PULLULAN | `2011` | NOT SPECIFIED | `TRS 966-JECFA 74/36` |
| 286 | `en:E1205` | `1205` | [`6474`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/6474) | BASIC METHACRYLATE COPOLYMER | `2018` | NOT SPECIFIED | `TRS 1014-JECFA 86/17` |
| 287 | `en:E1403` | `1403` | [`273`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/273) | BLEACHED STARCH | `1982` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/342 (1973)` |
| 288 | `en:E1410` | `1410` | [`2816`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2816) | MONOSTARCH PHOSPHATE | `1982` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/363 (1973)` |
| 289 | `en:E1411` | `1411` | [`2822`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/2822) | DISTARCH GLYCEROL | `1982` | NO ADI ALLOCATED | `FAS 5/NMRS 53A-JECFA 17/343 (1973)` |
| 290 | `en:E1412` | `1412` | [`3281`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3281) | DISTARCH PHOSPHATE | `1982` | NOT SPECIFIED | `FAS 5/NMRS 53A-JECFA 17/345 (1973)` |
| 291 | `en:E1413` | `1413` | [`1068`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1068) | PHOSPHATED DISTARCH PHOSPHATE | `1982` | NOT SPECIFIED | `FAS 17-JECFA 26/135` |
| 292 | `en:E1414` | `1414` | [`1765`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/1765) | ACETYLATED DISTARCH PHOSPHATE | `1982` | NOT SPECIFIED | `FAS 17-JECFA 26/107` |
| 293 | `en:E1422` | `1422` | [`78`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/78) | ACETYLATED DISTARCH ADIPATE | `1982` | NOT SPECIFIED | `FAS 17-JECFA 26/95` |
| 294 | `en:E1423` | `1423` | [`79`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/79) | ACETYLATED DISTARCH GLYCEROL | `1982` | NO ADI ALLOCATED | `FAS 17-JECFA 26/102` |
| 295 | `en:E1440` | `1440` | [`3694`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3694) | HYDROXYPROPYL STARCH | `1982` | NOT SPECIFIED | `FAS 17-JECFA 26/129` |
| 296 | `en:E1503` | `1503` | [`96`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/96) | CASTOR oil | `1979` | 0-0.7 mg/kg bw | `FAS 14-JECFA 23/20` |
| 297 | `en:E1505` | `1505` | [`3286`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/3286) | TRIETHYL CITRATE | `1999` | 0-20 mg/kg bw (1984) | `FAS 44-JECFA 53/229` |
| 298 | `en:E1521` | `1521` | [`212`](https://apps.who.int/food-additives-contaminants-jecfa-database/Home/Chemical/212) | POLYETHYLENE GLYCOLS | `1979` | 0-10 mg/kg bw | `FAS 14-JECFA 23/76` |

## 6. Reconciliation: Pre-Promotion Audit (`298 + 17 = 315`) vs. Applied Taxonomy (`309 + 6 = 315`)

Following review of Section 4's **17** `Requires further review` candidates, **11** entries were approved and promoted alongside the **298** straightforward entries in `external-data/jecfa/jecfa_candidates.json`, yielding **309** `approved` entries applied to `taxonomies/additives.txt` and **6** `exact_verified` entries intentionally left unapproved (`skipped_unapproved`). Zero candidates were added, removed, or re-mapped outside the audited **315** pool.

- **Approved from the 17 `further review` entries (11 -> total `298 + 11 = 309` applied):**
  - Flavouring / wash-residue latest JECFA toxicological evaluation years (`8`): `en:E236` (`1997`), `en:E260` (`2004`), `en:E270` (`2001`), `en:E280` (`1997`), `en:E297` (`1999`), `en:E355` (`1999`), `en:E620` (`2004`), `en:E1518` (`2002`).
  - Historical toxicological evaluations predating CCFA53 withdrawal notices (`2`): `en:E927a` (`1965`), `en:E1206` (`2018`).
  - Umbrella choline salts entry matching JECFA `1951 CHOLINE salts` (`1`): `en:E1001` (`1971`).
- **Withheld from the 17 `further review` entries (6 -> remain `status: "exact_verified"`, NOT applied to `taxonomies/additives.txt`):**
  - OFF taxonomy synonym conflation/corruption (`3`): `en:E125` (*Scarlet GN* vs *Ponceau SX*), `en:E164` (*saffron* vs *Gardenia Yellow*), `en:E225` (*Calcium Disulphite* listed ahead of *Potassium sulfite*).
  - Withdrawn ADI (`2`): `en:E472f` (combined into `472e` under JECFA `1126`), `en:E636` (2018 evaluation withdrew additive ADI).
  - Deprecated / replaced tag (`1`): `en:E960` (replaced by `en:E960a/c/d` in OFF taxonomy).
- **Parity check:** `309` `approved` entries in `jecfa_candidates.json` == `309` `jecfa_evaluation_url:en` + `309` `jecfa_evaluation_date:en` entries in `taxonomies/additives.txt` (`+618` lines, 0 mismatches, 0 extra entries).
