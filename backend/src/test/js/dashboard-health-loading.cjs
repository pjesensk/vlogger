'use strict';

// Local script-level evidence for R2-S02-AC3; no model or telemetry service is used.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const html = fs.readFileSync('src/main/resources/templates/dashboard.html', 'utf8');
const script = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const flush = () => new Promise(resolve => setImmediate(resolve));

async function main() {
    assert.match(html, /id="vehicle-health-selection"[^>]*aria-live="polite"/);
    const elements = new Map();
    for (const id of ['vehicle-select', 'latest-readings', 'question-input', 'ai-response', 'ask-btn']) {
        elements.set(id, {value: '', innerHTML: '', disabled: false});
    }
    // textContent replaces the entire region, including nested prior assessment markup.
    const region = {
        innerHTML: '',
        get textContent() { return this.innerHTML; },
        set textContent(value) { this.innerHTML = value; }
    };
    elements.set('vehicle-health-selection', region);
    const listeners = new Map();
    const pending = [];
    const context = vm.createContext({
        document: {
            getElementById: id => elements.get(id),
            addEventListener: (event, callback) => listeners.set(event, callback)
        },
        console: {warn() {}},
        fetch(url) {
            if (url.endsWith('/health')) {
                assert.equal(region.textContent,
                    `Vehicle telemetry is being analysed for ${elements.get('vehicle-select').value}.`,
                    'Loading must replace the prior assessment before the request starts');
                return new Promise((resolve, reject) => pending.push({resolve, reject}));
            }
            return new Promise(() => {});
        }
    });
    vm.runInContext(script, context);
    const handler = html.match(/<select\b[^>]*id="vehicle-select"[^>]*onchange="([^"]+)"/)[1];
    for (const [index, vehicleId] of ['bmw_m140i', 'lada_niva'].entries()) {
        region.innerHTML = '<strong>Prior synthetic vehicle assessment</strong><ul><li>Old finding</li></ul>';
        elements.get('vehicle-select').value = vehicleId;
        if (index === 0) listeners.get('DOMContentLoaded')();
        else vm.runInContext(handler, context);
        const loading = `Vehicle telemetry is being analysed for ${vehicleId}.`;
        assert.equal(pending.length, index + 1);
        assert.equal(region.textContent, loading);
        assert.doesNotMatch(region.innerHTML, /Prior|Old finding|<strong>|<ul>/);
        await flush();
        assert.equal(region.textContent, loading, 'A pending request must keep the analysing message');
        assert.equal(elements.get('ask-btn').disabled, false);
        assert.equal(elements.get('ai-response').innerHTML, '');
    }
    // A superseded offline failure must not restore an earlier assessment during the active request.
    pending[0].reject(new Error('Synthetic offline failure'));
    await flush();
    assert.equal(region.textContent, 'Vehicle telemetry is being analysed for lada_niva.');
    console.log('Analysing state replaces prior assessment before initial and selection requests');
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
