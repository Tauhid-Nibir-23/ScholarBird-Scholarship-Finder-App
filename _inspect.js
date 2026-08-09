// _inspect.js — analyze mojibake
const fs = require('fs');
const buf = fs.readFileSync('lib/admin/notifications_page.dart');
const t = buf.toString('utf8');
const lines = t.split(/\r?\n/);
const l509 = lines[508];
const startMarker = "'Country: ";
const i1 = l509.indexOf(startMarker) + startMarker.length;
const i2 = l509.lastIndexOf("'");
const seg = l509.slice(i1, i2);
console.log('seg chars:', seg.length);
console.log('seg bytes:', Buffer.byteLength(seg, 'utf8'));
console.log('seg:', seg);
console.log('hex:', Buffer.from(seg, 'utf8').toString('hex'));
console.log('---');
// Try round-trips
let b = Buffer.from(seg, 'utf8');
for (let n = 1; n <= 5; n++) {
  const lat = b.toString('latin1');
  b = Buffer.from(lat, 'utf8');
  console.log('round', n, 'bytes:', b.length, 'text:', b.toString('utf8').replace(/\uFFFD/g, '?'));
}

