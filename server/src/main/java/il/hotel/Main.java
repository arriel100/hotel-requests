package il.hotel;

import java.time.Clock;

/** Starts the demo server. It listens on this computer only; the emulator reaches it at 10.0.2.2. */
public final class Main {
    public static void main(String[] args) throws Exception {
        String file = args.length > 0 ? args[0] : "./data/hotel";
        Clock clock = Clock.systemUTC();
        Database db = new Database("jdbc:h2:file:" + file);
        ApiServer server = new ApiServer("127.0.0.1", 8080, new AuthService(db, clock),
            new RequestService(db, new DemoRazidGateway(), clock));
        System.out.println("Hotel server is running on http://localhost:" + server.port());
        Runtime.getRuntime().addShutdownHook(new Thread(() -> { server.close(); db.close(); }));
    }

    private Main() { }
}
