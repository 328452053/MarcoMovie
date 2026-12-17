package com.pilipala.marcomovie;

import android.content.SharedPreferences;
import com.github.catvod.spider.Cloud_quark;
import com.github.catvod.spider.Pan;
import java.io.File;
import java.lang.reflect.Field;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Map;
import org.json.JSONObject;

/**
 * Permanent pure-JVM behavioral regression suite using the REAL {@link TvFtyCredentialHarvester},
 * {@link NetdiskCookieSync}, {@link TvFtyQuarkSession}, and {@link PlaybackFailure} classes.
 *
 * <p>Covers:
 * <ul>
 *   <li>All 5 cross-storage mixing scenarios from Codex Round 8 ({@code fileOnly},
 *       {@code separatePrefs}, {@code filePaired}, {@code filePlusPrefs},
 *       {@code filePlusPrefsExisting}) using the real harvester</li>
 *   <li>Same-SharedPreferences separate-key isolation vs single-record JSON pairing</li>
 *   <li>Direct-QR ticket protection against passive on-disk file leftovers</li>
 *   <li>Orphan live-singleton ticket isolation &amp; cross-account isolation</li>
 *   <li>Safe legacy mis-paired ticket recovery without wiping logins or widening grants</li>
 *   <li>Confirmed-sync complement/update, cold restart continuity, logout &amp; account-switch
 *       rejection of stale write-backs</li>
 * </ul>
 */
public final class TvQuarkSessionChecks {
    static int checks;
    private static String baseFixtureRoot;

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

    private static MainActivity newIsolatedActivity(String caseId) {
        File dir = new File(baseFixtureRoot, caseId);
        dir.mkdirs();
        System.setProperty("fixture.root", dir.getAbsolutePath());
        FixtureAccount.instance = new FixtureAccount();
        TvFtyQuarkSession.clearRestoredAccounts();
        MainActivity a = new MainActivity();
        a.configEngine.verified = true;
        return a;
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
        baseFixtureRoot = System.getProperty("fixture.root", "fixture-root");
        installFixtureBinding();
        testRealHarvesterFiveMixCases();
        testRealHarvesterEightNestedJsonCases();
        testRealHarvesterSamePrefAndOrphanEdgeCases();
        testLiveAccountOriginIsolation();
        testCrossAccountIsolationAndStaleProtection();
        testConfirmedSyncTicketComplementAndUpdateWithRealHarvester();
        testLegacyMispairedSafeRecovery();
        testTicketChainDifferentLiveAndRejectedBlocklist();
        testColdRestartRenewalAndLogoutLifecycle();
        testLogoutAndAccountSwitchRejectStaleWriteback();
        testFiveWayErrorMessageClassification();
        System.out.println("OK " + checks + " TV Quark real-harvester & session checks passed");
    }

    /**
     * Incorporates all 5 Codex Round 8 cross-storage scenarios using the REAL {@link
     * TvFtyCredentialHarvester}: {@code fileOnly}, {@code separatePrefs}, {@code filePaired},
     * {@code filePlusPrefs}, and {@code filePlusPrefsExisting}.
     */
    private static void testRealHarvesterFiveMixCases() throws Exception {
        String webA = "__pus=fixture-web-A-0000; __puus=fixture-session-A-1111";
        String otherB = "fixture-ticket-B-2222";
        String ownA = "fixture-ticket-A-1111";
        String[] modes = {
            "fileOnly", "separatePrefs", "filePaired", "filePlusPrefs", "filePlusPrefsExisting"
        };

        for (String mode : modes) {
            MainActivity a = newIsolatedActivity("mix-" + mode);
            a.center = mkSite("center", "stable");
            a.config.sites.add(a.center);
            Cms.Site siteA = mkSite("A", "stable");
            a.config.sites.add(siteA);

            boolean existing = "filePlusPrefsExisting".equals(mode);
            boolean paired = "filePaired".equals(mode);
            if (existing) {
                check(
                        NetdiskCookieSync.saveDirectDriveCredential(a, "quark", webA, ownA)
                                && ownA.equals(TvFtyQuarkSession.readQuarkServiceTicket(a, webA)),
                        mode + ": pre-existing paired ticket A saved in vault");
            }
            if (mode.startsWith("file")) {
                a.getFilesDir().mkdirs();
                String payload =
                        paired
                                ? new JSONObject()
                                        .put("cookie", webA)
                                        .put("serviceTicket", ownA)
                                        .toString()
                                : webA;
                Files.write(
                        new File(a.getFilesDir(), "quark_cookie.txt").toPath(),
                        payload.getBytes(StandardCharsets.UTF_8));
            } else {
                a.getSharedPreferences("ff_sp", 0)
                        .edit()
                        .putString("quark_cookie", webA)
                        .apply();
            }
            if (!"fileOnly".equals(mode)) {
                a.getSharedPreferences("spUtils", 0)
                        .edit()
                        .putString("quarkSt", otherB)
                        .apply();
            }

            TvFtyCredentialHarvester.HarvestResult got =
                    TvFtyCredentialHarvester.harvestDetailed(a, a.configEngine);
            check(
                    webA.equals(got.credentials.get("quark"))
                            && !got.quarkWebSource.isEmpty()
                            && !otherB.equals(got.quarkMobileTicket)
                            && (paired
                                    ? ownA.equals(got.quarkMobileTicket)
                                            && got.quarkWebSource.equals(got.quarkTicketSource)
                                    : got.quarkMobileTicket.isEmpty()
                                            && got.quarkTicketSource.isEmpty()),
                    mode + ": real harvester records non-empty web source and never pairs B");

            confirmedSync(a);
            boolean expectPaired = existing || paired;
            String approved = NetdiskCookieSync.approvedCredentials(a, a.config, siteA).get("quark");
            String storedTicket = TvFtyQuarkSession.readQuarkServiceTicket(a, webA);
            check(
                    webA.equals(approved)
                            && !otherB.equals(storedTicket)
                            && (expectPaired ? ownA.equals(storedTicket) : storedTicket.isEmpty()),
                    mode + ": confirmed sync grants A, blocks B, and preserves/stores own A only when paired");

            FixtureAccount acc = FixtureAccount.get();
            Pan plugin = new Pan();
            for (int round = 1; round <= 2; round++) {
                TvFtyQuarkSession.RestoreOutcome outcome =
                        TvFtyQuarkSession.restore(a, approved, siteA, plugin, null, "");
                boolean ok =
                        webA.equals(acc.web)
                                && !otherB.equals(acc.mobile)
                                && (expectPaired
                                        ? ownA.equals(acc.mobile)
                                                && outcome
                                                        == TvFtyQuarkSession.RestoreOutcome
                                                                .RESTORED_FULL
                                        : acc.mobile.isEmpty()
                                                && outcome
                                                        == TvFtyQuarkSession.RestoreOutcome
                                                                .WEB_ONLY_NO_TICKET);
                check(ok, mode + ": restore #" + round + " matches expected pairing state");
            }
        }
    }

    /**
     * Incorporates all 8 Codex Round 9 nested JSON cases using the REAL {@link
     * TvFtyCredentialHarvester}: ensures web cookie and mobile ticket are always extracted from
     * the exact same JSON account object ({@code user} or root), never splicing inner {@code user}
     * cookie with outer root ticket, while keeping {@code direct_qr} protection intact.
     */
    private static void testRealHarvesterEightNestedJsonCases() throws Exception {
        String webA = "__pus=fixture-web-A-0000; __puus=fixture-session-A-1111";
        String webB = "__pus=fixture-web-B-9999; __puus=fixture-session-B-8888";
        String ownA = "fixture-ticket-A-1111";
        String otherB = "fixture-ticket-B-2222";
        String[] modes = {
            "filePaired",
            "fileNestedOnly",
            "fileNestedPairA",
            "fileNestedOuterB",
            "fileNestedPairAOuterB",
            "prefNestedPairAOuterB",
            "fileNestedPairAOuterBExisting",
            "prefNestedPairAOuterBExisting"
        };

        for (String mode : modes) {
            MainActivity a = newIsolatedActivity("nested-" + mode);
            a.center = mkSite("center", "stable");
            a.config.sites.add(a.center);
            Cms.Site siteA = mkSite("A", "stable");
            a.config.sites.add(siteA);

            boolean existing = mode.endsWith("Existing");
            boolean paired = "filePaired".equals(mode) || mode.contains("PairA");
            if (existing) {
                check(
                        NetdiskCookieSync.saveDirectDriveCredential(a, "quark", webA, ownA)
                                && ownA.equals(TvFtyQuarkSession.readQuarkServiceTicket(a, webA)),
                        mode + ": direct_qr fixture A saved");
            }

            JSONObject inner = new JSONObject().put("cookie", webA);
            if (paired) inner.put("serviceTicket", ownA);
            JSONObject record;
            if ("filePaired".equals(mode)) {
                record = inner;
            } else {
                record = new JSONObject().put("user", inner);
                if (mode.contains("OuterB")) {
                    record.put("cookie", webB).put("serviceTicket", otherB);
                }
            }
            if (mode.startsWith("file")) {
                a.getFilesDir().mkdirs();
                Files.write(
                        new File(a.getFilesDir(), "quark_cookie.txt").toPath(),
                        record.toString().getBytes(StandardCharsets.UTF_8));
            } else {
                a.getSharedPreferences("ff_sp", 0)
                        .edit()
                        .putString("quark_cookie", record.toString())
                        .apply();
            }

            TvFtyCredentialHarvester.HarvestResult got =
                    TvFtyCredentialHarvester.harvestDetailed(a, a.configEngine);
            check(
                    webA.equals(got.credentials.get("quark"))
                            && !otherB.equals(got.quarkMobileTicket)
                            && (paired
                                    ? ownA.equals(got.quarkMobileTicket)
                                            && got.quarkWebSource.equals(got.quarkTicketSource)
                                    : got.quarkMobileTicket.isEmpty()
                                            && got.quarkTicketSource.isEmpty()),
                    mode + ": same-JSON-object extraction selects A cleanly and never pairs B");

            confirmedSync(a);
            String approved = NetdiskCookieSync.approvedCredentials(a, a.config, siteA).get("quark");
            String stored = TvFtyQuarkSession.readQuarkServiceTicket(a, webA);
            boolean expectPaired = existing || paired;
            check(
                    webA.equals(approved)
                            && !otherB.equals(stored)
                            && (expectPaired ? ownA.equals(stored) : stored.isEmpty()),
                    mode + ": confirmed sync persists/preserves A only and rejects outer B");

            FixtureAccount acc = FixtureAccount.get();
            Pan plugin = new Pan();
            for (int round = 1; round <= 2; round++) {
                TvFtyQuarkSession.RestoreOutcome out =
                        TvFtyQuarkSession.restore(a, approved, siteA, plugin, null, "");
                boolean ok =
                        webA.equals(acc.web)
                                && !otherB.equals(acc.mobile)
                                && (expectPaired
                                        ? ownA.equals(acc.mobile)
                                                && out
                                                        == TvFtyQuarkSession.RestoreOutcome
                                                                .RESTORED_FULL
                                        : acc.mobile.isEmpty()
                                                && out
                                                        == TvFtyQuarkSession.RestoreOutcome
                                                                .WEB_ONLY_NO_TICKET);
                check(ok, mode + ": restore #" + round + " matches expected JSON object pairing");
            }
        }
    }

    /**
     * Incorporates all 3 Codex Round 9 live-origin cases ({@code pluginOwn}, {@code appWeb},
     * {@code appFull}) plus same-ClassLoader switch from authorized Site A to unauthorized Site B
     * and genuine independent replacement on the plugin singleton.
     */
    private static void testLiveAccountOriginIsolation() {
        String webA = "__pus=origin-web-A-0000; __puus=origin-session-A-1111";
        String ownA = "origin-ticket-A-1111";
        String webC = "__pus=origin-web-C-3333; __puus=origin-session-C-3333";
        String ticketC = "origin-ticket-C-3333";

        String[] modes = {"pluginOwn", "appWeb", "appFull"};
        for (String mode : modes) {
            MainActivity a = newIsolatedActivity("origin-" + mode);
            a.center = mkSite("center", "stable");
            a.config.sites.add(a.center);
            Cms.Site siteA = mkSite("A", "stable");
            a.config.sites.add(siteA);
            Pan sharedPlugin = new Pan();
            a.configEngine.spider = sharedPlugin;
            FixtureAccount acc = FixtureAccount.get();

            boolean nativeLogin = "pluginOwn".equals(mode);
            boolean webOnly = "appWeb".equals(mode);
            if (nativeLogin) {
                acc.web = webA;
                acc.mobile = ownA;
            } else {
                check(
                        NetdiskCookieSync.saveDirectDriveCredential(
                                a, "quark", webA, webOnly ? "" : ownA),
                        mode + ": vault login saved");
                confirmedSync(a);
                String grantedA =
                        NetdiskCookieSync.approvedCredentials(a, a.config, siteA).get("quark");
                TvFtyQuarkSession.RestoreOutcome outcome =
                        TvFtyQuarkSession.restore(a, grantedA, siteA, sharedPlugin, null, "");
                check(
                        webA.equals(grantedA)
                                && outcome
                                        == (webOnly
                                                ? TvFtyQuarkSession.RestoreOutcome
                                                        .WEB_ONLY_NO_TICKET
                                                : TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL),
                        mode + ": authorized Site A restored onto shared plugin singleton");
            }

            // Switch to an unauthorized site sharing the EXACT SAME plugin instance / ClassLoader
            Cms.Site unauthSite = mkSite("newAfterSync", "stable");
            a.config.sites.add(unauthSite);
            boolean noGrant = NetdiskCookieSync.approvedCredentials(a, a.config, unauthSite).isEmpty();
            boolean independent =
                    TvFtyQuarkSession.hasIndependentLiveAccount(
                            a, sharedPlugin, null, java.util.Collections.<ClassLoader>emptySet());
            int simulatedSpiderCalls = (!noGrant || independent) ? 1 : 0;
            check(
                    noGrant
                            && independent == nativeLogin
                            && simulatedSpiderCalls == (nativeLogin ? 1 : 0),
                    mode
                            + ": unauthorized site on same loader sees independent="
                            + nativeLogin
                            + " (spiderCalls="
                            + simulatedSpiderCalls
                            + ")");

            // If app restored A and then the plugin genuinely logs into its own distinct account C,
            // hasIndependentLiveAccount MUST recognize C as independent.
            if (!nativeLogin) {
                acc.web = webC;
                acc.mobile = ticketC;
                check(
                        TvFtyQuarkSession.hasIndependentLiveAccount(
                                a,
                                sharedPlugin,
                                null,
                                java.util.Collections.<ClassLoader>emptySet()),
                        mode + ": subsequent native plugin login C is recognized as independent");
            }
        }
    }

    private static void testRealHarvesterSamePrefAndOrphanEdgeCases() throws Exception {
        String webA = "__pus=edge-web-A; __puus=edge-session-A";
        String ownA = "edge-ticket-A-1111";
        String otherB = "edge-ticket-B-2222";
        String staleA = "edge-ticket-stale-0000";

        // 1. Two separate keys in the SAME SharedPreferences (spUtils.quark_cookie + spUtils.quarkSt)
        //    must NEVER be spliced together as a paired ticket.
        MainActivity aSepKey = newIsolatedActivity("same-pref-separate-keys");
        aSepKey.center = mkSite("center", "stable");
        aSepKey.config.sites.add(aSepKey.center);
        aSepKey.config.sites.add(mkSite("A", "stable"));
        aSepKey.getSharedPreferences("spUtils", 0)
                .edit()
                .putString("quark_cookie", webA)
                .putString("quarkSt", otherB)
                .apply();
        TvFtyCredentialHarvester.HarvestResult sepKeyRes =
                TvFtyCredentialHarvester.harvestDetailed(aSepKey, aSepKey.configEngine);
        check(
                webA.equals(sepKeyRes.credentials.get("quark"))
                        && sepKeyRes.quarkWebSource.startsWith("pref:spUtils:")
                        && sepKeyRes.quarkMobileTicket.isEmpty(),
                "separate keys inside the same spUtils pref are never spliced into a paired ticket");

        // 2. Single pref record JSON containing both cookie + serviceTicket IS paired, while
        //    ignoring sibling spUtils.quarkSt.
        MainActivity aSameRec = newIsolatedActivity("same-pref-single-record");
        aSameRec.center = mkSite("center", "stable");
        aSameRec.config.sites.add(aSameRec.center);
        aSameRec.config.sites.add(mkSite("A", "stable"));
        aSameRec.getSharedPreferences("spUtils", 0)
                .edit()
                .putString(
                        "quark_info",
                        new JSONObject()
                                .put("cookie", webA)
                                .put("serviceTicket", ownA)
                                .toString())
                .putString("quarkSt", otherB)
                .apply();
        TvFtyCredentialHarvester.HarvestResult sameRecRes =
                TvFtyCredentialHarvester.harvestDetailed(aSameRec, aSameRec.configEngine);
        check(
                webA.equals(sameRecRes.credentials.get("quark"))
                        && ownA.equals(sameRecRes.quarkMobileTicket)
                        && sameRecRes.quarkWebSource.equals(sameRecRes.quarkTicketSource)
                        && !otherB.equals(sameRecRes.quarkMobileTicket),
                "single pref record JSON keeps its own paired ticket and ignores unrelated quarkSt");

        // 3. Direct-QR verified ticket in vault is protected from passive on-disk file overwrite.
        MainActivity aDirectProt = newIsolatedActivity("direct-qr-protected-from-file");
        aDirectProt.center = mkSite("center", "stable");
        aDirectProt.config.sites.add(aDirectProt.center);
        aDirectProt.config.sites.add(mkSite("A", "stable"));
        check(
                NetdiskCookieSync.saveDirectDriveCredential(aDirectProt, "quark", webA, ownA),
                "direct QR pair saved with direct_qr provenance");
        aDirectProt.getFilesDir().mkdirs();
        Files.write(
                new File(aDirectProt.getFilesDir(), "quark_cookie.txt").toPath(),
                new JSONObject()
                        .put("cookie", webA)
                        .put("serviceTicket", staleA)
                        .toString()
                        .getBytes(StandardCharsets.UTF_8));
        confirmedSync(aDirectProt);
        check(
                ownA.equals(TvFtyQuarkSession.readQuarkServiceTicket(aDirectProt, webA)),
                "passive file backup with older ticket never overwrites direct_qr verified ticket");

        // 4. Orphan live singleton ticket (empty web) + file web cookie (no ticket) -> orphan cleared!
        MainActivity aOrphan = newIsolatedActivity("orphan-live-plus-file");
        aOrphan.center = mkSite("center", "stable");
        aOrphan.config.sites.add(aOrphan.center);
        aOrphan.config.sites.add(mkSite("A", "stable"));
        aOrphan.configEngine.spider = new Pan();
        FixtureAccount.get().web = "";
        FixtureAccount.get().mobile = otherB;
        aOrphan.getFilesDir().mkdirs();
        Files.write(
                new File(aOrphan.getFilesDir(), "quark_cookie.txt").toPath(),
                webA.getBytes(StandardCharsets.UTF_8));
        TvFtyCredentialHarvester.HarvestResult orphanRes =
                TvFtyCredentialHarvester.harvestDetailed(aOrphan, aOrphan.configEngine);
        check(
                webA.equals(orphanRes.credentials.get("quark"))
                        && orphanRes.quarkMobileTicket.isEmpty()
                        && orphanRes.quarkTicketSource.isEmpty(),
                "orphan live singleton ticket is cleared when web cookie comes from a separate file");

        // 5. Provenance helper rejects unknown/empty or mismatched origins
        check(
                !TvFtyCredentialHarvester.hasVerifiedQuarkTicketPairing("", "")
                        && !TvFtyCredentialHarvester.hasVerifiedQuarkTicketPairing(
                                "", "pref:spUtils:quarkSt")
                        && !TvFtyCredentialHarvester.hasVerifiedQuarkTicketPairing(
                                "file:quark_cookie.txt", "pref:spUtils:quarkSt")
                        && !TvFtyCredentialHarvester.hasVerifiedQuarkTicketPairing(
                                "cloud_singleton:Cloud_quark", "cloud_singleton:Cloud_quark")
                        && TvFtyCredentialHarvester.hasVerifiedQuarkTicketPairing(
                                "live_singleton", "live_singleton")
                        && TvFtyCredentialHarvester.hasVerifiedQuarkTicketPairing(
                                "file:quark_cookie.txt", "file:quark_cookie.txt")
                        && TvFtyCredentialHarvester.hasVerifiedQuarkTicketPairing(
                                "ticket_exchange", "ticket_exchange"),
                "hasVerifiedQuarkTicketPairing accepts only identical trusted single-record or exchange origins");
    }

    private static void testCrossAccountIsolationAndStaleProtection() {
        String acctA = "__pus=acct-a-web";
        String acctB = "__pus=acct-b-web";
        String ticketOld = "ticket_old_value_1111";
        String ticketLive = "ticket_live_value_2222";
        String ticketA = "ticket_acct_a_3333";

        // 1. Different account live on plugin + Account A lacks mobile ticket
        MainActivity a = newIsolatedActivity("iso-foreign");
        FixtureAccount acc = FixtureAccount.get();
        acc.web = acctB;
        acc.mobile = ticketLive;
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

        // 2. Same account live on plugin + vault empty -> captures verified live pair
        MainActivity aSame = newIsolatedActivity("iso-same");
        acc = FixtureAccount.get();
        acc.web = acctA;
        acc.mobile = ticketLive;

        TvFtyQuarkSession.RestoreOutcome s1 =
                TvFtyQuarkSession.restore(aSame, acctA, guardSite, plugin, null, "");
        TvFtyQuarkSession.RestoreOutcome s2 =
                TvFtyQuarkSession.restore(aSame, acctA, guardSite, plugin, null, "");
        check(
                s1 == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && s2 == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && ticketLive.equals(TvFtyQuarkSession.readQuarkServiceTicket(aSame, acctA))
                        && "live_singleton"
                                .equals(
                                        TvFtyQuarkSession.readQuarkServiceTicketSource(
                                                aSame, acctA)),
                "matching live plugin pair is captured with live_singleton provenance across repeated calls");

        // 3. Stale legacy local ticket vs live newer ticket for SAME account -> older local NEVER
        //    overwrites live ticket, and legacy untagged vault entry self-heals to live ticket.
        MainActivity aStale = newIsolatedActivity("iso-stale");
        acc = FixtureAccount.get();
        acc.web = acctA;
        acc.mobile = ticketLive;
        TvFtyQuarkSession.saveQuarkServiceTicket(aStale, acctA, ticketOld);

        TvFtyQuarkSession.RestoreOutcome stRes =
                TvFtyQuarkSession.restore(aStale, acctA, guardSite, plugin, null, "");
        check(
                stRes == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && ticketLive.equals(acc.mobile)
                        && !ticketOld.equals(acc.mobile)
                        && ticketLive.equals(
                                TvFtyQuarkSession.readQuarkServiceTicket(aStale, acctA))
                        && "live_singleton"
                                .equals(
                                        TvFtyQuarkSession.readQuarkServiceTicketSource(
                                                aStale, acctA)),
                "older legacy local ticket never overwrites live matching plugin ticket and heals vault provenance");

        // 4. App-written web-only cookie is never treated as plugin confirmation for orphan mobile
        MainActivity aWebOnly = newIsolatedActivity("iso-web-only");
        acc = FixtureAccount.get();
        TvFtyQuarkSession.RestoreOutcome w1 =
                TvFtyQuarkSession.restore(aWebOnly, acctA, guardSite, plugin, null, "");
        acc.mobile = ticketLive;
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

        // 5. Full paired (acctA, ticketA) restores atomically & updates cleanly on refresh
        MainActivity aFull = newIsolatedActivity("iso-full");
        acc = FixtureAccount.get();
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

    private static void testConfirmedSyncTicketComplementAndUpdateWithRealHarvester() {
        String fakeWeb = "__pus=sync-quark-user; __puus=sync-quark-session";
        String oldTicket = "old_synced_ticket_1111";
        String freshTicket = "fresh_synced_ticket_2222";
        String[] modes = {"empty", "webOnly", "stale", "complete"};

        for (String mode : modes) {
            MainActivity a = newIsolatedActivity("sync-" + mode);
            a.center = mkSite("center", "stable");
            a.config.sites.add(a.center);
            Cms.Site siteA = mkSite("A", "stable");
            Cms.Site siteB = mkSite("B", "stable");
            a.config.sites.add(siteA);
            a.config.sites.add(siteB);

            // Real TvFtyCredentialHarvester reads live Cloud_quark singleton from centerEngine.spider
            a.configEngine.spider = new Pan();
            FixtureAccount.get().web = fakeWeb;
            FixtureAccount.get().mobile = freshTicket;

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
                    fakeWeb.equals(
                                    NetdiskCookieSync.approvedCredentials(a, a.config, siteA)
                                            .get("quark"))
                            && fakeWeb.equals(
                                    NetdiskCookieSync.approvedCredentials(a, a.config, siteB)
                                            .get("quark"))
                            && freshTicket.equals(
                                    TvFtyQuarkSession.readQuarkServiceTicket(a, fakeWeb)),
                    mode
                            + ": first confirmed sync via real harvester grants sites and stores/updates paired live ticket");

            confirmedSync(a);
            check(
                    freshTicket.equals(TvFtyQuarkSession.readQuarkServiceTicket(a, fakeWeb)),
                    mode + ": second confirmed sync keeps latest paired mobile ticket");

            // Different live account in center must NOT attach to existing vaulted account
            FixtureAccount.get().web = "__pus=different-center-account";
            FixtureAccount.get().mobile = "different_account_ticket_9999";
            confirmedSync(a);
            check(
                    freshTicket.equals(TvFtyQuarkSession.readQuarkServiceTicket(a, fakeWeb))
                            && TvFtyQuarkSession.readQuarkServiceTicket(
                                            a, "__pus=different-center-account")
                                    .isEmpty(),
                    mode
                            + ": mismatched live center account never overwrites or cross-pairs existing Quark ticket");

            siteA.ext = "mutated-ext";
            check(
                    NetdiskCookieSync.approvedCredentials(a, a.config, siteA).isEmpty(),
                    mode + ": mutated site identity cannot inherit grant");
        }
    }

    /**
     * Verifies safe recovery for upgraded users whose vault already contained a legacy mis-paired
     * mobile ticket (no {@code quark_st_source}): never bulk-wipes logins or grants, clears ONLY
     * the rejected ticket upon confirmed web recovery, scrubs only app-written singleton mobile
     * fields, and never touches foreign accounts.
     */
    private static void testLegacyMispairedSafeRecovery() {
        String webA = "__pus=legacy-user-A; __puus=legacy-session-A";
        String badTicketB = "legacy-mispaired-B-9999";
        String foreignWebB = "__pus=foreign-user-B";

        MainActivity a = newIsolatedActivity("legacy-recovery");
        a.center = mkSite("center", "stable");
        a.config.sites.add(a.center);
        Cms.Site siteA = mkSite("A", "stable");
        Cms.Site siteB = mkSite("B", "stable");
        a.config.sites.add(siteA);
        a.config.sites.add(siteB);

        // Simulate pre-upgrade user: webA logged in, siteA+siteB granted, legacy unverified ticketB
        check(
                NetdiskCookieSync.saveDirectDriveCredential(a, "quark", webA),
                "legacy recovery: pre-upgrade webA saved");
        confirmedSync(a);
        TvFtyQuarkSession.saveQuarkServiceTicket(a, webA, badTicketB);
        check(
                badTicketB.equals(TvFtyQuarkSession.readQuarkServiceTicket(a, webA))
                        && TvFtyQuarkSession.readQuarkServiceTicketSource(a, webA).isEmpty(),
                "legacy recovery: pre-upgrade unverified ticket present without bulk wipe");

        // Restore injects legacy ticket into empty plugin singleton
        Pan plugin = new Pan();
        FixtureAccount acc = FixtureAccount.get();
        TvFtyQuarkSession.RestoreOutcome r1 =
                TvFtyQuarkSession.restore(a, webA, siteA, plugin, null, "");
        check(
                r1 == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && webA.equals(acc.web)
                        && badTicketB.equals(acc.mobile),
                "legacy recovery: existing user login and grants remain intact before rejection");

        // Plugin fails while direct webA succeeds -> invalidateRejectedTicket clears ONLY ticketB
        check(
                TvFtyQuarkSession.invalidateRejectedTicket(a, webA, badTicketB),
                "legacy recovery: invalidateRejectedTicket succeeds on rejected mobile ticket");
        check(
                TvFtyQuarkSession.readQuarkServiceTicket(a, webA).isEmpty()
                        && acc.mobile.isEmpty()
                        && webA.equals(acc.web)
                        && webA.equals(
                                NetdiskCookieSync.approvedCredentials(a, a.config, siteA)
                                        .get("quark"))
                        && webA.equals(
                                NetdiskCookieSync.approvedCredentials(a, a.config, siteB)
                                        .get("quark")),
                "legacy recovery: clears ONLY broken ticket while preserving web login and all site grants");

        // Subsequent restore cleanly stays WEB_ONLY_NO_TICKET (no more mis-paired injection)
        TvFtyQuarkSession.RestoreOutcome r2 =
                TvFtyQuarkSession.restore(a, webA, siteA, plugin, null, "");
        check(
                r2 == TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET && acc.mobile.isEmpty(),
                "legacy recovery: subsequent playback stays on clean web-only path");

        // Foreign plugin singleton holding badTicketB is NEVER touched by invalidateRejectedTicket
        FixtureAccount.instance = new FixtureAccount();
        FixtureAccount foreignAcc = FixtureAccount.get();
        foreignAcc.web = foreignWebB;
        foreignAcc.mobile = badTicketB;
        TvFtyQuarkSession.invalidateRejectedTicket(a, webA, badTicketB);
        check(
                foreignWebB.equals(foreignAcc.web) && badTicketB.equals(foreignAcc.mobile),
                "legacy recovery: never modifies an independent foreign plugin account");
    }

    /**
     * Incorporates Codex Round 10 {@code differentLive} and {@code rejectionControl} guarantees:
     * <ul>
     *   <li>When the plugin ran with its own live ticket differing from the verified vault ticket,
     *       rejecting it NEVER deletes the vault ticket, blocks the rejected plugin ticket from
     *       re-adoption even if the plugin reloads it, and installs the verified vault ticket on
     *       the very next restore.</li>
     *   <li>When the plugin actually used the vault ticket and received a login rejection, only
     *       that ticket is removed (web login &amp; site grants preserved) and the rejected ticket
     *       is never re-adopted on the next restore.</li>
     * </ul>
     */
    private static void testTicketChainDifferentLiveAndRejectedBlocklist() {
        String web = "__pus=chain-web-A-0000; __puus=chain-session-A-1111";
        String own = "chain-verified-own-1111";
        String pluginOld = "chain-plugin-old-9999";

        // 1. differentLive: vault has direct_qr `own`, plugin live has `pluginOld`
        MainActivity aDiff = newIsolatedActivity("chain-different-live");
        aDiff.center = mkSite("center", "stable");
        aDiff.config.sites.add(aDiff.center);
        Cms.Site siteA = mkSite("A", "stable");
        aDiff.config.sites.add(siteA);
        check(
                NetdiskCookieSync.saveDirectDriveCredential(aDiff, "quark", web, own),
                "differentLive: verified direct_qr ticket saved in vault");
        confirmedSync(aDiff);
        String grant = NetdiskCookieSync.approvedCredentials(aDiff, aDiff.config, siteA).get("quark");
        Pan plugin = new Pan();
        FixtureAccount acc = FixtureAccount.get();
        acc.web = web;
        acc.mobile = pluginOld;

        TvFtyQuarkSession.RestoreResult r1 =
                TvFtyQuarkSession.restoreWithDetail(aDiff, grant, siteA, plugin, null, "");
        check(
                r1.outcome == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && pluginOld.equals(r1.effectiveMobileTicket)
                        && !r1.usedVaultTicket
                        && pluginOld.equals(acc.mobile)
                        && own.equals(TvFtyQuarkSession.readQuarkServiceTicket(aDiff, web)),
                "differentLive: restore #1 records actual plugin ticket without overwriting live session");

        // Even if caller passes vault ticket `own` (or `pluginOld`), invalidateRejectedTicket MUST
        // reject ONLY `pluginOld` and preserve `own` in the vault.
        check(
                TvFtyQuarkSession.invalidateRejectedTicket(aDiff, web, own)
                        && own.equals(TvFtyQuarkSession.readQuarkServiceTicket(aDiff, web))
                        && acc.mobile.isEmpty(),
                "differentLive: login rejection preserves unrelated verified vault ticket and scrubs rejected plugin ticket");

        // Even if the plugin reloads `pluginOld` from disk before the next playback, restore #2 MUST
        // reject `pluginOld`, refuse to re-adopt it, and actively install vault's verified `own`!
        acc.mobile = pluginOld;
        String[] liveReadAfterReject =
                TvFtyQuarkSession.readLiveAccount(aDiff, plugin, null, null);
        check(
                liveReadAfterReject != null && liveReadAfterReject[1].isEmpty(),
                "differentLive: readLiveAccount refuses to expose rejected plugin ticket");

        TvFtyQuarkSession.RestoreResult r2 =
                TvFtyQuarkSession.restoreWithDetail(aDiff, grant, siteA, plugin, null, "");
        check(
                r2.outcome == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && own.equals(r2.effectiveMobileTicket)
                        && r2.usedVaultTicket
                        && own.equals(acc.mobile)
                        && own.equals(TvFtyQuarkSession.readQuarkServiceTicket(aDiff, web))
                        && !pluginOld.equals(TvFtyQuarkSession.readQuarkServiceTicket(aDiff, web)),
                "differentLive: next restore rejects old plugin ticket and actually installs verified vault ticket onto plugin");

        // 2. rejectionControl: plugin actually used vault's `own` -> login rejection clears `own`
        //    and blocks re-adopting `own`, while keeping web login and site grants intact.
        MainActivity aRej = newIsolatedActivity("chain-rejection-control");
        aRej.center = mkSite("center", "stable");
        aRej.config.sites.add(aRej.center);
        aRej.config.sites.add(siteA);
        check(
                NetdiskCookieSync.saveDirectDriveCredential(aRej, "quark", web, own),
                "rejectionControl: vault ticket saved");
        confirmedSync(aRej);
        String grantRej =
                NetdiskCookieSync.approvedCredentials(aRej, aRej.config, siteA).get("quark");
        FixtureAccount accRej = FixtureAccount.get();
        TvFtyQuarkSession.RestoreResult c1 =
                TvFtyQuarkSession.restoreWithDetail(aRej, grantRej, siteA, plugin, null, "");
        check(
                c1.outcome == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && own.equals(c1.effectiveMobileTicket)
                        && c1.usedVaultTicket
                        && own.equals(accRej.mobile),
                "rejectionControl: restore #1 injects vault ticket onto empty plugin");
        check(
                TvFtyQuarkSession.invalidateRejectedTicket(aRej, web, own)
                        && TvFtyQuarkSession.readQuarkServiceTicket(aRej, web).isEmpty()
                        && accRej.mobile.isEmpty()
                        && web.equals(
                                NetdiskCookieSync.approvedCredentials(aRej, aRej.config, siteA)
                                        .get("quark")),
                "rejectionControl: clears rejected vault ticket while preserving web login and grant");

        // Even if `own` reappears on plugin singleton, next restore stays WEB_ONLY and never re-adopts it
        accRej.web = web;
        accRej.mobile = own;
        TvFtyQuarkSession.RestoreOutcome c2 =
                TvFtyQuarkSession.restore(aRej, grantRej, siteA, plugin, null, "");
        check(
                c2 == TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET
                        && TvFtyQuarkSession.readQuarkServiceTicket(aRej, web).isEmpty(),
                "rejectionControl: rejected ticket is never automatically re-adopted on next restore");
    }

    /**
     * Simulates full multi-session lifecycle including simulated cold restart (copying vault prefs
     * into a brand-new MainActivity + cleared singletons), multi-site reuse, ticket renewal, and
     * post-logout isolation.
     */
    private static void testColdRestartRenewalAndLogoutLifecycle() {
        String web = "__pus=lifecycle-user; __puus=lifecycle-session";
        String ticket1 = "lifecycle-ticket-v1-1111";
        String ticket2 = "lifecycle-ticket-v2-2222";

        MainActivity boot1 = newIsolatedActivity("lifecycle-boot1");
        boot1.center = mkSite("center", "stable");
        boot1.config.sites.add(boot1.center);
        Cms.Site siteA = mkSite("A", "stable");
        Cms.Site siteB = mkSite("B", "stable");
        boot1.config.sites.add(siteA);
        boot1.config.sites.add(siteB);

        check(
                NetdiskCookieSync.saveDirectDriveCredential(boot1, "quark", web, ticket1),
                "lifecycle: direct QR pair saved on boot1");
        check(
                NetdiskCookieSync.approvedCredentials(boot1, boot1.config, siteA).isEmpty(),
                "lifecycle: unauthorized before explicit consent");
        confirmedSync(boot1);

        // Cold restart: copy persisted vault prefs into brand-new Activity + blank plugin singleton
        MainActivity boot2 = newIsolatedActivity("lifecycle-boot2");
        copyPrefs(
                boot1.getSharedPreferences(NetdiskCookieSync.VAULT_PREF_NAME, 0),
                boot2.getSharedPreferences(NetdiskCookieSync.VAULT_PREF_NAME, 0));
        boot2.center = mkSite("center", "stable");
        boot2.config.sites.add(boot2.center);
        boot2.config.sites.add(siteA);
        boot2.config.sites.add(siteB);

        Pan plugin = new Pan();
        FixtureAccount acc = FixtureAccount.get();
        for (Cms.Site target : new Cms.Site[] {siteA, siteA, siteB}) {
            String approved =
                    NetdiskCookieSync.approvedCredentials(boot2, boot2.config, target).get("quark");
            TvFtyQuarkSession.RestoreOutcome out =
                    TvFtyQuarkSession.restore(boot2, approved, target, plugin, null, "");
            check(
                    web.equals(approved)
                            && out == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                            && web.equals(acc.web)
                            && ticket1.equals(acc.mobile),
                    "lifecycle cold boot2: zero re-scan reuse on site " + target.key);
        }

        // Renew ticket while signed in -> persists across next cold boot
        check(
                NetdiskCookieSync.saveDirectDriveCredential(boot2, "quark", web, ticket2),
                "lifecycle: renew ticket while signed in");
        MainActivity boot3 = newIsolatedActivity("lifecycle-boot3");
        copyPrefs(
                boot2.getSharedPreferences(NetdiskCookieSync.VAULT_PREF_NAME, 0),
                boot3.getSharedPreferences(NetdiskCookieSync.VAULT_PREF_NAME, 0));
        boot3.config.sites.add(siteA);
        String approved3 =
                NetdiskCookieSync.approvedCredentials(boot3, boot3.config, siteA).get("quark");
        TvFtyQuarkSession.RestoreOutcome out3 =
                TvFtyQuarkSession.restore(boot3, approved3, siteA, plugin, null, "");
        check(
                web.equals(approved3)
                        && out3 == TvFtyQuarkSession.RestoreOutcome.RESTORED_FULL
                        && ticket2.equals(FixtureAccount.get().mobile),
                "lifecycle cold boot3: renewed ticket survives cold restart");

        // Logout -> next cold boot has zero grant and zero ticket
        NetdiskCookieSync.clearDriveFromVault(boot3, "quark");
        MainActivity boot4 = newIsolatedActivity("lifecycle-boot4");
        copyPrefs(
                boot3.getSharedPreferences(NetdiskCookieSync.VAULT_PREF_NAME, 0),
                boot4.getSharedPreferences(NetdiskCookieSync.VAULT_PREF_NAME, 0));
        boot4.config.sites.add(siteA);
        check(
                NetdiskCookieSync.approvedCredentials(boot4, boot4.config, siteA).isEmpty()
                        && TvFtyQuarkSession.readQuarkServiceTicket(boot4, web).isEmpty(),
                "lifecycle cold boot4 after logout: zero grant and zero ticket remain");
    }

    private static void copyPrefs(SharedPreferences from, SharedPreferences to) {
        SharedPreferences.Editor ed = to.edit();
        for (Map.Entry<String, ?> e : from.getAll().entrySet()) {
            Object v = e.getValue();
            if (v instanceof Long) ed.putLong(e.getKey(), (Long) v);
            else if (v instanceof String) ed.putString(e.getKey(), (String) v);
        }
        ed.apply();
    }

    private static void testLogoutAndAccountSwitchRejectStaleWriteback() {
        String acctA = "__pus=logout-acct-a";
        String acctB = "__pus=logout-acct-b";
        String ticketA = "ticket_logout_a_1111";

        MainActivity a = newIsolatedActivity("logout-stale");
        FixtureAccount acc = FixtureAccount.get();
        Cms.Site guardSite = mkSite("G2", "stable");
        Pan plugin = new Pan();

        check(
                NetdiskCookieSync.saveDirectDriveCredential(a, "quark", acctA, ticketA),
                "logout test: account A saved with paired ticket");
        TvFtyQuarkSession.restore(a, acctA, guardSite, plugin, null, "");
        check(
                acctA.equals(acc.web) && ticketA.equals(acc.mobile),
                "logout test: account A restored to plugin singleton");

        NetdiskCookieSync.clearDriveFromVault(a, "quark");
        check(
                acc.web.isEmpty()
                        && acc.mobile.isEmpty()
                        && TvFtyQuarkSession.readQuarkServiceTicket(a, acctA).isEmpty(),
                "logout clears app-written plugin singleton fields and vault ticket");

        TvFtyQuarkSession.saveQuarkServiceTicket(a, acctA, ticketA);
        TvFtyQuarkSession.RestoreOutcome lateRestore =
                TvFtyQuarkSession.restore(a, acctA, guardSite, plugin, null, "");
        check(
                TvFtyQuarkSession.readQuarkServiceTicket(a, acctA).isEmpty()
                        && lateRestore == TvFtyQuarkSession.RestoreOutcome.WEB_ONLY_NO_TICKET
                        && acc.web.isEmpty()
                        && acc.mobile.isEmpty(),
                "post-logout stale ticket save and stale restore are strictly rejected");

        check(
                NetdiskCookieSync.saveDirectDriveCredential(a, "quark", acctB),
                "switch to account B succeeds");
        TvFtyQuarkSession.saveQuarkServiceTicket(a, acctA, ticketA);
        check(
                TvFtyQuarkSession.readQuarkServiceTicket(a, acctA).isEmpty()
                        && TvFtyQuarkSession.readQuarkServiceTicket(a, acctB).isEmpty(),
                "stale account A ticket write-back is rejected after switching vault to account B");
    }

    private static void testFiveWayErrorMessageClassification() {
        String expiredMsg = "夸克网盘授权已失效，请在「网盘登录」重新扫码并同步";
        String unauthSourceMsg = "当前来源尚未获得本机夸克账号授权，如需复用请在「网盘登录」中手动确认同步";
        String passcodeMsg = "该夸克分享提取码错误或缺失，请切换其他线路";
        String shareInvalidMsg = "该夸克分享链接已失效或文件不存在，请切换其他线路";
        String networkErrMsg = "连接夸克网盘超时或网络异常，请检查网络后重试";
        String directNullMsg = "夸克网盘直连解析暂未获取到播放地址，请重试或切换其他线路";

        check(
                PlaybackFailure.requiresNetdiskLogin(expiredMsg)
                        && !PlaybackFailure.requiresNetdiskLogin(unauthSourceMsg)
                        && !PlaybackFailure.requiresNetdiskLogin(passcodeMsg)
                        && !PlaybackFailure.requiresNetdiskLogin(shareInvalidMsg)
                        && !PlaybackFailure.requiresNetdiskLogin(networkErrMsg)
                        && !PlaybackFailure.requiresNetdiskLogin(directNullMsg),
                "PlaybackFailure distinguishes expired login from unauthorized source, wrong passcode, invalid share, and network errors");
    }
}
