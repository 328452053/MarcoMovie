package com.pilipala.marcomovie;

import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

/** A single full listing through an anonymous pipe; the Binder message contains no results. */
final class TvNativeSearchPage {
    static boolean affected(int type, String api) {
        return type == 3 && "csp_Bili".equals(api);
    }

    static void write(String raw, OutputStream out) throws IOException {
        if (raw == null || raw.isEmpty() || raw.length() > Cms.MAX_JSON)
            throw new IOException("来源返回的搜索页为空或超过大小限制");
        byte[] bytes = raw.getBytes(StandardCharsets.UTF_8);
        if (bytes.length > Cms.MAX_JSON) throw new IOException("搜索页超过大小限制");
        DataOutputStream data = new DataOutputStream(out);
        data.writeInt(bytes.length);
        data.write(bytes);
    }

    static String read(InputStream in) throws IOException {
        DataInputStream data = new DataInputStream(in);
        int length = data.readInt();
        if (length <= 0 || length > Cms.MAX_JSON) throw new IOException("来源未返回有效的搜索页");
        byte[] bytes = new byte[length];
        data.readFully(bytes);
        return new String(bytes, StandardCharsets.UTF_8);
    }
}
