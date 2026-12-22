package com.jobdrive.gdrive;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;

import javax.crypto.Cipher;
import javax.crypto.Mac;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;

import com.jobdrive.config.PlatformProperties;

/** Google refresh tokens are encrypted at rest and the consent state is signed, both with CONNECTOR_KEY. */
@Component
class DriveSecrets {

	private final PlatformProperties platform;
	private final SecureRandom random = new SecureRandom();

	DriveSecrets(PlatformProperties platform) {
		this.platform = platform;
	}

	/** Google Drive features need the OAuth client and the encryption key. */
	boolean available() {
		return platform.google().driveEnabled() && StringUtils.hasText(platform.connectorKey());
	}

	String sign(String payload) {
		try {
			Mac mac = Mac.getInstance("HmacSHA256");
			mac.init(new SecretKeySpec(key("drive-state"), "HmacSHA256"));
			return HexFormat.of().formatHex(mac.doFinal(payload.getBytes(StandardCharsets.UTF_8)));
		}
		catch (GeneralSecurityException e) {
			throw new IllegalStateException(e);
		}
	}

	/** The signed, URL-safe form of a consent state. */
	String state(String payload) {
		return Base64.getUrlEncoder().withoutPadding().encodeToString(payload.getBytes(StandardCharsets.UTF_8)) + "."
				+ sign(payload);
	}

	String encrypt(String plain) {
		try {
			byte[] iv = new byte[12];
			random.nextBytes(iv);
			Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
			c.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key("drive-token"), "AES"), new GCMParameterSpec(128, iv));
			byte[] ct = c.doFinal(plain.getBytes(StandardCharsets.UTF_8));
			byte[] out = new byte[iv.length + ct.length];
			System.arraycopy(iv, 0, out, 0, iv.length);
			System.arraycopy(ct, 0, out, iv.length, ct.length);
			return Base64.getEncoder().encodeToString(out);
		}
		catch (GeneralSecurityException e) {
			throw new IllegalStateException(e);
		}
	}

	String decrypt(String enc) {
		try {
			byte[] all = Base64.getDecoder().decode(enc);
			Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
			c.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key("drive-token"), "AES"), new GCMParameterSpec(128, all, 0, 12));
			return new String(c.doFinal(all, 12, all.length - 12), StandardCharsets.UTF_8);
		}
		catch (GeneralSecurityException e) {
			throw new GoogleDriveClient.DriveException("Stored Drive access can't be read (the key changed). Connect again.", true);
		}
	}

	private byte[] key(String purpose) {
		try {
			return MessageDigest.getInstance("SHA-256")
				.digest((purpose + ":" + platform.connectorKey()).getBytes(StandardCharsets.UTF_8));
		}
		catch (GeneralSecurityException e) {
			throw new IllegalStateException(e);
		}
	}

}
