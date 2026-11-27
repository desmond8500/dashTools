package com.dash.dashtools

import android.content.Context
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity

/**
 * Android filtre le multicast Wi-Fi par défaut : sans ce verrou, les réponses
 * SADP (239.255.255.250:37020) et ONVIF WS-Discovery (3702) ne sont pas reçues.
 */
class MainActivity : FlutterActivity() {
    private var multicastLock: WifiManager.MulticastLock? = null

    override fun onResume() {
        super.onResume()
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager ?: return
        multicastLock = wifi.createMulticastLock("dashtools-discovery").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    override fun onPause() {
        multicastLock?.release()
        multicastLock = null
        super.onPause()
    }
}
