package cyrustourist.ir.app

import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * روشن‌کردن بلوتوث و وای‌فای برای شبکهٔ آفلاین (کانال cyrus/radios):
 *  - state      : {bt, hasBt, wifi}
 *  - enableBt   : پنجرهٔ سیستمی «بلوتوث روشن شود؟» (یک لمس) و برگرداندن وضعیت
 *  - enableWifi : پنل کوچک وای‌فای سیستم (اندروید ۱۰+) یا صفحهٔ تنظیمات وای‌فای
 * اندروید اجازهٔ روشن‌کردن بی‌صدا نمی‌دهد؛ این نزدیک‌ترین راه مجاز است.
 */
class RadiosBridge(private val act: Activity) {
    private var pending: MethodChannel.Result? = null

    companion object {
        const val RC_BT = 7711
        const val RC_WIFI = 7712
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "cyrus/radios").setMethodCallHandler { call, result ->
            when (call.method) {
                "state" -> result.success(state())
                "enableBt" -> ask(result, true)
                "enableWifi" -> ask(result, false)
                else -> result.notImplemented()
            }
        }
    }

    private fun state(): Map<String, Any> {
        var hasBt = false
        var bt = false
        try {
            val ad = (act.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
            hasBt = ad != null
            bt = ad?.isEnabled == true
        } catch (_: Exception) {}
        var wifi = false
        try {
            val wm = act.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            wifi = wm.isWifiEnabled
        } catch (_: Exception) {}
        return mapOf("bt" to bt, "hasBt" to hasBt, "wifi" to wifi)
    }

    private fun ask(result: MethodChannel.Result, bluetooth: Boolean) {
        if (pending != null) {
            result.success(state())
            return
        }
        try {
            if (bluetooth) {
                act.startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), RC_BT)
            } else {
                val i = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) Intent(Settings.Panel.ACTION_WIFI)
                else Intent(Settings.ACTION_WIFI_SETTINGS)
                act.startActivityForResult(i, RC_WIFI)
            }
            pending = result
        } catch (e: Exception) {
            result.success(state())
        }
    }

    /** از onActivityResult صدا زده می‌شود؛ true یعنی نتیجه مال همین پل بود. */
    fun handleResult(requestCode: Int): Boolean {
        if (requestCode != RC_BT && requestCode != RC_WIFI) return false
        val r = pending
        pending = null
        r?.success(state())
        return true
    }
}
