package il.hotel;

/** An error the user should see, with its HTTP status code. */
final class ApiException extends RuntimeException {
    final int status;

    ApiException(int status, String message) {
        super(message);
        this.status = status;
    }
}
