package il.hotel;

import java.sql.Connection;
import java.sql.SQLException;
import java.time.Clock;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The rules for guest requests: create, list, change status and report. */
final class RequestService {
    static final int MAX_NOTE = 200;
    private static final String SELECT = """
        select r.id, r.room, r.service_id, s.name service, s.icon, s.department, r.note, r.status,
               r.version, r.created_at, r.done_at
        from requests r join services s on s.id = r.service_id
        """;

    private final Database db;
    private final RequestGateway gateway;
    private final Clock clock;

    RequestService(Database db, RequestGateway gateway, Clock clock) {
        this.db = db;
        this.gateway = gateway;
        this.clock = clock;
    }

    List<Map<String, Object>> services() {
        return db.tx(c -> Database.list(c, "select id, name, icon from services order by id"));
    }

    /** Saves a request. The same key from the same room returns the first request, so a double tap is harmless. */
    synchronized Map<String, Object> create(Session who, Object serviceId, String note, String key) {
        allow(who, Role.GUEST);
        if (!(serviceId instanceof Long)) throw new ApiException(400, "צריך לבחור שירות");
        if (note.length() > MAX_NOTE) throw new ApiException(400, "ההערה ארוכה מדי, עד 200 תווים");
        if (key.isBlank() || key.length() > 64) throw new ApiException(400, "הבקשה לא תקינה");
        return db.tx(c -> {
            Map<String, Object> old = Database.one(c, SELECT + "where r.room=? and r.client_key=?", who.room(), key);
            if (old != null) return old;
            if (Database.one(c, "select id from services where id=?", serviceId) == null)
                throw new ApiException(400, "השירות לא קיים");
            long now = clock.millis();
            long id = Database.insert(c, """
                insert into requests(room,service_id,note,status,version,client_key,created_at)
                values(?,?,?,'NEW',1,?,?)""", who.room(), serviceId, note, key, now);
            addHistory(c, id, Status.NEW, who, now);
            gateway.forward(c, id, now);
            return find(c, id);
        });
    }

    /** A guest gets only the requests of their own room. */
    List<Map<String, Object>> mine(Session who) {
        allow(who, Role.GUEST);
        return db.tx(c -> Database.list(c, SELECT + "where r.room=? order by r.created_at desc, r.id desc", who.room()));
    }

    /** Oldest first, so nobody is forgotten. Housekeeping gets only its own department. */
    List<Map<String, Object>> forStaff(Session who, String status, String serviceId) {
        allow(who, Role.RECEPTION, Role.HOUSEKEEPING, Role.MANAGER);
        StringBuilder sql = new StringBuilder(SELECT).append("where 1=1");
        List<Object> args = new ArrayList<>();
        if (who.role() == Role.HOUSEKEEPING) sql.append(" and s.department='HOUSEKEEPING'");
        if ("OPEN".equals(status)) sql.append(" and r.status in ('NEW','IN_PROGRESS')");
        else if (status != null) { sql.append(" and r.status=?"); args.add(Status.parse(status).name()); }
        if (serviceId != null) {
            if (!serviceId.matches("\\d{1,9}")) throw new ApiException(400, "השירות לא קיים");
            sql.append(" and r.service_id=?");
            args.add(Long.valueOf(serviceId));
        }
        return db.tx(c -> Database.list(c, sql + " order by r.created_at, r.id", args.toArray()));
    }

    /** version is what the worker saw. If someone else changed the request since then, the update is refused. */
    Map<String, Object> changeStatus(Session who, long id, Status next, Object version) {
        allow(who, Role.RECEPTION, Role.HOUSEKEEPING);
        return db.tx(c -> {
            Map<String, Object> r = visible(c, who, id);
            if (!(version instanceof Long v) || v != ((Number) r.get("version")).longValue()) throw changed();
            if (!Status.valueOf((String) r.get("status")).canMoveTo(next))
                throw new ApiException(409, "אי אפשר לעבור לסטטוס הזה");
            if (next == Status.CANCELLED) allow(who, Role.RECEPTION);
            long now = clock.millis();
            int rows = Database.run(c, "update requests set status=?, version=version+1, done_at=? where id=? and version=?",
                next.name(), next == Status.DONE ? now : null, id, version);
            if (rows == 0) throw changed();
            addHistory(c, id, next, who, now);
            return find(c, id);
        });
    }

    List<Map<String, Object>> history(Session who, long id) {
        allow(who, Role.RECEPTION, Role.HOUSEKEEPING, Role.MANAGER);
        return db.tx(c -> {
            visible(c, who, id);
            return Database.list(c, "select status, changed_by, changed_at from history where request_id=? order by id", id);
        });
    }

    Map<String, Object> report(Session who) {
        allow(who, Role.MANAGER);
        return db.tx(c -> {
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("total", Database.one(c, "select count(*) n from requests").get("n"));
            r.put("by_status", Database.list(c, "select status, count(*) n from requests group by status"));
            r.put("by_service", Database.list(c, """
                select s.name service, count(*) n from requests r join services s on s.id=r.service_id
                group by s.name order by n desc, s.name"""));
            Object avg = Database.one(c, "select avg(done_at - created_at) a from requests where done_at is not null").get("a");
            r.put("avg_minutes", avg == null ? null : Math.round(((Number) avg).doubleValue() / 6000) / 10.0);
            r.put("razid_demo", Database.one(c, "select count(*) n from razid_demo_outbox").get("n"));
            return r;
        });
    }

    private static ApiException changed() {
        return new ApiException(409, "מישהו כבר עדכן את הבקשה. הרשימה תתרענן");
    }

    private static Map<String, Object> visible(Connection c, Session who, long id) throws SQLException {
        Map<String, Object> r = find(c, id);
        if (r == null) throw new ApiException(404, "הבקשה לא נמצאה");
        if (who.role() == Role.HOUSEKEEPING && !"HOUSEKEEPING".equals(r.get("department")))
            throw new ApiException(403, "אין הרשאה לפעולה הזו");
        return r;
    }

    private static Map<String, Object> find(Connection c, long id) throws SQLException {
        return Database.one(c, SELECT + "where r.id=?", id);
    }

    private static void addHistory(Connection c, long id, Status s, Session who, long now) throws SQLException {
        Database.run(c, "insert into history(request_id,status,changed_by,changed_at) values(?,?,?,?)",
            id, s.name(), who.name(), now);
    }

    private static void allow(Session who, Role... roles) {
        for (Role r : roles) if (who.role() == r) return;
        throw new ApiException(403, "אין הרשאה לפעולה הזו");
    }
}
