package com.pilipala.marcomovie;

import android.graphics.Bitmap;
import android.graphics.Color;
import android.view.View;
import android.widget.EditText;
import com.google.zxing.BarcodeFormat;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.qrcode.QRCodeWriter;

/**
 * Mobile-slimmed QR helper retaining pure QR bitmap rendering (used by {@link SpiderGatewayDialog})
 * and lightweight pass-through {@link EditText} wrappers for shared UI call sites.
 */
final class TvQrInputHelper {
    static final String TAG_WRAPPED_INPUT = "tv-qr-wrapped-input";
    static final String TAG_QR_BUTTON = "tv-qr-input-button";
    static final String TAG_QR_BUBBLE = "tv-qr-input-bubble";

    interface FileListener {
        String onFile(String fileName, byte[] data) throws Exception;
    }

    private TvQrInputHelper() {}

    static void dismissActive() {}

    static View wrap(MainActivity a, EditText input, String fieldLabel) {
        return input;
    }

    static View wrap(
            MainActivity a,
            EditText input,
            String fieldLabel,
            boolean multiline,
            boolean password,
            boolean numericPin,
            Runnable onSubmitted) {
        return input;
    }

    static View wrapWithFileUpload(
            MainActivity a,
            EditText input,
            String fieldLabel,
            boolean multiline,
            String fileAccept,
            String fileHint,
            FileListener fileListener,
            Runnable onFileImported) {
        return input;
    }

    static void attachToExistingPluginEditText(MainActivity a, EditText input) {}

    static void showSearchBubble(MainActivity a, View anchor, String url) {}

    static Bitmap renderQrBitmap(String content, int sizePx) throws Exception {
        int px = Math.max(96, sizePx);
        BitMatrix matrix = new QRCodeWriter().encode(content, BarcodeFormat.QR_CODE, px, px);
        int[] pixels = new int[px * px];
        for (int y = 0; y < px; y++) {
            for (int x = 0; x < px; x++) {
                pixels[y * px + x] = matrix.get(x, y) ? Color.BLACK : Color.WHITE;
            }
        }
        return Bitmap.createBitmap(pixels, px, px, Bitmap.Config.ARGB_8888);
    }
}
