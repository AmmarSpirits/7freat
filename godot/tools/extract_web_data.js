// Pulls the Arabic dictionary and the illustrated tool icons out of the web version so both versions stay in sync.
// usage: node tools/extract_web_data.js <web js dir> <godot project dir>
const fs = require('fs'), path = require('path'), vm = require('vm');
const [web, out] = process.argv.slice(2);
const store = {};
const ctx = { window: {}, localStorage: { getItem: () => null, setItem() {} }, document: { querySelectorAll: () => [], documentElement: {}, getElementById: () => null }, console };
ctx.window = ctx; vm.createContext(ctx);
vm.runInContext('var G = window.G = {U:{esc:(s)=>s}}; var THREE = new Proxy({}, {get: () => function () { return {}; }});', ctx);
vm.runInContext(fs.readFileSync(path.join(web, 'i18n.js'), 'utf8').replace('G.applyStatic();', ''), ctx);
fs.writeFileSync(path.join(out, 'data/i18n_ar_web.json'), JSON.stringify(ctx.G.AR, null, 1));
vm.runInContext(fs.readFileSync(path.join(web, 'items.js'), 'utf8'), ctx);
const I = ctx.G.Items;
for (const [id, body] of Object.entries(I.ICONS)) fs.writeFileSync(path.join(out, 'assets/icons', id + '.svg'), `<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 48 48">${body}</svg>\n`);
console.log('strings', Object.keys(ctx.G.AR).length, 'icons', Object.keys(I.ICONS).length);
