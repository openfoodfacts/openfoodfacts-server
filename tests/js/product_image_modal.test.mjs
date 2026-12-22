import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const source = readFileSync(
    new URL('../../html/js/display.js', import.meta.url),
    'utf8'
);

const template = readFileSync(
    new URL('../../templates/web/panels/image.tt.html', import.meta.url),
    'utf8'
);

const script = source.match(
    /^function setProductImageZoom\([\s\S]*?^\}, true\);/m
)?.[0];

function createViewer(initialZoomed = false) {
    const classes = new Set(['product-image-modal']);

    if (initialZoomed) {
        classes.add('is-zoomed');
    }

    const content = {
        scrollTop: 100,
        scrollLeft: 50
    };

    const zoomButton = {
        pressed: String(initialZoomed),
        setAttribute(name, value) {
            assert.equal(name, 'aria-pressed');
            this.pressed = value;
        },
        closest(selector) {
            assert.equal(selector, '.product-image-modal');
            return modal;
        }
    };

    const modal = {
        classList: {
            contains(name) {
                return classes.has(name);
            },
            toggle(name, enabled) {
                if (enabled) {
                    classes.add(name);
                } else {
                    classes.delete(name);
                }
            }
        },
        querySelector(selector) {
            if (selector === '.product-image-modal-zoom') {
                return zoomButton;
            }

            assert.equal(selector, '.product-image-modal-content');
            return content;
        }
    };

    let clickHandler;

    const document = {
        getElementById(id) {
            if (id === 'drop_front') {
                return modal;
            }

            return {
                classList: {
                    contains() {
                        return false;
                    }
                }
            };
        },
        addEventListener(name, handler, capture) {
            assert.equal(name, 'click');
            assert.equal(capture, true);
            clickHandler = handler;
        }
    };

    assert.ok(script, 'product image viewer initialization exists');
    vm.runInNewContext(script, {document});

    return {
        classes,
        content,
        zoomButton,
        clickTrigger(id) {
            clickHandler({
                target: {
                    closest(selector) {
                        return selector === '[data-reveal-id]'
                            ? {dataset: {revealId: id}}
                            : null;
                    }
                }
            });
        },
        clickImage() {
            clickHandler({
                target: {
                    closest(selector) {
                        return selector === '.product-image-modal-zoom'
                            ? zoomButton
                            : null;
                    }
                }
            });
        }
    };
}

test('thumbnail and Zoom button target the same modal', () => {
    const triggers = template.match(
        /data-reveal-id="drop_\[% image\.type %\]"/g
    );

    assert.equal(triggers?.length, 2);
});

test('opening the viewer resets zoom and scroll position', () => {
    const viewer = createViewer(true);

    viewer.clickTrigger('drop_front');

    assert.equal(viewer.classes.has('is-zoomed'), false);
    assert.equal(viewer.zoomButton.pressed, 'false');
    assert.equal(viewer.content.scrollTop, 0);
    assert.equal(viewer.content.scrollLeft, 0);
});

test('clicking the image toggles zoom and accessible state', () => {
    const viewer = createViewer();

    viewer.clickImage();

    assert.equal(viewer.classes.has('is-zoomed'), true);
    assert.equal(viewer.zoomButton.pressed, 'true');

    viewer.clickImage();

    assert.equal(viewer.classes.has('is-zoomed'), false);
    assert.equal(viewer.zoomButton.pressed, 'false');
});

test('other Reveal modals do not affect product image zoom', () => {
    const viewer = createViewer(true);

    viewer.clickTrigger('other_modal');

    assert.equal(viewer.classes.has('is-zoomed'), true);
    assert.equal(viewer.zoomButton.pressed, 'true');
});
