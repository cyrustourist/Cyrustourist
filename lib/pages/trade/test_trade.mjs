// تست یکپارچه با SQLite درون‌حافظه (شبیه D1) و قیمت‌های ساختگی؛ فقط برای تست خودکار
import { DatabaseSync } from "node:sqlite";
import fs from "node:fs";
const sqlite = new DatabaseSync(":memory:");
function D1() {
  const mk = (sql) => { let args = []; const o = {
    bind: (...a) => { args = a; return o; },
    first: async () => sqlite.prepare(sql).get(...args) || null,
    all: async () => ({ results: sqlite.prepare(sql).all(...args) }),
    run: async () => { const r = sqlite.prepare(sql).run(...args); return { meta: { changes: Number(r.changes) } }; },
    _exec: () => sqlite.prepare(sql).run(...args)
  }; return o; };
  return { prepare: mk, batch: async (list) => { for (const q of list) q._exec(); } };
}
const db = D1();
sqlite.exec("CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT)");
sqlite.exec("CREATE TABLE game_wallet (user_uid TEXT PRIMARY KEY, coins INTEGER NOT NULL DEFAULT 0)");
sqlite.exec("CREATE TABLE game_ledger (id INTEGER PRIMARY KEY AUTOINCREMENT, user_uid TEXT, delta INTEGER, reason TEXT, ref TEXT, created_at INTEGER)");
sqlite.exec("INSERT INTO game_wallet VALUES ('user_aaaaaaaa', 5000)");

let price = 100;  // قیمت ساختگی
let candles = [];
globalThis.caches = undefined;
globalThis.fetch = async (u) => {
  u = String(u);
  const ok = (j) => ({ ok: true, json: async () => j });
  if (u.includes("ticker/price")) return ok({ price: String(price) });
  if (u.includes("/klines")) return ok(candles.map(c => [c[0], c[1], c[2], c[3], c[4], c[5], 0]));
  throw new Error("no");
};
const src = fs.readFileSync(new URL("./worker_trade_module.js", import.meta.url), "utf8");
const json = (d, s = 200) => ({ status: s, body: d });
const stubs = `
const ensureChatTables=async()=>{}, ensureAccountTables=async()=>{}, ensureGameTables=async()=>{};
const badgeClean=(x)=>String(x||"");
const callAuthFast=async()=>({user:{display_name:"t"}});
const gameWallet=async(db,uid)=>db.prepare("SELECT * FROM game_wallet WHERE user_uid=?").bind(uid).first();
const gameCredit=async(db,uid,c,x,r,ref)=>{await db.prepare("UPDATE game_wallet SET coins=coins+? WHERE user_uid=?").bind(c,uid).run();await db.prepare("INSERT INTO game_ledger (user_uid,delta,reason,ref,created_at) VALUES (?,?,?,?,?)").bind(uid,c,r,ref,Date.now()).run();};
`;
const mod = new Function("json", "db", "state", stubs + src + `
return { handleTradeRoutes, tradeLiq, tradePnl, tradePickTf, tradeScheduled, stakeSettleDue };`);
const M = mod(json, db, {});
let asserts = 0; const eq = (a, b, m) => { asserts++; if (JSON.stringify(a) !== JSON.stringify(b)) { console.error("FAIL", m, a, b); process.exit(1); } };
const near = (a, b, m) => { asserts++; if (Math.abs(a - b) > 1e-6) { console.error("FAIL", m, a, b); process.exit(1); } };
async function call(path, method = "GET", body = {}) {
  const url = new URL("https://x" + path); body = { user_uid: "user_aaaaaaaa", ...body };
  if (method === "GET") for (const [k, v] of Object.entries(body)) url.searchParams.set(k, v);
  const req = { method, url: url.toString(), json: async () => body, headers: { get: () => "" } };
  const r = await M.handleTradeRoutes({ ...req, }, { CYRUS_DB: db }, url, url.pathname, {});
  return r;
}
const T0 = Date.now() - 3600000;
const mk = (t, o, h, l, c) => [t, o, h, l, c, 10];

// ریاضی
near(M.tradeLiq("long", 100, 10), 100 * (1 - 0.1 + 0.005), "liq long");
near(M.tradeLiq("short", 100, 4), 100 * (1 + 0.25 - 0.005), "liq short");
near(M.tradePnl("short", 100, 90, 2), 20, "pnl short");
eq(M.tradePickTf(3600000), "1m", "tf 1h");
eq(M.tradePickTf(3 * 86400000), "5m", "tf 3d"); eq(M.tradePickTf(10 * 86400000), "15m", "tf 10d");

// مسیرها
candles = [mk(T0, 100, 101, 99, 100)];
let r = await call("/api/trade/wallet"); eq(r.body.wallet.balance, 100000, "start balance");
// حد ضرر اجباری
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 4, margin: 1000, client_id: "cid_00000001" }); eq(r.body.error, "sl_required", "sl req");
// حداقل ورود
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 4, margin: 100, sl: 90, client_id: "cid_00000002" }); eq(r.body.error, "min_margin", "min");
// اهرم نامعتبر
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 5, margin: 1000, sl: 90, client_id: "cid_00000003" }); eq(r.body.error, "bad_lev", "lev");
// سمت حد ضرر
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 4, margin: 1000, sl: 110, client_id: "cid_00000004" }); eq(r.body.error, "sl_side", "sl side");
// باز کردن لانگ
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 4, margin: 1000, sl: 95, tp: 120, client_id: "cid_00000005" });
eq(r.body.success, true, "open ok"); const id1 = r.body.position.id;
near(r.body.position.qty, 40, "qty"); near(r.body.position.fee_open, 2, "fee");
near(r.body.wallet.balance, 100000 - 1000 - 2, "balance after open");
// ثبت دوباره (idempotent)
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 4, margin: 1000, sl: 95, tp: 120, client_id: "cid_00000005" });
eq(r.body.dup, true, "dup"); near(r.body.wallet.balance, 100000 - 1002, "no double charge");
// بستن دستی با سود: قیمت ۱۱۰
price = 110; candles = [mk(T0, 100, 101, 99, 100)];
r = await call("/api/trade/close", "POST", { id: id1 });
eq(r.body.success, true, "close ok");
// pnl = (110-100)*40 - 40*110*0.0005 = 400 - 2.2
near(r.body.position.pnl, 400 - 2.2, "pnl close");
near(r.body.wallet.balance, 100000 - 1002 + 1000 + 397.8, "balance after close");
// خوردن حد ضرر روی شمع بعدی
price = 100;
r = await call("/api/trade/open", "POST", { sym: "ETH", side: "short", lev: 8, margin: 2000, sl: 105, tp: 90, client_id: "cid_00000006" });
eq(r.body.success, true, "short open"); const id2 = r.body.position.id;
candles = [mk(T0, 100, 101, 99, 100), mk(Date.now() + 60000, 100, 106, 99, 104)];
price = 104;
r = await call("/api/trade/positions");
eq(r.body.positions.length, 0, "sl closed it");
r = await call("/api/trade/history");
const h = r.body.history.find(x => x.id === id2); eq(h.reason, "sl", "reason sl"); near(h.close_price, 105, "sl price");
// حد سود و حد ضرر هم‌زمان در یک شمع ← حد ضرر
price = 100; candles = [mk(T0, 100, 101, 99, 100)];
r = await call("/api/trade/open", "POST", { sym: "DOGE", side: "long", lev: 2, margin: 500, sl: 90, tp: 110, client_id: "cid_00000007" });
const id3 = r.body.position.id;
candles = [mk(T0, 100, 101, 99, 100), mk(Date.now() + 60000, 100, 120, 80, 100)];
r = await call("/api/trade/positions"); r = await call("/api/trade/history");
eq(r.body.history.find(x => x.id === id3).reason, "sl", "worst case sl");
// سفارش حد (limit): در انتظار ← پر شدن
price = 100; candles = [mk(T0, 100, 101, 99, 100)];
r = await call("/api/trade/open", "POST", { sym: "TON", side: "long", lev: 2, margin: 500, sl: 85, limit: 95, type: "limit", client_id: "cid_00000008" });
eq(r.body.position.status, "pending", "pending"); const id4 = r.body.position.id;
r = await call("/api/trade/open", "POST", { sym: "TON", side: "long", lev: 2, margin: 500, sl: 85, limit: 105, type: "limit", client_id: "cid_00000009" });
eq(r.body.error, "limit_side", "limit side");
candles = [mk(T0, 100, 101, 99, 100), mk(Date.now() + 60000, 99, 99.5, 94, 96)];
price = 96;
r = await call("/api/trade/positions");
eq(r.body.positions.find(x => x.id === id4).status, "open", "limit filled"); near(r.body.positions.find(x => x.id === id4).entry, 95, "limit entry");
// لغو سفارش در انتظار برمی‌گرداند
price = 100; candles = [mk(T0, 100, 101, 99, 100)];
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "short", lev: 2, margin: 500, sl: 120, limit: 110, type: "limit", client_id: "cid_00000010" });
const id5 = r.body.position.id; const balBefore = r.body.wallet.balance;
r = await call("/api/trade/cancel", "POST", { id: id5 }); near(r.body.wallet.balance, balBefore + 500 + 500 * 2 * 0.0005, "cancel refund");
// قطع قیمت: سفارش ثبت نمی‌شود
const keep = globalThis.fetch; globalThis.fetch = async () => { throw new Error("down"); };
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 2, margin: 500, sl: 90, client_id: "cid_00000011" });
eq(r.body.error, "feed_down", "feed down"); eq(r.status, 503, "503");
globalThis.fetch = keep;
// بازنشانی
r = await call("/api/trade/reset", "POST", {}); eq(r.body.error, "confirm_required", "confirm");
r = await call("/api/trade/reset", "POST", { confirm: true }); eq(r.body.wallet.balance, 100000, "reset");

// استیک
r = await call("/api/stake/info"); eq(r.body.rate_bp, 2500, "rate"); eq(r.body.days, 30, "days");
r = await call("/api/stake/create", "POST", { amount: 50, client_id: "stk_client_01" }); eq(r.body.error, "min_stake", "stake min");
r = await call("/api/stake/create", "POST", { amount: 9999, client_id: "stk_client_02" }); eq(r.body.error, "no_coins", "stake no coins");
r = await call("/api/stake/create", "POST", { amount: 1000, client_id: "stk_client_03" }); eq(r.body.success, true, "stake ok"); eq(r.body.stake.reward, 250, "reward 25%");
const sid = r.body.stake.id;
r = await call("/api/stake/create", "POST", { amount: 1000, client_id: "stk_client_03" }); eq(r.body.dup, true, "stake dup");
eq(sqlite.prepare("SELECT coins FROM game_wallet").get().coins, 4000, "coins locked once");
// هنوز زود است
r = await call("/api/stake/list"); eq(r.body.stakes[0].status, "active", "still active");
// سررسید: ۳۰ روز بعد
sqlite.prepare("UPDATE stake_pos SET end_ts=? WHERE id=?").run(Date.now() - 1000, sid);
const n = await M.stakeSettleDue(db, 100); eq(n, 1, "cron paid one");
eq(sqlite.prepare("SELECT coins FROM game_wallet").get().coins, 5250, "paid amount + reward");
const n2 = await M.stakeSettleDue(db, 100); eq(n2, 0, "no double pay");
await M.tradeScheduled({ CYRUS_DB: db });
// ترید زمان‌دار: hold_min ثبت می‌شود، بعد از پایان مدت با قیمت همان لحظه بسته می‌شود
price = 100; candles = [mk(T0, 100, 101, 99, 100)];
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 2, margin: 500, sl: 80, hold_min: 5, client_id: "cid_00000020" });
eq(r.body.position.hold_ms, 300000, "hold ms"); const id20 = r.body.position.id;
near(r.body.position.close_at - r.body.position.open_ts, 300000, "close_at");
r = await call("/api/trade/open", "POST", { sym: "BTC", side: "long", lev: 2, margin: 500, sl: 80, hold_min: 7, client_id: "cid_00000021" });
eq(r.body.position.hold_ms, 0, "invalid hold ignored"); const id21 = r.body.position.id;
sqlite.prepare("UPDATE trade_pos SET open_ts=open_ts-400000, close_at=close_at-400000 WHERE id=?").run(id20);
price = 104; candles = [mk(T0, 100, 101, 99, 100)];
r = await call("/api/trade/positions");
eq(r.body.positions.find(x => x.id === id20), undefined, "timed trade closed");
eq(!!r.body.positions.find(x => x.id === id21), true, "untimed stays open");
r = await call("/api/trade/history"); const h20 = r.body.history.find(x => x.id === id20);
eq(h20.reason, "time", "reason time");
console.log("ALL OK —", asserts, "assertions");
