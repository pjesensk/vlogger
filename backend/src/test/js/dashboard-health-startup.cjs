'use strict';

// Executes the real inline page script using local DOM/network doubles only.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const html = fs.readFileSync('src/main/resources/templates/dashboard.html', 'utf8');
const script = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const flush = () => new Promise(resolve => setImmediate(resolve));

async function checkStartup(vehicleId, healthResponse) {
    const elements = new Map();
    for (const id of ['vehicle-select', 'question-input', 'ai-response', 'ask-btn', 'latest-readings',
        'vehicle-health-selection']) {
        elements.set(id, {value: '', innerHTML: '', disabled: false});
    }
    elements.get('vehicle-select').value = vehicleId;
    const requests = [];
    const warnings = [];
    const listeners = new Map();
    const context = vm.createContext({
        document: {
            getElementById: id => elements.get(id),
            addEventListener: (event, callback) => listeners.set(event, callback)
        },
        console: {warn: message => warnings.push(message)},
        fetch(url, options) {
            requests.push({url, options});
            if (url.endsWith('/health')) return healthResponse();
            // A slow telemetry read must not delay the automatic analysis.
            return new Promise(() => {});
        }
    });
    vm.runInContext(script, context);
    assert.equal(requests.length, 0);
    assert.ok(listeners.has('DOMContentLoaded'));
    listeners.get('DOMContentLoaded')();
    await flush();
    const healthRequests = requests.filter(request => request.url.endsWith('/health'));
    assert.equal(healthRequests.length, vehicleId ? 1 : 0,
        'Page ready alone must start exactly one health request for the initial selection');
    if (vehicleId) {
        assert.equal(healthRequests[0].url, `/api/v1/insights/${encodeURIComponent(vehicleId)}/health`);
        assert.equal(healthRequests[0].options.cache, 'no-store');
    } else {
        assert.equal(requests.length, 0, 'An empty selector must start no requests');
        assert.equal(elements.get('vehicle-health-selection').textContent, 'No vehicle is selected.');
    }
    assert.equal(requests.some(request => request.url.endsWith('/ask')), false);
    assert.equal(elements.get('question-input').value, '');
    assert.equal(elements.get('ai-response').innerHTML, '');
    assert.equal(elements.get('ask-btn').disabled, false);
    return warnings;
}

async function main() {
    for (const vehicleId of ['bmw_m140i', 'lada_niva', 'synthetic vehicle/one']) {
        assert.deepEqual(await checkStartup(vehicleId, () => Promise.resolve({ok: true})), []);
    }
    assert.deepEqual(await checkStartup('', () => assert.fail('No vehicle request expected')), []);
    for (const response of [
        () => Promise.reject(new Error('Private synthetic offline detail')),
        () => Promise.resolve({ok: false, status: 503})
    ]) {
        const warnings = await checkStartup('bmw_m140i', response);
        assert.deepEqual(warnings, ['Vehicle telemetry analysis request failed.']);
    }
    console.log('Automatic initial vehicle health request checks passed');
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
