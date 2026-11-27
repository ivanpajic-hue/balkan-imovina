// Balkan Imovina — ponovno računanje CSP hash-a posle izmene JavaScript koda u index.html.
// Pokretanje iz korena projekta:  node tools/csp-hash.mjs
// Izmena bloka bi-config (Supabase URL/ključ) NE zahteva ovaj korak.
import fs from 'node:fs'; import crypto from 'node:crypto';
const html = fs.readFileSync('index.html', 'utf8');
const m = html.match(/<script>([\s\S]*?)<\/script>/);
if (!m) { console.error('Glavni <script> blok nije pronađen u index.html.'); process.exit(1); }
const hash = 'sha256-' + crypto.createHash('sha256').update(m[1], 'utf8').digest('base64');
const v = JSON.parse(fs.readFileSync('vercel.json', 'utf8'));
const h = v.headers[0].headers.find(x => x.key === 'Content-Security-Policy');
const before = h.value; h.value = h.value.replace(/'sha256-[A-Za-z0-9+/=]+'/, `'${hash}'`);
fs.writeFileSync('vercel.json', JSON.stringify(v, null, 2) + '\n');
console.log(before === h.value ? `Hash je već ispravan: ${hash}` : `vercel.json ažuriran: ${hash}`);
