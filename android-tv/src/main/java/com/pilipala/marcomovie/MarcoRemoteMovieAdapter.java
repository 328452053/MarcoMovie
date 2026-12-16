package com.pilipala.marcomovie;

import android.app.Dialog;
import android.content.Context;
import android.media.AudioManager;
import android.os.Build;
import android.os.Looper;
import android.os.SystemClock;
import android.text.InputType;
import android.view.KeyEvent;
import android.view.View;
import android.widget.EditText;
import com.pilipala.marcomovie.hud.SleepTimerSheet;
import java.lang.ref.WeakReference;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

/**
 * Main-thread domain adapter bridging {@link MarcoRemoteServer} Protocol v1.0 commands to
 * {@link MainActivity}'s foreground UI, search screen, generic TV input fields, media player, and
 * live TV controller.
 *
 * <p>Enforces every safety invariant from {@code PROTOCOL_MARCO_APP_V1}:
 * <ul>
 *   <li>All UI mutations execute on the main thread with deadline and foreground re-verification.
 *   <li>Privacy Space unlock prompts always force {@code surface="blocked"} and are never remotely
 *       editable or unlockable.
 *   <li>{@code password}/{@code pin} {@code inputPrompt.initialValue} is unconditionally redacted
 *       to {@code ""}.
 *   <li>Playback and live controls are strictly gated by active {@code player}/{@code live}
 *       surface.
 * </ul>
 */
final class MarcoRemoteMovieAdapter implements MarcoRemoteServer.CommandHandler {
    static final class ActiveInputField {
        final WeakReference<EditText> editRef;
        final String kind;
        final String title;
        final String hint;
        final int maxChars;
        final boolean allowSubmit;
        final Runnable onSubmitted;

        ActiveInputField(
                EditText edit,
                String kind,
                String title,
                String hint,
                int maxChars,
                boolean allowSubmit,
                Runnable onSubmitted) {
            this.editRef = new WeakReference<EditText>(edit);
            this.kind = kind;
            this.title = title;
            this.hint = hint;
            this.maxChars = maxChars;
            this.allowSubmit = allowSubmit;
            this.onSubmitted = onSubmitted;
        }

        EditText getActiveEdit() {
            EditText edit = editRef.get();
            if (edit == null) return null;
            if (!edit.isShown()) return null;
            if (Build.VERSION.SDK_INT >= 19 && !edit.isAttachedToWindow()) return null;
            return edit;
        }
    }

    private final MainActivity a;
    private final MarcoRemoteManager manager;

    private int focusRevision = 1;
    private int layoutRevision = 1;
    private int stateRevision = 1;
    private String lastSignature = "";
    private ActiveInputField activeInput;

    MarcoRemoteMovieAdapter(MainActivity activity, MarcoRemoteManager manager) {
        this.a = activity;
        this.manager = manager;
    }

    void registerActiveInput(
            EditText edit,
            String fieldLabel,
            boolean multiline,
            boolean password,
            boolean numericPin,
            Runnable onSubmitted) {
        if (edit == null || PrivacySpace.isPromptOpen()) return;
        String kind = inferInputKind(edit, multiline, password, numericPin);
        CharSequence hintSeq = edit.getHint();
        String hint = hintSeq != null ? hintSeq.toString().trim() : "";
        String title =
                fieldLabel != null && !fieldLabel.trim().isEmpty()
                        ? fieldLabel.trim()
                        : (!hint.isEmpty() ? hint : "手机输入");
        int maxChars = numericPin ? 4 : RemoteInputServer.DEFAULT_MAX_CHARS;
        if (maxChars > 2048) maxChars = 2048;
        activeInput =
                new ActiveInputField(
                        edit, kind, title, hint, maxChars, onSubmitted != null, onSubmitted);
        focusRevision++;
        stateRevision++;
        manager.notifyStateChanged();
    }

    void clearActiveInput(EditText edit) {
        if (activeInput == null) return;
        EditText cur = activeInput.editRef.get();
        if (edit == null || cur == null || cur == edit) {
            activeInput = null;
            focusRevision++;
            stateRevision++;
            manager.notifyStateChanged();
        }
    }

    void noteLocalUiChange(boolean focusChanged, boolean layoutChanged) {
        if (focusChanged) focusRevision++;
        if (layoutChanged) layoutRevision++;
        stateRevision++;
    }

    private static String inferInputKind(
            EditText edit, boolean multiline, boolean password, boolean numericPin) {
        if (numericPin) return "pin";
        if (password) return "password";
        int inputType = edit.getInputType();
        int variation = inputType & InputType.TYPE_MASK_VARIATION;
        if (variation == InputType.TYPE_TEXT_VARIATION_PASSWORD
                || variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
                || variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD) {
            return "password";
        }
        if (variation == InputType.TYPE_TEXT_VARIATION_URI) {
            return "url";
        }
        if (multiline || (inputType & InputType.TYPE_TEXT_FLAG_MULTI_LINE) != 0) {
            return "multiline";
        }
        CharSequence hint = edit.getHint();
        if (hint != null) {
            String h = hint.toString().toLowerCase(java.util.Locale.US);
            if (h.contains("http") || h.contains("url") || h.contains("网址") || h.contains("地址")) {
                return "url";
            }
        }
        return "text";
    }

    @Override
    public Map<String, Object> getStatePayload() {
        return runOnUiSync(
                MarcoRemoteServer.monotonicMs() + 1200L,
                new UiTask<Map<String, Object>>() {
                    @Override
                    public Map<String, Object> run() {
                        return buildStatePayloadOnUi();
                    }
                },
                buildBlockedFallbackState());
    }

    @Override
    public Map<String, Object> execute(
            final String cmdType, final Map<String, Object> payload, final long deadlineMonoMs) {
        if (payload == null) {
            return makeResult("rejected", "invalid_payload", null);
        }
        if ("tv.focus.snapshot".equals(cmdType)
                || "tv.card.activate".equals(cmdType)
                || "tv.group.switch".equals(cmdType)) {
            return makeResult("rejected", "unsupported_capability", null);
        }
        if (MarcoRemoteServer.monotonicMs() > deadlineMonoMs) {
            return makeResult("rejected", "expired", null);
        }
        return runOnUiSync(
                deadlineMonoMs,
                new UiTask<Map<String, Object>>() {
                    @Override
                    public Map<String, Object> run() {
                        return executeOnUi(cmdType, payload, deadlineMonoMs);
                    }
                },
                makeResult("rejected", "expired", null));
    }

    private interface UiTask<T> {
        T run();
    }

    private <T> T runOnUiSync(long deadlineMonoMs, final UiTask<T> task, T timeoutFallback) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            return task.run();
        }
        long waitMs = deadlineMonoMs - MarcoRemoteServer.monotonicMs();
        if (waitMs <= 0L) return timeoutFallback;
        final AtomicReference<T> ref = new AtomicReference<T>(timeoutFallback);
        final CountDownLatch latch = new CountDownLatch(1);
        a.ui.post(
                new Runnable() {
                    @Override
                    public void run() {
                        try {
                            ref.set(task.run());
                        } catch (Throwable ignored) {
                        } finally {
                            latch.countDown();
                        }
                    }
                });
        try {
            if (!latch.await(Math.max(50L, waitMs), TimeUnit.MILLISECONDS)) {
                return timeoutFallback;
            }
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return timeoutFallback;
        }
        return ref.get();
    }

    private boolean isActivityDeadOnUi() {
        return a.isFinishing() || (Build.VERSION.SDK_INT >= 17 && a.isDestroyed());
    }

    private ActiveInputField resolveActiveInputOnUi() {
        if (PrivacySpace.isPromptOpen() || manager.isPairingOrApprovalDialogShowing()) {
            return null;
        }
        if (activeInput == null) return null;
        if (activeInput.getActiveEdit() == null) {
            activeInput = null;
            return null;
        }
        return activeInput;
    }

    private String computeSurfaceOnUi() {
        if (isActivityDeadOnUi() || !a.foreground) return "blocked";
        if (PrivacySpace.isPromptOpen()) return "blocked";
        if (manager.isPairingOrApprovalDialogShowing()) return "blocked";
        if (a.activeOnboarding != null) return "blocked";
        if (a.current != null && a.current.player && !a.miniMode && a.playerLocked) {
            return "blocked";
        }
        Dialog ownDlg = activeOwnDialog();
        boolean ownModalFocused =
                ownDlg != null
                        && ownDlg.getWindow() != null
                        && ownDlg.getWindow().getDecorView() != null
                        && ownDlg.getWindow().getDecorView().hasWindowFocus();
        if (!a.hasWindowFocus() && !ownModalFocused) {
            // System dialog, permission prompt, or screensaver stole window focus.
            return "blocked";
        }
        ActiveInputField field = resolveActiveInputOnUi();
        if (ownDlg != null) {
            return field != null ? "input" : "browse";
        }
        if (a.searchScreen != null && a.searchScreen.current()) {
            return "search";
        }
        if (a.current != null && a.current.player && !a.miniMode) {
            if (a.playbackControls != null && a.playbackControls.dialogOpen) {
                return field != null ? "input" : "browse";
            }
            return LiveController.isLive(a) ? "live" : "player";
        }
        if (field != null) {
            return "input";
        }
        return "browse";
    }

    private Map<String, Object> buildInputPromptOnUi(String surface) {
        if ("search".equals(surface) && a.searchScreen != null && a.searchScreen.current()) {
            String cur = a.searchScreen.currentRemoteQuery();
            return MarcoRemoteMovieModel.sanitizeInputPrompt(
                    "search", "全局搜索", "输入片名、演员或拼音首字母", cur, 80, true, focusRevision);
        }
        if ("input".equals(surface)) {
            ActiveInputField field = resolveActiveInputOnUi();
            if (field == null) return null;
            EditText edit = field.getActiveEdit();
            if (edit == null) return null;
            CharSequence text = edit.getText();
            String rawInitial = text != null ? text.toString() : "";
            return MarcoRemoteMovieModel.sanitizeInputPrompt(
                    field.kind,
                    field.title,
                    field.hint,
                    rawInitial,
                    field.maxChars,
                    field.allowSubmit,
                    focusRevision);
        }
        return null;
    }

    private static final String[] ASPECT_LABELS = {"适应画面", "铺满屏幕", "16:9", "4:3", "裁切填充"};

    private Map<String, Object> capabilitiesForRuntimeOnUi(String surface, boolean hasPrompt) {
        Map<String, Object> caps = new LinkedHashMap<String, Object>();
        if ("blocked".equals(surface)) {
            caps.put("nav", Collections.<Object>emptyList());
            caps.put("textCommit", Boolean.FALSE);
            caps.put("tvCards", Boolean.FALSE);
            caps.put("mediaControl", Collections.<Object>emptyList());
            return caps;
        }
        List<Object> nav =
                new ArrayList<Object>(
                        Arrays.asList(
                                "up", "down", "left", "right", "confirm", "back", "home", "menu"));
        List<Object> mediaCaps =
                new ArrayList<Object>(
                        Arrays.asList("searchCommit", "quickNav", "history", "volume"));
        if ("player".equals(surface)) {
            mediaCaps.addAll(
                    Arrays.asList(
                            "play",
                            "pause",
                            "toggle",
                            "seekTo",
                            "seekDelta",
                            "setSpeed",
                            "selectEpisode",
                            "episodes",
                            "lines",
                            "tracks",
                            "danmaku",
                            "aspect",
                            "skipIntro",
                            "sleepTimer"));
        } else if ("live".equals(surface)) {
            mediaCaps.addAll(
                    Arrays.asList(
                            "play",
                            "pause",
                            "toggle",
                            "switchChannel",
                            "channels",
                            "epg",
                            "aspect",
                            "sleepTimer"));
        }
        boolean allowText = hasPrompt && ("search".equals(surface) || "input".equals(surface));
        caps.put("nav", nav);
        caps.put("textCommit", Boolean.valueOf(allowText));
        caps.put("tvCards", Boolean.FALSE);
        caps.put("mediaControl", mediaCaps);
        return caps;
    }

    private void appendVolumeFieldsOnUi(Map<String, Object> target) {
        int vol = 0;
        int maxVol = 15;
        boolean muted = false;
        try {
            AudioManager am = (AudioManager) a.getSystemService(Context.AUDIO_SERVICE);
            if (am != null) {
                vol = am.getStreamVolume(AudioManager.STREAM_MUSIC);
                maxVol = Math.max(1, am.getStreamMaxVolume(AudioManager.STREAM_MUSIC));
                muted =
                        (vol == 0)
                                || (Build.VERSION.SDK_INT >= 23
                                        && am.isStreamMute(AudioManager.STREAM_MUSIC));
            }
        } catch (Throwable ignored) {
        }
        target.put("volume", Integer.valueOf(vol));
        target.put("maxVolume", Integer.valueOf(maxVol));
        target.put("muted", Boolean.valueOf(muted));
    }

    private static String trimLen(String s, int max) {
        if (s == null) return "";
        String t = s.trim();
        return t.length() > max ? t.substring(0, max) : t;
    }

    private String resolveChannelGroupOnUi(LiveCatalog.Channel ch) {
        if (ch == null || a.liveSession == null) return "";
        List<LiveCatalog.Group> groups =
                (a.liveSession.displayGroups != null && !a.liveSession.displayGroups.isEmpty())
                        ? a.liveSession.displayGroups
                        : a.liveSession.groups;
        if (groups == null) return "";
        for (LiveCatalog.Group g : groups) {
            if (g == null || g.channels == null) continue;
            if (LiveSession.FAVORITES_GROUP_NAME.equals(g.name)
                    || LiveSession.SEARCH_GROUP_NAME.equals(g.name)) continue;
            if (g.channels.contains(ch)) {
                return g.name != null ? g.name.trim() : "";
            }
        }
        return "";
    }

    private String resolveCurrentEpgOnUi(LiveCatalog.Channel ch) {
        if (ch == null || a.liveSession == null || a.liveSession.epgGuide == null) return "";
        try {
            LiveEpgService.Program p =
                    a.liveSession.epgGuide.currentProgram(
                            ch.id, ch.options.get("tvg-name"), ch.name, System.currentTimeMillis());
            if (p != null && p.title != null && !p.title.isEmpty()) {
                String range = p.timeRangeLabel();
                return trimLen(range.isEmpty() ? p.title : (range + " " + p.title), 48);
            }
        } catch (Throwable ignored) {
        }
        return "";
    }

    private Map<String, Object> buildMediaStateOnUi(String surface) {
        Map<String, Object> m = new LinkedHashMap<String, Object>();
        String title = "";
        String videoTitle = "";
        String episodeName = "";
        String lineName = "";
        int lineIndex = 0;
        int lineCount = 0;
        String channelName = "";
        String channelGroup = "";
        String epgNow = "";
        boolean playing = false;
        int positionMs = 0;
        int durationMs = 0;
        double speed = 1.0;
        int episodeIndex = 0;
        int episodeCount = 0;
        int channelIndex = 0;
        int channelCount = 0;
        boolean danmakuEnabled = false;
        int aspectIndex =
                a.prefs != null
                        ? Math.max(
                                0,
                                Math.min(ASPECT_LABELS.length - 1, a.prefs.getInt(Prefs.ASPECT, 0)))
                        : 0;
        int sleepMode = PlaybackControls.SESSION_SLEEP_TIMER.getMode();
        String sleepLabel =
                sleepMode > 0 && sleepMode < SleepTimerSheet.PRESET_LABELS.length
                        ? SleepTimerSheet.PRESET_LABELS[sleepMode]
                        : "关闭";
        int audioTrackCount = 0;
        int subtitleTrackCount = 0;

        if ("player".equals(surface) && a.playbackControls != null) {
            if (a.playbackControls.video != null && a.playbackControls.video.title != null) {
                videoTitle = trimLen(a.playbackControls.video.title, 48);
                title = videoTitle;
            }
            if (a.activeEpisode != null
                    && a.activeEpisode.name != null
                    && !a.activeEpisode.name.trim().isEmpty()) {
                episodeName = trimLen(a.activeEpisode.name, 36);
                title = title.isEmpty() ? episodeName : (title + " · " + episodeName);
            }
            if (a.playbackControls.video != null && a.playbackControls.video.lines != null) {
                lineCount = a.playbackControls.video.lines.size();
                int li = a.playbackControls.lineIndex();
                lineIndex = li >= 0 ? li : 0;
                if (lineIndex < lineCount
                        && a.playbackControls.video.lines.get(lineIndex) != null) {
                    lineName = trimLen(a.playbackControls.video.lines.get(lineIndex).name, 28);
                }
            }
            if (a.playbackControls.danmaku != null) {
                danmakuEnabled = a.playbackControls.danmaku.enabled;
            }
            if (a.player != null) {
                try {
                    playing = a.player.isPlaying();
                    int rawPos = a.player.getCurrentPosition();
                    positionMs = Math.max(0, a.playbackControls.displayPosition(rawPos));
                    durationMs = Math.max(0, a.player.getDuration());
                    float sp = a.player.getSpeed();
                    if (!Float.isNaN(sp) && !Float.isInfinite(sp) && sp >= 0.25f && sp <= 4.0f) {
                        speed = Math.round(sp * 100.0) / 100.0;
                    }
                    if (a.prepared) {
                        audioTrackCount = a.player.trackLabels(1).size();
                        subtitleTrackCount = a.player.trackLabels(3).size();
                    }
                } catch (Throwable ignored) {
                }
            }
            if (a.activeLine != null && a.activeLine.episodes != null) {
                episodeCount = a.activeLine.episodes.size();
                int idx = a.playbackControls.episodeIndex();
                episodeIndex = idx >= 0 ? idx : 0;
            }
        } else if ("live".equals(surface)) {
            if (a.liveSession != null) {
                channelCount = a.liveSession.channels.size();
                channelIndex =
                        a.liveSession.index >= 0 && a.liveSession.index < channelCount
                                ? a.liveSession.index
                                : 0;
                if (channelCount > 0 && channelIndex < channelCount) {
                    LiveCatalog.Channel ch = a.liveSession.channels.get(channelIndex);
                    if (ch != null && ch.name != null) {
                        channelName = trimLen(ch.name, 40);
                        title = channelName;
                        channelGroup = trimLen(resolveChannelGroupOnUi(ch), 24);
                        epgNow = resolveCurrentEpgOnUi(ch);
                    }
                }
            }
            if (a.player != null) {
                try {
                    playing = a.player.isPlaying();
                } catch (Throwable ignored) {
                }
            }
        }

        m.put("title", title);
        m.put("videoTitle", videoTitle);
        m.put("episodeName", episodeName);
        m.put("lineName", lineName);
        m.put("lineIndex", Integer.valueOf(lineIndex));
        m.put("lineCount", Integer.valueOf(lineCount));
        m.put("channelName", channelName);
        m.put("channelGroup", channelGroup);
        m.put("epgNow", epgNow);
        m.put("playing", Boolean.valueOf(playing));
        m.put("positionMs", Integer.valueOf(positionMs));
        m.put("durationMs", Integer.valueOf(durationMs));
        m.put("speed", Double.valueOf(speed));
        m.put("episodeIndex", Integer.valueOf(episodeIndex));
        m.put("episodeCount", Integer.valueOf(episodeCount));
        m.put("channelIndex", Integer.valueOf(channelIndex));
        m.put("channelCount", Integer.valueOf(channelCount));
        m.put("danmakuEnabled", Boolean.valueOf(danmakuEnabled));
        m.put("aspectIndex", Integer.valueOf(aspectIndex));
        m.put("aspectLabel", ASPECT_LABELS[aspectIndex]);
        m.put("sleepTimerMode", Integer.valueOf(sleepMode));
        m.put("sleepTimerLabel", sleepLabel);
        m.put("audioTrackCount", Integer.valueOf(audioTrackCount));
        m.put("subtitleTrackCount", Integer.valueOf(subtitleTrackCount));
        appendVolumeFieldsOnUi(m);
        return m;
    }

    private void syncRevisionSignatureOnUi(
            String surface, Map<String, Object> prompt, Map<String, Object> media) {
        String sig =
                surface
                        + "|"
                        + (prompt != null ? String.valueOf(prompt.get("kind")) : "none")
                        + "|"
                        + media.get("title")
                        + "|"
                        + media.get("playing")
                        + "|"
                        + media.get("episodeIndex")
                        + "|"
                        + media.get("lineIndex")
                        + "|"
                        + media.get("channelIndex")
                        + "|"
                        + media.get("speed")
                        + "|"
                        + media.get("danmakuEnabled")
                        + "|"
                        + media.get("aspectIndex")
                        + "|"
                        + media.get("sleepTimerMode");
        if (!lastSignature.isEmpty() && !lastSignature.equals(sig)) {
            stateRevision++;
        }
        lastSignature = sig;
    }

    private Map<String, Object> buildStatePayloadOnUi() {
        String surface = computeSurfaceOnUi();
        Map<String, Object> prompt = buildInputPromptOnUi(surface);
        Map<String, Object> media = buildMediaStateOnUi(surface);
        syncRevisionSignatureOnUi(surface, prompt, media);
        if (prompt != null) {
            prompt.put("focusRevision", Integer.valueOf(focusRevision));
        }

        Map<String, Object> st = new LinkedHashMap<String, Object>();
        st.put("surface", surface);
        st.put("focusRevision", Integer.valueOf(focusRevision));
        st.put("layoutRevision", Integer.valueOf(layoutRevision));
        st.put("stateRevision", Integer.valueOf(stateRevision));
        st.put("capabilities", capabilitiesForRuntimeOnUi(surface, prompt != null));
        st.put("inputPrompt", prompt);
        st.put("tvState", null);
        st.put("mediaState", ("player".equals(surface) || "live".equals(surface)) ? media : null);
        return st;
    }

    private Map<String, Object> buildBlockedFallbackState() {
        Map<String, Object> st = new LinkedHashMap<String, Object>();
        st.put("surface", "blocked");
        st.put("focusRevision", Integer.valueOf(focusRevision));
        st.put("layoutRevision", Integer.valueOf(layoutRevision));
        st.put("stateRevision", Integer.valueOf(stateRevision));
        st.put("capabilities", capabilitiesForRuntimeOnUi("blocked", false));
        st.put("inputPrompt", null);
        st.put("tvState", null);
        st.put("mediaState", null);
        return st;
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> executeOnUi(
            String cmdType, Map<String, Object> payload, long deadlineMonoMs) {
        if (MarcoRemoteServer.monotonicMs() > deadlineMonoMs) {
            return makeResult("rejected", "expired", null);
        }

        String surface = computeSurfaceOnUi();
        Map<String, Object> prompt = buildInputPromptOnUi(surface);
        Map<String, Object> media = buildMediaStateOnUi(surface);
        syncRevisionSignatureOnUi(surface, prompt, media);

        if ("media.snapshot".equals(cmdType)) {
            if ("blocked".equals(surface)) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("mediaState", media);
            return makeResult("applied", null, data);
        }

        if ("blocked".equals(surface)) {
            return makeResult("rejected", "unsupported_surface", null);
        }

        Map<String, Object> caps = capabilitiesForRuntimeOnUi(surface, prompt != null);
        List<Object> navCaps = (List<Object>) caps.get("nav");
        List<Object> mediaCaps = (List<Object>) caps.get("mediaControl");
        boolean textCommitCap = Boolean.TRUE.equals(caps.get("textCommit"));

        if ("nav.step".equals(cmdType)) {
            Object rawDir = payload.get("dir");
            if (!(rawDir instanceof String) || !MarcoRemoteCodec.VALID_DIRS.contains(rawDir)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            String dir = (String) rawDir;
            if (!navCaps.contains(dir)) {
                return makeResult("rejected", "unsupported_capability", null);
            }
            if (payload.containsKey("expectedFocusRevision")) {
                Object exp = payload.get("expectedFocusRevision");
                if (!MarcoRemoteCodec.isExactInt(exp)) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                if (MarcoRemoteCodec.asLong(exp) != focusRevision) {
                    return makeResult("rejected", "stale_focus", null);
                }
            }
            int keyCode = mapDirToKeyCode(dir);
            dispatchInAppKey(keyCode);
            focusRevision++;
            stateRevision++;
            schedulePostActionStatePush();
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("dir", dir);
            return makeResult("applied", null, data);
        }

        if ("nav.action".equals(cmdType)) {
            Object rawAction = payload.get("action");
            if (!(rawAction instanceof String)
                    || !MarcoRemoteCodec.VALID_ACTIONS.contains(rawAction)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            String action = (String) rawAction;
            if (!navCaps.contains(action)) {
                return makeResult("rejected", "unsupported_capability", null);
            }
            if ("back".equals(action)) {
                Dialog dlg = activeOwnDialog();
                if (dlg != null) {
                    dlg.onBackPressed();
                } else {
                    a.onBackPressed();
                }
            } else if ("home".equals(action)) {
                dismissOwnDialogIfOpen();
                a.home();
            } else if ("confirm".equals(action)) {
                dispatchInAppKey(KeyEvent.KEYCODE_DPAD_CENTER);
            } else if ("menu".equals(action)) {
                dispatchInAppKey(KeyEvent.KEYCODE_MENU);
            } else {
                return makeResult("rejected", "unsupported_capability", null);
            }
            stateRevision++;
            schedulePostActionStatePush();
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("action", action);
            return makeResult("applied", null, data);
        }

        if ("media.navigate".equals(cmdType)) {
            Object rawTarget = payload.get("target");
            if (!(rawTarget instanceof String)
                    || !MarcoRemoteCodec.VALID_NAV_TARGETS.contains(rawTarget)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            String target = (String) rawTarget;
            dismissOwnDialogIfOpen();
            if ("home".equals(target)) {
                a.home();
            } else if ("live".equals(target)) {
                a.open(new MainActivity.Screen(() -> LiveController.liveSources(a)), true);
            } else if ("search".equals(target)) {
                a.openSearch("");
            } else if ("history".equals(target)) {
                a.open(new MainActivity.Screen(a::historyPage), true);
            } else if ("favorites".equals(target)) {
                a.open(new MainActivity.Screen(() -> new FavoritesScreen(a).show()), true);
            } else if ("settings".equals(target)) {
                a.settings();
            }
            focusRevision++;
            stateRevision++;
            schedulePostActionStatePush();
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("target", target);
            return makeResult("applied", null, data);
        }

        if ("media.catalog".equals(cmdType)) {
            return executeCatalogOnUi(surface, payload);
        }

        if ("media.resumeHistory".equals(cmdType)) {
            if (a.privateMode || PrivacySpace.isPromptOpen()) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            Object rawIdx = payload.get("index");
            if (!MarcoRemoteCodec.isExactInt(rawIdx)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            int idx = (int) MarcoRemoteCodec.asLong(rawIdx);
            List<WatchHistory.Entry> entries = a.watchHistory();
            int cap = Math.min(16, entries.size());
            if (idx < 0 || idx >= cap) {
                return makeResult("rejected", "invalid_payload", null);
            }
            dismissOwnDialogIfOpen();
            WatchHistory.Entry chosen = entries.get(idx);
            a.resumeHistory(chosen);
            focusRevision++;
            stateRevision++;
            schedulePostActionStatePush();
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("resumedTitle", trimLen(chosen.title, 48));
            return makeResult("applied", null, data);
        }

        if ("media.searchCommit".equals(cmdType)) {
            if (!mediaCaps.contains("searchCommit")) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            Object rawQuery = payload.get("query");
            Object rawAuto =
                    payload.containsKey("autoSearch") ? payload.get("autoSearch") : Boolean.TRUE;
            if (!(rawQuery instanceof String) || !(rawAuto instanceof Boolean)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            String query = ((String) rawQuery).trim();
            if (query.isEmpty()
                    || query.length() > 80
                    || query.getBytes(StandardCharsets.UTF_8).length
                            > MarcoRemoteCodec.MAX_TEXT_UTF8_BYTES) {
                return makeResult("rejected", "invalid_payload", null);
            }
            if (payload.containsKey("expectedFocusRevision")) {
                Object exp = payload.get("expectedFocusRevision");
                if (!MarcoRemoteCodec.isExactInt(exp)) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                if (MarcoRemoteCodec.asLong(exp) != focusRevision) {
                    return makeResult("rejected", "stale_focus", null);
                }
            }
            boolean autoSearch = ((Boolean) rawAuto).booleanValue();
            if (a.searchScreen != null && a.searchScreen.current()) {
                a.searchScreen.applyRemoteSearch(query, autoSearch);
            } else {
                dismissOwnDialogIfOpen();
                a.openSearch(query);
            }
            focusRevision++;
            stateRevision++;
            schedulePostActionStatePush();
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("lastSearchQuery", query);
            data.put("autoSearch", Boolean.valueOf(autoSearch));
            return makeResult("applied", null, data);
        }

        if ("text.commit".equals(cmdType)) {
            if (!textCommitCap || prompt == null) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            Object rawText = payload.get("text");
            Object rawSubmit =
                    payload.containsKey("submit") ? payload.get("submit") : Boolean.FALSE;
            Object rawExp = payload.get("expectedFocusRevision");
            if (!(rawText instanceof String)
                    || !(rawSubmit instanceof Boolean)
                    || !MarcoRemoteCodec.isExactInt(rawExp)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            String text = (String) rawText;
            int maxChars = MarcoRemoteMovieModel.intOr(prompt.get("maxChars"), 80);
            if (text.getBytes(StandardCharsets.UTF_8).length > MarcoRemoteCodec.MAX_TEXT_UTF8_BYTES
                    || text.length() > maxChars) {
                return makeResult("rejected", "invalid_payload", null);
            }
            if (MarcoRemoteCodec.asLong(rawExp) != focusRevision) {
                return makeResult("rejected", "stale_focus", null);
            }
            boolean submit = ((Boolean) rawSubmit).booleanValue();
            if ("search".equals(surface) && a.searchScreen != null && a.searchScreen.current()) {
                a.searchScreen.applyRemoteSearch(text, submit);
            } else {
                ActiveInputField field = resolveActiveInputOnUi();
                EditText edit = field != null ? field.getActiveEdit() : null;
                if (edit == null || PrivacySpace.isPromptOpen()) {
                    return makeResult("rejected", "unsupported_surface", null);
                }
                edit.setText(text);
                try {
                    edit.setSelection(text.length());
                } catch (Throwable ignored) {
                }
                if (submit && field.onSubmitted != null) {
                    field.onSubmitted.run();
                }
            }
            focusRevision++;
            stateRevision++;
            schedulePostActionStatePush();
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("lastCommittedText", text);
            data.put("submitted", Boolean.valueOf(submit));
            return makeResult("applied", null, data);
        }

        if ("media.command".equals(cmdType)) {
            Object rawOp = payload.get("op");
            if (!(rawOp instanceof String)
                    || !MarcoRemoteCodec.VALID_EXTENDED_MEDIA_OPS.contains(rawOp)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            String op = (String) rawOp;

            // Volume & mute work on ANY non-blocked surface.
            if ("volumeDelta".equals(op) || "toggleMute".equals(op)) {
                if ("volumeDelta".equals(op)) {
                    Object val = payload.get("value");
                    if (!MarcoRemoteCodec.isExactInt(val) || MarcoRemoteCodec.asLong(val) == 0L) {
                        return makeResult("rejected", "invalid_payload", null);
                    }
                    adjustAudioVolumeOnUi(MarcoRemoteCodec.asLong(val) > 0L ? 1 : -1, false);
                } else {
                    adjustAudioVolumeOnUi(0, true);
                }
                stateRevision++;
                Map<String, Object> updated = buildMediaStateOnUi(surface);
                schedulePostActionStatePush();
                return makeResult("applied", null, updated);
            }

            if ("setAspect".equals(op) || "cycleAspect".equals(op)) {
                if (!mediaCaps.contains("aspect") || a.playbackControls == null) {
                    return makeResult("rejected", "unsupported_surface", null);
                }
                int cur = a.prefs != null ? a.prefs.getInt(Prefs.ASPECT, 0) : 0;
                int next;
                if ("cycleAspect".equals(op)) {
                    next = (cur + 1) % ASPECT_LABELS.length;
                } else {
                    Object val = payload.get("value");
                    if (!MarcoRemoteCodec.isExactInt(val)) {
                        return makeResult("rejected", "invalid_payload", null);
                    }
                    long lv = MarcoRemoteCodec.asLong(val);
                    if (lv < 0L || lv >= ASPECT_LABELS.length) {
                        return makeResult("rejected", "invalid_payload", null);
                    }
                    next = (int) lv;
                }
                if (a.prefs != null) a.prefs.edit().putInt(Prefs.ASPECT, next).apply();
                a.playbackControls.resize(
                        a.playbackControls.videoWidth, a.playbackControls.videoHeight);
                a.playbackControls.updateLabels();
                a.toast("画面比例：" + ASPECT_LABELS[next]);
                stateRevision++;
                Map<String, Object> updated = buildMediaStateOnUi(surface);
                schedulePostActionStatePush();
                return makeResult("applied", null, updated);
            }

            if ("setSleepTimer".equals(op)) {
                if (!mediaCaps.contains("sleepTimer") || a.playbackControls == null) {
                    return makeResult("rejected", "unsupported_surface", null);
                }
                Object val = payload.get("value");
                if (!MarcoRemoteCodec.isExactInt(val)) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                int mode = (int) MarcoRemoteCodec.asLong(val);
                if (mode < SleepTimerSheet.MODE_OFF || mode > SleepTimerSheet.MODE_END_OF_EPISODE) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                long now = SystemClock.elapsedRealtime();
                PlaybackControls.SESSION_SLEEP_TIMER.selectPreset(mode, now);
                if (a.playbackControls.sleepWarningPill != null) {
                    a.playbackControls.sleepWarningPill.hide();
                }
                if (a.playerChrome != null) a.playerChrome.syncSleepHudPill(now);
                a.toast(
                        mode == SleepTimerSheet.MODE_OFF
                                ? "已关闭定时停止"
                                : "定时关闭：" + SleepTimerSheet.PRESET_LABELS[mode]);
                stateRevision++;
                Map<String, Object> updated = buildMediaStateOnUi(surface);
                schedulePostActionStatePush();
                return makeResult("applied", null, updated);
            }

            if ("toggleDanmaku".equals(op)) {
                if (!mediaCaps.contains("danmaku")
                        || a.playbackControls == null
                        || a.playbackControls.danmaku == null) {
                    return makeResult("rejected", "unsupported_surface", null);
                }
                boolean nextEnabled = !a.playbackControls.danmaku.enabled;
                a.playbackControls.danmaku.enabled(nextEnabled);
                a.toast(nextEnabled ? "弹幕已开启" : "弹幕已关闭");
                stateRevision++;
                Map<String, Object> updated = buildMediaStateOnUi(surface);
                schedulePostActionStatePush();
                return makeResult("applied", null, updated);
            }

            if ("selectLine".equals(op)) {
                if (!mediaCaps.contains("lines")
                        || a.playbackControls == null
                        || a.playbackControls.video == null
                        || a.playbackControls.video.lines == null) {
                    return makeResult("rejected", "unsupported_surface", null);
                }
                Object val = payload.get("value");
                if (!MarcoRemoteCodec.isExactInt(val)) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                int lineIdx = (int) MarcoRemoteCodec.asLong(val);
                List<Cms.Line> lines = a.playbackControls.video.lines;
                if (lineIdx < 0 || lineIdx >= lines.size()) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                Cms.Line targetLine = lines.get(lineIdx);
                if (targetLine == null
                        || targetLine.episodes == null
                        || targetLine.episodes.isEmpty()) {
                    return makeResult("rejected", "unsupported_surface", null);
                }
                int curEp = Math.max(0, a.playbackControls.episodeIndex());
                int epIdx = Math.min(curEp, targetLine.episodes.size() - 1);
                int pos =
                        a.prepared && a.player != null
                                ? Math.max(0, a.player.getCurrentPosition())
                                : 0;
                PlaybackControls.markSleepTimerInPlaceSwitch();
                a.changeEpisode(
                        a.playbackControls.site,
                        a.playbackControls.video,
                        targetLine,
                        targetLine.episodes.get(epIdx),
                        pos);
                stateRevision++;
                Map<String, Object> updated = buildMediaStateOnUi(surface);
                updated.put("lineIndex", Integer.valueOf(lineIdx));
                updated.put("lineName", trimLen(targetLine.name, 28));
                schedulePostActionStatePush();
                return makeResult("applied", null, updated);
            }

            if ("selectAudio".equals(op) || "selectSubtitle".equals(op)) {
                if (!mediaCaps.contains("tracks")
                        || a.playbackControls == null
                        || a.player == null
                        || !a.prepared) {
                    return makeResult("rejected", "unsupported_surface", null);
                }
                Object val = payload.get("value");
                if (!MarcoRemoteCodec.isExactInt(val)) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                int trackIdx = (int) MarcoRemoteCodec.asLong(val);
                if ("selectAudio".equals(op)) {
                    List<String> labels = a.player.trackLabels(1);
                    if (trackIdx < -1 || trackIdx >= labels.size()) {
                        return makeResult("rejected", "invalid_payload", null);
                    }
                    String rawLabel =
                            trackIdx >= 0 ? labels.get(trackIdx).replaceFirst("^✓\\s*", "") : null;
                    a.playbackControls.selectAndRememberAudio(trackIdx, rawLabel);
                    a.toast(rawLabel == null ? "音轨：自动默认" : ("音轨：" + rawLabel));
                } else {
                    List<String> labels = a.player.trackLabels(3);
                    if (trackIdx < -2 || trackIdx >= labels.size()) {
                        return makeResult("rejected", "invalid_payload", null);
                    }
                    if (trackIdx == -2) {
                        a.player.selectTrack(3, -2);
                        a.toast("字幕已关闭");
                    } else {
                        String rawLabel =
                                trackIdx >= 0
                                        ? labels.get(trackIdx).replaceFirst("^✓\\s*", "")
                                        : null;
                        a.playbackControls.selectAndRememberSubtitle(trackIdx, rawLabel);
                        a.toast(rawLabel == null ? "字幕：自动默认" : ("字幕：" + rawLabel));
                    }
                }
                stateRevision++;
                Map<String, Object> updated = buildMediaStateOnUi(surface);
                schedulePostActionStatePush();
                return makeResult("applied", null, updated);
            }

            if ("skipIntro".equals(op)) {
                if (!mediaCaps.contains("skipIntro")
                        || a.player == null
                        || !a.prepared
                        || a.playbackControls == null) {
                    return makeResult("rejected", "unsupported_surface", null);
                }
                int cur =
                        Math.max(
                                0,
                                a.playbackControls.displayPosition(a.player.getCurrentPosition()));
                int dur = Math.max(0, a.player.getDuration());
                int target = cur + 90_000;
                if (dur > 10_000 && target > dur - 5_000) {
                    target = dur - 5_000;
                }
                a.playbackControls.recordUserSeek(target);
                a.player.seekTo(target);
                if (a.playerChrome != null) a.playerChrome.update();
                a.toast("已跳过片头（+90秒）");
                stateRevision++;
                Map<String, Object> updated = buildMediaStateOnUi(surface);
                schedulePostActionStatePush();
                return makeResult("applied", null, updated);
            }

            if (!mediaCaps.contains(op)) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            if (a.player == null || !a.prepared || a.playbackControls == null) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            if ("play".equals(op)) {
                if (!a.player.isPlaying()) {
                    PlaybackController.togglePlayback(a);
                }
            } else if ("pause".equals(op)) {
                if (a.player.isPlaying()) {
                    PlaybackController.togglePlayback(a);
                }
            } else if ("toggle".equals(op)) {
                PlaybackController.togglePlayback(a);
            } else if ("seekTo".equals(op)) {
                Object val = payload.get("value");
                if (!MarcoRemoteCodec.isExactInt(val) || MarcoRemoteCodec.asLong(val) < 0L) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                int dur = Math.max(0, a.player.getDuration());
                long target = MarcoRemoteCodec.asLong(val);
                int clamped = dur > 0 ? (int) Math.min(target, dur) : (int) target;
                a.playbackControls.recordUserSeek(clamped);
                a.player.seekTo(clamped);
                if (a.playerChrome != null) a.playerChrome.update();
            } else if ("seekDelta".equals(op)) {
                Object val = payload.get("value");
                if (!MarcoRemoteCodec.isExactInt(val) || MarcoRemoteCodec.asLong(val) == 0L) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                int cur =
                        Math.max(
                                0,
                                a.playbackControls.displayPosition(a.player.getCurrentPosition()));
                int dur = Math.max(0, a.player.getDuration());
                long next = (long) cur + MarcoRemoteCodec.asLong(val);
                if (next < 0L) next = 0L;
                if (dur > 0 && next > dur) next = dur;
                int clamped = (int) next;
                a.playbackControls.recordUserSeek(clamped);
                a.player.seekTo(clamped);
                if (a.playerChrome != null) a.playerChrome.update();
            } else if ("setSpeed".equals(op)) {
                Object val = payload.get("value");
                if (!MarcoRemoteCodec.isStrictNumber(val)) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                double sp = ((Number) val).doubleValue();
                if (Double.isNaN(sp) || Double.isInfinite(sp) || sp < 0.25 || sp > 4.0) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                float fsp = (float) sp;
                a.player.setSpeed(fsp);
                if (fsp >= 0.5f && fsp <= 2.0f) {
                    PlaybackControls.TV_DRAMA_SPEED_SESSION.setSpeedForDrama(
                            a.playbackControls.site, a.playbackControls.video, fsp);
                }
                if (a.playerChrome != null) a.playerChrome.update();
            }
            stateRevision++;
            Map<String, Object> updated = buildMediaStateOnUi(surface);
            schedulePostActionStatePush();
            return makeResult("applied", null, updated);
        }

        if ("media.selectEpisode".equals(cmdType)) {
            if (!mediaCaps.contains("selectEpisode")
                    || a.playbackControls == null
                    || a.activeLine == null
                    || a.activeLine.episodes == null) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            Object rawEp = payload.get("episodeIndex");
            Object rawExp = payload.get("expectedStateRevision");
            if (!MarcoRemoteCodec.isExactInt(rawEp) || !MarcoRemoteCodec.isExactInt(rawExp)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            int ep = (int) MarcoRemoteCodec.asLong(rawEp);
            int epCount = a.activeLine.episodes.size();
            if (ep < 0 || ep >= epCount) {
                return makeResult("rejected", "invalid_payload", null);
            }
            if (MarcoRemoteCodec.asLong(rawExp) != stateRevision) {
                return makeResult("rejected", "stale_state", media);
            }
            Cms.Episode targetEp = a.activeLine.episodes.get(ep);
            PlaybackControls.markSleepTimerInPlaceSwitch();
            a.changeEpisode(
                    a.playbackControls.site, a.playbackControls.video, a.activeLine, targetEp, 0);
            stateRevision++;
            Map<String, Object> updated = buildMediaStateOnUi(surface);
            updated.put("episodeIndex", Integer.valueOf(ep));
            updated.put("positionMs", Integer.valueOf(0));
            schedulePostActionStatePush();
            return makeResult("applied", null, updated);
        }

        if ("media.switchChannel".equals(cmdType)) {
            if (!mediaCaps.contains("switchChannel")
                    || !LiveController.isLive(a)
                    || a.liveSession == null
                    || a.liveSession.channels.isEmpty()) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            Object rawExp = payload.get("expectedStateRevision");
            if (!MarcoRemoteCodec.isExactInt(rawExp)) {
                return makeResult("rejected", "invalid_payload", null);
            }
            boolean hasIdx = payload.containsKey("channelIndex");
            boolean hasDelta = payload.containsKey("delta");
            if (hasIdx == hasDelta) {
                return makeResult("rejected", "invalid_payload", null);
            }
            if (MarcoRemoteCodec.asLong(rawExp) != stateRevision) {
                return makeResult("rejected", "stale_state", media);
            }
            int count = a.liveSession.channels.size();
            int targetIdx;
            if (hasIdx) {
                Object rawIdx = payload.get("channelIndex");
                if (!MarcoRemoteCodec.isExactInt(rawIdx)) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                long idxVal = MarcoRemoteCodec.asLong(rawIdx);
                if (idxVal < 0L || idxVal >= count) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                targetIdx = (int) idxVal;
            } else {
                Object rawDelta = payload.get("delta");
                if (!MarcoRemoteCodec.isExactInt(rawDelta)) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                long d = MarcoRemoteCodec.asLong(rawDelta);
                if (d != -1L && d != 1L) {
                    return makeResult("rejected", "invalid_payload", null);
                }
                int cur = Math.max(0, a.liveSession.index);
                targetIdx = ((cur + (int) d) % count + count) % count;
            }
            LiveController.tuneLive(a, targetIdx, LiveController.AUTO_QUALITY);
            stateRevision++;
            Map<String, Object> updated = buildMediaStateOnUi(surface);
            updated.put("channelIndex", Integer.valueOf(targetIdx));
            schedulePostActionStatePush();
            return makeResult("applied", null, updated);
        }

        return makeResult("rejected", "invalid_payload", null);
    }

    private void dismissOwnDialogIfOpen() {
        Dialog dlg = activeOwnDialog();
        if (dlg != null) {
            try {
                dlg.dismiss();
            } catch (Throwable ignored) {
            }
        }
    }

    private void adjustAudioVolumeOnUi(int delta, boolean toggleMute) {
        try {
            AudioManager am = (AudioManager) a.getSystemService(Context.AUDIO_SERVICE);
            if (am == null) return;
            if (toggleMute) {
                if (Build.VERSION.SDK_INT >= 23) {
                    am.adjustStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            AudioManager.ADJUST_TOGGLE_MUTE,
                            AudioManager.FLAG_SHOW_UI);
                } else {
                    int cur = am.getStreamVolume(AudioManager.STREAM_MUSIC);
                    am.setStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            cur > 0
                                    ? 0
                                    : Math.max(
                                            1,
                                            am.getStreamMaxVolume(AudioManager.STREAM_MUSIC) / 3),
                            AudioManager.FLAG_SHOW_UI);
                }
            } else if (delta > 0) {
                am.adjustStreamVolume(
                        AudioManager.STREAM_MUSIC,
                        AudioManager.ADJUST_RAISE,
                        AudioManager.FLAG_SHOW_UI);
            } else if (delta < 0) {
                am.adjustStreamVolume(
                        AudioManager.STREAM_MUSIC,
                        AudioManager.ADJUST_LOWER,
                        AudioManager.FLAG_SHOW_UI);
            }
        } catch (Throwable ignored) {
        }
    }

    private Map<String, Object> executeCatalogOnUi(String surface, Map<String, Object> payload) {
        Object rawKind = payload.get("kind");
        if (!(rawKind instanceof String)
                || !MarcoRemoteCodec.VALID_CATALOG_KINDS.contains(rawKind)) {
            return makeResult("rejected", "invalid_payload", null);
        }
        String kind = (String) rawKind;
        int offset =
                MarcoRemoteCodec.isExactInt(payload.get("offset"))
                        ? Math.max(0, (int) MarcoRemoteCodec.asLong(payload.get("offset")))
                        : 0;
        int limit =
                MarcoRemoteCodec.isExactInt(payload.get("limit"))
                        ? Math.max(
                                1,
                                Math.min(80, (int) MarcoRemoteCodec.asLong(payload.get("limit"))))
                        : 60;
        String filterGroup =
                payload.get("group") instanceof String
                        ? ((String) payload.get("group")).trim()
                        : "";
        String query =
                payload.get("query") instanceof String
                        ? ((String) payload.get("query")).trim().toLowerCase(Locale.ROOT)
                        : "";

        if ("episodes".equals(kind)) {
            if (!"player".equals(surface) || a.playbackControls == null) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            String vTitle =
                    a.playbackControls.video != null
                            ? trimLen(a.playbackControls.video.title, 48)
                            : "";
            data.put("videoTitle", vTitle);
            List<Map<String, Object>> lineList = new ArrayList<Map<String, Object>>();
            int curLineIdx = Math.max(0, a.playbackControls.lineIndex());
            if (a.playbackControls.video != null && a.playbackControls.video.lines != null) {
                List<Cms.Line> lines = a.playbackControls.video.lines;
                for (int i = 0; i < lines.size() && lineList.size() < 24; i++) {
                    Cms.Line ln = lines.get(i);
                    Map<String, Object> lo = new LinkedHashMap<String, Object>();
                    lo.put("index", Integer.valueOf(i));
                    lo.put(
                            "name",
                            ln != null && ln.name != null && !ln.name.trim().isEmpty()
                                    ? trimLen(ln.name, 28)
                                    : ("线路 " + (i + 1)));
                    lo.put(
                            "count",
                            Integer.valueOf(
                                    ln != null && ln.episodes != null ? ln.episodes.size() : 0));
                    lineList.add(lo);
                }
            }
            data.put("lineIndex", Integer.valueOf(curLineIdx));
            data.put("lines", lineList);

            List<Cms.Episode> eps =
                    a.activeLine != null && a.activeLine.episodes != null
                            ? a.activeLine.episodes
                            : Collections.<Cms.Episode>emptyList();
            int total = eps.size();
            int curEp = Math.max(0, a.playbackControls.episodeIndex());
            int from = Math.min(offset, total);
            int to = Math.min(from + Math.min(80, limit), total);
            List<Map<String, Object>> items = new ArrayList<Map<String, Object>>();
            int epBudget = 10500;
            for (int i = from; i < to; i++) {
                Cms.Episode e = eps.get(i);
                String epName =
                        e != null && e.name != null && !e.name.trim().isEmpty()
                                ? trimLen(e.name, 32)
                                : ("第 " + (i + 1) + " 集");
                int est = 40 + epName.getBytes(StandardCharsets.UTF_8).length;
                if (!items.isEmpty() && epBudget - est < 0) break;
                epBudget -= est;
                Map<String, Object> eo = new LinkedHashMap<String, Object>();
                eo.put("index", Integer.valueOf(i));
                eo.put("name", epName);
                items.add(eo);
            }
            data.put("episodeIndex", Integer.valueOf(curEp));
            data.put("total", Integer.valueOf(total));
            data.put("offset", Integer.valueOf(from));
            data.put("items", items);
            return makeResult("applied", null, data);
        }

        if ("channels".equals(kind)) {
            if (!"live".equals(surface) || a.liveSession == null) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            List<String> groupNames = new ArrayList<String>();
            List<LiveCatalog.Group> rawGroups =
                    (a.liveSession.displayGroups != null && !a.liveSession.displayGroups.isEmpty())
                            ? a.liveSession.displayGroups
                            : a.liveSession.groups;
            Map<LiveCatalog.Channel, String> channelGroupMap =
                    new LinkedHashMap<LiveCatalog.Channel, String>();
            if (rawGroups != null) {
                for (LiveCatalog.Group g : rawGroups) {
                    if (g == null || g.name == null || g.name.trim().isEmpty()) continue;
                    String gn = trimLen(g.name, 24);
                    if (LiveSession.SEARCH_GROUP_NAME.equals(gn)) continue;
                    if (!groupNames.contains(gn) && groupNames.size() < 28) {
                        groupNames.add(gn);
                    }
                    if (!LiveSession.FAVORITES_GROUP_NAME.equals(gn) && g.channels != null) {
                        for (LiveCatalog.Channel c : g.channels) {
                            if (c != null && !channelGroupMap.containsKey(c)) {
                                channelGroupMap.put(c, gn);
                            }
                        }
                    }
                }
            }

            List<Map<String, Object>> matched = new ArrayList<Map<String, Object>>();
            List<LiveCatalog.Channel> allChannels = a.liveSession.channels;
            List<LiveCatalog.Channel> scopeChannels = allChannels;
            if (!filterGroup.isEmpty() && rawGroups != null) {
                for (LiveCatalog.Group g : rawGroups) {
                    if (g != null && filterGroup.equals(trimLen(g.name, 24))) {
                        scopeChannels = g.channels;
                        break;
                    }
                }
            }
            for (LiveCatalog.Channel ch : scopeChannels) {
                if (ch == null) continue;
                int globalIdx = allChannels.indexOf(ch);
                if (globalIdx < 0) continue;
                String name = trimLen(ch.name, 36);
                String grp =
                        channelGroupMap.containsKey(ch) ? channelGroupMap.get(ch) : filterGroup;
                String epg = resolveCurrentEpgOnUi(ch);
                if (!query.isEmpty()
                        && !name.toLowerCase(Locale.ROOT).contains(query)
                        && !epg.toLowerCase(Locale.ROOT).contains(query)
                        && !grp.toLowerCase(Locale.ROOT).contains(query)) {
                    continue;
                }
                Map<String, Object> item = new LinkedHashMap<String, Object>();
                item.put("index", Integer.valueOf(globalIdx));
                item.put("name", name);
                item.put("group", trimLen(grp, 24));
                item.put("epgNow", epg);
                matched.add(item);
            }

            int total = matched.size();
            int from = Math.min(offset, total);
            int to = Math.min(from + Math.min(48, limit), total);
            List<Map<String, Object>> page = new ArrayList<Map<String, Object>>();
            int chBudget = 10500;
            for (int i = from; i < to; i++) {
                Map<String, Object> item = matched.get(i);
                String n = (String) item.get("name");
                String g = (String) item.get("group");
                String e = (String) item.get("epgNow");
                int est =
                        72
                                + (n == null ? 0 : n.getBytes(StandardCharsets.UTF_8).length)
                                + (g == null ? 0 : g.getBytes(StandardCharsets.UTF_8).length)
                                + (e == null ? 0 : e.getBytes(StandardCharsets.UTF_8).length);
                if (!page.isEmpty() && chBudget - est < 0) break;
                chBudget -= est;
                page.add(item);
            }
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("channelIndex", Integer.valueOf(Math.max(0, a.liveSession.index)));
            data.put("groups", groupNames);
            data.put("total", Integer.valueOf(total));
            data.put("offset", Integer.valueOf(from));
            data.put("items", page);
            return makeResult("applied", null, data);
        }

        if ("tracks".equals(kind)) {
            if (!"player".equals(surface) && !"live".equals(surface)) {
                return makeResult("rejected", "unsupported_surface", null);
            }
            List<Map<String, Object>> audioList = new ArrayList<Map<String, Object>>();
            List<Map<String, Object>> subList = new ArrayList<Map<String, Object>>();
            if (a.player != null && a.prepared) {
                List<String> rawAudio = a.player.trackLabels(1);
                for (int i = 0; i < rawAudio.size() && audioList.size() < 20; i++) {
                    String raw = rawAudio.get(i);
                    boolean sel = raw != null && raw.startsWith("✓");
                    String clean =
                            raw == null
                                    ? ("音轨 " + (i + 1))
                                    : trimLen(raw.replaceFirst("^✓\\s*", ""), 40);
                    Map<String, Object> to = new LinkedHashMap<String, Object>();
                    to.put("index", Integer.valueOf(i));
                    to.put("label", clean);
                    to.put("selected", Boolean.valueOf(sel));
                    audioList.add(to);
                }
                List<String> rawSub = a.player.trackLabels(3);
                for (int i = 0; i < rawSub.size() && subList.size() < 24; i++) {
                    String raw = rawSub.get(i);
                    boolean sel = raw != null && raw.startsWith("✓");
                    String clean =
                            raw == null
                                    ? ("字幕 " + (i + 1))
                                    : trimLen(raw.replaceFirst("^✓\\s*", ""), 40);
                    Map<String, Object> to = new LinkedHashMap<String, Object>();
                    to.put("index", Integer.valueOf(i));
                    to.put("label", clean);
                    to.put("selected", Boolean.valueOf(sel));
                    subList.add(to);
                }
            }
            int aspectIdx =
                    a.prefs != null
                            ? Math.max(
                                    0,
                                    Math.min(
                                            ASPECT_LABELS.length - 1,
                                            a.prefs.getInt(Prefs.ASPECT, 0)))
                            : 0;
            boolean dmEnabled =
                    a.playbackControls != null
                            && a.playbackControls.danmaku != null
                            && a.playbackControls.danmaku.enabled;
            Map<String, Object> data = new LinkedHashMap<String, Object>();
            data.put("audioTracks", audioList);
            data.put("subtitleTracks", subList);
            data.put("aspectIndex", Integer.valueOf(aspectIdx));
            data.put("aspectLabels", Arrays.asList(ASPECT_LABELS));
            data.put("danmakuEnabled", Boolean.valueOf(dmEnabled));
            data.put(
                    "sleepTimerMode",
                    Integer.valueOf(PlaybackControls.SESSION_SLEEP_TIMER.getMode()));
            data.put("sleepTimerLabels", Arrays.asList(SleepTimerSheet.PRESET_LABELS));
            appendVolumeFieldsOnUi(data);
            return makeResult("applied", null, data);
        }

        // kind == "history" — strict PrivacySpace guard!
        Map<String, Object> data = new LinkedHashMap<String, Object>();
        if (a.privateMode || PrivacySpace.isPromptOpen()) {
            data.put("privateBlocked", Boolean.TRUE);
            data.put("items", Collections.<Object>emptyList());
            return makeResult("applied", null, data);
        }
        List<WatchHistory.Entry> entries = a.watchHistory();
        List<Map<String, Object>> items = new ArrayList<Map<String, Object>>();
        int cap = Math.min(16, entries.size());
        for (int i = 0; i < cap; i++) {
            WatchHistory.Entry e = entries.get(i);
            if (e == null) continue;
            int pct =
                    e.duration > 0
                            ? Math.max(0, Math.min(100, (int) ((e.position * 100L) / e.duration)))
                            : 0;
            Map<String, Object> ho = new LinkedHashMap<String, Object>();
            ho.put("index", Integer.valueOf(i));
            ho.put("title", trimLen(e.title, 44));
            ho.put("episode", trimLen(e.episode, 28));
            ho.put("line", trimLen(e.line, 24));
            ho.put("progressPct", Integer.valueOf(pct));
            items.add(ho);
        }
        data.put("privateBlocked", Boolean.FALSE);
        data.put("items", items);
        return makeResult("applied", null, data);
    }

    private Dialog activeOwnDialog() {
        if (a.appDialog != null && a.appDialog.isShowing()) return a.appDialog;
        if (a.sourceDialog != null && a.sourceDialog.isShowing()) return a.sourceDialog;
        if (a.accountDialog != null && a.accountDialog.isShowing()) return a.accountDialog;
        return null;
    }

    private void dispatchInAppKey(int keyCode) {
        long now = SystemClock.uptimeMillis();
        KeyEvent down = new KeyEvent(now, now, KeyEvent.ACTION_DOWN, keyCode, 0);
        KeyEvent up = new KeyEvent(now, now + 10L, KeyEvent.ACTION_UP, keyCode, 0);
        Dialog dlg = activeOwnDialog();
        boolean handled = dlg != null ? dlg.dispatchKeyEvent(down) : a.dispatchKeyEvent(down);
        int focusDir = mapKeyCodeToFocusDir(keyCode);
        if (handled || focusDir == 0) {
            if (dlg != null) {
                dlg.dispatchKeyEvent(up);
            } else {
                a.dispatchKeyEvent(up);
            }
            if (!handled && keyCode == KeyEvent.KEYCODE_DPAD_CENTER) {
                View focused = dlg != null ? dlg.getCurrentFocus() : a.getCurrentFocus();
                if (focused != null && focused.isClickable()) {
                    focused.performClick();
                }
            }
            return;
        }
        android.view.Window w = dlg != null ? dlg.getWindow() : a.getWindow();
        View decor = w != null ? w.getDecorView() : null;
        if (decor instanceof android.view.ViewGroup) {
            android.view.ViewGroup root = (android.view.ViewGroup) decor;
            View focused = root.findFocus();
            View next =
                    focused != null
                            ? focused.focusSearch(focusDir)
                            : android.view.FocusFinder.getInstance()
                                    .findNextFocus(root, null, focusDir);
            if (next != null && next != focused) {
                next.requestFocus(focusDir);
            }
        }
    }

    private static int mapKeyCodeToFocusDir(int keyCode) {
        if (keyCode == KeyEvent.KEYCODE_DPAD_UP) return View.FOCUS_UP;
        if (keyCode == KeyEvent.KEYCODE_DPAD_DOWN) return View.FOCUS_DOWN;
        if (keyCode == KeyEvent.KEYCODE_DPAD_LEFT) return View.FOCUS_LEFT;
        if (keyCode == KeyEvent.KEYCODE_DPAD_RIGHT) return View.FOCUS_RIGHT;
        return 0;
    }

    private static int mapDirToKeyCode(String dir) {
        if ("up".equals(dir)) return KeyEvent.KEYCODE_DPAD_UP;
        if ("down".equals(dir)) return KeyEvent.KEYCODE_DPAD_DOWN;
        if ("left".equals(dir)) return KeyEvent.KEYCODE_DPAD_LEFT;
        return KeyEvent.KEYCODE_DPAD_RIGHT;
    }

    private void schedulePostActionStatePush() {
        a.ui.postDelayed(
                new Runnable() {
                    @Override
                    public void run() {
                        manager.notifyStateChanged();
                    }
                },
                140L);
    }

    private Map<String, Object> makeResult(
            String result, String errorCode, Map<String, Object> data) {
        Map<String, Object> out = new LinkedHashMap<String, Object>();
        out.put("result", result);
        out.put("errorCode", errorCode);
        out.put("focusRevision", Integer.valueOf(focusRevision));
        out.put("layoutRevision", Integer.valueOf(layoutRevision));
        out.put("stateRevision", Integer.valueOf(stateRevision));
        out.put("data", data != null ? data : Collections.<String, Object>emptyMap());
        return out;
    }
}
