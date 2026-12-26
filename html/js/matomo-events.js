/*exported trackMatomoEvent*/
/*global _paq*/

// Safely track event to Matomo queue, ignoring if blocked.
function trackMatomoEvent(category, action, name, value) {
    if (typeof _paq === 'undefined') {
        return;
    }

    const eventData = ['trackEvent', category, action];

    if (name) {
        eventData.push(name);
        if (typeof value === 'number') {
            eventData.push(value);
        }
    }

    _paq.push(eventData);
}

// Track product page scores (Nutri-Score, Eco-Score, NOVA) dynamically
document.addEventListener('DOMContentLoaded', () => {
    if (document.body.classList.contains('product_page')) {
        // Nutri-Score
        const nsImgs = document.querySelectorAll('img[src*="nutriscore-"]');
        for (const nsImg of nsImgs) {
            const nsMatch = (/nutriscore-([a-e])(?:[.-]|$)/i).exec(nsImg.src);
            if (nsMatch) {
                trackMatomoEvent('product', 'has_nutriscore', nsMatch[1].toLowerCase());
                break;
            }
        }

        // Green-Score (formerly Eco-Score)
        const gsImgs = document.querySelectorAll('img[src*="green-score-"]');
        for (const gsImg of gsImgs) {
            const gsMatch = (/green-score-(a-plus|[a-f])(?:[.-]|$)/i).exec(gsImg.src);
            if (gsMatch) {
                trackMatomoEvent('product', 'has_ecoscore', gsMatch[1].toLowerCase());
                break;
            }
        }

        // NOVA group
        const novaImgs = document.querySelectorAll('img[src*="nova-group-"]');
        for (const novaImg of novaImgs) {
            const novaMatch = (/nova-group-([1-4])(?:[.-]|$)/i).exec(novaImg.src);
            if (novaMatch) {
                trackMatomoEvent('product', 'has_nova', novaMatch[1]);
                break;
            }
        }
    }
});

// Donation banners: which one a click or a dismissal happened in, from the
// composed event path so a link inside the <donation-banner> shadow root counts.
// Named by the banner's utm-content when set.
function donationBannerName(path) {
    if (path.some((node) => node.tagName === 'DONATION-BANNER' && node.hasAttribute('variant'))) {
        return null;
    }
    const top = document.getElementById('donation-banner-top');
    if (top && path.includes(top)) {
        return top.querySelector('donation-banner')?.getAttribute('utm-content') || 'top';
    }
    const banner = path.find((node) => node.tagName === 'DONATION-BANNER' || (node.classList && node.classList.contains('donation-banner-footer')));
    if (banner) {
        return (banner.getAttribute && banner.getAttribute('utm-content')) || 'footer';
    }

    return null;
}

document.addEventListener('DOMContentLoaded', function () {
    const topBanner = document.getElementById('donation-banner-top');
    if (topBanner && getComputedStyle(topBanner).display !== 'none') {
        trackMatomoEvent('donation', 'banner_shown', topBanner.querySelector('donation-banner')?.getAttribute('utm-content') || 'top');
    }
});

document.addEventListener('click', function (event) {
    const path = event.composedPath();
    const banner = donationBannerName(path);
    if (banner === null) {
        return;
    }
    if (path.some((node) => node.id === 'hide-donate-banner')) {
        trackMatomoEvent('donation', 'banner_dismissed', banner);
    } else if (path.some((node) => node.tagName === 'A' && node.href)) {
        trackMatomoEvent('donation', 'banner_clicked', banner);
    }
});

document.addEventListener('donation-banner-state', function (event) {
    const events = {
        dismiss: 'banner_dismissed',
        minimize: 'banner_minimized',
        'already-donated': 'banner_already_donated',
        click: 'banner_clicked',
    };
    const name = event.target.getAttribute('utm-content');
    if (events[event.detail.action] && name) {
        trackMatomoEvent('donation', events[event.detail.action], name);
    }
});
