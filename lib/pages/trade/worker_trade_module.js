// ============================================================================
// ADMIN 86 — CYRUS TRADE (ترید آزمایشی آموزشی) + CYR STAKE (استیک سکه)
// ماژول کاملاً مستقل: فقط مسیرهای /api/trade/* و /api/stake/* و جدول‌های trade_* و stake_*.
// هیچ مسیر، جدول یا منطق قبلی تغییر نمی‌کند. فقط از توابع موجود gameWallet / gameCredit / json /
// badgeClean / callAuthFast استفاده می‌کند.
// تنظیمات (اختیاری) در جدول app_settings: trade_enabled, stake_enabled, stake_rate_bp,
// stake_days, stake_min, stake_pool_cap  (راهنما در INSTALL.md)
// ============================================================================
const TRADE_SYMS = { BTC: "BTCUSDT", ETH: "ETHUSDT", DOGE: "DOGEUSDT", TON: "TONUSDT" };
const TRADE_TFS = {
  "1m": { ms: 60000, bybit: "1", okx: "1m" },
  "5m": { ms: 300000, bybit: "5", okx: "5m" },
  "15m": { ms: 900000, bybit: "15", okx: "15m" },
  "30m": { ms: 1800000, bybit: "30", okx: "30m" },
  "1h": { ms: 3600000, bybit: "60", okx: "1H" },
  "4h": { ms: 14400000, bybit: "240", okx: "4H" },
  "1d": { ms: 86400000, bybit: "D", okx: "1D" }
};
const TRADE_TF_ORDER = ["1m", "5m", "15m", "30m", "1h", "4h", "1d"];
const TRADE_LEVS = [2, 4, 8, 10];
const TRADE_START_BAL = 100000;   // موجودی اولیه‌ی مجازی (CYR مجازی)
const TRADE_MIN_MARGIN = 250;     // حداقل ورود
const TRADE_FEE = 0.0005;         // کارمزد فرضی ۰٫۰۵٪ از حجم، هنگام باز و بسته شدن
const TRADE_MMR = 0.005;          // حاشیه‌ی نگهداری برای قیمت لیکوییدیشن فرضی
const TRADE_MAX_OPEN = 10;        // حداکثر معامله‌ی باز + سفارش در انتظار
const TRADE_PRICE_MAX_AGE = 20000; // قیمت قدیمی‌تر از ۲۰ ثانیه برای سفارش پذیرفته نمی‌شود
const TRADE_DEFAULTS = { trade_enabled: "1", stake_enabled: "1", stake_rate_bp: "2500", stake_days: "30", stake_min: "100", stake_pool_cap: "1000000" };

const TRADE_SCHEMA = [
  "CREATE TABLE IF NOT EXISTS trade_wallet (user_uid TEXT PRIMARY KEY, balance REAL NOT NULL, realized REAL NOT NULL DEFAULT 0, points INTEGER NOT NULL DEFAULT 0, resets INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL)",
  "CREATE TABLE IF NOT EXISTS trade_pos (id TEXT PRIMARY KEY, user_uid TEXT NOT NULL, client_id TEXT NOT NULL, sym TEXT NOT NULL, side TEXT NOT NULL, lev INTEGER NOT NULL, margin REAL NOT NULL, qty REAL NOT NULL DEFAULT 0, entry REAL, limit_price REAL, sl REAL NOT NULL, tp REAL, liq REAL, fee_open REAL NOT NULL DEFAULT 0, status TEXT NOT NULL, created_at INTEGER NOT NULL, open_ts INTEGER, close_ts INTEGER, close_price REAL, pnl REAL, reason TEXT, risk_ok INTEGER NOT NULL DEFAULT 0)",
  "CREATE UNIQUE INDEX IF NOT EXISTS idx_trade_pos_client ON trade_pos(user_uid, client_id)",
  "CREATE INDEX IF NOT EXISTS idx_trade_pos_user ON trade_pos(user_uid, status)",
  "CREATE INDEX IF NOT EXISTS idx_trade_pos_status ON trade_pos(status, created_at)",
  "CREATE TABLE IF NOT EXISTS stake_pos (id TEXT PRIMARY KEY, user_uid TEXT NOT NULL, client_id TEXT NOT NULL, amount INTEGER NOT NULL, reward INTEGER NOT NULL, rate_bp INTEGER NOT NULL, start_ts INTEGER NOT NULL, end_ts INTEGER NOT NULL, status TEXT NOT NULL DEFAULT 'active', paid_ts INTEGER)",
  "CREATE UNIQUE INDEX IF NOT EXISTS idx_stake_client ON stake_pos(user_uid, client_id)",
  "CREATE INDEX IF NOT EXISTS idx_stake_user ON stake_pos(user_uid, status)",
  "CREATE INDEX IF NOT EXISTS idx_stake_due ON stake_pos(status, end_ts)"
];
let __tradeTablesReady = false;
async function ensureTradeTables(db) {
  if (__tradeTablesReady) return;
  await db.batch(TRADE_SCHEMA.map(function (s) { return db.prepare(s); }));
  __tradeTablesReady = true;
}

let __tradeCfgCache = { v: null, exp: 0 };
async function tradeCfg(db, force) {
  const t = Date.now();
  if (!force && __tradeCfgCache.v && __tradeCfgCache.exp > t) return __tradeCfgCache.v;
  const keys = Object.keys(TRADE_DEFAULTS);
  const m = Object.assign({}, TRADE_DEFAULTS);
  try {
    const sql = "SELECT key, value FROM app_settings WHERE key IN (" + keys.map(function () { return "?"; }).join(",") + ")";
    const rows = await db.prepare(sql).bind(...keys).all();
    (rows.results || []).forEach(function (r) { m[r.key] = String(r.value); });
  } catch (e) { /* جدول تنظیمات نبود: پیش‌فرض‌ها */ }
  const num = function (k, lo, hi) { const x = Number(m[k]); const v = Number.isFinite(x) ? x : Number(TRADE_DEFAULTS[k]); return Math.max(lo, Math.min(hi, v)); };
  const v = { trade: m.trade_enabled !== "0", stake: m.stake_enabled !== "0", rate_bp: Math.floor(num("stake_rate_bp", 0, 10000)), days: Math.floor(num("stake_days", 1, 365)), min: Math.floor(num("stake_min", 1, 1e9)), cap: Math.floor(num("stake_pool_cap", 0, 1e12)) };
  __tradeCfgCache = { v: v, exp: t + 30000 };
  return v;
}

// ---------------------------------------------------------------- محاسبات (خالص و قابل تست)
function tradeRound(x, d) { const k = Math.pow(10, d); return Math.round(x * k) / k; }
function tradeLiq(side, entry, lev) { return side === "long" ? entry * (1 - 1 / lev + TRADE_MMR) : entry * (1 + 1 / lev - TRADE_MMR); }
function tradePnl(side, entry, price, qty) { return side === "long" ? (price - entry) * qty : (entry - price) * qty; }
function tradePickTf(ageMs) {
  for (let i = 0; i < TRADE_TF_ORDER.length; i++) { if (TRADE_TFS[TRADE_TF_ORDER[i]].ms * 990 >= ageMs) return TRADE_TF_ORDER[i]; }
  return "1d";
}
// بررسی حد ضرر/حد سود/لیکوییدیشن روی شمع‌های بعد از ورود (بدترین حالت: اگر هر دو در یک شمع بخورند، حد ضرر)
function tradeHit(p, hi, lo) {
  if (p.side === "long") {
    if (lo <= p.sl) return { price: p.sl, reason: "sl" };
    if (lo <= p.liq) return { price: p.liq, reason: "liq" };
    if (p.tp && hi >= p.tp) return { price: p.tp, reason: "tp" };
  } else {
    if (hi >= p.sl) return { price: p.sl, reason: "sl" };
    if (hi >= p.liq) return { price: p.liq, reason: "liq" };
    if (p.tp && lo <= p.tp) return { price: p.tp, reason: "tp" };
  }
  return null;
}
function tradeScan(p, candles, price, nowTs) {
  for (let i = 0; i < candles.length; i++) {
    const c = candles[i];
    if (c[0] > p.open_ts) { const h = tradeHit(p, c[2], c[3]); if (h) { h.ts = c[0]; return h; } }
  }
  if (price) { const h2 = tradeHit(p, price, price); if (h2) { h2.ts = nowTs; return h2; } }
  return null;
}
function tradeScanFill(p, candles, price) {
  for (let i = 0; i < candles.length; i++) {
    const c = candles[i];
    if (c[0] > p.created_at) {
      if (p.side === "long" ? c[3] <= p.limit_price : c[2] >= p.limit_price) return c[0];
    }
  }
  if (price && (p.side === "long" ? price <= p.limit_price : price >= p.limit_price)) return Date.now();
  return 0;
}

// ---------------------------------------------------------------- قیمت و شمع از صرافی‌های عمومی (Binance ← Bybit ← OKX)
async function tradeFetchJson(url, ms) {
  const ctl = new AbortController();
  const timer = setTimeout(function () { ctl.abort(); }, ms || 4000);
  try {
    const r = await fetch(url, { signal: ctl.signal, headers: { accept: "application/json" } });
    if (!r.ok) throw new Error("http " + r.status);
    return await r.json();
  } finally { clearTimeout(timer); }
}
async function tradeCached(key, ttl, fn) {
  let cache = null; try { cache = caches.default; } catch (e) { cache = null; }
  const req = new Request("https://trade.cache.local/" + key);
  if (cache) { try { const hit = await cache.match(req); if (hit) return await hit.json(); } catch (e) {} }
  const val = await fn();
  if (val && cache) { try { await cache.put(req, new Response(JSON.stringify(val), { headers: { "content-type": "application/json", "cache-control": "max-age=" + ttl } })); } catch (e) {} }
  return val;
}
function tradeCleanCandles(list) {
  const out = [];
  for (let i = 0; i < list.length; i++) {
    const k = list[i];
    const c = [Number(k[0]), Number(k[1]), Number(k[2]), Number(k[3]), Number(k[4]), Number(k[5])];
    if (c.every(function (x) { return Number.isFinite(x); }) && c[3] > 0 && c[2] >= c[3]) out.push(c);
  }
  out.sort(function (a, b) { return a[0] - b[0]; });
  return out;
}
async function tradeFeedKlines(sym, tf, limit) {
  const pair = TRADE_SYMS[sym], meta = TRADE_TFS[tf];
  if (!pair || !meta) return null;
  const lim = Math.max(10, Math.min(1000, limit | 0 || 200));
  const dash = sym + "-USDT";
  const sources = [
    ["binance", async function () {
      let j;
      try { j = await tradeFetchJson("https://data-api.binance.vision/api/v3/klines?symbol=" + pair + "&interval=" + tf + "&limit=" + lim); }
      catch (e) { j = await tradeFetchJson("https://api.binance.com/api/v3/klines?symbol=" + pair + "&interval=" + tf + "&limit=" + lim); }
      return j;
    }],
    ["bybit", async function () {
      const j = await tradeFetchJson("https://api.bybit.com/v5/market/kline?category=spot&symbol=" + pair + "&interval=" + meta.bybit + "&limit=" + lim);
      return ((j.result && j.result.list) || []).map(function (k) { return [k[0], k[1], k[2], k[3], k[4], k[5]]; });
    }],
    ["okx", async function () {
      const j = await tradeFetchJson("https://www.okx.com/api/v5/market/candles?instId=" + dash + "&bar=" + meta.okx + "&limit=" + Math.min(lim, 300));
      return (j.data || []).map(function (k) { return [k[0], k[1], k[2], k[3], k[4], k[5]]; });
    }]
  ];
  for (let i = 0; i < sources.length; i++) {
    try { const c = tradeCleanCandles(await sources[i][1]()); if (c.length >= 1) return { source: sources[i][0], ts: Date.now(), candles: c }; } catch (e) { /* منبع بعدی */ }
  }
  return null;
}
async function tradeKlines(sym, tf, limit) {
  return await tradeCached("k_" + sym + "_" + tf + "_" + (limit | 0), tf === "1m" ? 5 : 15, function () { return tradeFeedKlines(sym, tf, limit); });
}
async function tradeFeedPrice(sym) {
  const pair = TRADE_SYMS[sym]; if (!pair) return null;
  const sources = [
    ["binance", async function () { let j; try { j = await tradeFetchJson("https://data-api.binance.vision/api/v3/ticker/price?symbol=" + pair); } catch (e) { j = await tradeFetchJson("https://api.binance.com/api/v3/ticker/price?symbol=" + pair); } return j.price; }],
    ["bybit", async function () { const j = await tradeFetchJson("https://api.bybit.com/v5/market/tickers?category=spot&symbol=" + pair); return j.result.list[0].lastPrice; }],
    ["okx", async function () { const j = await tradeFetchJson("https://www.okx.com/api/v5/market/ticker?instId=" + sym + "-USDT"); return j.data[0].last; }]
  ];
  for (let i = 0; i < sources.length; i++) {
    try { const p = Number(await sources[i][1]()); if (Number.isFinite(p) && p > 0) return { price: p, source: sources[i][0], ts: Date.now() }; } catch (e) { /* منبع بعدی */ }
  }
  return null;
}
async function tradePrice(sym) { return await tradeCached("p_" + sym, 3, function () { return tradeFeedPrice(sym); }); }

// ---------------------------------------------------------------- کیف پول مجازی و معامله
async function tradeWallet(db, uid) {
  let w = await db.prepare("SELECT * FROM trade_wallet WHERE user_uid=?").bind(uid).first();
  if (!w) {
    await db.prepare("INSERT OR IGNORE INTO trade_wallet (user_uid, balance, created_at) VALUES (?,?,?)").bind(uid, TRADE_START_BAL, Date.now()).run();
    w = await db.prepare("SELECT * FROM trade_wallet WHERE user_uid=?").bind(uid).first();
  }
  return w;
}
function tradePosView(p) {
  return { id: p.id, sym: p.sym, side: p.side, lev: p.lev, margin: p.margin, qty: p.qty, entry: p.entry, limit_price: p.limit_price, sl: p.sl, tp: p.tp, liq: p.liq, fee_open: p.fee_open, status: p.status, created_at: p.created_at, open_ts: p.open_ts, close_ts: p.close_ts, close_price: p.close_price, pnl: p.pnl, reason: p.reason, risk_ok: p.risk_ok };
}
async function tradeFinish(db, p, price, reason, ts) {
  const feeClose = reason === "liq" ? 0 : p.qty * price * TRADE_FEE;
  let pnl = tradePnl(p.side, p.entry, price, p.qty) - feeClose;
  let payout = Math.max(0, p.margin + pnl);
  if (reason === "liq" || payout === 0) { payout = 0; pnl = -p.margin; }
  const done = await db.prepare("UPDATE trade_pos SET status='closed', close_ts=?, close_price=?, pnl=?, reason=? WHERE id=? AND status='open'").bind(ts, price, pnl, reason, p.id).run();
  if (!done.meta || done.meta.changes !== 1) return null;
  await db.prepare("UPDATE trade_wallet SET balance=balance+?, realized=realized+? WHERE user_uid=?").bind(payout, pnl - p.fee_open, p.user_uid).run();
  return { pnl: pnl, payout: payout };
}
async function tradeSettleList(db, list) {
  const marks = {}; let feedOk = true;
  if (!list.length) return { marks: marks, feed_ok: true };
  const bySym = {};
  list.forEach(function (p) { (bySym[p.sym] = bySym[p.sym] || []).push(p); });
  const syms = Object.keys(bySym);
  for (let s = 0; s < syms.length; s++) {
    const sym = syms[s], ps = bySym[sym], now = Date.now();
    const oldest = Math.min.apply(null, ps.map(function (p) { return p.status === "open" ? p.open_ts : p.created_at; }));
    const tf = tradePickTf(now - oldest);
    const got = await Promise.all([tradePrice(sym), tradeKlines(sym, tf, 1000)]);
    const pr = got[0], kl = got[1];
    if (pr) marks[sym] = pr.price;
    if (!kl && !pr) { feedOk = false; continue; }
    const candles = kl ? kl.candles : [];
    for (let i = 0; i < ps.length; i++) {
      let pos = ps[i];
      if (pos.status === "pending") {
        const f = tradeScanFill(pos, candles, pr && pr.price);
        if (!f) continue;
        const upd = await db.prepare("UPDATE trade_pos SET status='open', entry=?, open_ts=? WHERE id=? AND status='pending'").bind(pos.limit_price, f, pos.id).run();
        if (!upd.meta || upd.meta.changes !== 1) continue;
        pos = Object.assign({}, pos, { status: "open", entry: pos.limit_price, open_ts: f });
      }
      const hit = tradeScan(pos, candles, pr && pr.price, now);
      if (hit) await tradeFinish(db, pos, hit.price, hit.reason, hit.ts);
    }
  }
  return { marks: marks, feed_ok: feedOk };
}
async function tradeSettleUser(db, uid) {
  const rows = (await db.prepare("SELECT * FROM trade_pos WHERE user_uid=? AND status IN ('open','pending')").bind(uid).all()).results || [];
  return await tradeSettleList(db, rows);
}
async function tradeWalletView(db, uid) {
  const w = await tradeWallet(db, uid);
  const l = await db.prepare("SELECT COALESCE(SUM(margin + fee_open),0) AS n, COUNT(*) AS c FROM trade_pos WHERE user_uid=? AND status IN ('open','pending')").bind(uid).first();
  return { balance: tradeRound(w.balance, 4), locked: tradeRound((l && l.n) || 0, 4), open_count: (l && l.c) || 0, realized: tradeRound(w.realized, 4), points: w.points, resets: w.resets, start: TRADE_START_BAL };
}

// ---------------------------------------------------------------- استیک
async function stakeSettleOne(db, s, now) {
  const done = await db.prepare("UPDATE stake_pos SET status='paid', paid_ts=? WHERE id=? AND status='active' AND end_ts<=?").bind(now, s.id, now).run();
  if (!done.meta || done.meta.changes !== 1) return false;
  await gameWallet(db, s.user_uid);
  await gameCredit(db, s.user_uid, s.amount, 0, "stake_return", s.id);
  if (s.reward > 0) await gameCredit(db, s.user_uid, s.reward, 0, "stake_reward", s.id);
  return true;
}
async function stakeSettleUser(db, uid) {
  const now = Date.now();
  const rows = (await db.prepare("SELECT * FROM stake_pos WHERE user_uid=? AND status='active' AND end_ts<=?").bind(uid, now).all()).results || [];
  for (let i = 0; i < rows.length; i++) await stakeSettleOne(db, rows[i], now);
  return rows.length;
}
async function stakeSettleDue(db, limit) {
  const now = Date.now();
  const rows = (await db.prepare("SELECT * FROM stake_pos WHERE status='active' AND end_ts<=? ORDER BY end_ts LIMIT ?").bind(now, limit || 200).all()).results || [];
  let n = 0;
  for (let i = 0; i < rows.length; i++) { if (await stakeSettleOne(db, rows[i], now)) n++; }
  return n;
}
function stakeView(s) {
  return { id: s.id, amount: s.amount, reward: s.reward, rate_bp: s.rate_bp, start_ts: s.start_ts, end_ts: s.end_ts, status: s.status, paid_ts: s.paid_ts };
}

// ---------------------------------------------------------------- مسیرها
async function handleTradeRoutes(request, env, url, path, ctx) {
  if (!path.startsWith("/api/trade/") && !path.startsWith("/api/stake/")) return null;
  const db = env.CYRUS_DB || env.DB;
  if (!db) return json({ success: false, message: "D1 binding not configured" }, 500);
  try {
    await ensureChatTables(db);
    await ensureAccountTables(db);
    await ensureGameTables(db);
    await ensureTradeTables(db);
    const cfg = await tradeCfg(db);
    const method = request.method;
    const isStake = path.startsWith("/api/stake/");
    let body = {};
    if (method === "POST") { try { body = await request.json(); } catch (e) { body = {}; } }
    const src = method === "GET" ? Object.fromEntries(url.searchParams) : body;

    // داده‌ی عمومی بازار (بدون ورود؛ کش‌شده)
    if (path === "/api/trade/config" && method === "GET") {
      return json({ success: true, enabled: cfg.trade, symbols: Object.keys(TRADE_SYMS), tfs: TRADE_TF_ORDER, levs: TRADE_LEVS, start_balance: TRADE_START_BAL, min_margin: TRADE_MIN_MARGIN, fee: TRADE_FEE, mmr: TRADE_MMR, max_open: TRADE_MAX_OPEN, stake: { enabled: cfg.stake, rate_bp: cfg.rate_bp, days: cfg.days, min: cfg.min } });
    }
    if (path === "/api/trade/price" && method === "GET") {
      const sym = String(src.sym || "").toUpperCase();
      if (!TRADE_SYMS[sym]) return json({ success: false, error: "bad_sym" }, 400);
      const pr = await tradePrice(sym);
      if (!pr) return json({ success: false, error: "feed_down", message: "اتصال به منبع قیمت برقرار نیست." }, 503);
      return json({ success: true, sym: sym, price: pr.price, source: pr.source, ts: pr.ts });
    }
    if (path === "/api/trade/klines" && method === "GET") {
      const sym = String(src.sym || "").toUpperCase(), tf = String(src.tf || "15m");
      if (!TRADE_SYMS[sym] || !TRADE_TFS[tf]) return json({ success: false, error: "bad_input" }, 400);
      const kl = await tradeKlines(sym, tf, Math.max(30, Math.min(500, parseInt(src.limit, 10) || 200)));
      if (!kl) return json({ success: false, error: "feed_down", message: "اتصال به منبع قیمت برقرار نیست." }, 503);
      return json({ success: true, sym: sym, tf: tf, source: kl.source, ts: kl.ts, candles: kl.candles });
    }

    // از اینجا به بعد ورود لازم است
    const uid = badgeClean(src.user_uid, 64);
    const g = await callAuthFast(db, request, body, uid);
    if (g.error) return g.error;
    const now = Date.now();

    // ---------------- استیک
    if (isStake) {
      if (!cfg.stake) return json({ success: false, error: "disabled", message: "استیک موقتاً غیرفعال است." }, 403);
      await stakeSettleUser(db, uid);
      const w = await gameWallet(db, uid);
      if (path === "/api/stake/info" && method === "GET") {
        const out = await db.prepare("SELECT COALESCE(SUM(reward),0) AS r FROM stake_pos WHERE status='active'").first();
        const mine = await db.prepare("SELECT COALESCE(SUM(amount),0) AS a, COALESCE(SUM(reward),0) AS r FROM stake_pos WHERE user_uid=? AND status='active'").bind(uid).first();
        return json({ success: true, rate_bp: cfg.rate_bp, days: cfg.days, min: cfg.min, coins: w.coins, pool_left: Math.max(0, cfg.cap - ((out && out.r) || 0)), my_locked: (mine && mine.a) || 0, my_reward: (mine && mine.r) || 0 });
      }
      if (path === "/api/stake/list" && method === "GET") {
        const rows = (await db.prepare("SELECT * FROM stake_pos WHERE user_uid=? ORDER BY start_ts DESC LIMIT 50").bind(uid).all()).results || [];
        return json({ success: true, now: now, stakes: rows.map(stakeView), coins: w.coins });
      }
      if (path === "/api/stake/create" && method === "POST") {
        const amount = Math.floor(Number(body.amount));
        const cid = String(body.client_id || "");
        if (!/^[A-Za-z0-9_-]{8,64}$/.test(cid) || !Number.isFinite(amount)) return json({ success: false, error: "bad_input" }, 400);
        const dup = await db.prepare("SELECT * FROM stake_pos WHERE user_uid=? AND client_id=?").bind(uid, cid).first();
        if (dup) return json({ success: true, dup: true, stake: stakeView(dup) });
        if (amount < cfg.min) return json({ success: false, error: "min_stake", min: cfg.min }, 400);
        if (w.coins < amount) return json({ success: false, error: "no_coins" }, 400);
        const reward = Math.floor(amount * cfg.rate_bp / 10000);
        const out = await db.prepare("SELECT COALESCE(SUM(reward),0) AS r FROM stake_pos WHERE status='active'").first();
        if (((out && out.r) || 0) + reward > cfg.cap) return json({ success: false, error: "pool_full", message: "ظرفیت استخر پاداش پر است." }, 400);
        const id = "stk_" + crypto.randomUUID().replace(/-/g, "").slice(0, 20);
        const ins = await db.prepare("INSERT OR IGNORE INTO stake_pos (id, user_uid, client_id, amount, reward, rate_bp, start_ts, end_ts) VALUES (?,?,?,?,?,?,?,?)").bind(id, uid, cid, amount, reward, cfg.rate_bp, now, now + cfg.days * 86400000).run();
        if (!ins.meta || ins.meta.changes !== 1) {
          const again = await db.prepare("SELECT * FROM stake_pos WHERE user_uid=? AND client_id=?").bind(uid, cid).first();
          return json({ success: true, dup: true, stake: again ? stakeView(again) : null });
        }
        const paid = await db.prepare("UPDATE game_wallet SET coins=coins-? WHERE user_uid=? AND coins>=?").bind(amount, uid, amount).run();
        if (!paid.meta || paid.meta.changes !== 1) {
          await db.prepare("DELETE FROM stake_pos WHERE id=?").bind(id).run();
          return json({ success: false, error: "no_coins" }, 400);
        }
        await db.prepare("INSERT INTO game_ledger (user_uid, delta, reason, ref, created_at) VALUES (?,?,?,?,?)").bind(uid, -amount, "stake_lock", id, now).run();
        const row = await db.prepare("SELECT * FROM stake_pos WHERE id=?").bind(id).first();
        return json({ success: true, stake: stakeView(row), coins: w.coins - amount });
      }
      return json({ success: false, error: "not_found" }, 404);
    }

    // ---------------- ترید آزمایشی
    if (!cfg.trade) return json({ success: false, error: "disabled", message: "بخش ترید آزمایشی موقتاً غیرفعال است." }, 403);
    await tradeWallet(db, uid);

    if (path === "/api/trade/wallet" && method === "GET") {
      const st = await tradeSettleUser(db, uid);
      return json({ success: true, wallet: await tradeWalletView(db, uid), feed_ok: st.feed_ok });
    }
    if (path === "/api/trade/positions" && method === "GET") {
      const st = await tradeSettleUser(db, uid);
      const rows = (await db.prepare("SELECT * FROM trade_pos WHERE user_uid=? AND status IN ('open','pending') ORDER BY created_at DESC").bind(uid).all()).results || [];
      return json({ success: true, positions: rows.map(tradePosView), marks: st.marks, feed_ok: st.feed_ok, ts: now, wallet: await tradeWalletView(db, uid) });
    }
    if (path === "/api/trade/history" && method === "GET") {
      const lim = Math.max(1, Math.min(100, parseInt(src.limit, 10) || 50));
      const rows = (await db.prepare("SELECT * FROM trade_pos WHERE user_uid=? AND status IN ('closed','cancelled') ORDER BY COALESCE(close_ts, created_at) DESC LIMIT ?").bind(uid, lim).all()).results || [];
      return json({ success: true, history: rows.map(tradePosView) });
    }

    if (path === "/api/trade/open" && method === "POST") {
      const sym = String(body.sym || "").toUpperCase();
      const side = body.side === "short" ? "short" : (body.side === "long" ? "long" : "");
      const lev = Math.floor(Number(body.lev));
      const margin = tradeRound(Number(body.margin), 2);
      const sl = Number(body.sl);
      const tp = (body.tp === null || body.tp === undefined || body.tp === "") ? null : Number(body.tp);
      const type = body.type === "limit" ? "limit" : "market";
      const lp = type === "limit" ? Number(body.limit) : null;
      const cid = String(body.client_id || "");
      if (!TRADE_SYMS[sym] || !side || !/^[A-Za-z0-9_-]{8,64}$/.test(cid) || !Number.isFinite(margin)) return json({ success: false, error: "bad_input" }, 400);
      if (TRADE_LEVS.indexOf(lev) < 0) return json({ success: false, error: "bad_lev" }, 400);
      if (margin < TRADE_MIN_MARGIN) return json({ success: false, error: "min_margin", min: TRADE_MIN_MARGIN }, 400);
      if (!Number.isFinite(sl) || sl <= 0) return json({ success: false, error: "sl_required", message: "حد ضرر اجباری است." }, 400);
      if (tp !== null && (!Number.isFinite(tp) || tp <= 0)) return json({ success: false, error: "bad_input" }, 400);
      if (type === "limit" && (!Number.isFinite(lp) || lp <= 0)) return json({ success: false, error: "bad_input" }, 400);
      const dup = await db.prepare("SELECT * FROM trade_pos WHERE user_uid=? AND client_id=?").bind(uid, cid).first();
      if (dup) return json({ success: true, dup: true, position: tradePosView(dup), wallet: await tradeWalletView(db, uid) });
      const cnt = await db.prepare("SELECT COUNT(*) AS c FROM trade_pos WHERE user_uid=? AND status IN ('open','pending')").bind(uid).first();
      if (cnt && cnt.c >= TRADE_MAX_OPEN) return json({ success: false, error: "too_many", max: TRADE_MAX_OPEN }, 400);
      const pr = await tradePrice(sym);
      if (!pr || now - pr.ts > TRADE_PRICE_MAX_AGE) return json({ success: false, error: "feed_down", message: "قیمت زنده در دسترس نیست؛ سفارش ثبت نشد." }, 503);
      if (type === "limit" && (side === "long" ? lp >= pr.price : lp <= pr.price)) return json({ success: false, error: "limit_side", message: "قیمت حد باید برای خرید پایین‌تر و برای فروش بالاتر از قیمت فعلی باشد." }, 400);
      const entry = type === "market" ? pr.price : lp;
      const liq = tradeLiq(side, entry, lev);
      if (side === "long" ? !(sl < entry && sl > liq) : !(sl > entry && sl < liq)) return json({ success: false, error: "sl_side", liq: liq, message: "حد ضرر باید بین قیمت ورود و قیمت لیکوییدیشن باشد." }, 400);
      if (tp !== null && (side === "long" ? tp <= entry : tp >= entry)) return json({ success: false, error: "tp_side" }, 400);
      const qty = margin * lev / entry;
      const feeOpen = margin * lev * TRADE_FEE;
      const w0 = await tradeWallet(db, uid);
      if (w0.balance < margin + feeOpen) return json({ success: false, error: "no_balance" }, 400);
      const lossAtSl = Math.abs(entry - sl) * qty + feeOpen + qty * sl * TRADE_FEE;
      const riskOk = (lossAtSl / w0.balance) <= 0.05 ? 1 : 0;
      const id = "tr_" + crypto.randomUUID().replace(/-/g, "").slice(0, 20);
      const ins = await db.prepare("INSERT OR IGNORE INTO trade_pos (id, user_uid, client_id, sym, side, lev, margin, qty, entry, limit_price, sl, tp, liq, fee_open, status, created_at, open_ts, risk_ok) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)")
        .bind(id, uid, cid, sym, side, lev, margin, qty, type === "market" ? entry : null, lp, sl, tp, liq, feeOpen, type === "market" ? "open" : "pending", now, type === "market" ? now : null, riskOk).run();
      if (!ins.meta || ins.meta.changes !== 1) {
        const again = await db.prepare("SELECT * FROM trade_pos WHERE user_uid=? AND client_id=?").bind(uid, cid).first();
        return json({ success: true, dup: true, position: again ? tradePosView(again) : null, wallet: await tradeWalletView(db, uid) });
      }
      const paid = await db.prepare("UPDATE trade_wallet SET balance=balance-?, points=points+? WHERE user_uid=? AND balance>=?").bind(margin + feeOpen, riskOk ? 2 : 0, uid, margin + feeOpen).run();
      if (!paid.meta || paid.meta.changes !== 1) {
        await db.prepare("DELETE FROM trade_pos WHERE id=?").bind(id).run();
        return json({ success: false, error: "no_balance" }, 400);
      }
      const row = await db.prepare("SELECT * FROM trade_pos WHERE id=?").bind(id).first();
      return json({ success: true, position: tradePosView(row), wallet: await tradeWalletView(db, uid), price_source: pr.source });
    }

    if (path === "/api/trade/close" && method === "POST") {
      const id = String(body.id || "");
      await tradeSettleUser(db, uid);
      const p = await db.prepare("SELECT * FROM trade_pos WHERE id=? AND user_uid=?").bind(id, uid).first();
      if (!p) return json({ success: false, error: "not_found" }, 404);
      if (p.status !== "open") return json({ success: false, error: "already_closed", position: tradePosView(p), wallet: await tradeWalletView(db, uid) });
      const pr = await tradePrice(p.sym);
      if (!pr || now - pr.ts > TRADE_PRICE_MAX_AGE) return json({ success: false, error: "feed_down", message: "قیمت زنده در دسترس نیست." }, 503);
      await tradeFinish(db, p, pr.price, "manual", now);
      const row = await db.prepare("SELECT * FROM trade_pos WHERE id=?").bind(id).first();
      return json({ success: true, position: tradePosView(row), wallet: await tradeWalletView(db, uid) });
    }

    if (path === "/api/trade/cancel" && method === "POST") {
      const id = String(body.id || "");
      const p = await db.prepare("SELECT * FROM trade_pos WHERE id=? AND user_uid=?").bind(id, uid).first();
      if (!p) return json({ success: false, error: "not_found" }, 404);
      const done = await db.prepare("UPDATE trade_pos SET status='cancelled', close_ts=?, reason='cancel' WHERE id=? AND user_uid=? AND status='pending'").bind(now, id, uid).run();
      if (!done.meta || done.meta.changes !== 1) return json({ success: false, error: "not_pending" }, 400);
      await db.prepare("UPDATE trade_wallet SET balance=balance+? WHERE user_uid=?").bind(p.margin + p.fee_open, uid).run();
      return json({ success: true, wallet: await tradeWalletView(db, uid) });
    }

    if (path === "/api/trade/reset" && method === "POST") {
      if (body.confirm !== true) return json({ success: false, error: "confirm_required" }, 400);
      await db.prepare("UPDATE trade_pos SET status='closed', close_ts=?, close_price=entry, pnl=0, reason='reset' WHERE user_uid=? AND status IN ('open','pending')").bind(now, uid).run();
      await db.prepare("UPDATE trade_wallet SET balance=?, realized=0, resets=resets+1 WHERE user_uid=?").bind(TRADE_START_BAL, uid).run();
      return json({ success: true, wallet: await tradeWalletView(db, uid) });
    }

    return json({ success: false, error: "not_found" }, 404);
  } catch (e) {
    console.error("trade route", e);
    return json({ success: false, error: "server" }, 500);
  }
}

// برای Cron: استیک‌های سررسیده پرداخت می‌شوند و حد ضرر/سود/لیکوییدیشن معامله‌های باز بررسی می‌شود
async function tradeScheduled(env) {
  const db = env.CYRUS_DB || env.DB;
  if (!db) return;
  try {
    await ensureGameTables(db);
    await ensureTradeTables(db);
    const cfg = await tradeCfg(db, true);
    if (cfg.stake) await stakeSettleDue(db, 300);
    if (cfg.trade) {
      const rows = (await db.prepare("SELECT * FROM trade_pos WHERE status IN ('open','pending') ORDER BY created_at LIMIT 150").all()).results || [];
      await tradeSettleList(db, rows);
    }
  } catch (e) { console.error("scheduled trade", e); }
}
// ============================ پایان ماژول ترید/استیک (ADMIN 86) ============================
