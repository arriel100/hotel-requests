package il.hotel;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** The REST API: turns HTTP calls into calls to the services, and errors into clear answers. */
final class ApiServer implements AutoCloseable {
    private static final int MAX_BODY = 10_000;
    private static final Pattern ONE = Pattern.compile("/api/requests/(\\d{1,15})(/history)?");
    private record Reply(int status, Object body) { }

    private final AuthService auth;
    private final RequestService requests;
    private final HttpServer http;
    private final ExecutorService pool = Executors.newFixedThreadPool(16);

    ApiServer(String host, int port, AuthService auth, RequestService requests) throws IOException {
        this.auth = auth;
        this.requests = requests;
        http = HttpServer.create(new InetSocketAddress(host, port), 0);
        http.createContext("/", this::handle);
        http.setExecutor(pool);
        http.start();
    }

    int port() { return http.getAddress().getPort(); }

    private void handle(HttpExchange x) throws IOException {
        Reply reply;
        try {
            reply = route(x);
        } catch (ApiException e) {
            reply = new Reply(e.status, Map.of("error", e.getMessage()));
        } catch (RuntimeException e) {
            System.err.println("Unexpected error in " + x.getRequestMethod() + " " + x.getRequestURI().getPath());
            e.printStackTrace();
            reply = new Reply(500, Map.of("error", "משהו השתבש. נסו שוב"));
        }
        byte[] out = Json.write(reply.body()).getBytes(StandardCharsets.UTF_8);
        x.getResponseHeaders().set("Content-Type", "application/json; charset=utf-8");
        x.sendResponseHeaders(reply.status(), out.length);
        x.getResponseBody().write(out);
        x.close();
    }

    private Reply route(HttpExchange x) throws IOException {
        String path = x.getRequestURI().getPath();
        String call = x.getRequestMethod() + " " + path;
        switch (call) {
            case "GET /api/health": return new Reply(200, Map.of("ok", true));
            case "GET /api/services": return new Reply(200, requests.services());
            case "POST /api/guest/login": {
                Map<String, Object> b = body(x);
                return login(auth.guest(text(b, "room"), text(b, "code")));
            }
            case "POST /api/staff/login": {
                Map<String, Object> b = body(x);
                return login(auth.staff(text(b, "username"), text(b, "password")));
            }
            default:
        }
        String token = token(x);
        Session who = auth.require(token);
        switch (call) {
            case "POST /api/logout": auth.logout(token); return new Reply(200, Map.of("ok", true));
            case "GET /api/requests/mine": return new Reply(200, requests.mine(who));
            case "GET /api/report": return new Reply(200, requests.report(who));
            case "GET /api/requests": {
                Map<String, String> q = query(x);
                return new Reply(200, requests.forStaff(who, q.get("status"), q.get("service")));
            }
            case "POST /api/requests": {
                Map<String, Object> b = body(x);
                return new Reply(201, requests.create(who, b.get("service_id"), text(b, "note").strip(), text(b, "client_key")));
            }
            default:
        }
        Matcher m = ONE.matcher(path);
        if (m.matches()) {
            long id = Long.parseLong(m.group(1));
            if (m.group(2) != null && x.getRequestMethod().equals("GET")) return new Reply(200, requests.history(who, id));
            if (m.group(2) == null && x.getRequestMethod().equals("PATCH")) {
                Map<String, Object> b = body(x);
                return new Reply(200, requests.changeStatus(who, id, Status.parse(b.get("status")), b.get("version")));
            }
        }
        throw new ApiException(404, "הכתובת לא קיימת");
    }

    private static Reply login(AuthService.Login l) {
        Map<String, Object> r = new LinkedHashMap<>();
        r.put("token", l.token());
        r.put("role", l.session().role());
        r.put("name", l.session().name());
        return new Reply(200, r);
    }

    private static String token(HttpExchange x) {
        String h = x.getRequestHeaders().getFirst("Authorization");
        return h != null && h.startsWith("Bearer ") ? h.substring(7) : null;
    }

    private static Map<String, Object> body(HttpExchange x) throws IOException {
        byte[] b = x.getRequestBody().readNBytes(MAX_BODY + 1);
        if (b.length > MAX_BODY) throw new ApiException(413, "הבקשה גדולה מדי");
        return Json.parseObject(new String(b, StandardCharsets.UTF_8));
    }

    private static String text(Map<String, Object> b, String key) {
        Object v = b.get(key);
        if (v == null) return "";
        if (!(v instanceof String s)) throw new ApiException(400, "הבקשה לא תקינה");
        return s;
    }

    private static Map<String, String> query(HttpExchange x) {
        Map<String, String> q = new HashMap<>();
        String raw = x.getRequestURI().getRawQuery();
        if (raw != null) for (String pair : raw.split("&")) {
            int k = pair.indexOf('=');
            if (k > 0) q.put(pair.substring(0, k), URLDecoder.decode(pair.substring(k + 1), StandardCharsets.UTF_8));
        }
        return q;
    }

    @Override public void close() {
        http.stop(0);
        pool.shutdownNow();
    }
}
