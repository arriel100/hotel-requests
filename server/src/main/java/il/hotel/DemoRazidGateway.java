package il.hotel;

import java.sql.Connection;
import java.sql.SQLException;

/**
 * SIMULATION ONLY. It does not contact REZID.NET: we do not know yet whether that system can be connected.
 * It writes down which requests would have been sent.
 */
final class DemoRazidGateway implements RequestGateway {
    @Override public void forward(Connection c, long requestId, long now) throws SQLException {
        Database.run(c, "insert into razid_demo_outbox values(?,?)", requestId, now);
    }
}
