document.addEventListener('DOMContentLoaded', function() {

    const StickyNav = new hcSticky('.topbarsticky', {
        stickTo: '#main_container'
    });
    // On the producers platform, the sticky header is taller when it shows the active organization.
    // Long organization names can wrap, so the height of the header depends on the width of the page.
    const getProdNavOffsets = function() {
        const activeOrganization = document.getElementById('active_organization');
        const extraHeaderHeight = activeOrganization ? activeOrganization.offsetHeight : 0;
        return {
            top: extraHeaderHeight,
            responsive: {
                1023: {
                    top: -20 + extraHeaderHeight
                },
                731: {
                    top: 40 + extraHeaderHeight
                },
            }
        };
    };
    const StickyNavProd = new hcSticky('.prod-nav', {
        stickTo: '#main_column',
        followScroll: false,
        ...getProdNavOffsets(),
        onBeforeResize: function() {
            StickyNavProd.update(getProdNavOffsets());
        }
    });
    //StickyNav.update({
    //top: 20
    //});
});
