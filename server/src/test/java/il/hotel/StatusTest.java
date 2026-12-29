package il.hotel;

import org.junit.Test;

import static org.junit.Assert.assertEquals;

public class StatusTest {
    @Test public void onlyTheAgreedMovesAreAllowed() {
        String allowed = "NEW>IN_PROGRESS NEW>CANCELLED IN_PROGRESS>DONE IN_PROGRESS>CANCELLED ";
        StringBuilder found = new StringBuilder();
        for (Status a : Status.values()) for (Status b : Status.values())
            if (a.canMoveTo(b)) found.append(a).append('>').append(b).append(' ');
        assertEquals(allowed, found.toString());
    }
}
