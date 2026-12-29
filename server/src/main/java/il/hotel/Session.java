package il.hotel;

/** A signed-in user. room is set for guests only, staffId for staff only. */
record Session(Role role, String room, Long staffId, String name, long expiresAt) { }
