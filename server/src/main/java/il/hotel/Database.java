package il.hotel;

import org.h2.jdbcx.JdbcConnectionPool;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.ResultSetMetaData;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** The SQL database: tables, demo data and short helpers for queries. */
final class Database implements AutoCloseable {
    interface Work<T> { T run(Connection c) throws SQLException; }

    private final JdbcConnectionPool pool;

    Database(String url) {
        pool = JdbcConnectionPool.create(url, "sa", "");
        tx(c -> {
            try (Statement s = c.createStatement()) {
                s.execute("""
                    create table if not exists rooms(
                      number varchar(10) primary key, code_hash varchar(200) not null);
                    create table if not exists services(
                      id bigint primary key, name varchar(60) not null,
                      department varchar(20) not null, icon varchar(20) not null);
                    create table if not exists staff(
                      id bigint auto_increment primary key, username varchar(40) unique not null,
                      name varchar(60) not null, role varchar(20) not null, password_hash varchar(200) not null);
                    create table if not exists requests(
                      id bigint auto_increment(1001) primary key,
                      room varchar(10) not null references rooms(number),
                      service_id bigint not null references services(id),
                      note varchar(200) not null, status varchar(20) not null, version int not null,
                      client_key varchar(64) not null, created_at bigint not null, done_at bigint,
                      constraint one_per_tap unique(room, client_key));
                    create table if not exists history(
                      id bigint auto_increment primary key,
                      request_id bigint not null references requests(id),
                      status varchar(20) not null, changed_by varchar(60) not null, changed_at bigint not null);
                    create table if not exists razid_demo_outbox(
                      request_id bigint primary key references requests(id), sent_at bigint not null);
                    """);
            }
            if (((Number) one(c, "select count(*) n from rooms").get("n")).intValue() == 0) seed(c);
            return null;
        });
    }

    /** Invented data for the demo. No real guests, staff or passwords. */
    private static void seed(Connection c) throws SQLException {
        String[][] rooms = {{"101", "1357"}, {"204", "4821"}, {"305", "7264"}, {"412", "9038"}};
        for (String[] r : rooms) run(c, "insert into rooms values(?,?)", r[0], Passwords.hash(r[1]));
        Object[][] services = {
            {1, "מגבות", "HOUSEKEEPING", "towel"}, {2, "שמפו וסבון", "HOUSEKEEPING", "soap"},
            {3, "ניקיון החדר", "HOUSEKEEPING", "clean"}, {4, "כרית או שמיכה", "HOUSEKEEPING", "bed"},
            {5, "תקלה בחדר", "RECEPTION", "repair"}, {6, "שירות אחר", "RECEPTION", "other"}};
        for (Object[] s : services) run(c, "insert into services values(?,?,?,?)", s);
        String[][] staff = {
            {"reception", "דנה מהקבלה", "RECEPTION"}, {"house", "יוסי ממשק הבית", "HOUSEKEEPING"},
            {"manager", "מיכל המנהלת", "MANAGER"}};
        for (String[] s : staff)
            run(c, "insert into staff(username,name,role,password_hash) values(?,?,?,?)",
                s[0], s[1], s[2], Passwords.hash("demo1234"));
    }

    /** Runs the work as one unit: all of it is saved, or none of it. */
    <T> T tx(Work<T> work) {
        try (Connection c = pool.getConnection()) {
            c.setAutoCommit(false);
            try {
                T result = work.run(c);
                c.commit();
                return result;
            } catch (SQLException | RuntimeException e) {
                c.rollback();
                throw e;
            }
        } catch (SQLException e) {
            throw new IllegalStateException(e);
        }
    }

    static List<Map<String, Object>> list(Connection c, String sql, Object... args) throws SQLException {
        try (PreparedStatement p = c.prepareStatement(sql)) {
            for (int k = 0; k < args.length; k++) p.setObject(k + 1, args[k]);
            try (ResultSet r = p.executeQuery()) {
                ResultSetMetaData m = r.getMetaData();
                List<Map<String, Object>> rows = new ArrayList<>();
                while (r.next()) {
                    Map<String, Object> row = new LinkedHashMap<>();
                    for (int k = 1; k <= m.getColumnCount(); k++) row.put(m.getColumnLabel(k).toLowerCase(), r.getObject(k));
                    rows.add(row);
                }
                return rows;
            }
        }
    }

    /** The first row, or null when nothing was found. */
    static Map<String, Object> one(Connection c, String sql, Object... args) throws SQLException {
        List<Map<String, Object>> rows = list(c, sql, args);
        return rows.isEmpty() ? null : rows.get(0);
    }

    static int run(Connection c, String sql, Object... args) throws SQLException {
        try (PreparedStatement p = c.prepareStatement(sql)) {
            for (int k = 0; k < args.length; k++) p.setObject(k + 1, args[k]);
            return p.executeUpdate();
        }
    }

    static long insert(Connection c, String sql, Object... args) throws SQLException {
        try (PreparedStatement p = c.prepareStatement(sql, Statement.RETURN_GENERATED_KEYS)) {
            for (int k = 0; k < args.length; k++) p.setObject(k + 1, args[k]);
            p.executeUpdate();
            try (ResultSet r = p.getGeneratedKeys()) {
                r.next();
                return r.getLong(1);
            }
        }
    }

    @Override public void close() { pool.dispose(); }
}
