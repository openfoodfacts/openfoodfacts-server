import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const donateScript = readFileSync(new URL('../../html/js/donate.js', import.meta.url), 'utf8');

function makeElement(attrs = {}, textContent = '') {
    const listeners = {};
    const attributes = {...attrs};
    return {
        hidden: false,
        textContent,
        value: '',
        style: {},
        classList: {toggle() {}},
        children: [],
        childNodes: [],
        getAttribute(name) {
            return attributes[name] ?? null;
        },
        setAttribute(name, val) {
            attributes[name] = String(val);
        },
        addEventListener(type, fn) {
            listeners[type] = listeners[type] || [];
            listeners[type].push(fn);
        },
        dispatch(type) {
            for (const fn of listeners[type] || []) {
                fn({currentTarget: this});
            }
        },
        appendChild(child) {
            this.children.push(child);
            return child;
        },
        querySelector() {
            return null;
        },
        _attributes: attributes,
    };
}

function makeTierButton(amount, popular = false) {
    const amountTextNode = {nodeType: 3, nodeValue: `€${amount}`};
    const smallNode = {nodeType: 1, tagName: 'SMALL', textContent: 'lookups'};
    const childNodes = popular
        ? [{nodeType: 1, tagName: 'SPAN', textContent: 'Most popular'}, amountTextNode, smallNode]
        : [amountTextNode, smallNode];
    const btn = makeElement({'data-amount': String(amount)});
    btn.childNodes = childNodes;
    btn._amountTextNode = amountTextNode;
    return btn;
}

function runDonateV2({hostname = 'world.openfoodfacts.org', campaignData, loadedBeforeScript = false}) {
    const nextTextNode = {nodeType: 3, nodeValue: 'Next'};
    const nextButton = {firstChild: nextTextNode};
    const shadowRoot = {
        children: [],
        appendChild(el) {
            this.children.push(el);
        },
        querySelector(sel) {
            return sel === '#standard_checkout_section button' ? nextButton : null;
        },
        addEventListener() {},
    };
    const widget = makeElement();
    widget.dataset = {};
    widget.shadowRoot = shadowRoot;
    if (loadedBeforeScript) {
        widget.campaignData = campaignData;
    }

    const recurringSet = makeElement();
    const toggleButtons = [
        makeElement({'data-interval': '1 M'}),
        makeElement({'data-interval': '1 Y'}),
        makeElement({'data-interval': '1 T'}),
    ];
    const tierButtons = [
        makeTierButton(3),
        makeTierButton(5, true),
        makeTierButton(10),
        makeTierButton(20),
    ];
    for (const btn of tierButtons) {
        btn.parentNode = recurringSet;
    }
    const otherInput = makeElement();
    const otherMinNote = makeElement({}, 'Minimum {amount}');
    const currencyChip = makeElement({}, 'EUR');
    const payLabel = makeElement();
    const payTplEls = [
        makeElement({'data-interval': '1 M'}, 'Pay {amount} a month with'),
        makeElement({'data-interval': '1 Y'}, 'Pay {amount} a year with'),
        makeElement({'data-interval': '1 T'}, 'Pay {amount} with'),
    ];
    const nextTemplates = {
        eur: makeElement({'data-currency': 'eur'}, 'Continue with card, PayPal, iDEAL or Wero'),
        usd: makeElement({'data-currency': 'usd'}, 'Continue with card or PayPal'),
    };
    const hideAskButton = makeElement();
    const hideAskNote = makeElement();

    const v2 = {
        querySelector(sel) {
            if (sel === 'dbox-widget') return widget;
            if (sel === '.donate-tiers[data-tier-set="recurring"]') return recurringSet;
            if (sel === '.donate-other-input') return otherInput;
            if (sel === '.donate-other-min') return otherMinNote;
            if (sel === '.donate-cur') return currencyChip;
            if (sel === '.donate-pay-label') return payLabel;
            if (sel === '.donate-hide-ask') return hideAskButton;
            if (sel === '.donate-hide-ask-note') return hideAskNote;
            if (sel === '.donate-next-note' || sel === '.donate-fine-cancel') return makeElement();
            const m = sel.match(/^\.donate-next-tpl\[data-currency="([^"]+)"\]$/);
            if (m) return nextTemplates[m[1]] || null;
            return null;
        },
        querySelectorAll(sel) {
            if (sel === '.donate-iv-btn') return toggleButtons;
            if (sel === '.donate-tier') return tierButtons;
            if (sel === '.donate-pay-tpl') return payTplEls;
            if (sel === '.donate-tiers') return [recurringSet];
            return [];
        },
    };

    const sessionStorage = {};
    const sandbox = {
        Math: Object.assign(Object.create(Math), {random: () => 0.1}),
        URLSearchParams,
        Intl,
        Number,
        Object,
        String,
        Date,
        isFinite,
        fetch: () => new Promise(() => {}),
        performance: {now: () => 0},
        _paq: {push() {}},
        setTimeout: () => 1,
        clearTimeout: () => {},
        MutationObserver: class {
            observe() {}
        },
        location: {
            hostname,
            origin: `https://${hostname}`,
            pathname: '/donate',
            search: '',
            hash: '',
        },
        history: {replaceState() {}},
        sessionStorage,
        document: {
            cookie: '',
            getElementById(id) {
                if (id === 'donate-v2') return v2;
                return null;
            },
            querySelector(sel) {
                return sel === 'dbox-widget' ? widget : null;
            },
            createElement() {
                return makeElement();
            },
        },
    };

    sandbox.window = sandbox;
    vm.runInNewContext(donateScript, sandbox, {filename: 'html/js/donate.js'});
    if (!loadedBeforeScript) {
        widget.campaignData = campaignData;
        widget.dispatch('dbox:campaign-loaded');
    }

    return {
        widget,
        currencyChip,
        payLabel,
        otherMinNote,
        tierButtons,
        tierLabels: tierButtons.map((b) => b._amountTextNode.nodeValue),
        nextTextNode,
        sessionStorage,
    };
}

test('embedded COUNTRY_CURRENCIES map stays in sync with taxonomies/countries.txt', () => {
    const mapMatch = donateScript.match(/const COUNTRY_CURRENCIES = (\{[^\n]+\});/);
    assert.ok(mapMatch, 'COUNTRY_CURRENCIES must be defined in html/js/donate.js');
    const embedded = JSON.parse(mapMatch[1]);

    const countriesTxt = readFileSync(new URL('../../taxonomies/countries.txt', import.meta.url), 'utf8');
    const expected = {};
    for (const block of countriesTxt.split(/\r?\n\s*\r?\n/)) {
        const cc2 = block.match(/^country_code_2:en:\s*(\S+)/m)?.[1]?.toUpperCase();
        const official = block.match(/^official_country_code_2:en:\s*(\S+)/m)?.[1]?.toUpperCase();
        const cur = block.match(/^currency_codes:en:\s*(\S+)/m)?.[1]?.toLowerCase();
        if (cur) {
            if (cc2) expected[cc2] = cur;
            if (official) expected[official] = cur;
        }
    }
    assert.deepEqual(embedded, expected);
});

test('Donorbox current_country takes precedence over uk subdomain (FR -> EUR)', () => {
    const res = runDonateV2({
        hostname: 'uk.openfoodfacts.org',
        campaignData: {
            current_country: 'FR',
            min_currencies_values: {eur: 1, usd: 1, gbp: 2},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.currencyChip.textContent, 'EUR');
    assert.equal(res.payLabel.textContent, 'Pay €5 a month with');
    assert.equal(res.otherMinNote.textContent, 'Minimum €1');
    assert.deepEqual(res.tierLabels, ['€3', '€5', '€10', '€20']);
    assert.equal(res.nextTextNode.nodeValue, 'Continue with card, PayPal, iDEAL or Wero');
});

test('form already loaded before the page script runs still gets currency and next-button text', () => {
    const res = runDonateV2({
        hostname: 'uk.openfoodfacts.org',
        campaignData: {
            current_country: 'FR',
            min_currencies_values: {eur: 1, usd: 1, gbp: 2},
        },
        loadedBeforeScript: true,
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.currencyChip.textContent, 'EUR');
    assert.equal(res.nextTextNode.nodeValue, 'Continue with card, PayPal, iDEAL or Wero');
});

test('subdomain uk.openfoodfacts.org fallback resolves GBP and formats tier tiles when current_country is absent', () => {
    const res = runDonateV2({
        hostname: 'uk.openfoodfacts.org',
        campaignData: {
            min_currencies_values: {eur: 1, usd: 1, gbp: 2},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'gbp');
    assert.equal(res.currencyChip.textContent, 'GBP');
    assert.equal(res.payLabel.textContent, 'Pay £5 a month with');
    assert.equal(res.otherMinNote.textContent, 'Minimum £2');
    assert.deepEqual(res.tierLabels, ['£3', '£5', '£10', '£20']);
    assert.equal(res.nextTextNode.nodeValue, 'Continue with card or PayPal');
});

test('world subdomain uses Donorbox current_country and matches official_country_code_2 (GB -> GBP)', () => {
    const res = runDonateV2({
        hostname: 'world.openfoodfacts.org',
        campaignData: {
            current_country: 'GB',
            min_currencies_values: {eur: 1, usd: 1, gbp: 1},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'gbp');
    assert.equal(res.currencyChip.textContent, 'GBP');
    assert.deepEqual(res.tierLabels, ['£3', '£5', '£10', '£20']);
});

test('dual-currency country selects first currency supported by Donorbox (PA -> PAB,USD -> usd)', () => {
    const res = runDonateV2({
        hostname: 'world.openfoodfacts.org',
        campaignData: {
            current_country: 'PA',
            min_currencies_values: {eur: 1, usd: 1},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'usd');
    assert.equal(res.payLabel.textContent, 'Pay $5 a month with');
    assert.deepEqual(res.tierLabels, ['$3', '$5', '$10', '$20']);
});

test('unsupported mapped currency falls back to Donorbox-supported currency', () => {
    const res = runDonateV2({
        hostname: 'world.openfoodfacts.org',
        campaignData: {
            current_country: 'GB',
            min_currencies_values: {eur: 1, usd: 1},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.payLabel.textContent, 'Pay €5 a month with');
    assert.deepEqual(res.tierLabels, ['€3', '€5', '€10', '€20']);
    assert.equal(res.nextTextNode.nodeValue, 'Continue with card, PayPal, iDEAL or Wero');
});

test('Donorbox current_country takes precedence over country-language subdomain (fr-en with US -> USD)', () => {
    const res = runDonateV2({
        hostname: 'fr-en.openfoodfacts.org',
        campaignData: {
            current_country: 'US',
            min_currencies_values: {eur: 1, usd: 1},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'usd');
    assert.equal(res.currencyChip.textContent, 'USD');
    assert.deepEqual(res.tierLabels, ['$3', '$5', '$10', '$20']);
});

test('country-language subdomain (fr-en) fallback resolves country currency (EUR) when current_country is absent', () => {
    const res = runDonateV2({
        hostname: 'fr-en.openfoodfacts.org',
        campaignData: {
            min_currencies_values: {eur: 1, usd: 1},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.currencyChip.textContent, 'EUR');
    assert.deepEqual(res.tierLabels, ['€3', '€5', '€10', '€20']);
});

test('unknown country code gracefully falls back to AMERICAS / EUR heuristic', () => {
    const res = runDonateV2({
        hostname: 'world.openfoodfacts.org',
        campaignData: {
            current_country: 'ZZ',
            min_currencies_values: {eur: 1, usd: 1},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.payLabel.textContent, 'Pay €5 a month with');
});
