package il.hotel;

import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Base64;

/** Stores codes and passwords as salted hashes, never as plain text. */
final class Passwords {
    private static final SecureRandom RANDOM = new SecureRandom();

    static String hash(String secret) {
        byte[] salt = new byte[16];
        RANDOM.nextBytes(salt);
        return encode(salt) + ":" + encode(derive(secret, salt));
    }

    static boolean matches(String secret, String stored) {
        String[] p = stored.split(":");
        byte[] salt = Base64.getDecoder().decode(p[0]);
        return MessageDigest.isEqual(derive(secret, salt), Base64.getDecoder().decode(p[1]));
    }

    static String token() {
        byte[] b = new byte[32];
        RANDOM.nextBytes(b);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(b);
    }

    private static String encode(byte[] b) { return Base64.getEncoder().encodeToString(b); }

    private static byte[] derive(String secret, byte[] salt) {
        try {
            return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                .generateSecret(new PBEKeySpec(secret.toCharArray(), salt, 120_000, 256)).getEncoded();
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    private Passwords() { }
}
