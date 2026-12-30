/* eslint-disable no-underscore-dangle */

// Donorbox contract, checked 2026-09-17: observed attributes amount, interval ("1 T"/"1 M"/"1 Y"),
// currency ("eur"/"usd"), page, page-id; dbox:campaign-loaded fires on the element once
// campaignData (current_country, min_currencies_values) exists. Every write sets amount
// last because their code clears it on an interval or currency change.
(function () {
  const params = new window.URLSearchParams(window.location.search);
  const source = (params.get("utm_content") || params.get("utm_campaign") || "direct").replace(
    /:B[13]:\w+$/,
    ""
  );

  const v2 = document.getElementById("donate-v2");

  const AMERICAS =
    "US CA MX BM BZ CR SV GT HN NI PA AI AG AW BS BB BQ VG KY CU CW DM DO GD HT JM MS PR KN LC VC SX TT TC VI AR BO BR CL CO EC FK GY PY PE SR UY VE".split(
      " "
    );
  // Generated from currency_codes:en in taxonomies/countries.txt (keyed by country_code_2:en and official_country_code_2:en)
  const COUNTRY_CURRENCIES = {
    AD: "eur",
    AE: "aed",
    AF: "afn",
    AG: "xcd",
    AI: "xcd",
    AL: "all",
    AM: "amd",
    AO: "aoa",
    AR: "ars",
    AS: "usd",
    AT: "eur",
    AU: "aud",
    AW: "awg",
    AX: "eur",
    AZ: "azn",
    BA: "bam",
    BB: "bbd",
    BD: "bdt",
    BE: "eur",
    BF: "xof",
    BG: "eur",
    BH: "bhd",
    BI: "bif",
    BJ: "xof",
    BL: "eur",
    BM: "bmd",
    BN: "bnd",
    BO: "bob",
    BQ: "usd",
    BR: "brl",
    BS: "bsd",
    BT: "btn,inr",
    BV: "nok",
    BW: "bwp",
    BY: "byn",
    BZ: "bzd",
    CA: "cad",
    CC: "aud",
    CD: "cdf",
    CF: "xaf",
    CG: "xaf",
    CH: "chf",
    CI: "xof",
    CK: "nzd",
    CL: "clp",
    CM: "xaf",
    CN: "cny",
    CO: "cop",
    CR: "crc",
    CU: "cup",
    CV: "cve",
    CW: "xcg",
    CX: "aud",
    CY: "eur",
    CZ: "czk",
    DE: "eur",
    DJ: "djf",
    DK: "dkk",
    DM: "xcd",
    DO: "dop",
    DZ: "dzd",
    EC: "usd",
    EE: "eur",
    EG: "egp",
    EH: "mad",
    ER: "ern",
    ES: "eur",
    ET: "etb",
    FI: "eur",
    FJ: "fjd",
    FK: "fkp",
    FM: "usd",
    FO: "dkk",
    FR: "eur",
    GA: "xaf",
    GB: "gbp",
    GD: "xcd",
    GE: "gel",
    GF: "eur",
    GG: "gbp",
    GH: "ghs",
    GI: "gip",
    GL: "dkk",
    GM: "gmd",
    GN: "gnf",
    GP: "eur",
    GQ: "xaf",
    GR: "eur",
    GS: "gbp",
    GT: "gtq",
    GU: "usd",
    GW: "xof",
    GY: "gyd",
    HK: "hkd",
    HM: "aud",
    HN: "hnl",
    HR: "eur",
    HT: "htg,usd",
    HU: "huf",
    ID: "idr",
    IE: "eur",
    IL: "ils",
    IM: "gbp",
    IN: "inr",
    IO: "usd",
    IQ: "iqd",
    IR: "irr",
    IS: "isk",
    IT: "eur",
    JE: "gbp",
    JM: "jmd",
    JO: "jod",
    JP: "jpy",
    KE: "kes",
    KG: "kgs",
    KH: "khr",
    KI: "aud",
    KM: "kmf",
    KN: "xcd",
    KP: "kpw",
    KR: "krw",
    KW: "kwd",
    KY: "kyd",
    KZ: "kzt",
    LA: "lak",
    LB: "lbp",
    LC: "xcd",
    LI: "chf",
    LK: "lkr",
    LR: "lrd",
    LS: "lsl,zar",
    LT: "eur",
    LU: "eur",
    LV: "eur",
    LY: "lyd",
    MA: "mad",
    MC: "eur",
    MD: "mdl",
    ME: "eur",
    MF: "eur",
    MG: "mga",
    MH: "usd",
    MK: "mkd",
    ML: "xof",
    MM: "mmk",
    MN: "mnt",
    MO: "mop",
    MP: "usd",
    MQ: "eur",
    MR: "mru",
    MS: "xcd",
    MT: "eur",
    MU: "mur",
    MV: "mvr",
    MW: "mwk",
    MX: "mxn",
    MY: "myr",
    MZ: "mzn",
    NA: "nad,zar",
    NC: "xpf",
    NE: "xof",
    NF: "aud",
    NG: "ngn",
    NI: "nio",
    NL: "eur",
    NO: "nok",
    NP: "npr",
    NR: "aud",
    NU: "nzd",
    NZ: "nzd",
    OM: "omr",
    PA: "pab,usd",
    PE: "pen",
    PF: "xpf",
    PG: "pgk",
    PH: "php",
    PK: "pkr",
    PL: "pln",
    PM: "eur",
    PN: "nzd",
    PR: "usd",
    PS: "ils,jod",
    PT: "eur",
    PW: "usd",
    PY: "pyg",
    QA: "qar",
    RE: "eur",
    RO: "ron",
    RS: "rsd",
    RU: "rub",
    RW: "rwf",
    SA: "sar",
    SB: "sbd",
    SC: "scr",
    SD: "sdg",
    SE: "sek",
    SG: "sgd",
    SH: "shp",
    SI: "eur",
    SJ: "nok",
    SK: "eur",
    SL: "sle",
    SM: "eur",
    SN: "xof",
    SO: "sos",
    SR: "srd",
    SS: "ssp",
    ST: "stn",
    SV: "usd",
    SX: "xcg",
    SY: "syp",
    SZ: "szl",
    TC: "usd",
    TD: "xaf",
    TF: "eur",
    TG: "xof",
    TH: "thb",
    TJ: "tjs",
    TK: "nzd",
    TL: "usd",
    TM: "tmt",
    TN: "tnd",
    TO: "top",
    TR: "try",
    TT: "ttd",
    TV: "aud",
    TW: "twd",
    TZ: "tzs",
    UA: "uah",
    UG: "ugx",
    UK: "gbp",
    UM: "usd",
    US: "usd",
    UY: "uyu",
    UZ: "uzs",
    VA: "eur",
    VC: "xcd",
    VE: "ves",
    VG: "usd",
    VI: "usd",
    VN: "vnd",
    VU: "vuv",
    WF: "xpf",
    WS: "wst",
    XK: "eur",
    YE: "yer",
    YT: "eur",
    ZA: "zar",
    ZM: "zmw",
    ZW: "zwg,usd",
  };

  function subdomainCountry(hostname) {
    const sub = (hostname || "").split(".")[0].split("-")[0];

    return /^[a-z]{2}$/i.test(sub) ? sub.toUpperCase() : "";
  }

  function formatMoney(value, cur) {
    const code = (cur || "eur").toLowerCase();
    if (typeof Intl !== "undefined" && Intl.NumberFormat) {
      try {
        return new Intl.NumberFormat("en", {
          style: "currency",
          currency: code.toUpperCase(),
          minimumFractionDigits: 0,
          maximumFractionDigits: 2,
        }).format(value);
      } catch {
        // unknown currency code: plain fallback below
      }
    }
    if (code === "usd") {
      return "$" + value;
    }
    if (code === "eur") {
      return "€" + value;
    }

    return code.toUpperCase() + " " + value;
  }

  // Donorbox's minimum is 1 EUR converted to each currency, so it doubles as the exchange rate
  function rateFor(cur) {
    const rate = supported[cur] / supported.eur;

    return rate > 0 && isFinite(rate) ? rate : 0;
  }

  // Nearest price-like whole number (500, 750, 1500) on a log scale
  function niceAmount(value) {
    const decade = Math.pow(10, Math.floor(Math.log10(value)));
    let best = 0;
    [1, 1.5, 2, 2.5, 3, 4, 5, 6, 7, 7.5, 8, 9, 10].forEach(function (mantissa) {
      const candidate = mantissa * decade;
      if (
        candidate >= 1 &&
        candidate % 1 === 0 &&
        (!best || Math.abs(Math.log(candidate / value)) < Math.abs(Math.log(best / value)))
      ) {
        best = candidate;
      }
    });

    return best || Math.round(value);
  }

  function toLocal(eur) {
    const rate = rateFor(currency);

    return currency === "eur" || !rate
      ? eur
      : Math.max(niceAmount(eur * rate), Math.ceil(minAmount));
  }

  function resolveCurrency(countryCode, supported) {
    const target = (countryCode || "").toUpperCase();
    const hasSupported = supported && Object.keys(supported).length > 0;
    const raw =
      target && Object.prototype.hasOwnProperty.call(COUNTRY_CURRENCIES, target)
        ? COUNTRY_CURRENCIES[target]
        : "";
    if (raw) {
      const codes = raw.split(",");
      let c;
      for (c = 0; c < codes.length; c++) {
        const cur = codes[c].trim().toLowerCase();
        if (cur && (!hasSupported || Object.prototype.hasOwnProperty.call(supported, cur))) {
          return cur;
        }
      }
    }
    const guess = AMERICAS.indexOf(target) >= 0 ? "usd" : "eur";
    if (hasSupported && !Object.prototype.hasOwnProperty.call(supported, guess)) {
      return Object.prototype.hasOwnProperty.call(supported, "eur")
        ? "eur"
        : Object.keys(supported)[0];
    }

    return guess;
  }

  const widget = v2.querySelector("dbox-widget");
  widget.style.maxInlineSize = "none";
  widget.style.minWidth = "0";
  widget.style.minInlineSize = "0";

  const toggleButtons = v2.querySelectorAll(".donate-iv-btn");
  const tierButtons = v2.querySelectorAll(".donate-tier");
  const tierSets = v2.querySelectorAll(".donate-tiers");
  const otherInput = v2.querySelector(".donate-other-input");
  const otherMinNote = v2.querySelector(".donate-other-min");
  const otherMinTemplate = otherMinNote.textContent;
  const currencySelect = v2.querySelector(".donate-cur");
  const payLabel = v2.querySelector(".donate-pay-label");
  const payTemplates = {};
  const payTplEls = v2.querySelectorAll(".donate-pay-tpl");
  let i;
  for (i = 0; i < payTplEls.length; i++) {
    payTemplates[payTplEls[i].getAttribute("data-interval")] = payTplEls[i].textContent;
  }
  const hideAskButton = v2.querySelector(".donate-hide-ask");
  const hideAskNote = v2.querySelector(".donate-hide-ask-note");
  const nextNote = v2.querySelector(".donate-next-note");
  const cancelNote = v2.querySelector(".donate-fine-cancel");

  let amount = 5;
  // euro value of a tile, link or preselection; null for a typed amount
  let amountEur = 5;
  let interval = "1 M";
  let currency = "eur";
  let currencyKnown = false;
  let minAmount = 1;
  let supported = {};

  let formReady = false;
  let prefilled = false;

  const urlAmount = Number(params.get("amount"));
  if (isFinite(urlAmount) && urlAmount >= minAmount) {
    amount = urlAmount;
    amountEur = urlAmount;
    prefilled = true;
  }
  const urlInterval = (params.get("interval") || "").replace(/^1([MYT])$/, "1 $1");
  if (urlInterval === "1 M" || urlInterval === "1 Y" || urlInterval === "1 T") {
    interval = urlInterval;
    if (!prefilled) {
      amountEur = Number(
        tierSetFor(interval).querySelector(".donate-pop").parentNode.getAttribute("data-amount")
      );
      amount = amountEur;
    }
    prefilled = true;
  }

  // A link that already picks the gift keeps it and stays out of the preselection test.
  let preselectArm = "none";
  if (!prefilled) {
    preselectArm = getDonateCookie("donation_preselect");
    if (preselectArm !== "a" && preselectArm !== "b") {
      preselectArm = Math.random() < 0.5 ? "a" : "b";
    }
    setDonateCookie("donation_preselect", preselectArm, 30);
    if (preselectArm === "b") {
      amount = 20;
      amountEur = 20;
      interval = "1 T";
    }
  }
  params.set("utm_content", source + ":B3:" + preselectArm);
  window.history.replaceState(
    null,
    "",
    window.location.pathname + "?" + params + window.location.hash
  );

  function track(action, name, value) {
    const event = [
      "trackEvent",
      "donation",
      action,
      params.get("utm_content") + (name ? ":" + name : ""),
    ];
    if (typeof value !== "undefined") {
      event.push(value);
    }
    window._paq.push(event);
  }

  function tierSetFor(forInterval) {
    const sets = { "1 T": "once", "1 Y": "yearly" };

    return v2.querySelector(
      '.donate-tiers[data-tier-set="' + (sets[forInterval] || "recurring") + '"]'
    );
  }

  function storeState() {
    try {
      window.sessionStorage.donation_amount = String(amount);
      window.sessionStorage.donation_interval = interval;
      if (currencyKnown) {
        window.sessionStorage.donation_currency = currency;
      }
      window.sessionStorage.donation_source = params.get("utm_content");
    } catch {
      // storage blocked: nothing to keep
    }
  }

  function apply(syncInput) {
    let j;
    let matchedTile = false;
    for (j = 0; j < toggleButtons.length; j++) {
      toggleButtons[j].setAttribute(
        "aria-pressed",
        toggleButtons[j].getAttribute("data-interval") === interval ? "true" : "false"
      );
    }
    const tierSet = tierSetFor(interval);
    for (j = 0; j < tierSets.length; j++) {
      tierSets[j].hidden = tierSets[j] !== tierSet;
    }
    for (j = 0; j < tierButtons.length; j++) {
      const tierAmount = toLocal(Number(tierButtons[j].getAttribute("data-amount")));
      const isMatch = tierButtons[j].parentNode === tierSet && amount === tierAmount;
      tierButtons[j].setAttribute("aria-pressed", isMatch ? "true" : "false");
      if (isMatch) {
        matchedTile = true;
      }
      const tierNodes = tierButtons[j].childNodes;
      if (tierNodes) {
        let n;
        for (n = 0; n < tierNodes.length; n++) {
          if (tierNodes[n].nodeType === 3 && tierNodes[n].nodeValue.trim()) {
            tierNodes[n].nodeValue = formatMoney(tierAmount, currency);
            break;
          }
        }
      }
    }
    if (syncInput) {
      otherInput.value = matchedTile ? "" : String(amount);
      otherMinNote.hidden = true;
    }

    payLabel.textContent = payTemplates[interval].replace(
      "{amount}",
      formatMoney(amount, currency)
    );
    otherMinNote.textContent = otherMinTemplate.replace(
      "{amount}",
      formatMoney(minAmount, currency)
    );
    cancelNote.hidden = interval === "1 T";

    widget.setAttribute("interval", interval);
    if (currencyKnown) {
      widget.setAttribute("currency", currency);
    }
    widget.setAttribute("amount", String(amount));

    storeState();
  }

  apply(true);

  const meter = v2.querySelector(".donate-meter");
  fetch("/data/tagline/web/main.json")
    .then(function (response) {
      return response.ok ? response.json() : null;
    })
    .then(function (feed) {
      const campaign = ((feed && feed.news) || {}).donation_campaign_2026;
      if (
        !campaign ||
        !(campaign.goal > 0) ||
        !(campaign.raised >= 0) ||
        new Date(String(campaign.end_date).replace(" ", "T")) < new Date()
      ) {
        return;
      }
      const lang = document.documentElement.lang;
      const money = new Intl.NumberFormat(lang, {
        style: "currency",
        currency: campaign.currency || "EUR",
        minimumFractionDigits: 0,
        maximumFractionDigits: 0,
      });
      const percent = Math.min(100, Math.round((campaign.raised / campaign.goal) * 100));
      const values = {
        raised: money.format(campaign.raised),
        goal: money.format(campaign.goal),
        count: new Intl.NumberFormat(lang).format(campaign.count || 0),
        percent: percent,
      };
      const walker = document.createTreeWalker(meter, window.NodeFilter.SHOW_TEXT);
      while (walker.nextNode()) {
        walker.currentNode.nodeValue = walker.currentNode.nodeValue.replace(
          /\{(\w+)\}/g,
          function (all, key) {
            return key in values ? values[key] : all;
          }
        );
      }
      meter.querySelector(".donate-bar").setAttribute("aria-valuenow", percent);
      meter.querySelector(".donate-bar-fill").style.width = percent + "%";
      meter.hidden = /\{\w+\}/.test(meter.textContent);
      const need = Math.round((campaign.goal - campaign.raised) / 1000) * 1000;
      const needTemplate = v2.querySelector(".donate-need-tpl").textContent;
      if (need > 0 && needTemplate.indexOf("{amount}") >= 0) {
        v2.querySelector("h1").textContent = needTemplate.replace("{amount}", money.format(need));
      }
    })
    .catch(function () {
      // no feed: the page keeps its static headline and no meter
    });

  // Stripe slots its wallet row into the widget's light DOM and only renders it while it has
  // layout, so the row is collapsed after a grace period, never before: without a wallet or Link
  // in this browser it stays 8 px tall and the "pay with" label and OR would sit above nothing.
  // 8 s = twice Stripe's slowest observed render (~4 s after the element is slotted)
  const EXPRESS_GRACE_MS = 8000;
  let expressEl = null;
  let expressTimer = null;
  let expressTracked = false;
  const expressObserver = window.ResizeObserver
    ? new window.ResizeObserver(function () {
        if (!expressEmpty()) {
          setNoExpress(false);
        }
      })
    : null;
  function expressEmpty() {
    const express = widget.querySelector('[slot="express_checkout"]');

    return !express || express.getBoundingClientRect().height < 20;
  }
  function setNoExpress(on) {
    widget.classList.toggle("donate-no-express", on);
    payLabel.hidden = on;
  }
  function watchExpress() {
    const express = widget.querySelector('[slot="express_checkout"]');
    if (express && express !== expressEl) {
      expressEl = express;
      setNoExpress(false);
      if (expressObserver) {
        expressObserver.observe(express);
      }
    }
    clearTimeout(expressTimer);
    expressTimer = setTimeout(function () {
      const empty = expressEmpty();
      setNoExpress(empty);
      if (!expressTracked) {
        expressTracked = true;
        track("express_row", empty ? "empty" : "shown");
      }
    }, EXPRESS_GRACE_MS);
  }
  watchExpress();
  new window.MutationObserver(watchExpress).observe(widget, { childList: true });

  new window.MutationObserver(function () {
    const page = widget.getAttribute("page-id");
    nextNote.hidden = Boolean(page) && page !== "page_select_amount";
    currencySelect.disabled = nextNote.hidden;
  }).observe(widget, { attributes: true, attributeFilter: ["page-id"] });

  function onIntervalClick(event) {
    const onTile = otherInput.value === "";
    interval = event.currentTarget.getAttribute("data-interval");
    if (
      onTile &&
      !tierSetFor(interval).querySelector('.donate-tier[data-amount="' + amountEur + '"]')
    ) {
      amountEur = Number(
        tierSetFor(interval).querySelector(".donate-pop").parentNode.getAttribute("data-amount")
      );
      amount = toLocal(amountEur);
    }
    apply();
  }

  function onTierClick(event) {
    amountEur = Number(event.currentTarget.getAttribute("data-amount"));
    amount = toLocal(amountEur);
    apply(true);
    track("amount_tap", interval.replace(" ", "") + (formReady ? "" : ":early"), amountEur);
  }

  for (i = 0; i < toggleButtons.length; i++) {
    toggleButtons[i].addEventListener("click", onIntervalClick);
  }

  for (i = 0; i < tierButtons.length; i++) {
    tierButtons[i].addEventListener("click", onTierClick);
  }

  otherInput.addEventListener("input", function () {
    const value = Number(otherInput.value.replace(",", "."));
    const valid = isFinite(value) && value >= minAmount;
    otherMinNote.hidden = valid || otherInput.value === "";
    if (valid) {
      amount = value;
      amountEur = null;
      apply();
    }
  });

  function onCampaignLoaded() {
    formReady = true;
    track("form_ready", "", Math.round(window.performance.now() / 100) / 10);
    if (!widget.shadowRoot) {
      return;
    }
    const style = document.createElement("style");
    style.textContent = [
      '#intervals,.recurring_message,#suggested_amounts,#custom_amount,#switch_currency,#comment,#donor_wall,#express_checkout_section>p,#standard_checkout_section>p,:host([page-id="page_select_amount"]) header{display:none!important}',
      "#loading.loaded{display:none}",
      "#donation_form{font-family:inherit;border:0;min-width:0}",
      "#page_select_amount{padding:0}",
      "#express_checkout_section{margin-top:0!important}",
      "#standard_checkout_section button{border-radius:24px;border:1.5px solid #201A17;background:#fff;color:#201A17;font-weight:700;font-size:15px;line-height:1.25;padding:12px 16px}",
      ".checkout-method-separator{font-size:12px;color:#85746C;margin:12px 0}",
      "footer.copyright{margin-top:12px}",
      ":host(.donate-no-express) .checkout-method-separator{display:none!important}",
      ":host(.donate-no-express) #express_checkout_section{height:0!important;overflow:hidden;margin:0!important}",
    ].join("\n");
    widget.shadowRoot.appendChild(style);

    const campaign = widget.campaignData || {};
    supported = campaign.min_currencies_values || {};
    const countryCode =
      (campaign.current_country || "").toUpperCase() || subdomainCountry(window.location.hostname);

    const codes = Object.keys(supported)
      .filter(rateFor)
      .sort(function (a, b) {
        return a.localeCompare(b);
      });
    if (codes.length) {
      currencySelect.textContent = "";
    }
    let c;
    for (c = 0; c < codes.length; c++) {
      const option = document.createElement("option");
      option.value = codes[c];
      option.textContent = codes[c].toUpperCase();
      currencySelect.appendChild(option);
    }

    let chosen = "";
    try {
      chosen = window.sessionStorage.donation_currency || "";
    } catch {
      // storage blocked: resolve from the country
    }
    if (!rateFor(chosen)) {
      chosen = resolveCurrency(countryCode, supported);
    }
    setCurrency(rateFor(chosen) ? chosen : "eur");
  }

  function setCurrency(next) {
    const previous = currency;
    currency = next;
    currencyKnown = true;
    minAmount = supported[currency] || 1;
    if (amountEur !== null) {
      amount = toLocal(amountEur);
    } else if (next !== previous) {
      amount = Math.max(
        niceAmount((amount / (rateFor(previous) || 1)) * rateFor(next)),
        Math.ceil(minAmount)
      );
    }
    currencySelect.value = currency;
    apply(true);

    const nextButton =
      widget.shadowRoot && widget.shadowRoot.querySelector("#standard_checkout_section button");
    const nextTemplate =
      v2.querySelector('.donate-next-tpl[data-currency="' + currency + '"]') ||
      v2.querySelector('.donate-next-tpl[data-currency="usd"]');
    if (
      nextButton &&
      nextTemplate &&
      nextButton.firstChild &&
      nextButton.firstChild.nodeType === 3
    ) {
      nextButton.firstChild.nodeValue = nextTemplate.textContent;
    }
  }

  currencySelect.addEventListener("change", function () {
    setCurrency(currencySelect.value);
    track("currency_change", currency);
  });

  // The Donorbox module loads async and can finish before this script runs
  if (widget.campaignData) {
    onCampaignLoaded();
  } else {
    widget.addEventListener("dbox:campaign-loaded", onCampaignLoaded, { once: true });
  }

  hideAskButton.addEventListener("click", function () {
    setDonateCookie("donation_done", 1, 365);
    setDonateCookie("donation_march_2026", 1, 365);
    hideAskButton.hidden = true;
    hideAskNote.hidden = false;
  });

  function getDonateCookie(name) {
    const match = document.cookie.match(new RegExp("(?:^|; )" + name + "=([^;]*)"));

    return match ? match[1] : "";
  }

  function setDonateCookie(name, value, days) {
    const expiry = new Date();
    expiry.setTime(expiry.getTime() + days * 24 * 60 * 60 * 1000);
    const domain = "domain=." + window.location.origin.split(".").slice(1).join(".");
    document.cookie =
      name +
      "=" +
      value +
      ";expires=" +
      expiry.toUTCString() +
      ";" +
      domain +
      ";SameSite=None;Secure;path=/";
  }
})();

// Donation funnel in Matomo, named by where the visitor came from (utm_content, else
// utm_campaign, else "direct"). The Donorbox form lives in an open shadow root and
// dispatches its own events there; nothing is sent to Donorbox.
(function () {
  const params = new window.URLSearchParams(window.location.search);
  const source = params.get("utm_content") || params.get("utm_campaign") || "direct";
  const widget = document.querySelector("dbox-widget");
  let started = false;

  function track(action) {
    window._paq.push(["trackEvent", "donation", action, source]);
  }

  // "1T" one-time, "1M" monthly, "1Y" yearly, then the currency: Donorbox writes
  // the visitor's own choices back to the widget attributes, so the monthly share
  // and the amount read per source. The amount is the event value, snapped to the
  // nearest step of a fixed ladder so every gift shares its figure with many others.
  const amountSteps = [1, 2, 3, 5, 10, 15, 20, 25, 30, 50, 75, 100, 150, 200, 300, 500];

  function snapAmount(amount) {
    let nearest = amountSteps[0];
    amountSteps.forEach(function (step) {
      if (Math.abs(step - amount) < Math.abs(nearest - amount)) {
        nearest = step;
      }
    });

    return nearest;
  }

  function trackWithInterval(action) {
    const interval = (widget.getAttribute("interval") || "").replace(" ", "");
    const currency = widget.getAttribute("currency") || "";
    const minimums = (widget.campaignData || {}).min_currencies_values || {};
    const rate = minimums[currency] / minimums.eur;
    // value in euros, so gifts in every currency share one ladder
    const amount =
      parseFloat(widget.getAttribute("amount")) / (rate > 0 && isFinite(rate) ? rate : 1);
    const name = source + ":" + (interval || "na") + ":" + (currency || "na");
    if (amount > 0) {
      window._paq.push(["trackEvent", "donation", action, name, snapAmount(amount)]);
    } else {
      window._paq.push(["trackEvent", "donation", action, name]);
    }
  }

  // Form pages, once each per visit, as page-id changes: select_amount, upsell,
  // donor_info, payment, thank_you
  const stepsSeen = {};
  let attemptFailed = false;

  function trackStep() {
    const page = (widget.getAttribute("page-id") || "").replace(/^page_/, "");
    if (page && !stepsSeen[page]) {
      stepsSeen[page] = true;
      window._paq.push(["trackEvent", "donation", "step", source + ":" + page]);
    }
  }

  function registerTracking(retriesLeft) {
    if (!widget || widget.dataset.offTrackingRegistered === "1") {
      return;
    }
    if (!widget.shadowRoot) {
      if (retriesLeft > 0) {
        window.requestAnimationFrame(function () {
          registerTracking(retriesLeft - 1);
        });
      }

      return;
    }

    widget.dataset.offTrackingRegistered = "1";

    // Donorbox itself sets page-id to page_select_amount while loading, and writes a
    // preset amount back unchanged, so only a new amount value counts as a start
    const observer = new window.MutationObserver(function (records) {
      const page = widget.getAttribute("page-id");
      const amountChanged = records.some(function (record) {
        return (
          record.attributeName === "amount" && record.oldValue !== widget.getAttribute("amount")
        );
      });
      if (!started && (amountChanged || (page && page !== "page_select_amount"))) {
        started = true;
        observer.disconnect();
        track("form_started");
      }
    });
    observer.observe(widget, {
      attributes: true,
      attributeOldValue: true,
      attributeFilter: ["amount", "page-id"],
    });
    // the observer above stops after the first change; steps keep counting
    new window.MutationObserver(trackStep).observe(widget, {
      attributes: true,
      attributeFilter: ["amount", "page-id"],
    });

    const shadowRoot = widget.shadowRoot;
    shadowRoot.addEventListener("dbox:payment-initiated", function () {
      attemptFailed = false;
      trackWithInterval("payment_initiated");
    });
    shadowRoot.addEventListener("dbox:donation-created", function () {
      trackWithInterval("succeeded");
    });
    // Donorbox reports one failure from more than one place: count it once per attempt
    ["dbox:donation-failed", "dbox:payment-recaptcha-failed"].forEach(function (type) {
      shadowRoot.addEventListener(type, function () {
        if (!attemptFailed) {
          attemptFailed = true;
          trackWithInterval("failed");
        }
      });
    });
  }

  track("page_landed");
  if (widget) {
    registerTracking(120);
    widget.addEventListener(
      "dbox:campaign-loaded",
      function () {
        registerTracking(120);
      },
      { once: true }
    );
  }
})();
