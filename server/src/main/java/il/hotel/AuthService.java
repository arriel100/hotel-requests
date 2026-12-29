package il.hotel;

import java.time.Clock;
import java.time.Duration;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/** Sign-in for guests and staff, with a lock after too many wrong attempts. */
final class AuthService {
    static final int MAX_ATTEMPTS = 5;
    static final Duration LOCK = Duration.ofMinutes(5);
    private static final Duration SESSION = Duration.ofHours(12);

    private record Failures(int count, long lockedUntil) { }
    record Login(String token, Session session) { }

    private final Database db;
    private final Clock clock;
    private final Map<String, Session> sessions = new ConcurrentHashMap<>();
    private final Map<String, Failures> failures = new ConcurrentHashMap<>();

    AuthService(Database db, Clock clock) {
        this.db = db;
        this.clock = clock;
    }

    Login guest(String room, String code) {
        String key = "room:" + room;
        checkLock(key);
        Map<String, Object> r = db.tx(c -> Database.one(c, "select * from rooms where number=?", room));
        if (r == null || !Passwords.matches(code, (String) r.get("code_hash")))
            throw failed(key, "מספר החדר או הקוד שגויים");
        failures.remove(key);
        return open(new Session(Role.GUEST, room, null, "חדר " + room, expiry()));
    }

    Login staff(String username, String password) {
        String key = "staff:" + username;
        checkLock(key);
        Map<String, Object> s = db.tx(c -> Database.one(c, "select * from staff where username=?", username));
        if (s == null || !Passwords.matches(password, (String) s.get("password_hash")))
            throw failed(key, "שם המשתמש או הסיסמה שגויים");
        failures.remove(key);
        return open(new Session(Role.valueOf((String) s.get("role")), null,
            ((Number) s.get("id")).longValue(), (String) s.get("name"), expiry()));
    }

    /** Finds the session of a token, or answers 401. */
    Session require(String token) {
        Session s = token == null ? null : sessions.get(token);
        if (s == null || s.expiresAt() < clock.millis()) {
            if (token != null) sessions.remove(token);
            throw new ApiException(401, "צריך להתחבר מחדש");
        }
        return s;
    }

    void logout(String token) { sessions.remove(token); }

    private long expiry() { return clock.millis() + SESSION.toMillis(); }

    private Login open(Session s) {
        String token = Passwords.token();
        sessions.put(token, s);
        return new Login(token, s);
    }

    private void checkLock(String key) {
        Failures f = failures.get(key);
        if (f != null && f.lockedUntil() > clock.millis())
            throw new ApiException(429, "יותר מדי ניסיונות. אפשר לנסות שוב בעוד 5 דקות");
    }

    private ApiException failed(String key, String message) {
        failures.compute(key, (k, f) -> {
            boolean expired = f == null || (f.lockedUntil() > 0 && f.lockedUntil() <= clock.millis());
            int count = expired ? 1 : f.count() + 1;
            return new Failures(count, count >= MAX_ATTEMPTS ? clock.millis() + LOCK.toMillis() : 0);
        });
        return new ApiException(401, message);
    }
}
