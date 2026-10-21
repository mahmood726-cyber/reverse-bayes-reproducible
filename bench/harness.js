#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { createHash } = require('node:crypto');

const fields = ['est', 'lo', 'hi', 'alpha'];
const floatingPoint = /^-?(?:\d+(?:\.\d+)?|\.\d+)(?:[eE][+-]?\d+)?$/;
const entities = { lt: '<', gt: '>', amp: '&', quot: '"', '#39': "'" };
const decode = s => s.replace(/&(lt|gt|amp|quot|#39);/g, (_, key) => entities[key]);
const plain = s => decode(s.replace(/<[^>]*>/g, ''));
const escapeText = s => s.replace(/[&<>]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' })[c]);
const copy = value => JSON.parse(JSON.stringify(value, (_, v) =>
  typeof v === 'number' && !Number.isFinite(v) ? String(v) : v));

function attributes(source) {
  const attrs = Object.create(null);
  const re = /([^\s=/>]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?/g;
  for (const m of source.matchAll(re)) {
    attrs[m[1].toLowerCase()] = decode(m[2] ?? m[3] ?? m[4] ?? '');
  }
  return attrs;
}

function element(tag, attrs) {
  let html = '', text = '', value = '';
  const listeners = new Map();
  return {
    id: attrs.id, tagName: tag.toUpperCase(), type: attrs.type ?? '',
    hidden: Object.hasOwn(attrs, 'hidden'), className: attrs.class ?? '',
    get value() { return value; },
    set value(v) {
      v = String(v);
      // min/max/step do not sanitize values; HTML number grammar, and (as Chromium/Edge) a value that overflows
      // to a non-finite double is also sanitised to "".
      value = tag === 'input' && this.type.toLowerCase() === 'number' &&
        !(floatingPoint.test(v) && Number.isFinite(Number(v))) ? '' : v;
    },
    get innerHTML() { return html; },
    set innerHTML(v) { html = String(v); text = plain(html); },
    get textContent() { return text; },
    set textContent(v) { text = v == null ? '' : String(v); html = escapeText(text); },
    get text() { return text; },
    addEventListener(type, fn) {
      if (!listeners.has(type)) listeners.set(type, []);
      listeners.get(type).push(fn);
    },
    click() {
      for (const fn of listeners.get('click') ?? []) {
        fn.call(this, { type: 'click', target: this, currentTarget: this });
      }
    },
  };
}

function parsePage(html) {
  const elements = new Map(), scripts = [], stack = [];
  const voidTags = new Set('area base br col embed hr img input link meta param source track wbr'.split(' '));
  // Tokenize these static pages, skipping comments and raw script/style bodies.
  // A quoted '>' must not end a tag.
  const tokens = /<!--[\s\S]*?-->|<![^>]*>|<\/?([a-z][\w:-]*)\b((?:"[^"]*"|'[^']*'|[^'">])*)>/gi;
  let m;
  while ((m = tokens.exec(html))) {
    if (!m[1]) continue;
    const tag = m[1].toLowerCase();
    if (m[0].startsWith('</')) {
      const index = stack.findLastIndex(entry => entry.tag === tag);
      if (index < 0) continue;
      const entry = stack[index];
      stack.length = index;
      if (entry.el) {
        entry.el.innerHTML = html.slice(entry.start, m.index);
        if (tag === 'select') {
          const options = [...entry.el.innerHTML.matchAll(/<option\b((?:"[^"]*"|'[^']*'|[^'">])*)>([\s\S]*?)<\/option\s*>/gi)]
            .map(option => ({ attrs: attributes(option[1]), text: plain(option[2]) }));
          const selected = options.find(option => Object.hasOwn(option.attrs, 'selected')) ?? options[0];
          entry.el.value = selected ? selected.attrs.value ?? selected.text : '';
        }
      }
      continue;
    }
    const attrs = attributes(m[2]);
    const el = Object.hasOwn(attrs, 'id') ? element(tag, attrs) : null;
    if (el) {
      elements.set(el.id, el);
      if (tag === 'input') el.value = attrs.value ?? '';
    }
    if (tag === 'script' || tag === 'style') {
      const end = new RegExp('</' + tag + '\\s*>', 'gi');
      end.lastIndex = tokens.lastIndex;
      const close = end.exec(html);
      if (!close) throw new Error('Unclosed ' + tag + ' element');
      const source = html.slice(tokens.lastIndex, close.index);
      if (el) el.textContent = source;
      if (tag === 'script') scripts.push({ attrs, source });
      tokens.lastIndex = end.lastIndex;
    } else if (!voidTags.has(tag)) {
      stack.push({ tag, el, start: tokens.lastIndex });
    }
  }
  return { elements, scripts };
}

function verifyManifest(appDir) {
  const manifest = JSON.parse(fs.readFileSync(path.join(appDir, 'MANIFEST.json'), 'utf8'));
  if (!manifest.files || typeof manifest.files !== 'object' || Array.isArray(manifest.files)) {
    throw new Error('Invalid MANIFEST.json files map');
  }
  for (const [rel, expected] of Object.entries(manifest.files)) {
    const actual = createHash('sha256').update(fs.readFileSync(path.join(appDir, rel))).digest('hex');
    if (actual !== expected) throw new Error('Manifest SHA-256 mismatch: ' + rel);
  }
  return manifest;
}

function run(appDir, corpusFile, outputFile, manifest) {
  const { configs } = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
  const byId = new Map();
  for (const config of configs) {
    if (typeof config.id !== 'string' || config.id === '__page_default__' || byId.has(config.id)) {
      throw new Error('Invalid or duplicate configuration id: ' + config.id);
    }
    byId.set(config.id, config);
  }
  const indexFile = path.resolve(appDir, 'reverse-bayes/index.html');
  const { elements, scripts } = parsePage(fs.readFileSync(indexFile, 'utf8'));
  const $ = id => elements.get(id) ?? null;
  const context = vm.createContext({ document: { getElementById: $ }, console });
  // Standard globals come from the VM realm; no CommonJS globals are supplied.
  vm.runInContext('globalThis.window = globalThis;', context, { filename: 'harness:globals' });
  let record = null;
  function spy(analyze) {
    return function (...args) {
      record = { args: copy(args), result: null };
      const result = Reflect.apply(analyze, this, args);
      record.result = copy(result);
      return result;
    };
  }

  // Observe API publication temporarily to capture the inline script's actual
  // automatic call. Install the lasting spy after loading all scripts, without
  // replaying defaults or changing any page script.
  let api;
  const originals = new WeakMap();
  Object.defineProperty(context, 'AlmReverseBayes', {
    configurable: true, enumerable: true,
    get() { return api; },
    set(value) {
      api = value;
      const wrapped = spy(api.analyze);
      originals.set(wrapped, api.analyze);
      api.analyze = wrapped;
    },
  });
  let loadError;
  scripts.forEach(({ attrs, source }, index) => {
    const external = Object.hasOwn(attrs, 'src');
    const filename = external ? path.resolve(path.dirname(indexFile), attrs.src)
      : indexFile + ':inline-' + (index + 1);
    try {
      vm.runInContext(external ? fs.readFileSync(filename, 'utf8') : source, context, { filename });
    } catch (e) {
      loadError ??= String(e);
    }
  });
  Object.defineProperty(context, 'AlmReverseBayes', { value: api, writable: true, enumerable: true, configurable: true });
  if (api) api.analyze = spy(originals.get(api.analyze) ?? api.analyze);

  function capture(id, typed) {
    return {
      id, typed,
      sanitised: Object.fromEntries(fields.map(key => [key, $(key).value])),
      analyzeCalled: record !== null, analyzeArgs: record?.args ?? null, result: record?.result ?? null,
      display: {
        verdictClass: $('verdict').className, verdictHTML: $('verdict').innerHTML,
        verdictText: $('verdict').text, statement: $('statement').textContent,
        tblHidden: $('tbl').hidden, noteHidden: $('note').hidden, noteText: $('note').text,
        ...Object.fromEntries(['rz', 'rtau', 'rint', 'rlim', 'rps'].map(key => [key, $(key).textContent])),
      },
    };
  }
  function execute(config) {
    $('scale').value = config.scale;
    for (const key of fields) $(key).value = config[key];
    record = null;
    $('run').click();
  }
  const captures = Object.create(null);
  const defaultTyped = Object.fromEntries(['scale', ...fields].map(key => [key, $(key).value]));
  captures.__page_default__ = loadError ? { error: loadError } : capture('__page_default__', defaultTyped);
  for (const config of configs) {
    try {
      // Execute just the specified predecessor, not its own predecessor chain.
      if (config.after != null) {
        if (!byId.has(config.after)) throw new Error('Unknown after id: ' + config.after);
        execute(byId.get(config.after));
      }
      execute(config);
      captures[config.id] = capture(config.id, Object.fromEntries(['scale', ...fields].map(key => [key, config[key]])));
    } catch (e) {
      captures[config.id] = { error: String(e) };
    }
  }
  const n = Object.keys(captures).length; // Includes the automatic page default.
  fs.writeFileSync(outputFile, JSON.stringify({ app: manifest, node: process.version, n, captures }, null, 0));
  console.log('captured ' + n + ' configurations from ' + appDir + ' (' + manifest.commit + ')');
}

const [appDir, corpusFile, outputFile] = process.argv.slice(2);
if (process.argv.length !== 5) {
  console.error('Usage: node bench/harness.js <appDir> <corpus.json> <out.json>');
  process.exitCode = 2;
} else {
  let manifest;
  try { manifest = verifyManifest(appDir); }
  catch (e) { console.error(String(e)); process.exitCode = 2; }
  if (manifest) {
    try { run(appDir, corpusFile, outputFile, manifest); }
    catch (e) { console.error(String(e)); process.exitCode = 1; }
  }
}
