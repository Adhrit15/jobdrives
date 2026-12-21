package com.jobdrive.cv;

import java.net.URI;
import java.time.Duration;

/** Where CV files live. Keys are never shown to users; access is only by short-lived signed URL. */
public interface CvStorage {

	void put(String key, byte[] bytes, String contentType);

	void delete(String key);

	/** The file's bytes, for copies to a company's Google Drive (D-76). */
	byte[] get(String key);

	/** A URL that lets whoever holds it read the file for {@code ttl}, then stops working. */
	URI signedUrl(String key, String downloadName, Duration ttl);

}
