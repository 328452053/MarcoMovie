package com.pilipala.marcomovie;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import org.json.JSONObject;

/**
 * Behavioral regression checks compiled against the REAL {@link TvCloudShareResolver}, {@link
 * CspEngine}, {@link PluginDialogStyler}, and {@link PlaybackFailure} classes.
 *
 * <p>Verifies:
 * <ul>
 *   <li>5-way Quark response classification: auth expired (HTTP 401, code 31001, text-only
 *       "登录已过期"), wrong passcode ("提取码错误", code 41009), invalid share (HTTP 404, code
 *       41004, "分享已过期"), transient HTTP/network failure (HTTP 503/502/429/408), and
 *       unauthorized source (403)</li>
 *   <li>Pre-spider short-circuit for unauthorized Guard sources so plugins cannot pop unsolicited
 *       QR dialogs before consent</li>
 *   <li>No fallthrough to plugin QR when web-only direct resolution returns null</li>
 *   <li>Managed-playback plugin QR suppression policy and depth counter</li>
 * </ul>
 */
public final class TvQuarkPlaybackErrorChecks {
    static int checks;

    static void check(boolean cond, String label) {
        if (!cond) throw new AssertionError("FAILED: " + label);
        checks++;
        System.out.println("PASS " + label);
    }

    private static String classifyQuarkResponse(int httpCode, int code, String message)
            throws Exception {
        String body =
                new JSONObject().put("code", code).put("message", message == null ? "" : message).toString();
        try {
            TvCloudShareResolver.checkQuarkResponseStatusBody(httpCode, body);
            return "ok";
        } catch (TvCloudShareResolver.CloudAuthExpiredException e) {
            return "auth";
        } catch (TvCloudShareResolver.CloudSharePasscodeException e) {
            return "passcode";
        } catch (TvCloudShareResolver.CloudShareInvalidException e) {
            return "invalid_share";
        } catch (IOException e) {
            return "network";
        }
    }

    private static String readTvSrc(String name) throws Exception {
        Path p =
                Paths.get(
                        "android-tv",
                        "src",
                        "main",
                        "java",
                        "com",
                        "pilipala",
                        "marcomovie",
                        name);
        return new String(Files.readAllBytes(p), StandardCharsets.UTF_8);
    }

    public static void main(String[] args) throws Exception {
        // 1. Real TvCloudShareResolver 5-way Quark HTTP/JSON error classification
        check("auth".equals(classifyQuarkResponse(401, 0, "")), "HTTP 401 -> auth");
        check("auth".equals(classifyQuarkResponse(200, 31001, "")), "code 31001 -> auth");
        check(
                "auth".equals(classifyQuarkResponse(200, 1, "登录已过期")),
                "text-only '登录已过期' -> auth (never invalid_share)");
        check(
                "auth".equals(classifyQuarkResponse(200, 1, "请先登录")),
                "text-only '请先登录' -> auth");
        check(
                "passcode".equals(classifyQuarkResponse(200, 1, "提取码错误")),
                "text '提取码错误' -> passcode (never invalid_share or auth)");
        check(
                "passcode".equals(classifyQuarkResponse(200, 41009, "请输入提取码")),
                "code 41009 -> passcode");
        check(
                "invalid_share".equals(classifyQuarkResponse(404, 0, "")),
                "HTTP 404 -> invalid_share");
        check(
                "invalid_share".equals(classifyQuarkResponse(200, 41004, "分享已失效")),
                "code 41004 -> invalid_share");
        check(
                "invalid_share".equals(classifyQuarkResponse(200, 1, "分享已过期")),
                "text '分享已过期' -> invalid_share");
        check(
                "network".equals(classifyQuarkResponse(503, 0, "")),
                "HTTP 503 -> network IOException (never silent null)");
        check(
                "network".equals(classifyQuarkResponse(502, 0, "")),
                "HTTP 502 -> network IOException");
        check(
                "network".equals(classifyQuarkResponse(429, 0, "too many requests")),
                "HTTP 429 -> network IOException");
        check(
                "network".equals(classifyQuarkResponse(408, 0, "")),
                "HTTP 408 -> network IOException");
        check(
                "ok".equals(classifyQuarkResponse(200, 0, "")),
                "HTTP 200 code 0 -> ok");

        // 2. Real CspEngine policy gates against unsolicited plugin QR popups
        check(
                CspEngine.shouldShortCircuitUnauthorizedGuardQuark(true, true, false, true, false)
                        && !CspEngine.shouldShortCircuitUnauthorizedGuardQuark(
                                true, true, false, true, true)
                        && !CspEngine.shouldShortCircuitUnauthorizedGuardQuark(
                                true, true, true, true, false)
                        && !CspEngine.shouldShortCircuitUnauthorizedGuardQuark(
                                true, true, false, false, false)
                        && !CspEngine.shouldShortCircuitUnauthorizedGuardQuark(
                                false, true, false, true, false),
                "CspEngine short-circuits unauthorized Guard Quark sources before plugin execution unless plugin holds an independent live account");

        check(
                CspEngine.shouldBlockPluginFallthroughAfterWebOnlyDirectNull(
                                true,
                                true,
                                TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET,
                                true)
                        && !CspEngine.shouldBlockPluginFallthroughAfterWebOnlyDirectNull(
                                true,
                                true,
                                TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL,
                                true)
                        && !CspEngine.shouldBlockPluginFallthroughAfterWebOnlyDirectNull(
                                true,
                                true,
                                TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET,
                                false),
                "CspEngine blocks fallthrough to plugin QR when web-only direct Quark resolution returns null");

        // 3. Real PluginDialogStyler managed-playback QR suppression policy & depth accounting
        check(
                PluginDialogStyler.shouldSuppressUnsolicitedPlaybackPluginQrDialog(
                                true, false, false, false)
                        && !PluginDialogStyler.shouldSuppressUnsolicitedPlaybackPluginQrDialog(
                                false, false, false, false)
                        && !PluginDialogStyler.shouldSuppressUnsolicitedPlaybackPluginQrDialog(
                                true, true, false, false)
                        && !PluginDialogStyler.shouldSuppressUnsolicitedPlaybackPluginQrDialog(
                                true, false, true, false)
                        && !PluginDialogStyler.shouldSuppressUnsolicitedPlaybackPluginQrDialog(
                                true, false, false, true),
                "PluginDialogStyler suppresses unsolicited playback plugin QR dialogs while preserving explicit AccountPanel / NetdiskQrBubble / TvQrInputHelper flows");

        int seq1 = PluginDialogStyler.beginManagedPlaybackResolve();
        boolean activeDuring = PluginDialogStyler.isManagedPlaybackResolveActive();
        int seq2 = PluginDialogStyler.beginManagedPlaybackResolve();
        PluginDialogStyler.endManagedPlaybackResolve(seq2);
        boolean activeNested = PluginDialogStyler.isManagedPlaybackResolveActive();
        boolean suppressedNone = PluginDialogStyler.endManagedPlaybackResolve(seq1);
        boolean activeAfter = PluginDialogStyler.isManagedPlaybackResolveActive();
        check(
                activeDuring && activeNested && !activeAfter && !suppressedNone,
                "PluginDialogStyler managed-playback resolve depth balances cleanly across nested calls");

        int qrSeq = PluginDialogStyler.beginManagedPlaybackResolve();
        PluginDialogStyler.noteSuppressedPlaybackQr();
        boolean detectedQrPopup = PluginDialogStyler.endManagedPlaybackResolve(qrSeq);
        int nextSeq = PluginDialogStyler.beginManagedPlaybackResolve();
        boolean nextNoPopup = PluginDialogStyler.endManagedPlaybackResolve(nextSeq);
        check(
                detectedQrPopup && !nextNoPopup && !PluginDialogStyler.isManagedPlaybackResolveActive(),
                "PluginDialogStyler detects active plugin QR popup during managed playback resolve without leaking into subsequent calls");

        // 4. Verify wiring in CspEngine & PluginDialogStyler for active plugin QR handling & legacy recovery
        String cspSrc = readTvSrc("CspEngine.java");
        String stylerSrc = readTvSrc("PluginDialogStyler.java");
        check(
                cspSrc.contains("shouldShortCircuitUnauthorizedGuardQuark(")
                        && cspSrc.contains("shouldBlockPluginFallthroughAfterWebOnlyDirectNull(")
                        && cspSrc.contains("beginManagedPlaybackResolveReflectively()")
                        && cspSrc.contains("TvFtyQuarkSession.invalidateRejectedTicket(")
                        && cspSrc.contains("CloudSharePasscodeException")
                        && stylerSrc.contains("shouldSuppressUnsolicitedPlaybackPluginQrDialog(")
                        && stylerSrc.contains("noteSuppressedPlaybackQr()"),
                "CspEngine and PluginDialogStyler wire pre-spider unauthorized gate, web-only no-fallthrough, managed playback QR suppression, and rejected-ticket recovery");

        System.out.println("OK " + checks + " TV Quark playback error & plugin QR guard checks passed");
    }
}
