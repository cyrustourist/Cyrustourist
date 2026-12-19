package cyrustourist.ir.app

import android.app.Presentation
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.hardware.display.DisplayManager
import android.os.Bundle
import android.view.Display
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.ImageView

/**
 * «دستهٔ تلویزیون» روی آینه/صفحهٔ دوم سیستم: وقتی اندروید تلویزیون (آینه، HDMI، Cast) را به‌صورت
 * صفحهٔ جدا (Presentation display) نشان می‌دهد، تصویر بازی فقط روی آن صفحه می‌رود و گوشی دسته می‌ماند.
 * فریم‌ها JPEG هستند و از Dart می‌رسند؛ بدون شبکه و بدون ضبط صفحه.
 */
object PadPresentation {
    private var pres: Pres? = null
    private var shown: Display? = null

    private class Pres(ctx: Context, d: Display) : Presentation(ctx, d) {
        val img = ImageView(ctx)
        override fun onCreate(savedInstanceState: Bundle?) {
            super.onCreate(savedInstanceState)
            window?.setFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON, WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            img.setBackgroundColor(Color.BLACK)
            img.scaleType = ImageView.ScaleType.FIT_CENTER
            setContentView(img, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        }
    }

    /** نام صفحه‌های دوم که می‌شود روی آن‌ها بازی نشان داد (خالی = گوشی چنین صفحه‌ای ندارد). */
    fun displays(ctx: Context): List<String> {
        val dm = ctx.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        return dm.getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION).map { it.name }
    }

    /** نرخ تازه‌سازی (هرتز) صفحهٔ تلویزیون؛ اگر صفحه‌ای نباشد ۰. */
    fun hz(ctx: Context): Float {
        val d = shown ?: (ctx.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager)
            .getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION).firstOrNull()
        return d?.refreshRate ?: 0f
    }

    fun start(ctx: Context): Boolean {
        stop()
        val dm = ctx.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        val d = dm.getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION).firstOrNull() ?: return false
        return try {
            val p = Pres(ctx, d)
            p.show()
            pres = p
            shown = d
            true
        } catch (_: Throwable) {
            pres = null
            false
        }
    }

    fun frame(b: ByteArray) {
        val p = pres ?: return
        val bmp: Bitmap = try { BitmapFactory.decodeByteArray(b, 0, b.size) } catch (_: Throwable) { null } ?: return
        p.img.post { p.img.setImageBitmap(bmp) }
    }

    fun running(): Boolean = pres?.isShowing == true

    fun stop() {
        try { pres?.dismiss() } catch (_: Throwable) {}
        pres = null
        shown = null
    }
}
