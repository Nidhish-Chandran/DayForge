package com.dayforge.dayforge

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Hide sensitive productivity content from Android app-switcher previews
        // and block screenshots while DayForge is active.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}
