package com.pilipala.marcomovie;

import android.content.Context;
import com.github.catvod.spider.Cloud_quark;
import com.github.catvod.spider.Pan;
import java.lang.reflect.Field;
import java.util.Map;

/**
 * Pure-JVM behavioral regression suite for Quark session pairing, cross-account isolation,
 * confirmed-sync ticket complement/update, post-logout stale write-back rejection, and 4-way
 * playback error classification (login expired vs unauthorized source vs share invalid vs network).
 */
public final class TvQuarkSessionChecks {
    static int checks;

    static void check(boolean cond, String label) {
        if (!cond) throw new AssertionError("FAILED: " + label);
        checks++;
        System.out.println("PASS " + label);
    }

    public static final class FixtureAccount {
        public String web = "";
        public String mobile = "";
        public static FixtureAccount instance = new FixtureAccount();

        public static FixtureAccount get() {
            return instance;
        }
    }

    static Cms.Site mkSite(String id, String ext) {
        Cms.Site s = new Cms.Site();
        s.key = id;
        s.name = id;
        s.api = "csp_FakeGuard";
        s.jar = "fixture.jar";
        s.ext = ext;
        return s;
    }

    private static void confirmedSync(MainActivity a) {
        NetdiskCookieSync.confirmSyncAllSources(a);
        AppDialog.positive.onClick(null, -1);
    }

    @SuppressWarnings("unchecked")
    private static void installFixtureBinding() throws Exception {
        Field bindings = TvFtyQuarkSession.class.getDeclaredField("BINDINGS");
        bindings.setAccessible(true);
        ((Map<Object, Object>) bindings.get(null))
                .put(
                        Cloud_quark.class,
                        new TvFtyQuarkSession.Binding(
                                FixtureAccount.class.getName(), "get", "web", "mobile"));
    }

    public static void main(String[] args) throws Exception {
        installFixtureBinding();
        testCrossAccountIsolationAndStaleProtection();
        testConfirmedSyncTicketComplementAndUpdate();
        testLogoutAndAccountSwitchRejectStaleWriteback();
        testFourWayErrorClassification();
        System.out.println("OK " + checks + " TV Quark session & pairing checks passed");
    }

    private static void testCrossAccountIsolationAndStaleProtection() {
        String acctA = "__pus=acct-a-web";
        String acctB = "__pus=acct-b-web";
        String ticketOld = "ticket_old_value_1111";
        String ticketLive = "ticket_live_value_2222";
        String ticketA = "ticket_acct_a_3333";

        // 1. Different account live on plugin + Account A lacks mobile ticket:
        //    MUST NOT bind Account B's live ticket to Account A across repeated restores,
        //    and MUST preserve Account B's independent plugin session intact.
        FixtureAccount.instance = new FixtureAccount();
        FixtureAccount acc = FixtureAccount.get();
        acc.web = acctB;
        acc.mobile = ticketLive;
        TvFtyQuarkSession.clearRestoredAccounts();

        MainActivity a = new MainActivity();
        Cms.Site guardSite = mkSite("G1", "stable");
        Pan plugin = new Pan();

        TvFtyQuarkSession.RestoreOutcome r1 =
                TvFtyQuarkSession.restore(a, acctA, guardSite, plugin, null, "");
        TvFtyQuarkSession.RestoreOutcome r2 =
                TvFtyQuarkSession.restore(a, acctA, guardSite, plugin, null, "");
        check(
                r1 == TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET
                        && r2 == TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET
                        && TvFtyQuarkSession.readQuarkServiceTicket(a, acctA).isEmpty()
                        && acctB.equals(acc.web)
                        && ticketLive.equals(acc.mobile),
                "foreign plugin account B is preserved untouched and never paired to web-only account A across repeated restores");

        // 2. Same account live on plugin + vault empty -> captures verified live pair on Restore 1 & stays full on Restore 2
        FixtureAccount.instance = new FixtureAccount();
        acc = FixtureAccount.get();
        acc.web = acctA;
        acc.mobile = ticketLive;
        TvFtyQuarkSession.clearRestoredAccounts();
        MainActivity aSame = new MainActivity();

        TvFtyQuarkSession.RestoreOutcome s1 =
                TvFtyQuarkSession.restore(aSame, acctA, guardSite, plugin, null, "");
        TvFtyQuarkSession.RestoreOutcome s2 =
                TvFtyQuarkSession.restore(aSame, acctA, guardSite, plugin, null, "");
        check(
                s1 == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && s2 == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && ticketLive.equals(TvFtyQuarkSession.readQuarkServiceTicket(aSame, acctA)),
                "matching live plugin pair is captured and restored across repeated calls");

        // 3. Stale local ticket vs live newer ticket for SAME account -> older local NEVER overwrites live ticket
        FixtureAccount.instance = new FixtureAccount();
        acc = FixtureAccount.get();
        acc.web = acctA;
        acc.mobile = ticketLive;
        TvFtyQuarkSession.clearRestoredAccounts();
        MainActivity aStale = new MainActivity();
        TvFtyQuarkSession.saveQuarkServiceTicket(aStale, acctA, ticketOld);

        TvFtyQuarkSession.RestoreOutcome stRes =
                TvFtyQuarkSession.restore(aStale, acctA, guardSite, plugin, null, "");
        check(
                stRes == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && ticketLive.equals(acc.mobile)
                        && !ticketOld.equals(acc.mobile),
                "older local ticket never overwrites live matching plugin ticket");

        // 4. Empty plugin -> app writes web-only -> external code later drops orphan mobile ->
        //    second restore MUST NOT trust our own web-only write as plugin identity confirmation
        FixtureAccount.instance = new FixtureAccount();
        acc = FixtureAccount.get();
        TvFtyQuarkSession.clearRestoredAccounts();
        MainActivity aWebOnly = new MainActivity();

        TvFtyQuarkSession.RestoreOutcome w1 =
                TvFtyQuarkSession.restore(aWebOnly, acctA, guardSite, plugin, null, "");
        acc.mobile = ticketLive; // unverified orphan mobile appears after our web-only write
        TvFtyQuarkSession.RestoreOutcome w2 =
                TvFtyQuarkSession.restore(aWebOnly, acctA, guardSite, plugin, null, "");
        String[] liveRead = TvFtyQuarkSession.readLiveAccount(aWebOnly, plugin, null, null);
        check(
                w1 == TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET
                        && w2 == TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET
                        && TvFtyQuarkSession.readQuarkServiceTicket(aWebOnly, acctA).isEmpty()
                        && liveRead != null
                        && liveRead[1].isEmpty(),
                "app-written web-only cookie is never treated as plugin confirmation for an unverified mobile ticket");

        // 5. Full paired (acctA, ticketA) restores cleanly onto empty plugin and updates cleanly when vault refreshes
        FixtureAccount.instance = new FixtureAccount();
        acc = FixtureAccount.get();
        TvFtyQuarkSession.clearRestoredAccounts();
        MainActivity aFull = new MainActivity();
        check(
                NetdiskCookieSync.saveDirectDriveCredential(aFull, "quark", acctA, ticketA),
                "atomic saveDirectDriveCredential persists Quark web cookie and paired ticket together");
        TvFtyQuarkSession.RestoreOutcome f1 =
                TvFtyQuarkSession.restore(aFull, acctA, guardSite, plugin, null, "");
        check(
                f1 == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && acctA.equals(acc.web)
                        && ticketA.equals(acc.mobile),
                "paired Quark account restores atomically into plugin singleton");
        // Now refresh vault with a newer paired ticket for our own previously-written session
        String ticketRefreshed = "ticket_acct_a_refreshed_4444";
        check(
                NetdiskCookieSync.saveDirectDriveCredential(aFull, "quark", acctA, ticketRefreshed),
                "atomic refresh updates paired Quark ticket for same account");
        TvFtyQuarkSession.RestoreOutcome f2 =
                TvFtyQuarkSession.restore(aFull, acctA, guardSite, plugin, null, "");
        check(
                f2 == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && ticketRefreshed.equals(acc.mobile),
                "refreshed vault ticket replaces our own earlier written ticket on plugin singleton");
    }

    private static void testConfirmedSyncTicketComplementAndUpdate() {
        String fakeWeb = "__pus=sync-quark-user";
        String oldTicket = "old_synced_ticket_1111";
        String freshTicket = "fresh_synced_ticket_2222";
        String[] modes = {"empty", "webOnly", "stale", "complete"};

        for (String mode : modes) {
            MainActivity a = new MainActivity();
            a.center = mkSite("center", "stable");
            a.config.sites.add(a.center);
            Cms.Site siteA = mkSite("A", "stable");
            Cms.Site siteB = mkSite("B", "stable");
            a.config.sites.add(siteA);
            a.config.sites.add(siteB);

            TvFtyCredentialHarvester.stubWeb = fakeWeb;
            TvFtyCredentialHarvester.stubTicket = freshTicket;

            if (!"empty".equals(mode)) {
                check(
                        NetdiskCookieSync.saveDirectDriveCredential(a, "quark", fakeWeb),
                        mode + ": local web cookie saved");
                check(
                        NetdiskCookieSync.approvedCredentials(a, a.config, siteA).isEmpty(),
                        mode + ": no implicit cross-source grant before user consent");
            }
            if ("stale".equals(mode)) {
                TvFtyQuarkSession.saveQuarkServiceTicket(a, fakeWeb, oldTicket);
            } else if ("complete".equals(mode)) {
                TvFtyQuarkSession.saveQuarkServiceTicket(a, fakeWeb, freshTicket);
            }

            confirmedSync(a);
            check(
                    fakeWeb.equals(NetdiskCookieSync.approvedCredentials(a, a.config, siteA).get("quark"))
                            && fakeWeb.equals(
                                    NetdiskCookieSync.approvedCredentials(a, a.config, siteB)
                                            .get("quark"))
                            && freshTicket.equals(
                                    TvFtyQuarkSession.readQuarkServiceTicket(a, fakeWeb)),
                    mode + ": first confirmed sync grants sites and stores/updates paired mobile ticket");

            confirmedSync(a);
            check(
                    freshTicket.equals(TvFtyQuarkSession.readQuarkServiceTicket(a, fakeWeb)),
                    mode + ": second confirmed sync keeps latest paired mobile ticket");

            // Different account harvested in center must NOT attach to existing vaulted account
            TvFtyCredentialHarvester.stubWeb = "__pus=different-center-account";
            TvFtyCredentialHarvester.stubTicket = "different_account_ticket_9999";
            confirmedSync(a);
            check(
                    freshTicket.equals(TvFtyQuarkSession.readQuarkServiceTicket(a, fakeWeb))
                            && TvFtyQuarkSession.readQuarkServiceTicket(
                                            a, "__pus=different-center-account")
                                    .isEmpty(),
                    mode + ": mismatched center account never overwrites or cross-pairs existing Quark ticket");

            siteA.ext = "mutated-ext";
            check(
                    NetdiskCookieSync.approvedCredentials(a, a.config, siteA).isEmpty(),
                    mode + ": mutated site identity cannot inherit grant");
        }
    }

    private static void testLogoutAndAccountSwitchRejectStaleWriteback() {
        String acctA = "__pus=logout-acct-a";
        String acctB = "__pus=logout-acct-b";
        String ticketA = "ticket_logout_a_1111";

        FixtureAccount.instance = new FixtureAccount();
        FixtureAccount acc = FixtureAccount.get();
        TvFtyQuarkSession.clearRestoredAccounts();

        MainActivity a = new MainActivity();
        Cms.Site guardSite = mkSite("G2", "stable");
        Pan plugin = new Pan();

        check(
                NetdiskCookieSync.saveDirectDriveCredential(a, "quark", acctA, ticketA),
                "logout test: account A saved with paired ticket");
        TvFtyQuarkSession.restore(a, acctA, guardSite, plugin, null, "");
        check(
                acctA.equals(acc.web) && ticketA.equals(acc.mobile),
                "logout test: account A restored to plugin singleton");

        // Logout clears vault, bumps revision, and clears app-written plugin singleton fields
        NetdiskCookieSync.clearDriveFromVault(a, "quark");
        check(
                acc.web.isEmpty()
                        && acc.mobile.isEmpty()
                        && TvFtyQuarkSession.readQuarkServiceTicket(a, acctA).isEmpty(),
                "logout clears app-written plugin singleton fields and vault ticket");

        // Late async write-back and late restore after logout MUST be rejected
        TvFtyQuarkSession.saveQuarkServiceTicket(a, acctA, ticketA);
        TvFtyQuarkSession.RestoreOutcome lateRestore =
                TvFtyQuarkSession.restore(a, acctA, guardSite, plugin, null, "");
        check(
                TvFtyQuarkSession.readQuarkServiceTicket(a, acctA).isEmpty()
                        && lateRestore == TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET
                        && acc.web.isEmpty()
                        && acc.mobile.isEmpty(),
                "post-logout stale ticket save and stale restore are strictly rejected");

        // Switching to Account B clears old ticket and rejects stale Account A write-back
        check(
                NetdiskCookieSync.saveDirectDriveCredential(a, "quark", acctB),
                "switch to account B succeeds");
        TvFtyQuarkSession.saveQuarkServiceTicket(a, acctA, ticketA);
        check(
                TvFtyQuarkSession.readQuarkServiceTicket(a, acctA).isEmpty()
                        && TvFtyQuarkSession.readQuarkServiceTicket(a, acctB).isEmpty(),
                "stale account A ticket write-back is rejected after switching vault to account B");
    }

    private static void testFourWayErrorClassification() {
        String expiredMsg = "夸克网盘授权已失效，请在「网盘登录」重新扫码并同步";
        String unauthSourceMsg = "当前来源尚未获得本机夸克账号授权，如需复用请在「网盘登录」中手动确认同步";
        String shareInvalidMsg = "该夸克分享链接已失效或文件不存在，请切换其他线路";
        String networkErrMsg = "连接夸克网盘超时或网络异常，请检查网络后重试";

        check(
                PlaybackFailure.requiresNetdiskLogin(expiredMsg)
                        && !PlaybackFailure.requiresNetdiskLogin(unauthSourceMsg)
                        && !PlaybackFailure.requiresNetdiskLogin(shareInvalidMsg)
                        && !PlaybackFailure.requiresNetdiskLogin(networkErrMsg),
                "PlaybackFailure distinguishes expired login from unauthorized source, invalid share, and network errors");
    }
}
