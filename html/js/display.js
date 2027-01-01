// This file is part of Product Opener.
//
// Product Opener
// Copyright (C) 2011-2023 Association Open Food Facts
// Contact: contact@openfoodfacts.org
// Address: 21 rue des Iles, 94100 Saint-Maur des Fossés, France
//
// Product Opener is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as
// published by the Free Software Foundation, either version 3 of the
// License, or (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

/* eslint-disable no-undefined */
/* exported lang countries */
/* global _paq */


function doWebShare(e) {
    e.preventDefault();

    if (!window.isSecureContext || navigator.share === undefined) {
        console.error('Error: Unsupported feature: navigator.share');
        
        return;
    }

    const title = this.title;
    const url = this.href;

    navigator.share({ title: title, url: url }).then(
        () => {
            console.info('Successfully sent share');

            if (typeof _paq !== 'undefined') {
                _paq.push(['trackEvent', 'product', 'share', 'product page']);
            }
        },
        (error) => console.error('Error sharing: ' + error)
    );
}

function onLoad() {
    const buttons = document.getElementsByClassName('share_button');
    const shareAvailable = window.isSecureContext && navigator.share !== undefined;

    [].forEach.call(buttons, function (button) {
        if (shareAvailable) {
            button.style.display = 'block';

            [].forEach.call(button.getElementsByTagName('a'), function (a) {
                a.addEventListener('click', doWebShare);
            });
        } else {
            button.style.display = 'none';
        }
    });
}

let langData;

function lang() {
    if (!langData) {
        $.ajax({
            url: document.location.protocol + '//static.' + document.querySelector('html').dataset.serverdomain + '/data/i18n/' + document.querySelector('html').lang + '/lang.json',
            dataType: 'json',
            async: false,
            success: function (json) {
                langData = json;
            }
        });
    }

    return langData;
}

let countriesData;

function countries() {
    if (!countriesData) {
        $.ajax({
            url: '/cgi/countries.pl',
            dataType: 'json',
            async: false,
            success: function (json) {
                countriesData = json;
            }
        });
    }

    return countriesData;
}

window.addEventListener('load', onLoad);

$(function () {
    const hostname = window.location.hostname;
    const domainParts = hostname.split('.');
    let currentCC = '';
    
    if (domainParts.length >= 2) {
        currentCC = domainParts[0];
    }
    if (currentCC === document.querySelector('html').dataset.serverdomain.split('.')[0]) {
        currentCC = 'world';
    }
    if (currentCC) {
        const allCountries = countries();
        const currentCountryName = allCountries[currentCC];

        if (currentCountryName) {
            const newOption = new Option(currentCountryName, currentCC, true, true);
            $('#select_country').append(newOption);
        }
    }
    $("#select_country").select2({
        allowClear: true,
        ajax: {
            url: '/cgi/countries.pl',
            dataType: 'json',
            processResults: function (data) {
                const results = [];
                let worldresult;
                // eslint-disable-next-line guard-for-in
                for (const k in data) {
                    if (k == 'world') {
                        worldresult = { id: k, text: data[k] };
                    } else {
                        results.push({ id: k, text: data[k] });
                    }
                }

                const locale = document.querySelector('html').lang;

                results.sort(function (a, b) {
                    return a.text.localeCompare(b.text, locale);
                });
                if (typeof worldresult === 'object') {
                    results.unshift(worldresult);
                }

                return {
                    results: results
                };
            }
        }
    }).on("select2:open", function () {
        const countrySelect = $(this);
        const select2 = countrySelect.data('select2');
        if (select2 && select2.dropdown && select2.dropdown.$search) {
            const searchLabel = countrySelect.attr('data-search-placeholder');
            select2.dropdown.$search.attr({
                placeholder: searchLabel,
                'aria-label': searchLabel
            });
        }
    }).on("select2:select", function (e) {
        let subdomain = e.params.data.id;
        if (!subdomain) {
            subdomain = 'world';
        }

        window.location.href = document.location.protocol + '//' + subdomain + '.' + document.querySelector('html').dataset.serverdomain;
    }).on("select2:unselect", function () {
        window.location.href = document.location.protocol + '//world.' + document.querySelector('html').dataset.serverdomain;
    });
});


function setProductImageZoom(modal, zoomed) {
    modal.classList.toggle('is-zoomed', zoomed);

    const zoomButton = modal.querySelector('.product-image-modal-zoom');
    zoomButton.setAttribute('aria-pressed', String(zoomed));

    const content = modal.querySelector('.product-image-modal-content');
    content.scrollTop = 0;
    content.scrollLeft = 0;
}

document.addEventListener('click', (event) => {
    const trigger = event.target.closest?.('[data-reveal-id]');

    if (trigger) {
        const modal = document.getElementById(trigger.dataset.revealId);

        if (modal?.classList.contains('product-image-modal')) {
            setProductImageZoom(modal, false);
        }

        return;
    }

    const zoomButton = event.target.closest?.('.product-image-modal-zoom');

    if (zoomButton) {
        const modal = zoomButton.closest('.product-image-modal');

        setProductImageZoom(
            modal,
            !modal.classList.contains('is-zoomed')
        );
    }
}, true);
