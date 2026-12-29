package il.hotel;

import java.sql.Connection;
import java.sql.SQLException;

/** Where a new request is passed on to. A real REZID.NET link would be another implementation. */
interface RequestGateway {
    void forward(Connection c, long requestId, long now) throws SQLException;
}
