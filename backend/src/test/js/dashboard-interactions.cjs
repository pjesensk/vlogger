'use strict';

// Local script-level regression tests; no browser, CDN, model or database is contacted.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const html = fs.readFileSync('src/main/resources/templates/dashboard.html', 'utf8');
const script = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]).join('\n');
const elements = new Map();
for (const id of ['vehicle-select', 'question-input', 'ai-response', 'ask-btn',
    'trips-panel', 'trips-content', 'latest-readings', 'vehicle-health-check']) {
    assert.ok(html.includes(`id="${id}"`), `Missing dashboard element ${id}`);
    elements.set(id, {value: '', innerHTML: '', className: '', disabled: false, style: {}});
}
elements.get('vehicle-select').value = 'bmw_m140i';
const widget = elements.get('vehicle-health-check');
widget.innerHTML = 'Independent vehicle telemetry analysis';
const widgetBefore = JSON.stringify(widget);
const requests = [];
let resolveRequest;
let rejectRequest;
const context = vm.createContext({
    document: {
        getElementById(id) {
            assert.ok(elements.has(id), `Unexpected DOM access: ${id}`);
            return elements.get(id);
        },
        addEventListener() {}
    },
    marked: {parse: answer => `<p>${answer}</p>`},
    fetch(url, options) {
        requests.push({url, options});
        return new Promise((resolve, reject) => {
            resolveRequest = resolve;
            rejectRequest = reject;
        });
    }
});
vm.runInContext(script, context);
const run = code => vm.runInContext(code, context);
const flush = () => new Promise(resolve => setImmediate(resolve));
const answer = elements.get('ai-response');
const ask = elements.get('ask-btn');
const input = elements.get('question-input');

async function complete(data) {
    resolveRequest({json: () => Promise.resolve(data)});
    await flush();
    assert.equal(JSON.stringify(widget), widgetBefore, 'Chat/trips must never mutate the health widget');
}

async function checkQuestion(handler, question) {
    run(handler);
    const request = requests.at(-1);
    assert.equal(request.url, '/api/v1/insights/bmw_m140i/ask');
    assert.equal(request.options.method, 'POST');
    assert.equal(request.options.headers['Content-Type'], 'application/json');
    assert.deepEqual(JSON.parse(request.options.body), {question});
    assert.equal(input.value, question);
    assert.equal(ask.disabled, true);
    assert.match(answer.innerHTML, /Analyzing/);
    await complete({answer: 'Synthetic test answer'});
    assert.equal(answer.innerHTML, '<p>Synthetic test answer</p>');
    assert.equal(ask.disabled, false);
}

async function main() {
    assert.match(html, /onkeypress="if\(event.key==='Enter'\) askQuestion\(\)"/);
    const askButton = html.match(/<button\b[^>]*onclick="([^"]*)"[^>]*id="ask-btn"/);
    assert.ok(askButton, 'Chat Ask control remains wired');
    input.value = '  What does my vehicle telemetry show?  ';
    await checkQuestion(askButton[1], 'What does my vehicle telemetry show?');
    const buttons = [...html.matchAll(/<button class="quick-btn" onclick="([^"]*)">/g)];
    assert.equal(buttons.length, 7);
    for (const [index, button] of buttons.entries()) {
        if (index === 6) break;
        const question = button[1].match(/^askQuestion\('(.+)'\)$/);
        assert.ok(question, 'Non-trip Quick Insight must invoke chat');
        await checkQuestion(button[1], question[1]);
    }
    input.value = 'How is my vehicle health overall?';
    await checkQuestion('askQuestion()', input.value);
    input.value = '   ';
    const count = requests.length;
    run('askQuestion()');
    assert.equal(requests.length, count, 'Blank questions must not send requests');

    input.value = 'Retry after network outage';
    run('askQuestion()');
    rejectRequest(new Error('Synthetic offline failure'));
    await flush();
    assert.match(answer.innerHTML, /Error:/);
    assert.equal(ask.disabled, false, 'Offline failure must release the Ask control');
    await checkQuestion('askQuestion()', input.value);
    run('askQuestion()');
    await complete({});
    assert.match(answer.innerHTML, /No response received/);
    assert.equal(ask.disabled, false);

    const chatBefore = answer.innerHTML;
    run(buttons[6][1]);
    assert.equal(requests.at(-1).url, '/api/v1/insights/bmw_m140i/trips?limit=5');
    assert.equal(elements.get('trips-panel').style.display, 'block');
    await complete([{startTime: '2026-01-01T10:00:00Z', duration: 'PT30M',
        pidStats: {}, anomalies: []}]);
    assert.match(elements.get('trips-content').innerHTML, /Trip 1/);
    assert.match(elements.get('trips-content').innerHTML, /30m/);
    assert.equal(answer.innerHTML, chatBefore, 'Trip Stats must not replace chat');
    run('loadTrips()');
    await complete([]);
    assert.match(elements.get('trips-content').innerHTML, /No trips found/);
    run('loadTrips()');
    rejectRequest(new Error('Synthetic offline failure'));
    await flush();
    assert.match(elements.get('trips-content').innerHTML, /Failed to load trips/);
    await checkQuestion('askQuestion()', input.value);
    assert.equal(JSON.stringify(widget), widgetBefore);
    console.log('Dashboard chat and all seven Quick Insights regression checks passed');
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
