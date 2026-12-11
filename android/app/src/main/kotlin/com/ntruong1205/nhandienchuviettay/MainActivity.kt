package com.ntruong1205.nhandienchuviettay

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterShellArgs

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Khi Android tái tạo Activity lúc đang debug với --start-paused, xoá cờ tạm dừng
        // để engine mới không treo vĩnh viễn ở màn hình chờ khi debugger đã gắn vào engine cũ.
        if (savedInstanceState != null) {
            intent?.removeExtra(FlutterShellArgs.ARG_KEY_START_PAUSED)
        }
        super.onCreate(savedInstanceState)
    }
}
