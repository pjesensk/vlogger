'use strict';

// Runs the served selection handler with local DOM/network doubles, not deployed services.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const html = fs.readFileSync('src/main/resources/templates/dashboard.html', 'utf8');
const script = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const flush = () => new Promise(resolve => setImmediate(resolve));

async function checkSelection(healthResponse) {
    const elements = new Map();
    for (const id of ['vehicle-select', 'latest-readings', 'vehicle-health-selection',
        'question-input', 'ai-response', 'ask-btn']) {
        elements.set(id, {value: '', innerHTML: '', textContent: '', disabled: false});
    }
    assert.match(html, /id="vehicle-health-selection"/);
    const requests = [];
    const warnings = [];
    const context = vm.createContext({
        document: {
            getElementById: id => elements.get(id),
            addEventListener() {}
        },
        console: {warn: message => warnings.push(message)},
        fetch(url, options) {
            requests.push({url, options});
            if (url.endsWith('/health')) return healthResponse();
            // Telemetry may remain pending independently.
            return new Promise(() => {});
        }
    });
    vm.runInContext(script, context);
    const handler = html.match(/<select\b[^>]*id="vehicle-select"[^>]*onchange="([^"]+)"/);
    assert.ok(handler, 'The served selector must invoke the change handler');
    for (const vehicleId of ['bmw_m140i', 'synthetic vehicle/two']) {
        elements.get('vehicle-select').value = vehicleId;
        vm.runInContext(handler[1], context);
        const healthRequests = requests.filter(request => request.url.endsWith('/health'));
        assert.equal(healthRequests.at(-1).url,
            `/api/v1/insights/${encodeURIComponent(vehicleId)}/health`);
        assert.equal(healthRequests.at(-1).options.cache, 'no-store');
        assert.equal(elements.get('vehicle-health-selection').textContent,
            `Vehicle telemetry is being analysed for ${vehicleId}.`);
        await flush();
    }
    elements.get('vehicle-select').value = '';
    elements.get('vehicle-health-selection').textContent = 'Prior synthetic assessment';
    vm.runInContext(handler[1], context);
    assert.equal(elements.get('vehicle-health-selection').textContent, 'No vehicle is selected.');
    await flush();
    assert.equal(requests.length, 4, 'Clearing selection must start no additional requests');
    assert.equal(elements.get('vehicle-health-selection').textContent, 'No vehicle is selected.');
    assert.equal(requests.filter(request => request.url.endsWith('/health')).length, 2);
    assert.equal(requests.filter(request => request.url.endsWith('/latest')).length, 2);
    assert.equal(elements.get('question-input').value, '');
    assert.equal(elements.get('ai-response').innerHTML, '');
    assert.equal(elements.get('ask-btn').disabled, false);
    return warnings;
}

async function main() {
    assert.deepEqual(await checkSelection(() => Promise.resolve({ok: true})), []);
    for (const response of [
        () => Promise.reject(new Error('Private synthetic offline detail')),
        () => Promise.resolve({ok: false, status: 503})
    ]) {
        assert.deepEqual(await checkSelection(response), [
            'Vehicle telemetry analysis request failed.',
            'Vehicle telemetry analysis request failed.'
        ]);
    }
    console.log('Vehicle selection health request and widget association checks passed');
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
