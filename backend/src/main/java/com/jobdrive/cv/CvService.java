package com.jobdrive.cv;

import java.io.IOException;
import java.net.URI;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Instant;
import java.util.HexFormat;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

import org.apache.tika.Tika;
import org.apache.tika.io.TikaInputStream;
import org.apache.tika.metadata.Metadata;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import com.jobdrive.common.ApiException;
import com.jobdrive.taxonomy.SkillTagger;
import com.jobdrive.taxonomy.Taxonomy;

/**
 * CV upload, text extraction, tagging, signed access and retention (brief: "Validate uploads by
 * type and size", "record consent at CV upload", "store a retention date on each CV").
 */
@Service
public class CvService {

	private static final Logger log = LoggerFactory.getLogger(CvService.class);

	static final String PDF = "application/pdf";
	static final String DOCX = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
	private static final Map<String, String> EXTENSIONS = Map.of(PDF, ".pdf", DOCX, ".docx");

	public record SignedUrl(URI url, long expiresInSeconds) {
	}

	private final CvDocumentRepository cvs;
	private final CvStorage storage;
	private final SkillService skills;
	private final SkillTagger tagger;
	private final Taxonomy taxonomy;
	private final CvProperties props;
	private final StorageProperties storageProps;
	private final Clock clock;
	private final Tika tika = new Tika();

	CvService(CvDocumentRepository cvs, CvStorage storage, SkillService skills, SkillTagger tagger, Taxonomy taxonomy,
			CvProperties props, StorageProperties storageProps, Clock clock) {
		this.cvs = cvs;
		this.storage = storage;
		this.skills = skills;
		this.tagger = tagger;
		this.taxonomy = taxonomy;
		this.props = props;
		this.storageProps = storageProps;
		this.clock = clock;
	}

	@Transactional
	public CvView upload(UUID seekerId, String originalName, byte[] bytes, boolean consent) {
		if (!consent) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "CONSENT_REQUIRED",
					"Please agree to share your CV with recruiters of the drives you enroll in.");
		}
		if (bytes.length == 0) {
			throw new ApiException(HttpStatus.BAD_REQUEST, "CV_EMPTY", "That file is empty. Choose your CV again.");
		}
		if (bytes.length > props.maxBytes()) {
			throw tooLarge();
		}
		String mime = detect(bytes);
		if (!EXTENSIONS.containsKey(mime)) {
			// Decided by the file's content, not its name or the browser's claim: a renamed file is caught.
			throw new ApiException(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "CV_TYPE_INVALID",
					"Upload your CV as a PDF or a Word (.docx) file.");
		}
		String text = extract(bytes);
		Instant now = clock.instant();

		String key = "cvs/" + seekerId + "/" + UUID.randomUUID() + EXTENSIONS.get(mime);
		storage.put(key, bytes, mime);
		Optional<CvDocument> previous = cvs.findBySeekerId(seekerId);
		previous.ifPresent(old -> {
			cvs.delete(old);
			cvs.flush();
			deleteFileAfterCommit(old.getStorageKey());
		});
		CvDocument cv = cvs.save(new CvDocument(seekerId, key, cleanName(originalName, mime), mime, bytes.length,
				sha256(bytes), text, taxonomy.version(), props.consentVersion(), now, now.plus(props.retention())));

		Set<String> found = tagger.tag(text);
		skills.applyAuto(seekerId, found);
		log.info("CV stored for seeker {}: {} bytes, {} chars of text, {} skills", seekerId, bytes.length,
				text == null ? 0 : text.length(), found.size());
		return view(cv);
	}

	@Transactional(readOnly = true)
	public Optional<CvView> find(UUID seekerId) {
		return cvs.findBySeekerId(seekerId).map(this::view);
	}

	@Transactional(readOnly = true)
	public boolean hasCv(UUID seekerId) {
		return cvs.existsBySeekerId(seekerId);
	}

	@Transactional(readOnly = true)
	public Optional<CvDocument> document(UUID seekerId) {
		return cvs.findBySeekerId(seekerId);
	}

	/** Only for the owner or an authorised recruiter: callers check access first. */
	@Transactional(readOnly = true)
	public SignedUrl signedUrl(UUID seekerId) {
		CvDocument cv = cvs.findBySeekerId(seekerId).orElseThrow(CvService::notFound);
		return new SignedUrl(storage.signedUrl(cv.getStorageKey(), cv.getFileName(), storageProps.signedUrlTtl()),
				storageProps.signedUrlTtl().toSeconds());
	}

	/** Enrolling keeps the CV for another retention period (D-21). */
	@Transactional
	public void extendRetention(UUID seekerId) {
		cvs.findBySeekerId(seekerId).ifPresent(cv -> cv.extendRetention(clock.instant().plus(props.retention())));
	}

	/** The seeker deletes their CV: file, text and CV-derived tags go (D-49). */
	@Transactional
	public void delete(UUID seekerId) {
		CvDocument cv = cvs.findBySeekerId(seekerId).orElseThrow(CvService::notFound);
		remove(cv);
	}

	/** "Delete my account": CV and every tag (D-22). */
	@Transactional
	public void eraseFor(UUID seekerId) {
		cvs.findBySeekerId(seekerId).ifPresent(this::remove);
		skills.eraseFor(seekerId);
	}

	/**
	 * CVs past their retention date are deleted with their text (D-21). Nightly, and also soon after
	 * start-up: a free server that sleeps at night would never reach the nightly time.
	 */
	@Scheduled(initialDelayString = "4m", fixedDelayString = "12h")
	@Scheduled(cron = "${jobdrive.cv.retention-cron}")
	@Transactional
	public int purgeExpired() {
		var expired = cvs.findByRetentionUntilBefore(clock.instant());
		expired.forEach(this::remove);
		if (!expired.isEmpty()) {
			log.info("Retention: deleted {} expired CVs", expired.size());
		}
		return expired.size();
	}

	private void remove(CvDocument cv) {
		cvs.delete(cv);
		skills.applyAuto(cv.getSeekerId(), Set.of());
		deleteFileAfterCommit(cv.getStorageKey());
	}

	/** The row goes in the transaction; the file only once that has committed. */
	private void deleteFileAfterCommit(String key) {
		Runnable delete = () -> {
			try {
				storage.delete(key);
			}
			catch (RuntimeException e) {
				log.warn("Could not delete CV file {}; it is no longer referenced", key, e);
			}
		};
		if (TransactionSynchronizationManager.isSynchronizationActive()) {
			TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
				@Override
				public void afterCommit() {
					delete.run();
				}
			});
		}
		else {
			delete.run();
		}
	}

	private CvView view(CvDocument cv) {
		String text = cv.getExtractedText();
		return new CvView(cv.getFileName(), cv.getMime(), cv.getSizeBytes(), cv.getUploadedAt(), cv.getRetentionUntil(),
				text != null && !text.isBlank(), skills.tags(cv.getSeekerId()));
	}

	private String detect(byte[] bytes) {
		try (TikaInputStream in = TikaInputStream.get(bytes)) {
			return tika.detect(in, new Metadata());
		}
		catch (IOException e) {
			throw unreadable();
		}
	}

	private String extract(byte[] bytes) {
		try (TikaInputStream in = TikaInputStream.get(bytes)) {
			String text = tika.parseToString(in, new Metadata(), props.maxTextChars());
			String clean = text == null ? "" : text.replaceAll("[\\t\\x0B\\f\\r ]+", " ").replaceAll("\\n\\s*\\n+", "\n").strip();
			return clean.isEmpty() ? null : clean;
		}
		catch (Exception e) {
			// Encrypted or corrupt files: the recruiter couldn't open them either.
			throw unreadable();
		}
	}

	private static String cleanName(String original, String mime) {
		String name = original == null ? "" : original.replaceAll("[\\\\/:*?\"<>|\\p{Cntrl}]", "").strip();
		if (name.isEmpty()) {
			name = "cv";
		}
		if (name.length() > 120) {
			name = name.substring(0, 120);
		}
		String ext = EXTENSIONS.get(mime);
		return name.toLowerCase().endsWith(ext) ? name : name + ext;
	}

	private static String sha256(byte[] bytes) {
		try {
			return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
		}
		catch (NoSuchAlgorithmException e) {
			throw new IllegalStateException(e);
		}
	}

	public static ApiException tooLarge() {
		return new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "CV_TOO_LARGE", "Your CV must be smaller than 5 MB.");
	}

	private static ApiException unreadable() {
		return new ApiException(HttpStatus.BAD_REQUEST, "CV_UNREADABLE",
				"We couldn't read that file. If it is password-protected, save an unprotected copy and try again.");
	}

	static ApiException notFound() {
		return new ApiException(HttpStatus.NOT_FOUND, "CV_NOT_FOUND", "You haven't uploaded a CV yet.");
	}

}
