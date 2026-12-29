package il.hotel;

import java.util.Set;

/** Request status, and which moves between statuses are allowed. */
enum Status {
    NEW, IN_PROGRESS, DONE, CANCELLED;

    boolean canMoveTo(Status next) {
        return switch (this) {
            case NEW -> Set.of(IN_PROGRESS, CANCELLED).contains(next);
            case IN_PROGRESS -> Set.of(DONE, CANCELLED).contains(next);
            case DONE, CANCELLED -> false;
        };
    }

    static Status parse(Object text) {
        try {
            return valueOf(String.valueOf(text));
        } catch (IllegalArgumentException e) {
            throw new ApiException(400, "סטטוס לא מוכר");
        }
    }
}
