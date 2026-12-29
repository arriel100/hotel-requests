package il.hotel;

import org.junit.After;
import org.junit.Before;
import org.junit.Test;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

/** Runs the real server on a free port with an empty in-memory database, and talks to it over HTTP. */
public class ApiTest {
    private static final class TestClock extends Clock {
        Instant now = Instant.parse("2026-12-28T10:00:00Z");
        @Override public ZoneId getZone() { return ZoneOffset.UTC; }
        @Override public Clock withZone(ZoneId z) { return this; }
        @Override public Instant instant() { return now; }
    }
    private record Answer(int status, String text) {
        Map<String, Object> json() { return Json.parseObject(text); }
        @SuppressWarnings("unchecked") List<Map<String, Object>> list() {
            return (List<Map<String, Object>>) Json.parseObject("{\"x\":" + text + "}").get("x");
        }
    }

    private final HttpClient http = HttpClient.newHttpClient();
    private final TestClock clock = new TestClock();
    private Database db;
    private ApiServer server;

    @Before public void start() throws Exception {
        db = new Database("jdbc:h2:mem:" + UUID.randomUUID() + ";DB_CLOSE_DELAY=-1");
        server = new ApiServer("127.0.0.1", 0, new AuthService(db, clock), new RequestService(db, new DemoRazidGateway(), clock));
    }

    @After public void stop() { server.close(); db.close(); }

    private Answer call(String method, String path, String token, String body) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + server.port() + path))
            .method(method, body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body));
        if (token != null) b.header("Authorization", "Bearer " + token);
        HttpResponse<String> r = http.send(b.build(), HttpResponse.BodyHandlers.ofString());
        return new Answer(r.statusCode(), r.body());
    }

    private Answer guestLogin(String room, String code) throws Exception {
        return call("POST", "/api/guest/login", null, Json.write(Map.of("room", room, "code", code)));
    }

    private String guest(String room, String code) throws Exception { return (String) guestLogin(room, code).json().get("token"); }

    private String staff(String user) throws Exception {
        return (String) call("POST", "/api/staff/login", null, Json.write(Map.of("username", user, "password", "demo1234"))).json().get("token");
    }

    private Answer send(String token, long service, String key) throws Exception {
        return call("POST", "/api/requests", token, Json.write(Map.of("service_id", service, "note", "", "client_key", key)));
    }

    private Answer move(String token, Object id, String status, Object version) throws Exception {
        return call("PATCH", "/api/requests/" + id, token, Json.write(Map.of("status", status, "version", version)));
    }

    // ---- US3: guest sign-in
    @Test public void guestSignsInWithRoomAndCode() throws Exception {
        Answer a = guestLogin("204", "4821");
        assertEquals(200, a.status());
        assertEquals("GUEST", a.json().get("role"));
    }

    @Test public void wrongCodeAndUnknownRoomGiveTheSameAnswer() throws Exception {
        Answer wrong = guestLogin("204", "0000"), unknown = guestLogin("999", "0000");
        assertEquals(401, wrong.status());
        assertEquals(wrong, unknown);
    }

    @Test public void fiveWrongCodesLockTheRoomForFiveMinutes() throws Exception {
        for (int k = 0; k < 5; k++) assertEquals(401, guestLogin("204", "0000").status());
        assertEquals(429, guestLogin("204", "4821").status());
        assertEquals("another room is not affected", 200, guestLogin("101", "1357").status());
        clock.now = clock.now.plus(Duration.ofMinutes(6));
        assertEquals(200, guestLogin("204", "4821").status());
    }

    // ---- US5: send a request, the four scenarios of the document
    @Test public void validRequestIsSavedAndConfirmed() throws Exception {
        String t = guest("204", "4821");
        Answer a = send(t, 1, "k1");
        assertEquals(201, a.status());
        assertEquals("NEW", a.json().get("status"));
        assertEquals("204", a.json().get("room"));
        assertNotNull(a.json().get("id"));
        assertEquals(1, call("GET", "/api/requests/mine", t, null).list().size());
    }

    @Test public void requestWithoutServiceIsRefused() throws Exception {
        String t = guest("204", "4821");
        assertEquals(400, call("POST", "/api/requests", t, "{\"note\":\"\",\"client_key\":\"k\"}").status());
        assertEquals(400, send(t, 99, "k").status());
        assertEquals(0, call("GET", "/api/requests/mine", t, null).list().size());
    }

    @Test public void doubleTapCreatesOneRequest() throws Exception {
        String t = guest("204", "4821");
        ExecutorService two = Executors.newFixedThreadPool(2);
        Callable<Answer> tap = () -> send(t, 2, "same");
        List<Future<Answer>> f = two.invokeAll(List.of(tap, tap));
        two.shutdown();
        assertEquals(f.get(0).get().json().get("id"), f.get(1).get().json().get("id"));
        assertEquals(1, call("GET", "/api/requests/mine", t, null).list().size());
    }

    @Test public void requestWithoutSignInIsRefused() throws Exception {
        assertEquals(401, send(null, 1, "k").status());
        assertEquals(401, send("made-up", 1, "k").status());
        assertEquals(0, call("GET", "/api/requests", staff("reception"), null).list().size());
    }

    @Test public void longNoteIsRefusedAndHebrewNoteIsKept() throws Exception {
        String t = guest("204", "4821");
        assertEquals(400, call("POST", "/api/requests", t, Json.write(Map.of("service_id", 1L, "note", "א".repeat(201), "client_key", "a"))).status());
        Answer ok = call("POST", "/api/requests", t, Json.write(Map.of("service_id", 1L, "note", "שתי \"מגבות\"\nגדולות", "client_key", "b")));
        assertEquals("שתי \"מגבות\"\nגדולות", ok.json().get("note"));
    }

    // ---- T10: a guest never reaches another room
    @Test public void guestSeesOnlyTheirOwnRoom() throws Exception {
        send(guest("204", "4821"), 1, "k");
        String other = guest("101", "1357");
        assertEquals(0, call("GET", "/api/requests/mine", other, null).list().size());
        assertEquals(403, call("GET", "/api/requests", other, null).status());
        assertEquals(403, call("GET", "/api/requests/1001/history", other, null).status());
        assertEquals(403, call("GET", "/api/report", other, null).status());
    }

    // ---- US7, US8: staff
    @Test public void wrongStaffPasswordIsRefused() throws Exception {
        assertEquals(401, call("POST", "/api/staff/login", null, "{\"username\":\"reception\",\"password\":\"x\"}").status());
    }

    @Test public void listIsFilteredAndOldestFirst() throws Exception {
        String t = guest("204", "4821"), r = staff("reception");
        Object first = send(t, 1, "a").json().get("id");
        clock.now = clock.now.plusSeconds(60);
        send(t, 5, "b");
        List<Map<String, Object>> all = call("GET", "/api/requests?status=OPEN", r, null).list();
        assertEquals(2, all.size());
        assertEquals(first, all.get(0).get("id"));
        assertEquals(1, call("GET", "/api/requests?service=5", r, null).list().size());
        assertEquals(0, call("GET", "/api/requests?status=DONE", r, null).list().size());
        assertEquals(400, call("GET", "/api/requests?status=NOPE", r, null).status());
    }

    @Test public void housekeepingSeesOnlyItsOwnWork() throws Exception {
        String t = guest("204", "4821"), h = staff("house");
        send(t, 1, "a");
        Object repair = send(t, 5, "b").json().get("id");
        assertEquals(1, call("GET", "/api/requests", h, null).list().size());
        assertEquals(403, move(h, repair, "IN_PROGRESS", 1).status());
    }

    // ---- US9: change status, the four scenarios of the document
    @Test public void statusChangeIsSavedWithNameAndTime() throws Exception {
        Object id = send(guest("204", "4821"), 1, "k").json().get("id");
        String h = staff("house");
        clock.now = clock.now.plus(Duration.ofMinutes(3));
        assertEquals("IN_PROGRESS", move(h, id, "IN_PROGRESS", 1).json().get("status"));
        List<Map<String, Object>> log = call("GET", "/api/requests/" + id + "/history", h, null).list();
        assertEquals(2, log.size());
        assertEquals("יוסי ממשק הבית", log.get(1).get("changed_by"));
        assertEquals(clock.millis(), log.get(1).get("changed_at"));
    }

    @Test public void doneRequestCannotGoBack() throws Exception {
        Object id = send(guest("204", "4821"), 1, "k").json().get("id");
        String r = staff("reception");
        assertEquals("cannot skip a step", 409, move(r, id, "DONE", 1).status());
        move(r, id, "IN_PROGRESS", 1);
        assertEquals(200, move(r, id, "DONE", 2).status());
        assertEquals(409, move(r, id, "IN_PROGRESS", 3).status());
    }

    @Test public void guestAndManagerCannotChangeStatus() throws Exception {
        String t = guest("204", "4821");
        Object id = send(t, 1, "k").json().get("id");
        assertEquals(403, move(t, id, "IN_PROGRESS", 1).status());
        assertEquals(403, move(staff("manager"), id, "IN_PROGRESS", 1).status());
    }

    @Test public void secondWorkerWithOldScreenIsRefused() throws Exception {
        Object id = send(guest("204", "4821"), 1, "k").json().get("id");
        assertEquals(200, move(staff("reception"), id, "IN_PROGRESS", 1).status());
        assertEquals(409, move(staff("house"), id, "CANCELLED", 1).status());
    }

    @Test public void onlyReceptionCancels() throws Exception {
        Object id = send(guest("204", "4821"), 1, "k").json().get("id");
        assertEquals(403, move(staff("house"), id, "CANCELLED", 1).status());
        assertEquals(200, move(staff("reception"), id, "CANCELLED", 1).status());
    }

    // ---- US11: report
    @Test public void reportCountsAndAverages() throws Exception {
        String t = guest("204", "4821"), r = staff("reception"), m = staff("manager");
        assertTrue(call("GET", "/api/report", m, null).text().contains("\"avg_minutes\":null"));
        Object id = send(t, 1, "a").json().get("id");
        send(t, 1, "b");
        move(r, id, "IN_PROGRESS", 1);
        clock.now = clock.now.plus(Duration.ofMinutes(12));
        move(r, id, "DONE", 2);
        Map<String, Object> report = call("GET", "/api/report", m, null).json();
        assertEquals(2L, report.get("total"));
        assertEquals(12.0, report.get("avg_minutes"));
        assertEquals(2L, report.get("razid_demo"));
        assertEquals(403, call("GET", "/api/report", r, null).status());
    }

    // ---- general
    @Test public void sessionEndsOnLogoutAndAfterTwelveHours() throws Exception {
        String t = guest("204", "4821"), other = guest("101", "1357");
        call("POST", "/api/logout", t, null);
        assertEquals(401, call("GET", "/api/requests/mine", t, null).status());
        clock.now = clock.now.plus(Duration.ofHours(13));
        assertEquals(401, call("GET", "/api/requests/mine", other, null).status());
    }

    @Test public void brokenInputGetsAClearError() throws Exception {
        assertEquals(400, call("POST", "/api/guest/login", null, "{oops").status());
        assertEquals(400, call("POST", "/api/guest/login", null, "{\"room\":5}").status());
        assertEquals(413, call("POST", "/api/guest/login", null, "x".repeat(20_000)).status());
        assertEquals(404, call("GET", "/api/nothing", staff("manager"), null).status());
        assertEquals(6, call("GET", "/api/services", null, null).list().size());
    }

    @Test public void secretsAreNotStoredAsPlainText() {
        Object hash = db.tx(c -> Database.one(c, "select code_hash from rooms where number='204'")).get("code_hash");
        assertFalse(hash.toString().contains("4821"));
    }
}
