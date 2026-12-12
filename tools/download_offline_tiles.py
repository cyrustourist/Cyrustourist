#!/usr/bin/env python3
"""
دانلود و بروزرسانی کاشی‌های کم‌زوم ایران برای لایهٔ پایهٔ آفلاین اپ.

  python3 tools/download_offline_tiles.py             فقط کاشی‌های ناموجود را می‌گیرد
  python3 tools/download_offline_tiles.py --refresh   همهٔ کاشی‌ها را با نسخهٔ فعلی OSM مقایسه می‌کند
                                                      و فقط کاشیِ تغییرکرده را جایگزین می‌کند

خروجی:  assets/tiles/{z}_{x}_{y}.webp  (زوم ۰ تا ۷ ≈ ۹۸ فایل؛ WebP کیفیت ۷۵ ≈ ۷۸٪ کم‌حجم‌تر از PNG)
نیاز: pip install pillow  (دانلود PNG است و قبل از ذخیره به WebP تبدیل می‌شود)
ETagها در tools/tiles_etags.json نگهداری می‌شود (بیرون از assets تا وارد APK نشود)؛
در اجرای بعدی با If-None-Match پرسیده می‌شود و کاشی بدون تغییر دوباره دانلود نمی‌شود.

سیاست OpenStreetMap دانلود انبوه را منع می‌کند؛ این اسکریپت فقط چند ده کاشی می‌گیرد،
بین درخواست‌ها مکث می‌کند و User-Agent مشخص می‌فرستد. زوم بالاتر از ۷ را با همین اسکریپت نگیرید.
"""
import hashlib, io, json, math, os, sys, time, urllib.error, urllib.request

from PIL import Image

WEBP_QUALITY = 75

CONTACT = "info@cyrustourist.ir"
MAX_ZOOM = 7
LAT_MIN, LAT_MAX = 24.0, 40.5
LON_MIN, LON_MAX = 43.5, 64.5
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "tiles")
ETAGS = os.path.join(HERE, "tiles_etags.json")
# منبع‌ها به ترتیب امتحان می‌شوند؛ اگر منبعی صفحهٔ «بلاک» داد، برای بقیهٔ اجرا کنار گذاشته می‌شود.
# با TILE_URL می‌توان فقط یک منبع مشخص را اجبار کرد.
URLS = [os.environ["TILE_URL"]] if os.environ.get("TILE_URL") else [
    "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
    "https://tile.openstreetmap.fr/osmfr/{z}/{x}/{y}.png",
    "https://a.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png",
    "https://a.tile.opentopomap.org/{z}/{x}/{y}.png",
    "https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png",
]
MAX_SAME = 20  # بیشتر از این تعداد کاشی با محتوای یکسان یعنی چیزی غلط است (مثلاً صفحهٔ بلاک)
DELAY = float(os.environ.get("TILE_DELAY", "1.2"))


def tile(lat, lon, z):
    n = 2 ** z
    x = int((lon + 180.0) / 360.0 * n)
    y = int((1.0 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2.0 * n)
    return max(0, min(n - 1, x)), max(0, min(n - 1, y))


def sha(b):
    return hashlib.sha256(b).hexdigest()


# صفحهٔ «403 Access blocked» که OSM به‌جای نقشه می‌فرستد؛ هرگز نباید به‌عنوان کاشی ذخیره شود
# هر دو اثرانگشت شناخته‌شده؛ نسخهٔ دوم همان چیزی است که در کاشی‌های قبلی پروژه ذخیره شده بود.
BLOCKED_SHAS = {
    "b02c44252dac5a5e820ecef1e9bf9200e9407c042df668a466a1aa81a9ecca7a",
    "109722facb0459991ce2c9983b3ae40232e84be7273aaa454071b50049e3d88b",
}


def valid_tile(data):
    return (
        len(data) > 100
        and data[:8] == b"\x89PNG\r\n\x1a\n"
        and sha(data) not in BLOCKED_SHAS
    )


def to_webp(png):
    """PNG معتبر سرور را به WebP کم‌حجم تبدیل می‌کند (بدون شفافیت؛ نقشهٔ پایه کاملاً مات است)."""
    im = Image.open(io.BytesIO(png)).convert("RGB")
    out = io.BytesIO()
    im.save(out, "WEBP", quality=WEBP_QUALITY, method=6)
    return out.getvalue()


def probe(u):
    """سه کاشی آزمایشی از مختصات متفاوت: باید معتبر و هرکدام متفاوت از دیگری باشند.
    اگر سرویس برای همه چیز یک تصویر ثابت بدهد (بلاک/جایگزین)، رد می‌شود."""
    shas = []
    for z, x, y in ((0, 0, 0), (1, 1, 0), (2, 2, 1)):
        req = urllib.request.Request(u.format(z=z, x=x, y=y), headers={"User-Agent": "CyrusTourist-offline-base/1.1 (%s)" % CONTACT})
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                d = r.read()
                ct = r.headers.get("Content-Type")
        except Exception as e:
            print("PROBE", u.split("/")[2], "ERROR", e)
            return False
        ok = valid_tile(d)
        print("PROBE", u.split("/")[2], "z%d" % z, "bytes=%d" % len(d), "sha=%s" % sha(d)[:12], "type=%s" % ct, "valid=%s" % ok)
        if not ok:
            return False
        shas.append(sha(d))
        time.sleep(DELAY)
    return len(set(shas)) == 3


def main():
    refresh = "--refresh" in sys.argv
    if MAX_ZOOM > 7:
        sys.exit("MAX_ZOOM must be <= 7")
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".png"):
            os.remove(os.path.join(OUT, f))  # PNGهای قدیمی حذف می‌شوند تا حجم برنامه زیاد نشود
    try:
        etags = json.load(open(ETAGS, encoding="utf-8"))
    except Exception:
        etags = {}
    jobs = []
    for z in range(0, MAX_ZOOM + 1):
        x0, y1 = tile(LAT_MIN, LON_MIN, z)
        x1, y0 = tile(LAT_MAX, LON_MAX, z)
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                jobs.append((z, x, y))
    print("tiles:", len(jobs), "mode:", "refresh" if refresh else "missing-only")
    added = changed = same = fail = 0
    live, bad = [], {}
    for u in URLS:
        if probe(u):
            live.append(u)
            print("SOURCE OK:", u)
            break  # یک منبع سالم کافی است (ظاهر یکدست)؛ بقیه فقط در صورت خرابی بعدی لازم می‌شوند
        print("SOURCE REJECTED:", u)
    if not live:
        sys.exit("ERROR: no tile source passed the probe. Nothing was changed. See PROBE lines above.")
    live += [u for u in URLS if u not in live]
    changed_names = []
    for i, (z, x, y) in enumerate(jobs, 1):
        name = "%d_%d_%d.webp" % (z, x, y)
        path = os.path.join(OUT, name)
        exists = os.path.exists(path) and os.path.getsize(path) > 0
        if exists and sha(open(path, "rb").read()) in BLOCKED_SHAS:
            os.remove(path)  # کاشی خراب (صفحهٔ بلاک) از قبل ذخیره شده؛ دوباره گرفته شود
            etags.pop(name, None)
            exists = False
        if exists and not refresh:
            same += 1
            continue
        headers = {"User-Agent": "CyrusTourist-offline-base/1.1 (%s)" % CONTACT}
        if exists and etags.get(name):
            headers["If-None-Match"] = etags[name]
        data = et = None
        try:
            for u in list(live):
                req = urllib.request.Request(u.format(z=z, x=x, y=y), headers=headers)
                try:
                    with urllib.request.urlopen(req, timeout=20) as r:
                        d = r.read()
                        e = r.headers.get("ETag")
                except urllib.error.HTTPError as er:
                    if er.code == 304:
                        data = b"304"
                        break
                    bad[u] = bad.get(u, 0) + 1
                    print("WARN", name, u.split("/")[2], er)
                    if bad[u] >= 3:
                        live.remove(u)
                        print("SOURCE DISABLED:", u)
                    continue
                if valid_tile(d):
                    data, et = d, e
                    bad[u] = 0
                    break
                bad[u] = bad.get(u, 0) + 1
                print("WARN", name, u.split("/")[2], "invalid or blocked response")
                if bad[u] >= 3:
                    live.remove(u)
                    print("SOURCE DISABLED:", u)
            if data == b"304":
                same += 1
            elif data is None:
                fail += 1
                print("FAIL", name, "no source gave a valid tile")
            else:
                data = to_webp(data)
                if et:
                    etags[name] = et
                if not exists:
                    open(path, "wb").write(data)
                    added += 1
                    changed_names.append(name + " (new)")
                elif sha(data) != sha(open(path, "rb").read()):
                    open(path, "wb").write(data)
                    changed += 1
                    changed_names.append(name)
                else:
                    same += 1
        except Exception as e:
            fail += 1
            print("FAIL", name, e)
        time.sleep(DELAY)
        if i % 10 == 0:
            print("%d/%d" % (i, len(jobs)))
    json.dump(etags, open(ETAGS, "w", encoding="utf-8"), indent=0, sort_keys=True)
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT) if f.endswith(".webp"))
    summary = "tiles new=%d updated=%d unchanged=%d failed=%d size=%.2f MB" % (added, changed, same, fail, total / 1048576.0)
    print(summary)
    for n in changed_names[:40]:
        print(" -", n)
    gs = os.environ.get("GITHUB_STEP_SUMMARY")
    if gs:
        with open(gs, "a", encoding="utf-8") as f:
            f.write("### Offline tiles\n%s\n" % summary)
    go = os.environ.get("GITHUB_OUTPUT")
    if go:
        with open(go, "a", encoding="utf-8") as f:
            f.write("updated=%d\n" % (added + changed))
    # بررسی نهایی: کاشی‌های یکسان زیاد = خرابی (مثلاً صفحهٔ «403 Access blocked»)
    counts = {}
    for f in os.listdir(OUT):
        if f.endswith(".webp"):
            h = sha(open(os.path.join(OUT, f), "rb").read())
            counts[h] = counts.get(h, 0) + 1
    worst = max(counts.values()) if counts else 0
    if worst > MAX_SAME:
        sys.exit("ERROR: %d tiles have identical content - the tile source is probably blocking us. Do not commit." % worst)
    if fail > len(jobs) * 0.2:
        sys.exit("too many failures")


if __name__ == "__main__":
    main()
