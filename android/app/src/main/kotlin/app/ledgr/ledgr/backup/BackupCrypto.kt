package app.ledgr.ledgr.backup

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.CipherInputStream
import javax.crypto.CipherOutputStream
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * Streaming AES-256-GCM encryption for optional password-protected cloud backups,
 * plus Android Keystore wrapping so the user's passphrase is never stored in plaintext locally.
 *
 * Container format for `payload.enc`:
 * - 4 bytes magic: "LDBK"
 * - 1 byte version: 1
 * - 4 bytes PBKDF2 iteration count (big-endian)
 * - 1 byte salt length (16)
 * - salt bytes
 * - 1 byte IV length (12)
 * - IV bytes
 * - AES-256-GCM ciphertext + 128-bit auth tag
 */
object BackupCrypto {
    const val ALGO_LABEL = "AES-256-GCM/PBKDF2WithHmacSHA256"
    private val MAGIC = byteArrayOf('L'.code.toByte(), 'D'.code.toByte(), 'B'.code.toByte(), 'K'.code.toByte())
    private const val CONTAINER_VERSION: Byte = 1
    private const val PBKDF2_ITERATIONS = 120_000
    private const val SALT_BYTES = 16
    private const val IV_BYTES = 12
    private const val GCM_TAG_BITS = 128
    private const val KEY_BITS = 256
    private const val BUFFER_BYTES = 64 * 1024
    private const val KEYSTORE_ALIAS = "ledgr_cloud_backup_passphrase_key"

    private fun deriveKey(passphrase: String, salt: ByteArray, iterations: Int): SecretKeySpec {
        val spec = PBEKeySpec(passphrase.toCharArray(), salt, iterations, KEY_BITS)
        val factory = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
        val bytes = try {
            factory.generateSecret(spec).encoded
        } finally {
            spec.clearPassword()
        }
        return SecretKeySpec(bytes, "AES")
    }

    /** Encrypts [input] into [output] using streaming AES-256-GCM (constant memory). */
    fun encryptStream(input: InputStream, output: OutputStream, passphrase: String) {
        require(passphrase.length >= 4) { "Encryption passphrase must be at least 4 characters." }
        val rng = SecureRandom()
        val salt = ByteArray(SALT_BYTES).also(rng::nextBytes)
        val iv = ByteArray(IV_BYTES).also(rng::nextBytes)
        val key = deriveKey(passphrase, salt, PBKDF2_ITERATIONS)

        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.ENCRYPT_MODE, key, GCMParameterSpec(GCM_TAG_BITS, iv))
        }

        val dos = DataOutputStream(output)
        dos.write(MAGIC)
        dos.writeByte(CONTAINER_VERSION.toInt())
        dos.writeInt(PBKDF2_ITERATIONS)
        dos.writeByte(salt.size)
        dos.write(salt)
        dos.writeByte(iv.size)
        dos.write(iv)
        dos.flush()

        val buffer = ByteArray(BUFFER_BYTES)
        CipherOutputStream(output, cipher).use { cos ->
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                cos.write(buffer, 0, read)
            }
            cos.flush()
        }
    }

    /**
     * Decrypts an `LDBK` AES-256-GCM stream into [output].
     * Throws [SecurityException] if the passphrase is wrong or ciphertext authentication fails.
     */
    fun decryptStream(input: InputStream, output: OutputStream, passphrase: String) {
        val dis = DataInputStream(input)
        val magic = ByteArray(4)
        dis.readFully(magic)
        if (!magic.contentEquals(MAGIC)) {
            throw IOException("Encrypted backup payload has an invalid header.")
        }
        val version = dis.readByte()
        if (version != CONTAINER_VERSION) {
            throw IOException("Unsupported encrypted backup version: $version.")
        }
        val iterations = dis.readInt()
        if (iterations !in 10_000..1_000_000) {
            throw IOException("Encrypted backup has invalid key derivation parameters.")
        }
        val saltLen = dis.readUnsignedByte()
        val salt = ByteArray(saltLen).also(dis::readFully)
        val ivLen = dis.readUnsignedByte()
        val iv = ByteArray(ivLen).also(dis::readFully)

        val key = deriveKey(passphrase, salt, iterations)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(GCM_TAG_BITS, iv))
        }

        val buffer = ByteArray(BUFFER_BYTES)
        try {
            CipherInputStream(dis, cipher).use { cis ->
                while (true) {
                    val read = cis.read(buffer)
                    if (read <= 0) break
                    output.write(buffer, 0, read)
                }
                output.flush()
            }
        } catch (e: IOException) {
            if (e.cause is GeneralSecurityException) {
                throw SecurityException("Incorrect passphrase or corrupted encrypted backup.", e)
            }
            throw e
        } catch (e: GeneralSecurityException) {
            throw SecurityException("Incorrect passphrase or corrupted encrypted backup.", e)
        }
    }

    // ---- Android Keystore wrapping for storing the optional auto-backup passphrase locally ----

    private fun getOrCreateMasterKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = ks.getKey(KEYSTORE_ALIAS, null)
        if (existing is SecretKey) return existing

        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            KEYSTORE_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        gen.init(spec)
        return gen.generateKey()
    }

    fun protectPassphraseLocally(plain: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.ENCRYPT_MODE, getOrCreateMasterKey())
        }
        val iv = cipher.iv
        val enc = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(iv, Base64.NO_WRAP) + ":" + Base64.encodeToString(enc, Base64.NO_WRAP)
    }

    fun unprotectPassphraseLocally(wrapped: String?): String? {
        if (wrapped.isNullOrBlank()) return null
        val parts = wrapped.split(":", limit = 2)
        if (parts.size != 2) return null
        return try {
            val iv = Base64.decode(parts[0], Base64.NO_WRAP)
            val enc = Base64.decode(parts[1], Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(Cipher.DECRYPT_MODE, getOrCreateMasterKey(), GCMParameterSpec(GCM_TAG_BITS, iv))
            }
            String(cipher.doFinal(enc), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }
}
