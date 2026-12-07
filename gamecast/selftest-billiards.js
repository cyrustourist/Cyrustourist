// تست منطق بیلیارد بدون مرورگر: node selftest-billiards.js
var fs = require('fs'), vm = require('vm');
var html = fs.readFileSync(__dirname + '/public/billiards.html', 'utf8');
var code = html.split('<script>')[1].split('</script>')[0];
var sent = [], T = 1000, ws;
var noop = new Proxy(function () {}, { get: function (t, k) { return k === 'measureText' ? function () { return { width: 10 }; } : noop; }, set: function () { return true; }, apply: function () { return noop; } });
function WS() { ws = this; this.readyState = 1; this.send = function (s) { sent.push(JSON.parse(s)); }; var me = this; setTimeout(function () { me.onopen && me.onopen(); }, 0); }
var raf = null;
var ctx = { document: { getElementById: function () { return { getContext: function () { return noop; }, style: {}, addEventListener: function () {} }; } },
  window: { innerWidth: 1280, innerHeight: 720, requestAnimationFrame: function (f) { raf = f; } },
  location: { host: 'x:8080' }, WebSocket: WS, Date: { now: function () { return T; } }, Math: Math, JSON: JSON, setTimeout: setTimeout, console: console };
vm.createContext(ctx); vm.runInContext(code, ctx);
setTimeout(function () {
  var gc = ctx.window.__gc;
  gc.onMsg({ t: 'joined', slot: 0, name: 'a', color: '#f00' });
  gc.onMsg({ t: 'joined', slot: 1, name: 'b', color: '#00f' });
  var s = gc.state(); console.log('شروع: نوبت', s.turn, 'توپ‌ها', s.balls.length);
  gc.onMsg({ t: 'in', slot: 1, k: 'shoot', v: 1 }); console.log('ضربهٔ بازیکن اشتباه نادیده شد:', gc.state().state === 'aim');
  gc.onMsg({ t: 'in', slot: 0, k: 'aim', v: 0 }); gc.onMsg({ t: 'in', slot: 0, k: 'pow', v: 100 }); gc.onMsg({ t: 'in', slot: 0, k: 'shoot', v: 1 });
  console.log('بعد از ضربه:', gc.state().state);
  var n = 0; while (gc.state().state === 'moving' && n < 100000) { T += 4; raf && (function () { var f = raf; raf = null; f(); })(); n++; }
  s = gc.state(); console.log('پایان حرکت بعد از', n, 'فریم؛ وضعیت', s.state, 'نوبت', s.turn, 'امتیاز', s.scores.join(','));
  var inside = s.balls.every(function (b) { return !b.alive || (b.x >= 0 && b.x <= 1000 && b.y >= 0 && b.y <= 500); });
  console.log('همهٔ توپ‌ها داخل میز:', inside);
  // بازی با ضربه‌های تصادفی تا پایان
  var guard = 0;
  while (gc.state().state !== 'over' && guard++ < 400) {
    var cur = gc.state().turn; var cue = gc.state().cue, tgt = null;
    gc.state().balls.forEach(function (b) { if (b.id && b.alive && !tgt) tgt = b; });
    var ang = Math.atan2(tgt.y - cue.y, tgt.x - cue.x) * 180 / Math.PI + (Math.random() - 0.5) * 6;
    gc.onMsg({ t: 'in', slot: cur, k: 'aim', v: Math.round(ang * 10) }); gc.onMsg({ t: 'in', slot: cur, k: 'pow', v: 70 }); gc.onMsg({ t: 'in', slot: cur, k: 'shoot', v: 1 });
    var m2 = 0; while (gc.state().state === 'moving' && m2++ < 100000) { T += 4; var f = raf; raf = null; f && f(); }
  }
  s = gc.state(); console.log('بازی کامل: وضعیت', s.state, 'ضربه‌ها', guard, 'امتیازها', s.scores.join(','));
  process.exit(0);
}, 50);
