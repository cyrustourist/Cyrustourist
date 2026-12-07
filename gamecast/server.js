// GameCast - سرور تست (بدون وابستگی، فقط Node.js)
var http = require('http'), fs = require('fs'), path = require('path'), crypto = require('crypto'), os = require('os');
var PORT = 8080, MAX = 4, COLORS = ['#ff4d4d', '#3da5ff', '#46d160', '#ffd23d'];
var PUB = path.join(__dirname, 'public');
var tv = null, players = [null, null, null, null];

var server = http.createServer(function (req, res) {
  var f = req.url.split('?')[0];
  if (f === '/') f = '/tv.html';
  var p = path.join(PUB, path.normalize(f));
  if (p.indexOf(PUB) !== 0) { res.writeHead(403); return res.end(); }
  fs.readFile(p, function (e, d) {
    if (e) { res.writeHead(404); return res.end('not found'); }
    res.writeHead(200, { 'Content-Type': p.slice(-5) === '.html' ? 'text/html; charset=utf-8' : 'text/plain', 'Cache-Control': 'no-store' });
    res.end(d);
  });
});

// ---- WebSocket حداقلی ----
function send(sock, obj) {
  if (!sock || sock.destroyed) return;
  var b = Buffer.from(JSON.stringify(obj)), h;
  if (b.length < 126) h = Buffer.from([0x81, b.length]);
  else { h = Buffer.alloc(4); h[0] = 0x81; h[1] = 126; h.writeUInt16BE(b.length, 2); }
  sock.write(Buffer.concat([h, b]));
}
server.on('upgrade', function (req, sock) {
  var key = req.headers['sec-websocket-key'];
  if (!key) return sock.destroy();
  var acc = crypto.createHash('sha1').update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
  sock.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ' + acc + '\r\n\r\n');
  sock.setNoDelay(true);
  var buf = Buffer.alloc(0); sock.slot = -1; sock.isTv = false;
  sock.on('data', function (d) {
    buf = Buffer.concat([buf, d]);
    while (buf.length >= 2) {
      var op = buf[0] & 15, len = buf[1] & 127, off = 2;
      if (len === 126) { if (buf.length < 4) return; len = buf.readUInt16BE(2); off = 4; }
      else if (len === 127) { if (buf.length < 10) return; len = buf.readUInt32BE(6); off = 10; }
      var masked = buf[1] & 128, need = off + (masked ? 4 : 0) + len;
      if (buf.length < need) return;
      var mask = masked ? buf.slice(off, off + 4) : null, start = off + (masked ? 4 : 0);
      var data = Buffer.from(buf.slice(start, start + len));
      if (mask) for (var i = 0; i < data.length; i++) data[i] ^= mask[i % 4];
      buf = buf.slice(need);
      if (op === 8) return sock.end();
      if (op === 9) { sock.write(Buffer.from([0x8a, 0])); continue; }
      if (op === 1) { try { onMsg(sock, JSON.parse(data.toString())); } catch (e) {} }
    }
  });
  function gone() {
    if (sock.isTv && tv === sock) tv = null;
    if (sock.slot >= 0 && players[sock.slot] === sock) {
      players[sock.slot] = null;
      send(tv, { t: 'left', slot: sock.slot });
    }
  }
  sock.on('close', gone); sock.on('error', function () {});
});

function onMsg(sock, m) {
  if (sock.isTv && m.t === 'to') return send(players[m.slot | 0], m.d);        // پیام تلویزیون به یک بازیکن
  if (sock.isTv && m.t === 'all') { players.forEach(function (p) { send(p, m.d); }); return; } // پیام به همه
  if (m.t === 'tv') { tv = sock; sock.isTv = true; players.forEach(function (p, i) { if (p) send(tv, { t: 'joined', slot: i, name: p.name, color: COLORS[i] }); }); return; }
  if (m.t === 'join') {
    var i = players.indexOf(null);
    if (i < 0) return send(sock, { t: 'full' });
    sock.slot = i; sock.name = String(m.name || 'بازیکن').slice(0, 12); players[i] = sock;
    send(sock, { t: 'welcome', slot: i, color: COLORS[i] });
    send(tv, { t: 'joined', slot: i, name: sock.name, color: COLORS[i] });
    return;
  }
  if (m.t === 'ping') return send(sock, { t: 'pong', ts: m.ts });
  if (m.t === 'in' && sock.slot >= 0) {                 // فقط فرمان معتبر و فقط از بازیکن واردشده
    var k = String(m.k).slice(0, 10), v = Math.round(Number(m.v)); if (isNaN(v)) v = 0; v = Math.max(-10000, Math.min(10000, v));
    send(tv, { t: 'in', slot: sock.slot, k: k, v: v });
  }
}

server.listen(PORT, '0.0.0.0', function () {
  console.log('\nGameCast روشن شد. این آدرس را در مرورگر تلویزیون بزنید:');
  var n = os.networkInterfaces();
  Object.keys(n).forEach(function (k) { n[k].forEach(function (a) { if (a.family === 'IPv4' && !a.internal) console.log('  http://' + a.address + ':' + PORT + '/billiards.html   (صفحهٔ نمایش بیلیارد)'); }); });
});
