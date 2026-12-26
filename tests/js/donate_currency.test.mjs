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

function runDonateV2({hostname = 'world.openfoodfacts.org', campaignData, loadedBeforeScript = false, random = 0.1, stored = {}, typed = '', search = ''}) {
    const observers = [];
    const nextTextNode = {nodeType: 3, nodeValue: 'Next'};
    const nextButton = {firstChild: nextTextNode};
    const shadowListeners = {};
    const shadowRoot = {
        children: [],
        appendChild(el) {
            this.children.push(el);
        },
        querySelector(sel) {
            return sel === '#standard_checkout_section button' ? nextButton : null;
        },
        addEventListener(type, fn) {
            shadowListeners[type] = fn;
        },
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
    const yearlySet = makeElement();
    const yearlyButtons = [makeTierButton(20), makeTierButton(50, true), makeTierButton(100), makeTierButton(200)];
    for (const btn of yearlyButtons) {
        btn.parentNode = yearlySet;
    }
    yearlySet.querySelector = (sel) => {
        if (sel === '.donate-pop') return {parentNode: yearlyButtons[1]};
        const m = sel.match(/data-amount="([^"]+)"/);
        return (m && yearlyButtons.find((b) => b.getAttribute('data-amount') === m[1])) || null;
    };
    const otherInput = makeElement();
    const otherMinNote = makeElement({}, 'Minimum {amount}');
    const currencySelect = makeElement({}, 'EUR');
    currencySelect.value = 'eur';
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
            if (sel === '.donate-tiers[data-tier-set="yearly"]') return yearlySet;
            if (sel === '.donate-other-input') return otherInput;
            if (sel === '.donate-other-min') return otherMinNote;
            if (sel === '.donate-cur') return currencySelect;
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
            if (sel === '.donate-tier') return [...tierButtons, ...yearlyButtons];
            if (sel === '.donate-pay-tpl') return payTplEls;
            if (sel === '.donate-tiers') return [recurringSet, yearlySet];
            return [];
        },
    };

    const sessionStorage = {...stored};
    const tracked = [];
    const sandbox = {
        Math: Object.assign(Object.create(Math), {random: () => random}),
        URLSearchParams,
        Intl,
        Number,
        Object,
        String,
        Date,
        isFinite,
        fetch: () => new Promise(() => {}),
        performance: {now: () => 0},
        _paq: {
            push(event) {
                tracked.push(event);
            },
        },
        setTimeout: () => 1,
        clearTimeout: () => {},
        MutationObserver: class {
            constructor(callback) {
                observers.push(callback);
            }
            observe() {}
            disconnect() {}
        },
        location: {
            hostname,
            origin: `https://${hostname}`,
            pathname: '/donate',
            search,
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
    if (typed) {
        otherInput.value = typed;
        otherInput.dispatch('input');
    }
    if (!loadedBeforeScript) {
        widget.campaignData = campaignData;
        widget.dispatch('dbox:campaign-loaded');
    }

    return {
        widget,
        currencySelect,
        currencyOptions: currencySelect.children.map((o) => o.value),
        payLabel,
        otherMinNote,
        tierButtons,
        toggleButtons,
        yearlySet,
        yearlyLabels: () => yearlyButtons.map((b) => b._amountTextNode.nodeValue),
        tierLabels: tierButtons.map((b) => b._amountTextNode.nodeValue),
        nextTextNode,
        sessionStorage,
        tracked,
        shadowListeners,
        otherInput,
        observers,
    };
}

test('embedded COUNTRY_CURRENCIES map stays in sync with taxonomies/countries.txt', () => {
    const mapMatch = donateScript.match(/const COUNTRY_CURRENCIES = (\{[\s\S]*?\});/);
    assert.ok(mapMatch, 'COUNTRY_CURRENCIES must be defined in html/js/donate.js');
    const embedded = vm.runInThisContext(`(${mapMatch[1]})`);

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
            min_currencies_values: {eur: 1, usd: 1.09, gbp: 0.84},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.currencySelect.value, 'eur');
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
            min_currencies_values: {eur: 1, usd: 1.09, gbp: 0.84},
        },
        loadedBeforeScript: true,
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.currencySelect.value, 'eur');
    assert.equal(res.nextTextNode.nodeValue, 'Continue with card, PayPal, iDEAL or Wero');
});

test('subdomain uk.openfoodfacts.org fallback resolves GBP and formats tier tiles when current_country is absent', () => {
    const res = runDonateV2({
        hostname: 'uk.openfoodfacts.org',
        campaignData: {
            min_currencies_values: {eur: 1, usd: 1.09, gbp: 0.84},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'gbp');
    assert.equal(res.currencySelect.value, 'gbp');
    assert.equal(res.payLabel.textContent, 'Pay £4 a month with');
    assert.equal(res.otherMinNote.textContent, 'Minimum £0.84');
    assert.deepEqual(res.tierLabels, ['£3', '£4', '£8', '£15']);
    assert.equal(res.nextTextNode.nodeValue, 'Continue with card or PayPal');
});

test('world subdomain uses Donorbox current_country and matches official_country_code_2 (GB -> GBP)', () => {
    const res = runDonateV2({
        hostname: 'world.openfoodfacts.org',
        campaignData: {
            current_country: 'GB',
            min_currencies_values: {eur: 1, usd: 1.09, gbp: 0.84},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'gbp');
    assert.equal(res.currencySelect.value, 'gbp');
    assert.deepEqual(res.tierLabels, ['£3', '£4', '£8', '£15']);
});

test('dual-currency country selects first currency supported by Donorbox (PA -> PAB,USD -> usd)', () => {
    const res = runDonateV2({
        hostname: 'world.openfoodfacts.org',
        campaignData: {
            current_country: 'PA',
            min_currencies_values: {eur: 1, usd: 1.09},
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
            min_currencies_values: {eur: 1, usd: 1.09},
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
            min_currencies_values: {eur: 1, usd: 1.09},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'usd');
    assert.equal(res.currencySelect.value, 'usd');
    assert.deepEqual(res.tierLabels, ['$3', '$5', '$10', '$20']);
});

test('country-language subdomain (fr-en) fallback resolves country currency (EUR) when current_country is absent', () => {
    const res = runDonateV2({
        hostname: 'fr-en.openfoodfacts.org',
        campaignData: {
            min_currencies_values: {eur: 1, usd: 1.09},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.currencySelect.value, 'eur');
    assert.deepEqual(res.tierLabels, ['€3', '€5', '€10', '€20']);
});

test('unknown country code gracefully falls back to AMERICAS / EUR heuristic', () => {
    const res = runDonateV2({
        hostname: 'world.openfoodfacts.org',
        campaignData: {
            current_country: 'ZZ',
            min_currencies_values: {eur: 1, usd: 1.09},
        },
    });
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.equal(res.payLabel.textContent, 'Pay €5 a month with');
});

const DONORBOX_MINIMUMS = {eur: 1, usd: 1.09, gbp: 0.84, inr: 100.61, jpy: 174, huf: 368.62};

for (const [country, cur, labels, pay] of [
    ['GB', 'gbp', ['£3', '£4', '£8', '£15'], 'Pay £4 a month with'],
    ['IN', 'inr', ['₹300', '₹500', '₹1,000', '₹2,000'], 'Pay ₹500 a month with'],
    ['JP', 'jpy', ['¥500', '¥900', '¥2,000', '¥4,000'], 'Pay ¥900 a month with'],
    ['US', 'usd', ['$3', '$5', '$10', '$20'], 'Pay $5 a month with'],
]) {
    test(`euro tiles convert at the Donorbox rate to whole ${cur.toUpperCase()} amounts`, () => {
        const res = runDonateV2({campaignData: {current_country: country, min_currencies_values: DONORBOX_MINIMUMS}});
        assert.equal(res.widget.getAttribute('currency'), cur);
        assert.deepEqual(res.tierLabels, labels);
        assert.equal(res.payLabel.textContent, pay);
        for (const label of res.tierLabels) {
            const local = Number(label.replace(/[^\d.]/g, ''));
            assert.ok(Number.isInteger(local) && local >= DONORBOX_MINIMUMS[cur], label);
        }
    });
}

test('tiles round to the nearest price-like amount', () => {
    const res = runDonateV2({campaignData: {current_country: 'GB', min_currencies_values: {eur: 1, gbp: 3.6}}});
    assert.deepEqual(res.tierLabels, ['£10', '£20', '£40', '£70']);
});

test('the one-time preselection (20 EUR) converts too', () => {
    const res = runDonateV2({random: 0.9, campaignData: {current_country: 'IN', min_currencies_values: DONORBOX_MINIMUMS}});
    assert.equal(res.widget.getAttribute('interval'), '1 T');
    assert.equal(res.widget.getAttribute('amount'), '2000');
});

test('no rate for the visitor currency falls back to euros', () => {
    const res = runDonateV2({campaignData: {current_country: 'IN', min_currencies_values: {inr: 100}}});
    assert.equal(res.widget.getAttribute('currency'), 'eur');
    assert.deepEqual(res.tierLabels, ['€3', '€5', '€10', '€20']);
});

test('the currency select lists the campaign currencies and re-converts the tiles', () => {
    const res = runDonateV2({campaignData: {current_country: 'FR', min_currencies_values: DONORBOX_MINIMUMS}});
    assert.deepEqual(res.currencyOptions, ['eur', 'gbp', 'huf', 'inr', 'jpy', 'usd']);
    res.currencySelect.value = 'huf';
    res.currencySelect.dispatch('change');
    assert.equal(res.widget.getAttribute('currency'), 'huf');
    assert.equal(res.widget.getAttribute('amount'), '2000');
    assert.equal(res.sessionStorage.donation_currency, 'huf');
    assert.deepEqual([...res.tracked.at(-1)], ['trackEvent', 'donation', 'currency_change', 'direct:B3:a:huf']);
});

test('a remembered currency choice wins over the country', () => {
    const res = runDonateV2({stored: {donation_currency: 'gbp'}, campaignData: {current_country: 'IN', min_currencies_values: DONORBOX_MINIMUMS}});
    assert.equal(res.widget.getAttribute('currency'), 'gbp');
});

test('the Matomo gift value is converted back to euros before the ladder snap', () => {
    const res = runDonateV2({campaignData: {current_country: 'IN', min_currencies_values: DONORBOX_MINIMUMS}});
    res.shadowListeners['dbox:payment-initiated']();
    assert.deepEqual([...res.tracked.at(-1)], ['trackEvent', 'donation', 'payment_initiated', 'direct:1M:inr', 5]);
});

test('an amount typed before the form loads is kept when the currency stays the same', () => {
    const res = runDonateV2({typed: '12', campaignData: {current_country: 'FR', min_currencies_values: DONORBOX_MINIMUMS}});
    assert.equal(res.widget.getAttribute('amount'), '12');
    assert.equal(res.otherInput.value, '12');
});

test('a typed amount switched to another currency becomes a whole amount above its minimum', () => {
    const res = runDonateV2({campaignData: {current_country: 'IN', min_currencies_values: DONORBOX_MINIMUMS}});
    res.otherInput.value = '700';
    res.otherInput.dispatch('input');
    res.currencySelect.value = 'gbp';
    res.currencySelect.dispatch('change');
    assert.equal(res.widget.getAttribute('amount'), '6');
});

test('without any rate the currency select keeps its euro option', () => {
    const res = runDonateV2({campaignData: {current_country: 'IN', min_currencies_values: {inr: 100}}});
    assert.equal(res.currencySelect.textContent, 'EUR');
    assert.equal(res.currencySelect.value, 'eur');
});

test('the currency select is locked once Donorbox is past the amount step', () => {
    const res = runDonateV2({campaignData: {current_country: 'FR', min_currencies_values: DONORBOX_MINIMUMS}});
    res.widget.setAttribute('page-id', 'page_donor_info');
    res.observers.forEach((callback) => callback([]));
    assert.equal(res.currencySelect.disabled, true);
    res.widget.setAttribute('page-id', 'page_select_amount');
    res.observers.forEach((callback) => callback([]));
    assert.equal(res.currencySelect.disabled, false);
});

test('a typed amount converted below the new currency minimum is raised to it', () => {
    const res = runDonateV2({campaignData: {current_country: 'FR', min_currencies_values: {eur: 1, cad: 1.3}}});
    res.otherInput.value = '1';
    res.otherInput.dispatch('input');
    res.currencySelect.value = 'cad';
    res.currencySelect.dispatch('change');
    assert.equal(res.widget.getAttribute('amount'), '2');
});

test('yearly has its own amounts and lands on its most popular one', () => {
    const res = runDonateV2({campaignData: {current_country: 'IN', min_currencies_values: DONORBOX_MINIMUMS}});
    res.toggleButtons[1].dispatch('click');
    assert.equal(res.widget.getAttribute('interval'), '1 Y');
    assert.equal(res.widget.getAttribute('amount'), '5000');
    assert.equal(res.yearlySet.hidden, false);
    assert.deepEqual(res.yearlyLabels(), ['₹2,000', '₹5,000', '₹10,000', '₹20,000']);
});

test('a link that only picks yearly starts on the yearly most popular tile', () => {
    const res = runDonateV2({search: '?interval=1Y', campaignData: {current_country: 'FR', min_currencies_values: DONORBOX_MINIMUMS}});
    assert.equal(res.widget.getAttribute('interval'), '1 Y');
    assert.equal(res.widget.getAttribute('amount'), '50');
    assert.equal(res.otherInput.value, '');
});

test('a link with interval and amount keeps the amount', () => {
    const res = runDonateV2({search: '?interval=1Y&amount=100', campaignData: {current_country: 'FR', min_currencies_values: DONORBOX_MINIMUMS}});
    assert.equal(res.widget.getAttribute('amount'), '100');
});
